# Phase 1 Data Model: Go & Grow Balance Extension

This feature's data model is small by design (Constitution Principle V): it maps the
spec's Key Entities onto the fields MoneyMoney's documented Web Banking API actually
expects from `ListAccounts` / `RefreshAccount`.

**2026-08-26 update**: added the `Transaction` entity (spec.md User Story 4,
FR-011–FR-014), sourced from the `v2/statements` API confirmed live in research.md §7.

**2026-08-26 update (2)**: added the `README.md` and `LICENSE` sections below (spec.md
User Story 5, User Story 6, FR-015–FR-024) — static documentation/legal files, not
runtime data, but specified here as "shape" so their required content is unambiguous
going into `/speckit-tasks`. Originally planned as separate feature
`002-readme-mit-license`, merged into this feature at the user's request.

## Go & Grow Account

Represents the user's Bondora Go & Grow account inside MoneyMoney. Returned by
`ListAccounts` (identity fields) and updated by `RefreshAccount` (balance fields).

| Field | Type | Source / Rule | Notes |
|---|---|---|---|
| `accountNumber` | string | The Go & Grow login username (FR-004, clarified 2026-08-25) | MUST be stable across refreshes — this is the field MoneyMoney uses to recognize "same account" (User Story 2). |
| `name` | string | Fixed, human-readable label, e.g. `"Bondora Go & Grow"` | Static; not derived from scraped content. |
| `currency` | string (ISO 4217) | Constant `"EUR"` (FR-008) | Confirmed via research (2026-08-25): Go & Grow's balance API never returns a currency field, and the product is EUR-only. Not a guess — the spec's original "report whatever Go & Grow provides" assumption resolved to a fixed constant once the real API was inspected. |
| `balance` | number | `SUM(ClientValue)` across every "goal" object in the balance API's response (FR-002, clarified 2026-08-25) | The API can return more than one goal per account; total balance is the sum across all of them, not just the first. Zero is a valid value (Edge Cases), not treated as missing/error. |
| `type` | constant | MoneyMoney's documented "savings"-style account type constant closest to a Go & Grow account | Exact constant to be confirmed against the current API docs during implementation (Constitution: "Every change to `ListAccounts`... MUST be checked against the current MoneyMoney Web Banking API documentation"). |

**Identity & uniqueness rule**: exactly one `Go & Grow Account` row is ever returned by
`ListAccounts` per configured login (single-account scope, spec Assumptions). Re-running
`ListAccounts`/`RefreshAccount` for the same login MUST yield the same `accountNumber`
every time.

**Lifecycle**: created once when the user adds the account in MoneyMoney (first
successful `InitializeSession` + `ListAccounts`); `balance`/`currency` updated in place
on every subsequent `RefreshAccount`. No delete/archive lifecycle is owned by the
extension — that's a MoneyMoney UI action outside this feature's scope.

**2026-08-26**: `RefreshAccount`'s return table now also includes `transactions`
(FR-011), an array of the `Transaction` rows below — see MoneyMoney's documented
`RefreshAccount` return shape: `{ balance = <number>, transactions = {<transaction>} }`.

## Transaction

Represents one Go & Grow account movement (deposit, withdrawal, or interest payout)
within the trailing 30 days (spec.md User Story 4, FR-011–FR-014). Sourced from the
`v2/statements` API (research.md §7) and mapped onto MoneyMoney's documented
per-transaction fields for `RefreshAccount`'s `transactions` array.

| MoneyMoney field | Type | Required? | Source / Rule | Notes |
|---|---|---|---|---|
| `amount` | number | Yes | Go & Grow `Amount`, as returned (already signed per FR-012) | Same sign convention Go & Grow's own UI uses (deposit/return positive, withdrawal negative) — no re-signing needed. |
| `bookingDate` | number (POSIX timestamp) | Yes | Parsed from Go & Grow `Date` (ISO 8601, day-granularity, always `T00:00:00`) | MoneyMoney expects a POSIX timestamp, not an ISO string — the extension MUST convert. Day-granularity only; no time-of-day information exists to preserve. |
| `name` | string | No | Fixed per Go & Grow `Type` — human-readable label (FR-012), e.g. `"Go & Grow Deposit"`, `"Go & Grow Withdrawal"`, `"Go & Grow Interest"` | Not derived from Go & Grow's own `Description` field (research.md §7: `Description`'s exact content/localization isn't load-bearing and isn't documented as stable); the extension owns a small, fixed `Type` → label table instead, covering all six observed values (`Withdrawal`, `Deposit`, `Return`, `InternalTransfer`, `GoalTransferDeposit`, `GoalTransferWithdrawal`). |
| `purpose` | string | No | Same fixed label as `name` (or omitted) | Kept simple; nothing else useful to put here without relying on the unconfirmed `Description` field. |
| `bookingText` | string | No | The raw Go & Grow `Type` value (e.g. `"Return"`) | Preserves the underlying category machine-readably, distinct from the human-readable `name`. |
| `currency` | string (ISO 4217) | No | Constant `"EUR"`, same as the account (FR-008) | The statements API, like the balance API, never returns a currency field. |
| `booked` | boolean | No | `true` | Go & Grow's statements list only ever contains settled/booked entries (no "pending" transaction concept was found in research.md §7); MoneyMoney's own pending-balance concept doesn't apply here. |

