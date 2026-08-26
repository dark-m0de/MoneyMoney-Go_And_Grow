# Contract: MoneyMoney Web Banking Extension Interface

This is the external interface `extension/GoAndGrow.lua` exposes to MoneyMoney, per
Constitution Principle I. MoneyMoney's own documentation
(https://moneymoney.app/api/webbanking/) is authoritative; this file records the
subset relevant to this feature, in terms of this feature's requirements (FR-001…
FR-010).

## Declaration

```lua
WebBanking{
  version     = 1,
  services    = {"Bondora Go & Grow"},
  description = "Reports the current balance of a Bondora Go & Grow account.",
}
```

## `SupportsBank(protocol, bankCode) -> boolean | string`

- Returns `true` (or an entry-URL string) only when `protocol == ProtocolWebBanking`
  and `bankCode` identifies "Bondora Go & Grow"; `false` otherwise.
- No network access. Pure identification logic.

## `InitializeSession(protocol, bankCode, username, reserved, password) -> nil | LoginFailed | string`

- **Input**: `username`/`password` as entered by the user in MoneyMoney.
- **Behavior**: performs the full login redirect chain (`goandgrow.eu` →
  `sso.bondora.com` Keycloak form → POST credentials → OIDC `form_post` callback back
  to `app.goandgrow.eu`), per research.md §1. On a transient network failure at any
  step, retries that step once before treating it as a failure (FR-006).
- **Returns**:
  - `nil` on success (session established).
  - `LoginFailed` when Keycloak rejects the credentials (FR-005).
  - An error string for any other failure (e.g. unreachable, unexpected page) after
    the single retry has also failed (FR-006).
- **Constraint**: every request issued MUST target only `goandgrow.eu`/subdomains or
  `sso.bondora.com` (FR-009 / Constitution Principle II).

## `ListAccounts(knownAccounts) -> { account } | string`

- Returns exactly one account table:
  ```lua
  {
    name           = "Bondora Go & Grow",
    accountNumber  = <go & grow username, trimmed/lowercased>,  -- FR-004
    currency       = "EUR",  -- constant; the balance API never returns a currency (research.md §5)
    type           = AccountTypeOther,
  }
  ```
- `accountNumber` MUST equal the same value on every call for the same login (User
  Story 2 / data-model.md identity rule).
- Returns an error string if account identity cannot be determined (should be rare,
  since it only needs the already-authenticated username).

## `RefreshAccount(account, since) -> { balance = number, transactions = {transaction} } | string`

- `GET`s `https://api.prd.goandgrow.eu/investor/api/v2/gogrow` with
  `Accept: application/json`, reusing the session cookies `InitializeSession`
  established (research.md §5) — a `goandgrow.eu` subdomain, no separate token needed.
- The response is a JSON array of "goal" objects, each with a `ClientValue` field;
  contributes `balance = SUM(ClientValue across all goals)` to the return value,
  satisfying FR-002's requirement to report the account's **total** value even if it's
  split across multiple goals.
- Also `GET`s `https://api.prd.goandgrow.eu/investor/api/v2/statements` with
  `Accept: application/json`, reusing the same session cookies (research.md §7) — also
  a `goandgrow.eu` subdomain, no separate token or constitution amendment needed. The
  response is a JSON array of statement entries (`Type`, `Description`, `Amount`,
  `Date`, `AnnualTargetReturnRate`, `Balance`); the extension filters it to entries
  dated within the trailing 30 days and maps each to a MoneyMoney transaction table per
  `data-model.md` → Transaction, contributing `transactions = {...}` to the return
  value (FR-011–FR-014). `since` (MoneyMoney's own "only give me transactions newer
  than this" hint) is accepted but not used to narrow the request — the 30-day window
  is spec-defined (FR-013), not derived from `since`; MoneyMoney's own deduplication
  handles entries it has already seen (data-model.md → Transaction, Identity rule).
- If the balance call succeeds but the statements call fails, the extension still
  returns the balance with an empty `transactions` list rather than failing the whole
  refresh — losing transaction history for one refresh is recoverable (it will be
  picked up on the next successful refresh, since it's always the trailing 30 days),
  whereas losing the balance is not (FR-006's "never misrepresent" concern applies to
  balance, not to a best-effort transaction list).
- On failure of the balance call (or of both calls) other than login failure (already
  handled in `InitializeSession`), returns a clear error string without altering what
  MoneyMoney already has cached (FR-006) — the extension itself must not report a
  fabricated/stale value as fresh.
- Retries once on a transient failure before returning an error (FR-006), same as
  `InitializeSession` — applied independently to each of the two API calls.

## `EndSession() -> nil | string`

- Cleanly terminates the Go & Grow / Keycloak session (logout call and/or simply
  discarding the session's cookies, whichever the actual site requires — to be
  confirmed during implementation).
- MUST be called once per refresh attempt regardless of whether it succeeded or failed
  (FR-007).
- Returns `nil` on success; an error string only if logout itself observably fails
  (this must never mask an already-successful balance read).

## Cross-cutting constraints (apply to every function above)

- Only `goandgrow.eu`/subdomains and `sso.bondora.com` may ever be contacted (FR-009).
- No credential is logged, persisted to `LocalStorage`, or included in any returned
  error string (Constitution: Security & Credential Handling).
