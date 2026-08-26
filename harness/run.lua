-- run.lua
--
-- Local test harness driver (Constitution Principle III). Loads the
-- MoneyMoney-compatibility shim and extension/GoAndGrow.lua unmodified,
-- then drives InitializeSession -> ListAccounts -> RefreshAccount ->
-- EndSession exactly like MoneyMoney would for one refresh, printing the
-- resulting balance as plain text (see
-- specs/001-go-and-grow-balance/contracts/local-test-harness-cli.md).

local scriptDir = arg[0]:match("(.*/)") or "./"

-- mm_compat.lua must be loaded before extension/GoAndGrow.lua, since
-- GoAndGrow.lua's top-level WebBanking{...} call and its use of Connection/
-- MM/the account-type constants all assume those globals already exist.
local mm_compat = dofile(scriptDir .. "mm_compat.lua")

io.stderr:write("Using " .. _VERSION .. " interpreter.\n")

local extensionChunk, loadErr = loadfile(scriptDir .. "../extension/GoAndGrow.lua")
if not extensionChunk then
  io.stderr:write("Error loading extension/GoAndGrow.lua: " .. tostring(loadErr) .. "\n")
  os.exit(1)
end
extensionChunk()

--- Credential acquisition (Constitution Principle III / v2.1.0) ----------
--
-- Priority: GOANDGROW_USERNAME / GOANDGROW_PASSWORD env vars, then the same
-- two keys in a .env file at the project root (if present), then an
-- interactive prompt. Command-line arguments and any file other than this
-- one .env are never read. The password prompt disables terminal echo
-- where possible.

local function promptVisible(label)
  io.write(label)
  io.flush()
  return io.read("*l")
end

local function promptHidden(label)
  io.write(label)
  io.flush()
  os.execute("stty -echo 2>/dev/null")
  local value = io.read("*l")
  os.execute("stty echo 2>/dev/null")
  io.write("\n")
  return value
end

-- Reads simple KEY=VALUE lines from a .env file (blank lines and lines
-- starting with "#" are ignored; values may optionally be wrapped in
-- matching single or double quotes). Read-only: this harness never writes
-- to .env. Returns {} if the file doesn't exist -- a missing .env is not
-- an error, since it's an optional credential source.
local function loadDotEnv(path)
  local values = {}
  local f = io.open(path, "r")
  if not f then
    return values
  end
  for line in f:lines() do
    local trimmed = line:match("^%s*(.-)%s*$")
    if trimmed ~= "" and not trimmed:match("^#") then
      local key, value = trimmed:match("^([%w_]+)%s*=%s*(.*)$")
      if key then
        values[key] = value:match('^"(.*)"$') or value:match("^'(.*)'$") or value
      end
    end
  end
  f:close()
  return values
end

local dotEnv = loadDotEnv(scriptDir .. "../.env")

local username = os.getenv("GOANDGROW_USERNAME") or dotEnv.GOANDGROW_USERNAME
if username == nil or username == "" then
  username = promptVisible("Go & Grow username: ")
end

local password = os.getenv("GOANDGROW_PASSWORD") or dotEnv.GOANDGROW_PASSWORD
if password == nil or password == "" then
  password = promptHidden("Go & Grow password: ")
end

--- Drive the lifecycle, mirroring what MoneyMoney itself does for one
--- refresh: InitializeSession -> ListAccounts -> RefreshAccount ->
--- EndSession, with EndSession always called last regardless of outcome.

local function fail(message)
  io.stderr:write("Error: " .. message .. "\n")
  pcall(EndSession)
  mm_compat.cleanup()
  os.exit(1)
end

local BANK_CODE = "Bondora Go & Grow"

if not SupportsBank(ProtocolWebBanking, BANK_CODE) then
  fail("extension does not report support for '" .. BANK_CODE .. "'.")
end

local loginResult = InitializeSession(ProtocolWebBanking, BANK_CODE, username, nil, password)
if loginResult == LoginFailed then
  fail("login failed -- check your Go & Grow username/password.")
elseif loginResult ~= nil then
  fail(tostring(loginResult))
end

local accounts = ListAccounts({})
if type(accounts) == "string" then
  fail(accounts)
end

local account = accounts[1]
if not account then
  fail("no Go & Grow account was returned.")
end

local refreshResult = RefreshAccount(account, 0)

-- EndSession is always called here, on the success path, mirroring
-- MoneyMoney's own lifecycle guarantee (FR-007). Failure paths above call
-- it via fail().
pcall(EndSession)
mm_compat.cleanup()

if type(refreshResult) == "string" then
  io.stderr:write("Error: " .. refreshResult .. "\n")
  os.exit(1)
end

print(string.format("Account:  %s", account.accountNumber))
print(string.format("Balance:  %.2f %s", refreshResult.balance, account.currency))

print("")
local transactions = refreshResult.transactions or {}
if #transactions == 0 then
  print("Transactions (last 30 days): none")
else
  print("Transactions (last 30 days):")
  for _, transaction in ipairs(transactions) do
    print(string.format(
      "%s  %+10.2f %s  %s",
      os.date("%Y-%m-%d", transaction.bookingDate),
      transaction.amount,
      transaction.currency,
      transaction.name
    ))
  end
end
