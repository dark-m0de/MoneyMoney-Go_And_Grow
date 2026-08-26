# Contract: Local Test Harness CLI

This is the external interface `test.sh` / `harness/run.lua` exposes to the developer,
per Constitution Principle III.

## Invocation

```sh
./test.sh
```

## Credential input (in priority order)

1. If `GOANDGROW_USERNAME` and/or `GOANDGROW_PASSWORD` environment variables are set,
   use them directly (Constitution Principle III, v1.1.0) — no prompt for that field.
2. Otherwise, read the same two keys from a `.env` file at the project root, if present
   (Constitution Principle III, v2.1.0). Read-only — the harness never writes to
   `.env`. This file MUST be listed in `.gitignore`.
3. Otherwise, prompt interactively on the terminal for the missing field(s). The
   password prompt MUST be entered without echoing to the terminal, where the shell
   environment allows it (Constitution: Security & Credential Handling).
4. Command-line arguments and any file other than the one `.env` above are never read
   (Constitution Principle III — explicitly disallowed).

## Behavior

Drives, in order: `InitializeSession` → `ListAccounts` → `RefreshAccount` →
`EndSession`, calling straight into `extension/GoAndGrow.lua` through
`harness/mm_compat.lua`.

## Output

- **On success**: prints the account's `accountNumber`, `currency`, `balance`, and the
  trailing-30-day transaction list (FR-011) as plain text to stdout. Example:
  ```text
  Account:  jane.doe@example.com
  Balance:  1234.56 EUR

  Transactions (last 30 days):
  2026-08-25   +1.23 EUR   Go & Grow Interest
  2026-08-01  +500.00 EUR  Go & Grow Deposit
  ```
  An account with no transactions in the last 30 days prints the balance followed by a
  line noting none were found — never an error (spec.md User Story 4, Acceptance
  Scenario 2).
- **On login failure**: prints a clear, unambiguous "login failed" message to stderr
  and exits non-zero. Never prints a balance or transactions in this case.
- **On any other failure** (network, unexpected page structure, etc.): prints a clear
  error message to stderr (including which step failed) and exits non-zero. Never
  prints a fabricated or stale balance. Per the interface contract, a statements-only
  failure does not fail the whole run — the harness still prints the balance and notes
  that transactions could not be retrieved this time.
- Never prints the password, in any code path, at any verbosity level.

## Exit codes

- `0`: balance retrieved and printed successfully.
- Non-zero: any failure (login failure or otherwise) — distinguished by the printed
  message, not by distinct exit codes (out of scope to define a machine-readable exit
  code contract for a single-developer local tool).
