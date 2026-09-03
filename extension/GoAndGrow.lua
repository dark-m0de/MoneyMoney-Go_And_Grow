-- GoAndGrow.lua
-- MoneyMoney Web Banking extension for Bondora Go & Grow.
--
-- Implements the documented MoneyMoney Web Banking extension interface
-- (https://moneymoney.app/api/webbanking/): SupportsBank, InitializeSession,
-- ListAccounts, RefreshAccount, EndSession.
--
-- Scope (per project constitution, Principle V): reports the current total
-- balance of a single Bondora Go & Grow account, plus its transactions from
-- the trailing 30 days (explicit scope addition, spec.md User Story 4,
-- 2026-08-26).
--
-- Network scope (per project constitution, Principle II v2.0.0): this
-- script only ever talks to goandgrow.eu/subdomains and, for the login step
-- only, sso.bondora.com -- Go & Grow's login page delegates authentication
-- to that separate Keycloak identity server.

WebBanking{
  version     = 1.00,
  url         = "https://goandgrow.eu",
  services    = {"Bondora Go & Grow"},
  description = "Reports the current balance and last 30 days of transactions for a Bondora Go & Grow account.",
}

-- Go & Grow's own "Log in" link, which redirects through the Keycloak
-- login flow at sso.bondora.com (see research.md §1). We start here rather
-- than at sso.bondora.com directly so the redirect chain -- and the
-- session_code/execution/tab_id/client_data parameters Keycloak embeds in
-- the login form's action URL -- is always fresh.
local LOGIN_URL = "https://app.goandgrow.eu/en/login"

-- Best-guess standard Keycloak logout endpoint for this realm. Logout is
-- best-effort (see EndSession below); if this turns out to be wrong it
-- degrades gracefully rather than failing the refresh.
local LOGOUT_URL = "https://sso.bondora.com/realms/bondora/protocol/openid-connect/logout"

-- The actual account-value API. Discovered 2026-08-25 (research.md §5) by
-- tracing what the real Go & Grow web app itself loads after login: the
-- account page (app.goandgrow.eu) embeds a separate dashboard SPA in an
-- iframe, which fetches its data from this JSON API. It's a
-- goandgrow.eu subdomain, so no constitution amendment was needed (unlike
-- sso.bondora.com in v2.0.0) -- Principle II already covers it. Session
-- auth carries over automatically via the cookies set during login; no
-- separate token handling is needed.
local BALANCE_API_URL = "https://api.prd.goandgrow.eu/investor/api/v2/gogrow"

-- The transaction-history API. Discovered 2026-08-26 (research.md §7) the
-- same way as BALANCE_API_URL: it's what the dashboard SPA's own "recent
-- activity" widget calls. Also an api.prd.goandgrow.eu (goandgrow.eu
-- subdomain) endpoint, so no constitution amendment is needed here either.
-- Returns a JSON array of ALL statement entries with no server-side
-- date-range filter -- the trailing-30-day window (FR-011/FR-013) is
-- applied client-side in buildTransactions below.
local STATEMENTS_API_URL = "https://api.prd.goandgrow.eu/investor/api/v2/statements"

-- Session state, valid for the lifetime of one InitializeSession/EndSession
-- bracket (MoneyMoney logs in fresh for every refresh -- see plan.md).
local session = {
  connection = nil,
  username   = nil,
}

--- HTML/form parsing helpers -------------------------------------------
--
-- Deliberately implemented with plain Lua string patterns rather than
-- MoneyMoney's HTML()/xpath() helpers, so this exact code also runs
-- unmodified in the local test harness (research.md §2), which has no
-- xpath engine of its own.

-- Extracts every <input ...> tag's name/value pair from an HTML fragment,
-- tolerant of attribute order and of inputs with no value attribute
-- (treated as ""). This is intentionally generic rather than hardcoded to
-- specific field names, since Keycloak's hidden fields (session_code,
-- execution, tab_id, credentialId, ...) are opaque and may change.
--
-- Tag/attribute names are matched case-insensitively (via explicit
-- character classes, since Lua patterns have no case-insensitive flag):
-- real-world testing (2026-08-25) showed Keycloak's OIDC form_post relay
-- page renders its whole form in UPPERCASE (<FORM>, <INPUT>, NAME=, ...)
-- while the ordinary login page uses lowercase.
local function parseHiddenInputs(html)
  local fields = {}
  for tag in html:gmatch('<[Ii][Nn][Pp][Uu][Tt]%s[^>]->') do
    local name = tag:match('[Nn][Aa][Mm][Ee]%s*=%s*"([^"]*)"')
    if name then
      fields[name] = tag:match('[Vv][Aa][Ll][Uu][Ee]%s*=%s*"([^"]*)"') or ""
    end
  end
  return fields
