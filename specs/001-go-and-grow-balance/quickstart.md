# Quickstart: Validating the Go & Grow Balance Extension

This is a validation guide, not an implementation guide — it assumes
`extension/GoAndGrow.lua` and `harness/` (see `plan.md` → Project Structure) already
exist. For interface details, see `contracts/`; for data shapes, see `data-model.md`.

## Prerequisites

- macOS with a `lua` (or `luajit`) interpreter and `curl` on `PATH` (harness only —
  neither is required for MoneyMoney itself, which bundles its own Lua VM).
- A real Bondora Go & Grow account, or at minimum access to `sso.bondora.com`'s login
  page to verify failure-path behavior with intentionally wrong credentials.
- MoneyMoney installed, for the MoneyMoney-side validation steps.

## 1. Validate outside MoneyMoney (local harness first)

Per Constitution Principle III, always validate here first — it's the only place you
can see real error output during development.

```sh
./test.sh
```

- Enter your Go & Grow username/password when prompted (or export
  `GOANDGROW_USERNAME`/`GOANDGROW_PASSWORD` beforehand — see
  `contracts/local-test-harness-cli.md`).
- **Expected on success**: the account/currency/balance are printed, matching what
  https://app.goandgrow.eu shows for the same account at the same time (spec SC-002),
  followed by the transactions from the trailing 30 days, matching the same window on
  https://app.goandgrow.eu (spec SC-006). An account with no activity in the last 30
  days prints the balance and a "no transactions" note, not an error (User Story 4,
  scenario 2).
- **Expected with a deliberately wrong password**: a clear login-failure message, no
  balance or transactions printed (spec SC-003 / User Story 3, scenario 1).
- **Expected with no network** (e.g. Wi-Fi off): a clear error message after one retry
  attempt (FR-006), no balance printed, no crash.

## 2. Confirm the network boundary

While running step 1 with valid credentials, capture the extension's outbound traffic
(e.g. `curl`'s verbose output, or a local proxy) and confirm every request targets only
`goandgrow.eu`/subdomains or `sso.bondora.com` (spec SC-005 / FR-009).

## 3. Validate inside MoneyMoney

1. Copy `extension/GoAndGrow.lua` into MoneyMoney's Extensions folder (MoneyMoney →
   Help → Show Database in Finder → Extensions, or as documented at
   https://moneymoney.app/extensions/).
2. In MoneyMoney, add a new account, search for "Bondora Go & Grow", and enter your
   real credentials.
3. **Expected**: the account appears with the current balance (User Story 1, scenario
   1) and, in the account's transaction list, entries for the trailing 30 days matching
   https://app.goandgrow.eu for the same window (User Story 4, scenario 1).
4. Trigger a manual refresh (⌘R or the refresh button).
   - **Expected**: the balance updates in place; no second/duplicate account appears
     (User Story 2 — repeat this refresh at least 10 times per SC-004, e.g. by
     refreshing manually several times over a few minutes). Re-running the refresh
     shortly after does not create duplicate transaction entries (User Story 4,
     scenario 3 / SC-007).
5. Temporarily change the stored password to something wrong (MoneyMoney account
   settings) and refresh again.
   - **Expected**: MoneyMoney surfaces a login-failure state for the account, not a
     stale/incorrect balance (User Story 3, scenario 1). Restore the correct password
     afterward.

## 4. Validate the README

- **User Story 5, scenario 1**: Read only `README.md`. Confirm you can state, in your
  own words, what the project does (Bondora Go & Grow balance + trailing-30-day
  transactions inside MoneyMoney) and what it explicitly does not do (no other Bondora
  products, single account only) — spec SC-008.
- **User Story 5, scenario 2**: Follow the README's installation steps exactly.
  Confirm they match step 1 of §3 above.
- **User Story 5, scenario 3**: Follow the README's local-testing instructions.
  Confirm `./test.sh` runs and that the README correctly explains the credential
  precedence (env vars → `.env` → interactive prompt) — spec SC-009.
- **User Story 5, scenario 4 / FR-020 / SC-012**: Search `README.md` for anything that
  looks like a real username, password, account balance, or transaction amount.
  **Expected**: zero matches — only placeholder/instructional text.

## 5. Validate the license

- **User Story 6, scenario 1**: Open `LICENSE`. Confirm it contains the complete MIT
  License text (compare against `research.md` §8) with a copyright line naming a
  holder and the year.
- **User Story 6, scenario 2**: Confirm `README.md` has a License section that states
  "MIT" and references the `LICENSE` file.
- **SC-011**: If available, run a license-detection tool against the repository (e.g.
  GitHub's own detection once pushed, or a local tool such as `licensee detect .` if
  installed) and confirm it reports "MIT". This step is best-effort in a local-only
  environment — the file-content match against research.md §8 is the primary check.

## 6. Cross-check the README against the rest of the repository

Run:

```sh
ls -la
```

and confirm every file/directory the README describes (`extension/`, `harness/`,
`test.sh`, `.env` handling, `.gitignore`) still matches what's actually present
(SC-010) — if the repository has changed since research.md §9 was written, update the
README to match rather than leaving it stale.

## 7. Done criteria

All of the above match their "Expected" outcomes, and the Success Criteria in
`spec.md` (SC-001 through SC-012) are satisfied.
