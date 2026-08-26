# Feature Specification: Go & Grow Balance Extension

**Feature Branch**: `001-go-and-grow-balance`

**Created**: 2026-08-25

**Status**: Draft

**Input**: User description: "I want you to implement an extension that implements the interface, reads the current balance from a go and grow account and writes it to the local data model"

## Clarifications

### Session 2026-08-25

- Q: When MoneyMoney refreshes the account, which figure should be reported as the balance — the account's total value, or only the portion currently available for withdrawal? → A: Total account balance (full value, including any amount pending withdrawal)
- Q: What should the extension use as the stable account identifier for the Go & Grow account across refreshes? → A: Derive it from the Go & Grow login username (e.g. use the username itself as the account number)
- Q: If a refresh hits a transient failure (timeout or temporary network error), should the extension retry automatically before reporting an error, or report the error on the first failure? → A: Automatically retry once on a transient error before reporting failure

### Session 2026-08-26

- Scope expanded: in addition to the current balance, the extension now also reports
  the account's transactions from the trailing 30 days (see User Story 4). This
  supersedes the original Assumptions note that transaction history was out of scope.
- Scope further expanded: a project README and an MIT license file are now also part
  of this feature (see User Story 5 and User Story 6). This work was originally
  specified as a separate feature (`002-readme-mit-license`); the user asked for it to
  be folded into this feature instead and for the separate feature to be removed, since
  it documents/licenses this same extension rather than being independently useful on
  its own.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - View current Go & Grow balance in MoneyMoney (Priority: P1)

A MoneyMoney user who holds a Bondora Go & Grow account wants to see its current balance
listed alongside their other bank accounts inside MoneyMoney, instead of having to log
into the Go & Grow website separately to check it.

**Why this priority**: This is the entire purpose of the extension. Without it, there is
no feature — a user cannot get any value from the extension until their Go & Grow balance
actually shows up correctly inside MoneyMoney.

**Independent Test**: Can be fully tested by adding the account with valid Go & Grow
credentials in MoneyMoney, triggering a refresh, and confirming the balance shown in
MoneyMoney matches the balance shown on the Go & Grow website.

**Acceptance Scenarios**:

1. **Given** a user has entered valid Go & Grow credentials for the account in MoneyMoney,
   **When** MoneyMoney refreshes the account, **Then** the current Go & Grow balance is
   retrieved and displayed as that account's balance in MoneyMoney.
2. **Given** the account has already been refreshed once, **When** the user triggers
   another refresh later, **Then** the displayed balance is updated to reflect the
   latest value from Go & Grow.

---

### User Story 2 - Stable account identity across refreshes (Priority: P2)

A MoneyMoney user refreshes their accounts regularly (manually or on a schedule). Each
time, the Go & Grow account must be recognized as the same account they already added,
not created anew.

**Why this priority**: Without stable identification, repeated refreshes would clutter
MoneyMoney with duplicate accounts or break the user's existing account setup (categorized
transactions, custom name, position in the account list), making the extension unusable
in practice even if the balance itself is technically correct.

**Independent Test**: Can be fully tested by refreshing the same account multiple times in
a row and confirming MoneyMoney continues to show exactly one Go & Grow account, updated
in place.

**Acceptance Scenarios**:

1. **Given** a Go & Grow account was already added in MoneyMoney, **When** the user
   refreshes it again, **Then** MoneyMoney updates the existing account entry rather than
   creating a new one.

---

### User Story 3 - Clear feedback when the balance cannot be retrieved (Priority: P3)

A MoneyMoney user attempts to refresh their Go & Grow account, but the credentials are
wrong, expired, or the Go & Grow website is temporarily unavailable. The user needs to
understand that the balance could not be retrieved, rather than seeing an incorrect or
silently-unchanged value with no explanation.

**Why this priority**: Correct error handling protects the user from believing an
outdated or wrong balance is current. It's important for trust in the extension but is
not required for the core happy-path value delivered by User Story 1.

**Independent Test**: Can be fully tested by attempting a refresh with invalid credentials
and separately by attempting a refresh while simulating Go & Grow being unreachable, then
confirming MoneyMoney surfaces a clear error in both cases.

**Acceptance Scenarios**:

1. **Given** the user has entered incorrect Go & Grow credentials, **When** MoneyMoney
   attempts to refresh the account, **Then** MoneyMoney reports a login failure to the
   user instead of showing a balance.
2. **Given** the Go & Grow website is unreachable or returns an unexpected response,
   **When** MoneyMoney attempts to refresh the account, **Then** MoneyMoney reports an
   error to the user and the previously known balance is not silently overwritten with
   incorrect data.

---

