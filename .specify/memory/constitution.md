<!--
Sync Impact Report
- Version change: 2.0.0 → 2.1.0
- Rationale: MINOR bump. Principle III is expanded again (same category as the
  1.0.0 → 1.1.0 amendment that added environment-variable credentials): the harness
  may now also read credentials directly from a `.env` file at the project root, as an
  opt-in convenience alongside the existing interactive-prompt default and
  environment-variable override. This adds a new, explicitly safeguarded source
  (mandatory `.gitignore` exclusion, read-only access, same no-log/no-echo rules) —
  it does not remove or weaken any existing non-negotiable rule, so MINOR applies
  rather than MAJOR.
- Modified principles: III. Local Test Harness Required — credential source list
  extended to include an optional, git-ignored `.env` file; precedence order among
  env vars / `.env` / interactive prompt made explicit.
- Added sections: none (Security & Credential Handling section amended in place)
- Removed sections: none
- Templates requiring follow-up: none for this feature's already-generated artifacts
  (spec.md/plan.md/tasks.md do not currently reference `.env`); a future
  `/speckit-tasks` or direct implementation pass is needed to actually add `.env`
  support to `harness/run.lua` and to create/update `.gitignore` — see the
  `/speckit-constitution` command's Next Actions for this session.
- Deferred placeholders: none remaining
-->

# MoneyMoney Bondora Go & Grow Extension Constitution

## Core Principles

### I. MoneyMoney API Compliance
The extension MUST implement the official MoneyMoney Web Banking Extension API
(https://moneymoney.app/api/webbanking/) exactly as documented, and that document is
the authoritative source of truth whenever this constitution and the API docs appear
to conflict on interface mechanics.
- The script MUST begin with a valid `WebBanking{}` declaration (services, description,
  version).
- The script MUST implement `SupportsBank`, `InitializeSession` (or `InitializeSession2`
  if a challenge/response flow is ever required), `ListAccounts`, `RefreshAccount`, and
  `EndSession` with the exact signatures and return conventions defined by the API
  (e.g. `nil` on success, `LoginFailed` on rejected credentials, an error string on
  failure).
- Returned data (accounts, balances) MUST conform to the documented data model
  (required fields such as `accountNumber`, correctly typed `balance`).
- Rationale: MoneyMoney loads and calls this script directly inside its sandboxed Lua
  VM; any deviation from the documented contract causes silent failures or rejection
  by the host application, which the user cannot debug from outside MoneyMoney.

### II. Network Access Restricted to Go & Grow (and Bondora SSO)
All HTTP/HTTPS requests issued by the extension (via `Connection():request/get/post`
or any other means) MUST target only:
- `https://goandgrow.eu` or its subdomains, for anything account/balance-related, and
- `https://sso.bondora.com`, solely for the login/authentication step, because Go &
  Grow's own login page delegates authentication to this Keycloak identity server —
  there is no way to log a user in without contacting it.

No other host, including analytics, CDN, or third-party endpoints (including other
`bondora.com` subdomains not named above), may be contacted.
- Rationale: The extension runs with the user's Bondora Go & Grow credentials inside a
  financial data application. Restricting network access to the smallest possible set
  of trusted hosts is the primary safeguard against credential or balance data
  exfiltration and is non-negotiable for a finance-adjacent extension. `sso.bondora.com`
  is included, and only it, because real-world testing showed it is structurally
  required for login to work at all; every other host remains disallowed.

### III. Local Test Harness Required
The project MUST provide a way to exercise the extension's lifecycle
(`InitializeSession` → `ListAccounts`/`RefreshAccount` → `EndSession`) outside of
MoneyMoney, via a bash script and/or a driver Lua script.
- The harness MUST support interactively prompting for username and password at
  runtime, and this MUST remain the default behavior when no other credential source
  is provided.
- The harness MAY additionally accept credentials via environment variables (e.g.
  `GOANDGROW_USERNAME` / `GOANDGROW_PASSWORD`) for non-interactive/scripted use; when
  set, these MUST take precedence over prompting for the corresponding value.
- The harness MAY additionally read credentials from a `.env` file (same
  `GOANDGROW_USERNAME` / `GOANDGROW_PASSWORD` variable names) at the project root, if
  present. This file MUST be listed in `.gitignore` so it is never committed. The
  harness MUST only ever read this file, never write or modify it. Precedence when
  more than one source is available: explicit environment variables first, then the
  `.env` file, then interactive prompting for whichever value is still missing.
- The harness MUST NOT read credentials from command-line arguments or from any file
  other than the one `.env` file described above.
- The harness MUST print the resulting Go & Grow account balance as plain text output
  on success, and a clear error message on failure.
- Rationale: MoneyMoney extensions cannot be debugged interactively inside the host
  application; a local harness is the only practical way to validate login and
  scraping logic during development. Interactive prompting remains the safe default
  since it avoids credentials ending up in shell history, files, or process listings;
  environment variables and a git-ignored `.env` file are permitted as explicit
  opt-in conveniences for repeated local/scripted use, where the caller already
  accepts that trade-off and the `.gitignore` requirement prevents the most likely
  accident (committing a real password). Command-line arguments and any other file
  remain disallowed since they are more easily leaked via shell history, process
  listings, or accidental version control.

### IV. Readable, Documented Lua
The Lua source MUST be written for a human reader, not just for the interpreter.
- Function and variable names MUST describe intent; the code MUST avoid unexplained
  "clever" constructs.
- Comments are REQUIRED where behavior is non-obvious (e.g. quirks of the Go & Grow
  site/API, workarounds for a specific response format, why a particular XPath or
  regex is structured the way it is) and MUST be avoided where the code is already
  self-explanatory.
- Rationale: The extension will be maintained against an external, unversioned website
  that can change without notice; readability and targeted documentation are what
  make future fixes tractable.

### V. Minimal, Focused Scope
The extension covers exactly one thing: reporting the current balance of a Bondora Go
& Grow account inside MoneyMoney. Features beyond that (e.g. transaction history,
multiple Bondora products, portfolio breakdowns, configuration UI) MUST NOT be added
unless the user explicitly requests them.
- Rationale: A small, single-purpose script is easier to keep compliant with
  Principles I–IV and easier to re-verify quickly whenever the Go & Grow site changes.

## Security & Credential Handling

- Credentials (username/password) MUST only ever be held in memory for the duration of
  a session and passed only to `goandgrow.eu` endpoints per Principle II; they MUST
  NOT be logged, written to disk, or included in error messages.
- The local test harness (Principle III) MUST mask or avoid echoing the password where
  the execution environment (bash/Lua) reasonably allows it.
- When credentials are supplied via environment variables or a `.env` file, the
  harness MUST NOT log, print, or otherwise echo their values.
- A `.env` file used for credentials MUST be listed in `.gitignore` and MUST NOT be
  committed. The harness itself MUST treat this file as read-only and MUST NOT write
  credentials (or anything else) into it. The caller is responsible for creating it
  locally.
- Any use of MoneyMoney's `LocalStorage` MUST be limited to non-sensitive state (e.g.
  cached account identifiers) and MUST NOT be used to persist credentials.