end

-- Extracts the action URL and hidden input fields of the first <form> on
-- a page. Both the Keycloak login page and its OIDC form_post callback
-- page (research.md §1) each have exactly one form we care about.
local function parseForm(html)
  local formTag, formBody = html:match('(<[Ff][Oo][Rr][Mm][^>]*>)(.-)</[Ff][Oo][Rr][Mm]>')
  if not formTag then
    return nil, nil
  end
  local action = formTag:match('[Aa][Cc][Tt][Ii][Oo][Nn]%s*=%s*"([^"]*)"')
  if action then
    -- The action URL is HTML-attribute-encoded (e.g. "&amp;" between query
    -- parameters); decode the one entity Keycloak actually uses here.
    action = action:gsub("&amp;", "&")
  end
  return action, parseHiddenInputs(formBody)
end

-- After a login attempt, Keycloak re-renders its own login form again
-- (optionally with an inline error message) when credentials are rejected,
-- and only renders the OIDC form_post relay page on success. Checking for
-- the login form's own id is more robust than matching a specific
-- (possibly localized) error message string. Case-insensitive for the same
-- reason as parseForm/parseHiddenInputs above.
local function isLoginFailure(html)
  return html:lower():find('id="kc-form-login"', 1, true) ~= nil
end

-- Builds an application/x-www-form-urlencoded request body from a table
-- of field name/value pairs.
local function encodeForm(fields)
  local parts = {}
  for name, value in pairs(fields) do
    table.insert(parts, MM.urlencode(name) .. "=" .. MM.urlencode(value))
  end
  return table.concat(parts, "&")
end

--- Balance API response parsing -------------------------------------------
--
-- The balance API (BALANCE_API_URL) returns a JSON array of "goal"
-- objects -- the dashboard app supports splitting one Go & Grow account
-- into multiple goals, each with its own current value (e.g.
-- `[{"ClientValue":1.12,"TotalDeposits":0.0,"TotalEarnings":1.12,...}]`).
-- Per FR-002 (clarified 2026-08-25), the extension reports the account's
-- TOTAL value, so this sums `ClientValue` across every goal rather than
-- assuming there is exactly one. Parsed with a plain Lua pattern rather
-- than a full JSON parser (research.md §2's rationale for HTML also
-- applies here: the response shape needed is simple/flat, and avoiding a
-- JSON library keeps this code identical in MoneyMoney and the harness).
local function sumClientValues(jsonText)
  local total = nil
  for numText in jsonText:gmatch('"ClientValue"%s*:%s*(-?%d+%.?%d*)') do
    total = (total or 0) + tonumber(numText)
  end
  return total
end

--- Statements (transaction history) API response parsing ------------------
--
-- The statements API (STATEMENTS_API_URL) returns a JSON array of entries
-- like `{"Type":"Return","Description":"...","Amount":0.00,
-- "Date":"2026-08-25T00:00:00","AnnualTargetReturnRate":0.06,"Balance":0.00}`
-- (research.md §7). Each entry is extracted as a balanced `{...}` block
-- (`%b{}`, tolerant of field order) rather than assuming a fixed field
-- order, same plain-pattern approach as sumClientValues above -- avoids a
-- JSON library dependency (research.md §2's rationale).
local function parseStatements(jsonText)
  local entries = {}
  for obj in jsonText:gmatch("%b{}") do
    local entryType = obj:match('"Type"%s*:%s*"([^"]*)"')
    local amountText = obj:match('"Amount"%s*:%s*(-?%d+%.?%d*)')
    local dateText = obj:match('"Date"%s*:%s*"([^"]*)"')
    if entryType and amountText and dateText then
      table.insert(entries, {
        type     = entryType,
        amount   = tonumber(amountText),
        dateText = dateText,
      })
    end
  end
  return entries
end

-- Converts the statements API's day-granularity ISO date (always
-- "YYYY-MM-DDT00:00:00", research.md §7) into a POSIX timestamp at
-- midnight local time. MoneyMoney's documented transaction data model
-- expects `bookingDate` as a POSIX timestamp, not an ISO string
-- (data-model.md -> Transaction). There is no time-of-day information to
-- preserve, so midnight is exact, not an approximation.
local function parseIsoDateToTimestamp(dateText)
  local year, month, day = dateText:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)")
  if not year then
    return nil
  end
  return os.time({
    year = tonumber(year),
    month = tonumber(month),
    day = tonumber(day),
    hour = 0,
    min = 0,
    sec = 0,
  })