### User Story 4 - View recent Go & Grow transactions in MoneyMoney (Priority: P2)

A MoneyMoney user who holds a Bondora Go & Grow account wants to see the account's
recent activity — deposits, withdrawals, and interest payouts — listed as transactions
inside MoneyMoney, the same way they can for their other bank accounts, instead of
checking the transaction history on the Go & Grow website separately.

**Why this priority**: Once the current balance is visible (User Story 1), transaction
history is the next most valuable capability — it lets the user understand *why* the
balance changed, not just what it currently is. It was originally out of scope for the
MVP but is now a core expectation of a fully useful integration.

**Independent Test**: Can be fully tested by refreshing the account and confirming the
transactions MoneyMoney lists for the trailing 30 days match the entries visible in that
same window on the Go & Grow website.

**Acceptance Scenarios**:

1. **Given** a user has entered valid Go & Grow credentials and the account has activity
   within the last 30 days, **When** MoneyMoney refreshes the account, **Then** each
   transaction from the last 30 days is listed with its date, its signed amount, and a
   human-readable description of its type.
2. **Given** the account has no activity within the last 30 days, **When** MoneyMoney
   refreshes the account, **Then** no transactions are listed and no error is reported.
3. **Given** the account was already refreshed once, **When** the user refreshes again
   shortly after, **Then** transactions already known to MoneyMoney from the prior
   refresh are not duplicated.

---

### User Story 5 - Understand and use the project from the README (Priority: P2)

Someone landing on this repository for the first time — a prospective user deciding
whether to install the extension, or a developer evaluating whether to contribute —
wants to understand what the project does, how to install it into MoneyMoney, and how
to verify it works, without having to read the source code.

**Why this priority**: Without a README, the repository's purpose and usage are opaque
to anyone but its original author. It doesn't block the extension's own functionality
(User Stories 1-4 work regardless), but it's necessary for anyone besides the original
author to actually use or build on the project.

**Independent Test**: Can be fully tested by having someone unfamiliar with the project
read only the README and successfully explain what the extension does, install it into
MoneyMoney, and run the local test harness — without consulting any other file.

**Acceptance Scenarios**:

1. **Given** a visitor has never seen this repository before, **When** they read the
   README, **Then** they can state in their own words what the project does (reports a
   Bondora Go & Grow account's balance and trailing-30-day transactions inside
   MoneyMoney) and what it explicitly does not do.
2. **Given** a user wants to install the extension, **When** they follow the README's
   installation steps, **Then** they end up with the extension correctly placed for
   MoneyMoney to load it, with no missing steps.
3. **Given** a developer wants to validate a change locally before touching MoneyMoney,
   **When** they follow the README's local-testing instructions, **Then** they can run
   the local test harness and understand how to supply credentials to it.
4. **Given** a visitor reads the README's credential-handling guidance, **When** they
   look for an example credential or account value, **Then** they find none — only
   instructions for supplying their own.

---

### User Story 6 - Understand usage rights via the license (Priority: P3)

Someone considering using, modifying, or redistributing this code — including a future
version of the project's own author — wants to know exactly what they're permitted to
do with it, without having to ask.

**Why this priority**: A repository with source code but no license leaves its legal
usage status ambiguous by default. This matters less than the README for someone just
trying to use the extension, but it's necessary for anyone considering reuse,
modification, or redistribution, and for the repository to be recognized as
open-source by tooling (e.g. code hosting platforms' license detectors).

**Independent Test**: Can be fully tested by opening the license file and confirming it
contains the complete, unmodified MIT License text with a correctly filled-in copyright
line, and that a standard license-detection tool recognizes it as "MIT".

**Acceptance Scenarios**:

1. **Given** a person wants to know their rights to use this code, **When** they open
   the license file at the repository root, **Then** they find the complete MIT License
   text with a copyright line naming the copyright holder and the current year.
2. **Given** a person is browsing the README, **When** they look for how the project is
   licensed, **Then** the README states the license and points to the license file.

---

### Edge Cases

- What happens when the Go & Grow account balance is zero or the account was only just
  opened? The balance MUST still be reported accurately (zero is a valid balance, not an
  error).
- What happens when a transaction occurred more than 30 days before the refresh? It
  MUST NOT be included — only transactions within the trailing 30-day window (relative
  to the moment of refresh) are reported.
- What happens when the same transaction falls within the 30-day window of two
  consecutive refreshes? The extension MUST supply stable, consistent details (date,
  amount, description) per transaction on every refresh so MoneyMoney's own
  duplicate-detection recognizes it as the same transaction rather than creating a
  second entry.
- How does the system handle a Go & Grow session that is still active from a previous,
  incomplete refresh? Each refresh MUST authenticate its own session independently rather
  than assuming prior session state is valid.
- How does the system handle Go & Grow requiring the user to re-authenticate mid-session
  (e.g. session expiry) during a refresh? This MUST be treated the same as a login
  failure — a clear error, not a wrong balance.
- What happens if the Go & Grow website's login or balance page structure changes
  unexpectedly? The extension MUST fail with a clear error rather than reporting a
  plausible-looking but incorrect balance.
- What happens if the README goes out of date as the project's scope changes (e.g. a
  future feature is added)? Out of scope for this feature to guarantee automatically —
  the README documents the project's state as of this feature's completion; keeping it
  current is an ongoing responsibility of future changes, not something this feature can
  enforce.
