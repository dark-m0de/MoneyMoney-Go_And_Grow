# Go & Grow for MoneyMoney

A [MoneyMoney](https://moneymoney.app/) Web Banking extension that reports your
[Bondora Go & Grow](https://www.bondora.com/en/go-and-grow) account's current balance
and its transactions from the last 30 days, right alongside your other bank accounts.

## What this is

- Reports the account's **current total balance** (including any amount pending
  withdrawal).
- Reports **transactions from the trailing 30 days** — deposits, withdrawals, and
  interest payouts — with date, signed amount, and a human-readable type.
- Recognizes the same Go & Grow account across refreshes, so repeated refreshes never
  create duplicate accounts or duplicate transactions.
- Surfaces a clear login-failure or error message if a refresh can't complete, instead
  of silently showing a stale or wrong balance.

**Out of scope**: only a single Go & Grow account is supported per login. No other
Bondora products, portfolio breakdowns, or transaction history beyond the trailing 30
days are covered.

## Installation

1. Copy `extension/GoAndGrow.lua` into MoneyMoney's Extensions folder. In MoneyMoney:
   **Help → Show Database in Finder → Extensions** (see MoneyMoney's own
   [extensions documentation](https://moneymoney.app/extensions/) for details).
2. In MoneyMoney, add a new account, search for **"Bondora Go & Grow"**, and enter your
   Go & Grow username and password.
3. Refresh the account. The current balance and last 30 days of transactions appear
   like any other account.

## Local development / testing

Extensions can't be debugged interactively inside MoneyMoney, so this project includes
a local test harness that drives the same extension code outside of MoneyMoney and
prints the resulting balance and transactions.

```sh
./test.sh
```

Requires a `lua` (or `luajit`) interpreter and `curl` on `PATH` (MoneyMoney itself
bundles its own Lua VM and doesn't need either).

The harness needs your Go & Grow username and password to run. It looks for them, in
this order:

1. The `GOANDGROW_USERNAME` / `GOANDGROW_PASSWORD` environment variables, if set.
2. A `.env` file at the project root, containing the same two keys (e.g.
   `GOANDGROW_USERNAME=you@example.com`). This file is git-ignored and must never be
   committed — the harness only ever reads it, never writes to it.
3. An interactive prompt for whichever value is still missing (the password is not
   echoed to the terminal).

No credentials are ever logged, persisted outside of your own `.env` file, or included
in any error message.

## License

MIT — see [LICENSE](LICENSE).