**Filtering rule** (FR-011/FR-013): only entries whose `bookingDate` falls within the 30
days prior to the moment of refresh are included; everything else from the raw
`v2/statements` response is discarded before being returned to MoneyMoney.

**Identity/deduplication rule** (FR-014, Edge Cases): MoneyMoney itself discards
transactions it already has, using undocumented internal matching (not a field this
extension controls — see research.md §7's WebFetch summary of the API docs, which
confirms "new" vs. "duplicate" classification exists but doesn't name a key). The
extension's only obligation is to compute the same `amount`/`bookingDate`/`name`
deterministically from the same underlying Go & Grow entry on every refresh, which the
mapping above already guarantees (all fields are pure functions of the API response,
no randomness or refresh-time-dependent values baked in).

**Lifecycle**: transactions are not stored by the extension between refreshes —
`RefreshAccount` recomputes the full trailing-30-day list from Go & Grow on every call;
MoneyMoney owns persistence and deduplication of what it has already seen.

## Credentials

Transient input used to authenticate one refresh; never a persisted entity from the
extension's own point of view.

| Field | Type | Source | Handling rule |
|---|---|---|---|
| `username` | string | Passed into `InitializeSession` by MoneyMoney (which owns storage/entry UI) | Also doubles as `accountNumber` above (FR-004). Held in memory only for the duration of one session (Constitution: Security & Credential Handling). |
| `password` | string | Passed into `InitializeSession` by MoneyMoney | Held in memory only; forwarded solely to `sso.bondora.com` as the Keycloak `password` form field; MUST NOT be logged, persisted, or included in any error message. |

**Local test harness variant**: the same two fields, sourced either from an interactive
prompt (default) or from `GOANDGROW_USERNAME`/`GOANDGROW_PASSWORD` environment
variables (Constitution Principle III, v1.1.0) — see `quickstart.md`.

## Transient session state (not user-facing data, not persisted)

Not a "data model" entity in the domain sense, but worth naming since it flows through
both the extension and the harness shim during one refresh:

- **Cookie jar**: the set of cookies accumulated across the Keycloak login redirect
  chain and the resulting `app.goandgrow.eu` session cookie. Inside MoneyMoney, this is
  handled automatically by `Connection()`. In the harness, it is a temporary `curl`
  cookie-jar file, created fresh per run and deleted at the end (research.md §3) — it
  MUST NOT be written anywhere credentials could later be read back from.

## README.md

A single Markdown file at the repository root, targeting both prospective users and
prospective developers/contributors in one document (spec.md Assumptions).

| Section | Required content | Traces to |
|---|---|---|
| Title / one-line description | Project name and a one-sentence statement of what it does | FR-016 |
| What this is / scope | Plain-language explanation: reports a Bondora Go & Grow account's current balance and its transactions from the trailing 30 days inside MoneyMoney; explicit "out of scope" note (single account, no other Bondora products, no portfolio breakdowns) | FR-016, FR-017 |
| Installation | Steps to copy `extension/GoAndGrow.lua` into MoneyMoney's Extensions folder and add the account in MoneyMoney (research.md §9) | FR-018 |
| Local development / testing | How to run `./test.sh`, and the harness's real credential-acquisition precedence (env vars → git-ignored `.env` → interactive prompt, research.md §9) — no example credential values | FR-019, FR-020 |
| License | States "MIT" and links/points to the `LICENSE` file | FR-021 |

**Validation rule**: MUST NOT contain any string that looks like a real Go & Grow
username, password, account balance, or transaction amount (FR-020, SC-012) — only
placeholder/instructional text (e.g. "your Go & Grow username").

**Lifecycle**: created once by this feature; expected to be updated by future features
that change the project's scope or setup (spec.md Edge Cases) — that maintenance is out
of this feature's own scope.

## LICENSE

A single plain-text file at the repository root (research.md §8: filename `LICENSE`,
no extension).

| Field | Value | Source / Rule |
|---|---|---|
| License body | The complete, unmodified MIT License text (research.md §8) | FR-022 |
| `[year]` | `2026` (current year at time of writing, spec.md Assumptions) | FR-023 |
| `[fullname]` | `Conrad Reisch` (spec.md Assumptions — inferred copyright holder) | FR-023 |

**Validation rule**: every word of the license body outside the copyright line MUST
match the canonical text in research.md §8 exactly — no paraphrasing, reordering, or
omission (FR-022, SC-011).

**Lifecycle**: written once; MIT License text itself never changes. Only the copyright
line would ever need a future edit (e.g. a change of copyright holder), which is
outside this feature's scope.
