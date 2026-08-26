# Implementation Plan: Go & Grow Balance Extension

**Branch**: `001-go-and-grow-balance` | **Date**: 2026-08-25 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/001-go-and-grow-balance/spec.md`

**Note**: This template is filled in by the `/speckit-plan` command; its definition describes the execution workflow.

## Summary

Implement a MoneyMoney Web Banking extension (`GoAndGrow.lua`) that logs into a user's
Bondora Go & Grow account, reads the current total balance plus the trailing 30 days of
transactions, and reports both back to MoneyMoney's account data model via the
documented `SupportsBank` / `InitializeSession` / `ListAccounts` / `RefreshAccount` /
`EndSession` interface. Login goes through Go & Grow's real authentication flow — a
redirect to a Keycloak identity server at `sso.bondora.com` — discovered during Phase 0
research, which required a user-approved amendment to the constitution's network-access
principle to add exactly that one host. A companion local test harness (bash entry
point + Lua driver) exercises the same extension code outside MoneyMoney for
development, prompting for credentials interactively (or via env vars) and printing the
resulting balance and transactions.

**Scope update (2026-08-26, transactions)**: transaction history was added to spec.md
(User Story 4, FR-011–FR-014) at the user's explicit request. Phase 0 research (below,
§7) found the underlying `v2/statements` API live against the real account (with the
user's sign-off — see spec.md Clarifications, Session 2026-08-26) to confirm it exists
and what it returns before committing to a data model / contract for it.

**Scope update (2026-08-26, README/license)**: a `README.md` and an MIT `LICENSE` file
were added to spec.md (User Story 5, User Story 6, FR-015–FR-024) — originally planned
as a separate feature (`002-readme-mit-license`), then merged into this feature at the
user's request and that feature directory removed. Both are static, non-code
deliverables at the repository root; see research.md §8–§9 and data-model.md's
`README.md`/`LICENSE` sections below.

## Technical Context

**Language/Version**: Lua, written to be portable across Lua 5.1–5.4 (MoneyMoney does
not document its embedded VM's exact version — see `research.md` §4). Actual local
interpreter version will be confirmed via `_VERSION` on first harness run.

**Primary Dependencies**: None beyond MoneyMoney's own built-in `Connection()` /
`MM.*` globals for the extension itself (per Constitution Principle I). The local test
harness additionally shells out to the system `curl` binary for HTTP (see
`research.md` §3) — no Lua package manager / rocks dependency required.

**Storage**: N/A for the extension (MoneyMoney owns persistent account/balance
storage). The harness uses a per-run temporary `curl` cookie-jar file, deleted after
each run.

**Testing**: Manual/integration verification via the local test harness (Constitution
Principle III) run against the live Go & Grow site — there is no unit test framework,
since the extension's correctness depends on the real, external site's HTML/redirect
structure rather than isolated internal logic. Any small pure-Lua helper functions
(e.g. amount/currency parsing) may get lightweight `assert`-based smoke checks, but
this is not a formal framework requirement.

**Target Platform**: macOS, inside MoneyMoney's sandboxed Lua VM (MoneyMoney is
Mac-only). The local harness runs on the developer's Mac via a system Lua interpreter.

**Project Type**: Single-file MoneyMoney extension plus a companion local CLI test
harness — not a library/service/web-app shape.

**Performance Goals**: A refresh (login + balance retrieval) completes well under 30
seconds under normal network conditions (spec SC-001).

**Constraints**: Runs inside MoneyMoney's sandboxed Lua VM (only documented MoneyMoney
globals + Lua stdlib available, no arbitrary OS/file access — Constitution Principle
I). Network access limited to `goandgrow.eu`/subdomains plus `sso.bondora.com` for
login only (Constitution Principle II, v2.0.0). No credential persistence by the
extension itself (Constitution Principle III/Security & Credential Handling).

**Scale/Scope**: Single user, single Go & Grow account, balance plus trailing-30-day
transactions (Constitution Principle V's explicit-request exception, spec.md User Story
4 / Assumptions) — no batching, concurrency, or multi-account handling. Plus two static
documentation/legal files at the repository root (`README.md`, `LICENSE`, User Stories
5–6) — no code, no runtime behavior.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principle / Section | Status | Notes |
|---|---|---|
| I. MoneyMoney API Compliance | PASS | Plan implements exactly `SupportsBank`, `InitializeSession`, `ListAccounts`, `RefreshAccount`, `EndSession` per the documented contract; no extra/renamed entry points. |
| II. Network Access Restricted to Go & Grow (and Bondora SSO) | PASS (post-amendment) | Phase 0 research found login requires `sso.bondora.com`. User explicitly approved amending Principle II (v1.1.0 → v2.0.0) to permit exactly this one additional host, scoped to login only. Plan's design does not contact any other host. |
| III. Local Test Harness Required | PASS | Plan includes a harness (`harness/run.lua` + bash entry point) that prompts interactively (or reads `GOANDGROW_USERNAME`/`GOANDGROW_PASSWORD`) and drives the same extension functions via a small `curl`-backed shim (research.md §3). |
| IV. Readable, Documented Lua | PASS | Plan calls for comments at the genuinely non-obvious points: the OIDC form_post relay step and the pattern-based field extraction, per research.md §1–2. |
| V. Minimal, Focused Scope | PASS | Principle V's own text permits scope beyond balance "unless the user explicitly requests" it. The user did (spec.md Clarifications, Session 2026-08-26), so trailing-30-day transaction history is now in scope; no other Bondora product, multi-account handling, or portfolio breakdown was added beyond that explicit request. |
| Security & Credential Handling | PASS | Credentials flow only to `sso.bondora.com`/`goandgrow.eu`, held in memory only, never logged/persisted by the extension or harness; harness cookie jar is a temp file discarded per run. |
| Development & Verification Workflow — new outbound host called out explicitly | SATISFIED | The `sso.bondora.com` addition was surfaced to the user via `AskUserQuestion` and explicitly approved before this plan was written (see constitution Sync Impact Report v2.0.0). |

No unresolved violations — Complexity Tracking table below is not needed.

**README/LICENSE addition (2026-08-26)**: re-checked against the same table. Rows I
(API compliance), II (network access), and IV (Lua readability) are N/A — no code,
network requests, or Lua source are added by a README/LICENSE. Row III (harness) is
unaffected — the README documents the harness's existing, already-implemented behavior
rather than changing it. Row V (Minimal, Focused Scope) stays PASS: only the two
explicitly-requested files were added, no CONTRIBUTING/CHANGELOG/CI scope creep
(spec.md Assumptions). Security & Credential Handling stays PASS and is in fact the
main constraint on this addition: FR-020/SC-012 require the README to contain zero real
credentials or financial values, checked explicitly in quickstart.md below.

**Post-Phase-1 re-check (2026-08-25, balance-only design)**: `data-model.md`,
`contracts/`, and `quickstart.md` were reviewed against the table above after being
written; none introduce a new host, a new persisted credential, or scope beyond balance
retrieval. Status unchanged: all rows still PASS.

**Post-Phase-1 re-check (2026-08-26, transaction-history addition)**: the updated
`data-model.md` (Transaction entity), `contracts/moneymoney-webbanking-interface.md`
(`RefreshAccount`'s new `transactions` return field), `contracts/local-test-harness-cli.md`,
and `quickstart.md` were reviewed against the table above. The new `v2/statements` API
call (research.md §7) targets `api.prd.goandgrow.eu` — already-covered by Principle II,
no amendment needed. No new credential is persisted; transactions are recomputed fresh
on every refresh (data-model.md → Transaction, Lifecycle), same as the balance. The
added scope itself was explicitly requested by the user, satisfying Principle V's own
exception clause and the Development & Verification Workflow's sign-off requirement.
Status unchanged: all rows still PASS.

**Post-Phase-1 re-check (2026-08-26, README/LICENSE addition)**: the updated
`data-model.md` (`README.md`/`LICENSE` sections), `quickstart.md` (README/LICENSE
validation steps), and `research.md` §8–§9 were reviewed against the table above. No
new host, no new persisted credential, no code change — the only load-bearing check is
that the README never contains real credentials/financial data (FR-020/SC-012),
verified as an explicit quickstart.md step. Status unchanged: all rows still PASS/N/A.

## Project Structure

### Documentation (this feature)

```text
specs/[###-feature]/
├── plan.md              # This file (/speckit-plan command output)
├── research.md          # Phase 0 output (/speckit-plan command)
├── data-model.md        # Phase 1 output (/speckit-plan command)
├── quickstart.md        # Phase 1 output (/speckit-plan command)
├── contracts/           # Phase 1 output (/speckit-plan command)
└── tasks.md             # Phase 2 output (/speckit-tasks command - NOT created by /speckit-plan)
```

### Source Code (repository root)

```text
README.md                 # Project overview, install instructions, local-harness
                          # usage, license pointer (User Story 5, FR-015–FR-021).
                          # No real credentials/financial data (FR-020).

LICENSE                   # Complete, unmodified MIT License text with a filled-in
                          # copyright line (User Story 6, FR-022–FR-024). Plain
                          # filename, no extension, for license-detection tooling.

extension/
└── GoAndGrow.lua        # The MoneyMoney extension: WebBanking{} declaration +
                          # SupportsBank/InitializeSession/ListAccounts/
                          # RefreshAccount/EndSession. Runs only inside MoneyMoney.

harness/
├── run.lua               # Local test harness driver: prompts for (or reads
│                         # GOANDGROW_USERNAME/GOANDGROW_PASSWORD env vars),
│                         # loads GoAndGrow.lua, calls its lifecycle functions,
│                         # prints the resulting balance or a clear error.
└── mm_compat.lua         # Shim providing just enough of MoneyMoney's Connection()
                          # (curl-backed, cookie-jar-persisted) and any used MM.*
                          # helpers to run GoAndGrow.lua outside MoneyMoney.

test.sh                   # Bash entry point: locates a Lua interpreter and runs
                          # harness/run.lua (Constitution Principle III).
```

**Structure Decision**: Single-script extension (`extension/GoAndGrow.lua`) kept
separate from the local-only test harness (`harness/`), so the file that actually
ships to MoneyMoney is unambiguous and stays exactly as small as Constitution
Principle V requires. `harness/mm_compat.lua` isolates all MoneyMoney-only-global
shimming in one place; `GoAndGrow.lua` itself only ever calls the documented
MoneyMoney API plus plain Lua stdlib (research.md §2), so it runs unmodified under
both MoneyMoney and the harness. No `tests/` directory in the conventional sense —
verification is the harness run against the live site (Constitution Principle III),
not an isolated automated test suite (see Technical Context → Testing). `README.md`
and `LICENSE` live at the repository root because that's where MoneyMoney extension
repositories, MIT-licensed projects, and standard license-detection tooling all expect
them (research.md §9) — no alternative location was considered.

## Complexity Tracking

*No entries — Constitution Check above reports no unresolved violations.*
