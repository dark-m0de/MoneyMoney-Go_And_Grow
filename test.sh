#!/usr/bin/env bash
# Entry point for the local test harness (Constitution Principle III).
# Locates a Lua interpreter and hands off to harness/run.lua, which drives
# extension/GoAndGrow.lua's lifecycle functions outside of MoneyMoney.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

LUA_BIN=""
for candidate in lua5.1 luajit lua5.3 lua5.4 lua; do
  if command -v "$candidate" >/dev/null 2>&1; then
    LUA_BIN="$candidate"
    break
  fi
done

if [ -z "$LUA_BIN" ]; then
  echo "Error: no Lua interpreter found on PATH (tried lua5.1, luajit, lua5.3, lua5.4, lua)." >&2
  echo "Install one (e.g. 'brew install lua') and try again." >&2
  exit 1
fi

if ! command -v curl >/dev/null 2>&1; then
  echo "Error: curl not found on PATH; the local harness needs it to make HTTP requests." >&2
  exit 1
fi

exec "$LUA_BIN" "$SCRIPT_DIR/harness/run.lua"