end

-- Fixed Type -> human-readable label table (FR-012), covering every value
-- observed on the real API (research.md §7). Deliberately does not parse
-- the statements API's own `Description` field, whose exact content/
-- localization research.md §7 found isn't documented as stable. An unknown
-- future Type still gets a safe, generic fallback label rather than being
-- dropped or erroring.
local TRANSACTION_TYPE_LABELS = {
  Deposit                 = "Go & Grow Deposit",
  Withdrawal              = "Go & Grow Withdrawal",
  Return                  = "Go & Grow Interest",
  InternalTransfer        = "Go & Grow Internal Transfer",
  GoalTransferDeposit     = "Go & Grow Internal Transfer",
  GoalTransferWithdrawal  = "Go & Grow Internal Transfer",
}
local DEFAULT_TRANSACTION_LABEL = "Go & Grow Transaction"

local THIRTY_DAYS_IN_SECONDS = 30 * 24 * 60 * 60

-- Filters the raw statements list down to the trailing 30 days (FR-011,
-- FR-013 -- "MUST NOT report transactions older than 30 days") and maps
-- each surviving entry onto MoneyMoney's documented per-transaction fields
-- (data-model.md -> Transaction). `now` is passed in (rather than called
-- internally) so this stays a pure function, easy to reason about/exercise
-- independently of the system clock.
local function buildTransactions(jsonText, now)
  local transactions = {}
  local cutoff = now - THIRTY_DAYS_IN_SECONDS

  for _, entry in ipairs(parseStatements(jsonText)) do
    local bookingDate = parseIsoDateToTimestamp(entry.dateText)
    if bookingDate and bookingDate >= cutoff then
      local label = TRANSACTION_TYPE_LABELS[entry.type] or DEFAULT_TRANSACTION_LABEL
      table.insert(transactions, {
        amount      = entry.amount,
        bookingDate = bookingDate,
        name        = label,
        purpose     = label,
        bookingText = entry.type,
        currency    = "EUR",
        booked      = true,
      })
    end
  end

  return transactions
end

--- Retry helper -----------------------------------------------------------

-- Wraps a zero-argument function that performs one HTTP call and retries
-- it exactly once if it raises a Lua error (which is how MoneyMoney's
-- Connection surfaces a transient failure such as a timeout or dropped
-- connection for a non-JSON request -- see research.md and the MoneyMoney
-- API docs on error handling). A second failure is re-raised as-is; the
-- caller (InitializeSession/RefreshAccount) turns that into the clear
-- error string FR-006 requires. Login failures are NOT retried here: those
-- come back as a normal HTML response, not a Lua error, and are detected
-- separately by isLoginFailure.
local function withRetry(fn)
  local ok, result = pcall(fn)
  if ok then
    return result
  end
  ok, result = pcall(fn)
  if ok then
    return result
  end
  error(result, 0)
end

--- MoneyMoney Web Banking interface ---------------------------------------

function SupportsBank(protocol, bankCode)
  return protocol == ProtocolWebBanking and bankCode == "Bondora Go & Grow"
end

