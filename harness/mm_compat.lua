-- mm_compat.lua
--
-- Minimal shim providing just enough of MoneyMoney's Web Banking extension
-- globals -- WebBanking{}, Connection(), the MM.* helpers, and the
-- constants -- for extension/GoAndGrow.lua to run outside of MoneyMoney
-- (Constitution Principle III). Only implements what GoAndGrow.lua actually
-- calls; see specs/001-go-and-grow-balance/contracts/ for the real,
-- documented MoneyMoney API this stands in for.
--
-- HTTP is implemented by shelling out to `curl` (research.md §3): curl is
-- preinstalled on macOS, follows redirects like a browser (-L), and its
-- own cookie-jar file (-c/-b) gives us MoneyMoney's automatic
-- cookie-persistence-per-session behavior for free.

local M = {}

-- Constants used by GoAndGrow.lua. MoneyMoney does not document these
-- constants' real underlying representation, so the harness only needs
-- distinct, comparable placeholders -- GoAndGrow.lua never inspects their
-- value, only compares/returns them.
ProtocolWebBanking = "webbanking"
LoginFailed = "LoginFailed"
AccountTypeOther = "other"

-- WebBanking{} is a declaration only; the harness has no use for its
-- contents (service name, version, ...) so it's a no-op here.
function WebBanking(_) end

MM = {}

-- application/x-www-form-urlencoded encoding (space -> "+", per the form
-- encoding standard real browsers use -- NOT the generic URI percent
-- encoding used in query strings, which would encode space as %20 and can
-- be rejected by a strict form parser expecting "+").
function MM.urlencode(s)
  s = tostring(s)
  s = s:gsub("\r\n", "\n"):gsub("\n", "\r\n")
  s = s:gsub("([^%w%-%_%.%~ ])", function(c)
    return string.format("%%%02X", string.byte(c))
  end)
  s = s:gsub(" ", "+")
  return s
end

-- Safely quotes a single argument for inclusion in a POSIX shell command
-- string, so URLs/headers/etc. can never break out of their argument
-- (this is the only place harness code builds a shell command, and it is
-- used for every argument, including ones influenced by remote content).
local function shellQuote(value)
  return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

local function chmod600(path)
  os.execute("chmod 600 " .. shellQuote(path))
end

-- Every cookie-jar file created by newConnection(), so they can all be
-- removed by M.cleanup() at the end of a harness run -- they hold session
-- cookies, which like any credential-adjacent data must not be left behind
-- (Constitution: Security & Credential Handling).
M._cookieJars = {}

function M.cleanup()
  for _, path in ipairs(M._cookieJars) do
    os.remove(path)
  end
  M._cookieJars = {}
end

-- Runs curl with the given argument list (each shell-quoted individually)
-- and returns (body, httpStatus, exitCode). Never raises on a non-2xx
-- response or network failure itself -- the caller decides what that
-- means.
local function runCurl(args)
  local parts = {"curl", "-sS", "-L", "--max-time", "30"}
  for _, a in ipairs(args) do
    table.insert(parts, shellQuote(a))
  end
  table.insert(parts, "-w")
  table.insert(parts, shellQuote("\n___HTTP_STATUS___:%{http_code}"))

  local shellCmd = table.concat(parts, " ") .. "; printf '\\n___EXIT___:%s' \"$?\""
  local handle = io.popen(shellCmd, "r")
  local output = handle:read("*a")
  handle:close()

  local body, httpStatus, exitCode = output:match("^(.-)\n___HTTP_STATUS___:(%d+)\n___EXIT___:(%-?%d+)$")
  if not body then
    return nil, 0, -1
  end
  return body, tonumber(httpStatus), tonumber(exitCode)
end

-- Constructs one Connection-like object. Mirrors the subset of the real
-- Connection object's surface that GoAndGrow.lua uses: the `language` /
-- `useragent` attributes and the request/get/post methods.
local function newConnection()
  local jarPath = os.tmpname()
  chmod600(jarPath)
  table.insert(M._cookieJars, jarPath)

  local conn = { language = nil, useragent = nil }

  local function doRequest(method, url, postContent, postContentType, headers)
    -- Deliberately no explicit `-X <method>`: curl infers POST from
    -- --data-binary below (and GET otherwise) on its own, and automatically
    -- downgrades to GET on a 301/302/303 redirect -- matching real browser
    -- behavior, which this OIDC login flow's redirect chain depends on.
    -- Passing an explicit -X here (as an earlier version of this file did)
    -- makes curl reuse that exact method for every redirect hop too, which
    -- real-world testing (2026-08-25) showed breaks Go & Grow's login
    -- callback: the POST to app.goandgrow.eu/signin-oidc got redirected,
    -- and curl kept POSTing instead of following browsers' GET-downgrade,
    -- producing a bogus "411 Length Required" from the ASP.NET/IIS backend.
    local args = {url, "-c", jarPath, "-b", jarPath}

    local tmpBodyFile = nil
    if postContent then
      -- Written to a temp file (rather than passed as a curl argument) so
      -- the POST body -- which may contain the user's password -- never
      -- appears in this process's command-line arguments, where other
      -- local users could observe it via `ps` (Constitution: Security &
      -- Credential Handling).
      tmpBodyFile = os.tmpname()
      chmod600(tmpBodyFile)
      local f = io.open(tmpBodyFile, "wb")
      f:write(postContent)
      f:close()
      table.insert(args, "--data-binary")
      table.insert(args, "@" .. tmpBodyFile)
    end

    if postContentType then
      table.insert(args, "-H")
      table.insert(args, "Content-Type: " .. postContentType)
    end
    if conn.useragent then
      table.insert(args, "-A")
      table.insert(args, conn.useragent)
    end
    if conn.language then
      table.insert(args, "-H")
      table.insert(args, "Accept-Language: " .. conn.language)
    end
    if headers then
      for name, value in pairs(headers) do
        table.insert(args, "-H")
        table.insert(args, name .. ": " .. value)
      end
    end

    local ok, body, httpStatus, exitCode = pcall(runCurl, args)

    if tmpBodyFile then
      os.remove(tmpBodyFile)
    end

    if not ok then
      error("Go & Grow request failed: " .. tostring(body), 0)
    end

    if exitCode ~= 0 or httpStatus == 0 then
      error("Go & Grow request failed: local network error (curl exit " .. tostring(exitCode) .. ").", 0)
    end

    if httpStatus >= 400 then
      error("Go & Grow request failed with HTTP status " .. tostring(httpStatus) .. ".", 0)
    end

    return body
  end

  function conn:request(method, url, postContent, postContentType, headers)
    return doRequest(method, url, postContent, postContentType, headers)
  end

  function conn:get(url)
    return doRequest("GET", url)
  end

  function conn:post(url, postContent, postContentType)
    return doRequest("POST", url, postContent, postContentType)
  end

  return conn
end

Connection = newConnection

return M