- What happens if someone copies the license text incorrectly or partially? The license
  file MUST contain the complete, standard MIT License text verbatim (aside from the
  copyright line), so there is nothing to omit or paraphrase.
- What happens if the repository is later published somewhere that auto-detects
  licenses (e.g. a code hosting platform)? The license file MUST be named and formatted
  so standard license-detection tooling recognizes it as MIT without manual tagging.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The extension MUST authenticate against the user's Bondora Go & Grow account
  using the username and password the user has entered for the account in MoneyMoney.
- **FR-002**: The extension MUST retrieve the current total account balance from Go & Grow
  after a successful authentication — the full account value, including any amount
  currently pending withdrawal, not only the amount immediately available for withdrawal.
- **FR-003**: The extension MUST report the retrieved value as the account's balance
  within MoneyMoney's account data, so it appears alongside the user's other accounts.
- **FR-004**: The extension MUST identify the Go & Grow account using the account's Go &
  Grow login username as its stable identifier, so MoneyMoney recognizes it as the same
  account on every refresh rather than creating duplicates.
- **FR-005**: The extension MUST report a distinguishable login-failure error when
  authentication does not succeed (e.g. wrong credentials), rather than showing an
  incorrect or stale balance.
- **FR-006**: The extension MUST report a clear error when the balance cannot be
  retrieved for any reason other than a login failure (e.g. Go & Grow unreachable,
  unexpected response), without misrepresenting the previously known balance as current.
  On a transient failure (e.g. timeout, temporary network error), the extension MUST
  automatically retry the failed step once before reporting the error; a second failure
  in the same refresh MUST be reported immediately without further retries.
- **FR-007**: The extension MUST end its Go & Grow session cleanly after each refresh
  attempt, whether the attempt succeeded or failed.
- **FR-008**: The extension MUST report the balance in the currency provided by Go & Grow.
- **FR-009**: All communication performed by the extension MUST occur only with Go &
  Grow's own servers (`goandgrow.eu` and its subdomains) and, solely for the
  login/authentication step, Bondora's shared identity server (`sso.bondora.com`); no
  other destination may be contacted.
- **FR-010**: The extension MUST NOT persist the user's Go & Grow password itself; credential
  storage between refreshes is handled by MoneyMoney, not by the extension.
- **FR-011**: The extension MUST retrieve all Go & Grow account transactions dated within
  the 30 days prior to the moment of refresh, in addition to the current balance.
- **FR-012**: The extension MUST report each retrieved transaction to MoneyMoney with at
  least: its date, its signed amount (reflecting deposit, withdrawal, or interest
  direction), and a human-readable description of the transaction's type.
- **FR-013**: The extension MUST NOT report transactions dated more than 30 days before
  the moment of refresh.
- **FR-014**: The extension MUST report the same transaction with consistent field values
  (date, amount, description) across repeated refreshes, so MoneyMoney can recognize it
  as the same transaction rather than creating a duplicate entry.
- **FR-015**: The project MUST include a README file at the repository root.
- **FR-016**: The README MUST explain, in plain language, what the project does: it
  reports a Bondora Go & Grow account's current balance and its transactions from the
  trailing 30 days inside MoneyMoney.
- **FR-017**: The README MUST state the project's explicit scope boundaries (e.g. single
  account, balance and 30-day transaction history only, no other Bondora products), so
  a reader doesn't have to infer them from the source.
- **FR-018**: The README MUST explain how to install the extension into MoneyMoney.
- **FR-019**: The README MUST explain how to run the local test harness for development
  and validation, including how it acquires credentials (environment variables, an
  optional git-ignored `.env` file, or an interactive prompt).
- **FR-020**: The README MUST NOT include any real account credentials, personal
  financial data, or other sensitive values — only instructions and placeholders.
- **FR-021**: The README MUST state the project's license and link to the license file.
- **FR-022**: The project MUST include a license file at the repository root containing
  the complete, standard MIT License text.