- TLS certificate validation for requests to `goandgrow.eu` MUST NOT be disabled
  outside of a clearly-marked, temporary local debugging change.

## Development & Verification Workflow

- Before a change is considered done, it MUST be exercised via the local test harness
  (Principle III) against the real Go & Grow login flow, confirming the reported
  balance is correct.
- Every change to `InitializeSession`, `ListAccounts`, or `RefreshAccount` MUST be
  checked against the current MoneyMoney Web Banking API documentation, since the host
  application's expectations are external to this repository and can evolve.
- Changes that would add a new outbound host (Principle II) or new scope (Principle V)
  MUST be called out explicitly and require the user's explicit sign-off before
  implementation.

## Governance

This constitution supersedes ad-hoc practice for this repository. All plans, specs,
and task lists produced by Spec Kit commands MUST be consistent with it; where a
conflict is found, the constitution wins unless the user explicitly amends it.

**Amendment procedure**: Amendments are made by editing this file via the
`/speckit-constitution` command (or direct edit reviewed the same way). Each amendment
MUST update the version per the policy below, refresh `Last Amended`, and prepend an
updated Sync Impact Report.

**Versioning policy** (semantic versioning for governance):
- MAJOR: Removal or backward-incompatible redefinition of a principle (e.g. relaxing
  the Go & Grow-only network restriction).
- MINOR: A new principle or materially expanded guidance is added.
- PATCH: Wording clarifications, typo fixes, non-semantic refinements.

**Compliance review**: Before treating any implementation task as complete, verify it
against Principles I–V, the Security & Credential Handling section, and the
Development & Verification Workflow section above.

**Version**: 2.1.0 | **Ratified**: 2026-08-25 | **Last Amended**: 2026-08-25