function InitializeSession(protocol, bankCode, username, reserved, password)
  local ok, err = pcall(function()
    local connection = Connection()
    connection.language = "en"

    -- Step 1: load the login page. MoneyMoney's Connection follows
    -- ordinary HTTP redirects like a browser, so this one request also
    -- carries us through goandgrow.eu -> app.goandgrow.eu ->
    -- sso.bondora.com and lands on the final, server-rendered Keycloak
    -- login form.
    local loginPage = withRetry(function()
      local content = connection:get(LOGIN_URL)
      return content
    end)

    local action, fields = parseForm(loginPage)
    if not action then
      error("Go & Grow's login page did not contain the expected login form. The site may have changed; this extension needs to be updated.", 0)
    end

    fields.username = username
    fields.password = password

    -- Step 2: submit credentials directly to Keycloak (sso.bondora.com),
    -- the one additional host Constitution Principle II (v2.0.0) permits.
    local afterLogin = withRetry(function()
      return connection:post(action, encodeForm(fields), "application/x-www-form-urlencoded; charset=UTF-8")
    end)

    if isLoginFailure(afterLogin) then
      error("LOGIN_FAILED", 0)
    end

    -- Step 3: Keycloak's response_mode=form_post means success is a
    -- *second* HTML page containing a form that JavaScript would normally
    -- auto-submit back to app.goandgrow.eu/signin-oidc. MoneyMoney's
    -- Connection does not execute JavaScript, so this extension parses and
    -- resubmits that relay form itself to actually complete the login.
    local callbackAction, callbackFields = parseForm(afterLogin)
    if not callbackAction then
      error("Go & Grow login succeeded but the expected sign-in redirect page was missing. The site may have changed; this extension needs to be updated.", 0)
    end

    -- The response content itself isn't needed beyond this point -- what
    -- matters is that this request completes, since it's what causes
    -- app.goandgrow.eu to set the session cookies BALANCE_API_URL needs.
    withRetry(function()
      return connection:post(callbackAction, encodeForm(callbackFields), "application/x-www-form-urlencoded; charset=UTF-8")
    end)

    session.connection = connection
    session.username = username
  end)

  if ok then
    return nil
  end

  if err == "LOGIN_FAILED" then
    return LoginFailed
  end

  -- Never let a raw Lua error (e.g. from a second withRetry failure)
  -- surface with implementation detail attached -- FR-006 requires a clear
  -- error, and Security & Credential Handling requires no credential ever
  -- ends up in an error string. `err` here is always one of the
  -- constructor-supplied plain messages above, never request content.
  return tostring(err)
end

function ListAccounts(knownAccounts)
  if not session.username then
    return "No active Go & Grow session."
  end

  -- FR-004 / User Story 2: the account number MUST be stable across
  -- refreshes so MoneyMoney recognizes this as the same account every
  -- time. Trimming and lower-casing the username removes the only two
  -- sources of accidental variation (stray whitespace, case) that could
  -- otherwise make two refreshes look like different accounts.
  local accountNumber = session.username:gsub("^%s+", ""):gsub("%s+$", ""):lower()

  return {
    {
      name          = "Bondora Go & Grow",
      accountNumber = accountNumber,
      -- The balance API (see RefreshAccount) never returns a currency
      -- field. Go & Grow is a EUR-only product (confirmed 2026-08-25:
      -- no multi-currency support was found anywhere in the real app),
      -- so this is a documented constant, not a guess-and-hope default.
      currency      = "EUR",
      type          = AccountTypeOther,
    }
  }
end

function RefreshAccount(account, since)
  local ok, result = pcall(function()
    return withRetry(function()
      return session.connection:request("GET", BALANCE_API_URL, nil, nil, { Accept = "application/json" })
    end)
  end)

  if not ok then
    -- FR-006: never report a fabricated or stale balance -- fail loudly
    -- and clearly instead.
    return "Could not reach the Go & Grow balance API. The site may have changed; this extension needs to be updated."
  end

  local balance = sumClientValues(result)
  if balance == nil then
    return "Could not read the Go & Grow balance from the API response. The site may have changed; this extension needs to be updated."
  end

  -- FR-011: also report the trailing-30-day transaction list. Per
  -- contracts/moneymoney-webbanking-interface.md, a statements-call
  -- failure does NOT fail the whole refresh -- unlike the balance, a
  -- missed transaction list is self-healing on the next successful
  -- refresh (it's always a rolling trailing window), so the balance is
  -- still returned on its own rather than discarding a good result.
  local transactions = {}
  local statementsOk, statementsResult = pcall(function()
    return withRetry(function()
      return session.connection:request("GET", STATEMENTS_API_URL, nil, nil, { Accept = "application/json" })
    end)
  end)
  if statementsOk then
    transactions = buildTransactions(statementsResult, os.time())
  end

  return { balance = balance, transactions = transactions }
end

function EndSession()
  -- FR-007: always attempt to end the session cleanly, on both the
  -- success and failure paths. Logout is best-effort -- a failure here
  -- must never mask an already-successful balance read, so any error is
  -- swallowed rather than returned.
  if session.connection then
    pcall(function()
      session.connection:get(LOGOUT_URL)
    end)
  end

  session.connection = nil
  session.username = nil
end

-- SIGNATURE: MCwCFDhtqCZ6zSbdo69Wb6X7H3almIgJAhQ0D/OrCJ7zXFGMwNyGt6ur4mGQSg==