- **FR-023**: The license file's copyright line MUST name a copyright holder and the
  current year.
- **FR-024**: The license file MUST be named and formatted so that standard
  license-detection tooling recognizes it as the MIT License.

### Key Entities

- **Go & Grow Account**: The user's Bondora Go & Grow account as represented inside
  MoneyMoney. Key attributes: a stable account identifier (the Go & Grow login username),
  the current total balance, its currency, and its transactions from the last 30 days.
- **Transaction**: A single dated movement on the Go & Grow account — a deposit,
  withdrawal, or interest payout — occurring within the trailing 30-day window. Key
  attributes: date, signed amount, currency, and a human-readable description of its
  type.
- **Credentials**: The username and password the user enters into MoneyMoney to identify
  themselves to Go & Grow. Used transiently to authenticate each refresh; not stored by
  the extension itself.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A user can see their current Go & Grow balance in MoneyMoney within the
  time a normal MoneyMoney account refresh takes (well under 30 seconds), without
  visiting the Go & Grow website.
- **SC-002**: The balance shown in MoneyMoney matches the balance shown on the Go & Grow
  website at the time of refresh, on every successful refresh.
- **SC-003**: When credentials are invalid, the user is shown a login-failure message on
  100% of refresh attempts, never a blank or incorrect balance.
- **SC-004**: Refreshing the account repeatedly (at least 10 consecutive refreshes in
  testing) never results in more than one Go & Grow account appearing in MoneyMoney.
- **SC-005**: Inspection of network activity during a refresh shows requests going only
  to Go & Grow's own domain and, only during login, Bondora's identity server, with no
  other destination contacted.
- **SC-006**: On every successful refresh, the transactions shown in MoneyMoney for the
  trailing 30 days match those visible on the Go & Grow website for that same window.
- **SC-007**: Refreshing the account repeatedly never produces more than one MoneyMoney
  transaction entry for the same underlying Go & Grow transaction.
- **SC-008**: A person unfamiliar with the project can correctly describe what it does
  and does not do after reading only the README, in under 2 minutes.
- **SC-009**: A developer can get the local test harness running by following only the
  README's instructions, without reading any source file first.
- **SC-010**: 100% of the README's setup/usage instructions match the actual repository
  structure and commands (no stale or broken references) at the time this feature is
  completed.
- **SC-011**: The license file is recognized as "MIT" by standard automated
  license-detection tooling, with no manual classification needed.
- **SC-012**: The README contains zero real credentials, account identifiers, or
  financial values.

## Assumptions

- The user has a single Bondora Go & Grow account to track; supporting multiple Go &
  Grow accounts per user is out of scope for this feature.
- Transaction history is in scope, limited to a rolling trailing 30-day window measured
  from the moment of refresh (not a fixed calendar range). All transaction types Go &
  Grow reports for the account (deposits, withdrawals, interest payouts) are included.
  Interest/return breakdown detail beyond what's needed to describe a transaction, and
  other Bondora products, remain out of scope for this feature.
- Go & Grow login is confirmed (via inspection during planning) to delegate to a
  server-rendered Keycloak/OpenID Connect login form at `sso.bondora.com`, with plain
  `username`/`password` fields reachable via ordinary web requests. No two-factor or
  challenge/response step was observed on the unauthenticated login page; if Keycloak
  prompts for MFA for a given account during actual login, the login flow will need to
  be revisited.
- Go & Grow reports balances in a single, consistent currency per account (expected to be
  EUR, but the extension reports whatever currency Go & Grow itself provides).
- The user is responsible for entering correct credentials into MoneyMoney; the extension
  does not handle account registration, password recovery, or credential changes.
- The copyright holder for the license is the repository's owner. Based on identity
  information available in this environment (git identity `conradreisch`, and the email
  domain `reisch.io`), "Conrad Reisch" is used as the copyright holder name; this is
  easily corrected later if inaccurate since it's a single line in the license file.
- The copyright year is the current year (2026) at the time the license is added; this
  feature does not attempt to backdate it to the project's original creation date.
- "Standard license-detection tooling" refers to common automated classifiers (e.g. the
  kind code-hosting platforms use to show a repository's license badge), which key off
  the license file's name and its match against the canonical MIT License text — not a
  specific named product.
- The README targets both prospective end users (people who want to install the
  extension) and prospective contributors/developers (people who want to run or modify
  it locally) in one document, rather than splitting into separate user-facing and
  contributor-facing documents — appropriate for a project this size (Constitution
  Principle V: Minimal, Focused Scope).
- No other documentation files (e.g. CONTRIBUTING, CODE_OF_CONDUCT, CHANGELOG) are in
  scope; only the README and the MIT license file were requested.
