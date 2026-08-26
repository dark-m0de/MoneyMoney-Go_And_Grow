---

description: "Task list template for feature implementation"
---

# Tasks: Go & Grow Balance Extension

**Input**: Design documents from `/specs/001-go-and-grow-balance/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md (all present)

**Tests**: Not included as a separate category — the feature spec does not request TDD, and per plan.md's Technical Context, verification is via the local test harness / MoneyMoney (Constitution Principle III) rather than an automated test framework. Validation steps are still tracked as explicit tasks within each story.

**Organization**: Tasks are grouped by user story (spec.md) to enable independent implementation and testing of each story.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: Which user story this task belongs to (US1, US2, US3)
- Every task names an exact file path

## Path Conventions

Per plan.md → Project Structure:
- `extension/GoAndGrow.lua` — the MoneyMoney extension (ships to MoneyMoney)
- `harness/run.lua`, `harness/mm_compat.lua` — local-only test harness
- `test.sh` — bash entry point for the harness
- `README.md`, `LICENSE` — repository-root documentation/legal files (added 2026-08-26)

---

## Phase 1: Setup

**Purpose**: Project skeleton, before any interface logic exists.

- [X] T001 Create the project directory structure (`extension/`, `harness/`) per plan.md → Project Structure
- [X] T002 [P] Create `test.sh`: locate a `lua`/`luajit` interpreter on `PATH` and exec `harness/run.lua`, per `contracts/local-test-harness-cli.md`

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Infrastructure every user story depends on — MoneyMoney can't load the extension, and nothing can be locally validated (Constitution Principle III), until this phase is done.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T003 Create `extension/GoAndGrow.lua` with the `WebBanking{}` declaration and `SupportsBank(protocol, bankCode)`, per `contracts/moneymoney-webbanking-interface.md`
- [X] T004 [P] Implement `harness/mm_compat.lua`: a `curl`-backed `Connection()` shim (`request`/`get`/`post`) using a per-run temporary cookie-jar file that is deleted at the end of the run, per `research.md` §3
- [X] T005 [P] Implement `harness/run.lua`: credential acquisition (`GOANDGROW_USERNAME`/`GOANDGROW_PASSWORD` env vars take precedence, else interactive prompt with the password not echoed) and an orchestration skeleton that will call `InitializeSession` → `ListAccounts` → `RefreshAccount` → `EndSession` from `extension/GoAndGrow.lua`, per `contracts/local-test-harness-cli.md` and Constitution Principle III

**Checkpoint**: `WebBanking{}`/`SupportsBank` let MoneyMoney load the (still-incomplete) extension; the harness skeleton is ready to exercise whatever lifecycle functions exist. User story work can begin.

---

## Phase 3: User Story 1 - View current Go & Grow balance in MoneyMoney (Priority: P1) 🎯 MVP

**Goal**: A user with valid Go & Grow credentials sees the correct current total balance inside MoneyMoney after a refresh.

**Independent Test**: Add the account with valid credentials (in MoneyMoney or via `./test.sh`), trigger a refresh, and confirm the balance shown matches https://app.goandgrow.eu at that moment.

### Implementation for User Story 1

- [X] T006 [US1] Implement retrieval and field-extraction of the Keycloak login form (parse the `action` URL and hidden fields returned by the `goandgrow.eu` → `sso.bondora.com` redirect chain) in `extension/GoAndGrow.lua`, using Lua string patterns per `research.md` §2 — validated live: the harness correctly fetched and parsed the real login form
- [X] T007 [US1] Implement the credential POST to the Keycloak login form and the OIDC `form_post` callback relay back to `app.goandgrow.eu/signin-oidc` in `extension/GoAndGrow.lua`, per `research.md` §1 — validated live (see T019)
- [X] T008 [US1] Implement `InitializeSession(protocol, bankCode, username, reserved, password)` in `extension/GoAndGrow.lua`, wiring T006/T007 together and returning `nil` on success, per `contracts/moneymoney-webbanking-interface.md`
- [X] T009 [US1] Implement `ListAccounts(knownAccounts)` in `extension/GoAndGrow.lua`, returning a single account with `accountNumber` = the Go & Grow login username and `name` = `"Bondora Go & Grow"`, per `data-model.md` and FR-004
- [x] T010 [US1] Discover the authenticated balance page/endpoint on `app.goandgrow.eu` by running `./test.sh` against a real account (Constitution Principle III), and record the findings (URL, HTML structure, currency field) in `research.md` §5 — **done**. The real balance source is a JSON API (`api.prd.goandgrow.eu/investor/api/v2/gogrow`), not the wrapper page's HTML; full response shape recorded.
- [x] T011 [US1] Implement balance and currency extraction from the real API response in `extension/GoAndGrow.lua` (`sumClientValues`), per `research.md` §5 — **done and validated live**: `./test.sh` printed the correct real balance, matching the raw API response exactly.
- [X] T012 [US1] Implement `RefreshAccount(account, since)` in `extension/GoAndGrow.lua`, returning `{ balance = <number> }` using T011, per `contracts/moneymoney-webbanking-interface.md` — wiring/error-path complete; accuracy depends on T011
- [X] T013 [US1] Implement `EndSession()` in `extension/GoAndGrow.lua` (logout / cookie/session teardown), per FR-007
- [X] T014 [US1] Wire `harness/run.lua`'s orchestration to call `InitializeSession` → `ListAccounts` → `RefreshAccount` → `EndSession` and print `accountNumber`/`currency`/`balance` on success, per `contracts/local-test-harness-cli.md`
- [x] T015 [US1] Validate end-to-end via `./test.sh` with real credentials; cross-check the printed balance against https://app.goandgrow.eu, per `quickstart.md` §1 and spec SC-001/SC-002 — **done**. `./test.sh` printed the correct account/balance, matching the real API response used as ground truth (the wrapper page itself has no figure to visually cross-check against — see research.md §5).
- [ ] T016 [US1] **BLOCKED on real credentials + MoneyMoney app — not done.** Validate inside MoneyMoney: copy `extension/GoAndGrow.lua` into MoneyMoney's Extensions folder, add the account with real credentials, and confirm the balance appears, per `quickstart.md` §3 (steps 1-3)

**Checkpoint**: User Story 1 is fully functional and independently testable — this is the MVP.

---

## Phase 4: User Story 2 - Stable account identity across refreshes (Priority: P2)

**Goal**: Repeated refreshes always recognize the same Go & Grow account instead of creating duplicates.

**Independent Test**: Refresh the same account many times in a row and confirm MoneyMoney continues to show exactly one Go & Grow account, updated in place.

### Implementation for User Story 2

- [X] T017 [US2] In `extension/GoAndGrow.lua`'s `ListAccounts`, normalize the username-derived `accountNumber` (consistent trimming/casing) and add a comment explaining why stability matters here, per Constitution Principle IV and the `data-model.md` identity rule
- [ ] T018 [US2] **Not done — needs MoneyMoney app, and pace it slowly.** Validate stability: refresh the account repeatedly inside MoneyMoney (10+ times over a few minutes, not in a tight loop), confirming no duplicate account ever appears, per `quickstart.md` §3 (step 4) and spec SC-004. Note: real testing (2026-08-25) showed Go & Grow's login server rate-limits (`429`) after several login attempts in quick succession — don't script 10 consecutive `./test.sh` runs back-to-back; space them out, or rely on MoneyMoney's own refresh cadence instead.

**Checkpoint**: User Stories 1 and 2 both work independently — refreshing is safe to repeat.

---

## Phase 5: User Story 3 - Clear feedback when the balance cannot be retrieved (Priority: P3)

**Goal**: Login failures and other errors are surfaced clearly, with a single automatic retry on transient failures, and the balance is never silently wrong.

**Independent Test**: Attempt a refresh with invalid credentials (expect a login-failure message, no balance) and separately with the network unavailable (expect a clear error after one retry, no balance).

### Implementation for User Story 3

- [X] T019 [US3] In `extension/GoAndGrow.lua`'s `InitializeSession`, detect Keycloak's invalid-credentials response and return the `LoginFailed` constant, per FR-005 — **validated live** against the real `sso.bondora.com` with a deliberately wrong password: correctly returned `LoginFailed`
- [X] T020 [US3] Implement a single-retry-on-transient-failure wrapper around the HTTP calls used by `InitializeSession` and `RefreshAccount` in `extension/GoAndGrow.lua`, returning a clear error string only after the retry also fails, per FR-006 — **validated live** by pointing the login flow at an unreachable host: exactly two attempts were made before a clear error was returned
- [X] T021 [US3] Ensure `RefreshAccount`'s failure path in `extension/GoAndGrow.lua` never returns a fabricated or stale balance (zero balance stays valid; unexpected page structure fails loudly), per FR-006 and spec Edge Cases
- [X] T022 [US3] Ensure `harness/run.lua`'s orchestration always calls `EndSession()` after `InitializeSession`/`ListAccounts`/`RefreshAccount`, whether they succeeded or failed, per FR-007 — exercised by both live tests above (T019/T020 failure paths)
- [x] T023 [US3] Validate failure paths via `./test.sh`: a deliberately wrong password (expect a login-failure message, no balance) — **done, live** — and a simulated network outage (expect a clear error after one retry, no balance) — **done, live** (via a temporarily unreachable `LOGIN_URL`, then reverted), per `quickstart.md` §1 and spec SC-003
- [ ] T024 [US3] **BLOCKED on real credentials + MoneyMoney app — not done.** Validate the failure path inside MoneyMoney: temporarily set a wrong password on the account and refresh, confirming MoneyMoney shows a login-failure state rather than a stale balance, then restore the correct password, per `quickstart.md` §3 (step 5)

**Checkpoint**: All three user stories are independently functional.

---

## Phase 6: User Story 4 - View recent Go & Grow transactions in MoneyMoney (Priority: P2)

**Goal**: A user with valid Go & Grow credentials sees the account's transactions from the trailing 30 days (deposits, withdrawals, interest payouts) inside MoneyMoney after a refresh, without duplicates on repeated refreshes.

**Independent Test**: Refresh the account (in MoneyMoney or via `./test.sh`) and confirm the transactions shown for the trailing 30 days match https://app.goandgrow.eu's own statement list for the same window; refresh again shortly after and confirm no duplicate transactions appear.

### Implementation for User Story 4

- [x] T030 [US4] Discover the transaction-history source by running probe requests against a real account (Constitution Principle III), and record the findings (endpoint URL, response shape, `Type` enum values) in `research.md` §7 — **done**. The real source is `api.prd.goandgrow.eu/investor/api/v2/statements`, a JSON array with `Type`/`Description`/`Amount`/`Date`/`AnnualTargetReturnRate`/`Balance` fields; no server-side date-range filter exists on it.
- [X] T031 [US4] Add a `STATEMENTS_API_URL` constant and implement fetching + parsing the statements JSON array into a list of `{type, amount, dateText}` entries in `extension/GoAndGrow.lua`, per `research.md` §7 (mirrors T011's `sumClientValues` pattern: plain Lua string patterns, no JSON library)
- [X] T032 [US4] Implement an ISO-date-string → POSIX-timestamp helper in `extension/GoAndGrow.lua` for the day-granularity `Date` field (e.g. `"2026-08-25T00:00:00"`), per `data-model.md` → Transaction's `bookingDate` field (MoneyMoney expects a POSIX timestamp, not an ISO string)
- [X] T033 [US4] Implement the fixed `Type` → human-readable label table in `extension/GoAndGrow.lua` covering all six observed values (`Withdrawal`, `Deposit`, `Return`, `InternalTransfer`, `GoalTransferDeposit`, `GoalTransferWithdrawal`), per `data-model.md` → Transaction and FR-012
- [X] T034 [US4] Implement the trailing-30-day filter (entries with `dateText` parsed via T032 older than 30 days from the moment of refresh are dropped) in `extension/GoAndGrow.lua`, per FR-011/FR-013
- [X] T035 [US4] Apply the existing single-retry-on-transient-failure wrapper (from T020) to the statements HTTP call in `extension/GoAndGrow.lua`, per FR-006 and `contracts/moneymoney-webbanking-interface.md`
- [X] T036 [US4] Wire T031–T035 into `RefreshAccount(account, since)` in `extension/GoAndGrow.lua`: add `transactions = {...}` (mapped per `data-model.md` → Transaction: `amount`, `bookingDate`, `name`, `purpose`, `bookingText`, `currency`, `booked`) to its return table; if the statements call fails after retry, still return the balance with an empty `transactions` list rather than failing the whole refresh, per `contracts/moneymoney-webbanking-interface.md`
- [X] T037 [US4] Update `harness/run.lua` to print the transaction list (date, signed amount, human-readable type) after the balance, or a clear "no transactions in the last 30 days" note when the list is empty, per `contracts/local-test-harness-cli.md`
- [x] T038 [US4] Validate end-to-end via `./test.sh` with real credentials: cross-check the printed transactions against https://app.goandgrow.eu's own statement list for the same trailing-30-day window, per `quickstart.md` §1 and spec SC-006 — **done, live**. `./test.sh` printed the balance plus all 10 real transactions (2026-08-16 through 2026-08-25, all `Return`/interest type, correctly labeled "Go & Grow Interest" and within the 30-day window), matching the account's real activity used as ground truth (research.md §7).
- [ ] T039 [US4] **BLOCKED on MoneyMoney app — not done.** Validate inside MoneyMoney: refresh the account and confirm the transaction list shows the trailing-30-day entries matching https://app.goandgrow.eu, per `quickstart.md` §3 (step 3); refresh again and confirm no duplicate transactions appear, per `quickstart.md` §3 (step 4) and spec SC-007

**Checkpoint**: All four user stories are independently functional.

---

## Phase 8: User Story 5 - Understand and use the project from the README (Priority: P2)

**Goal**: Someone unfamiliar with the project can read only `README.md` and correctly
explain what the extension does, install it into MoneyMoney, and run the local test
harness — with zero real credentials or financial values anywhere in the file.

**Independent Test**: Have someone unfamiliar with the project read only `README.md`
and successfully explain what the extension does, install it, and run `./test.sh` —
without consulting any other file.

### Implementation for User Story 5

- [X] T040 [US5] Write the title, one-line description, and "what this is / scope"
  section of `README.md` (what the extension does — balance + trailing-30-day
  transactions — and what's explicitly out of scope: single account, no other Bondora
  products), per `data-model.md` → README.md and FR-016/FR-017
- [X] T041 [US5] Write the Installation section of `README.md` (copy
  `extension/GoAndGrow.lua` into MoneyMoney's Extensions folder, add the account),
  reusing the already-validated steps from `quickstart.md` §3 step 1 / research.md §9,
  per FR-018
- [X] T042 [US5] Write the Local development / testing section of `README.md`: how to
  run `./test.sh` and the harness's real credential-acquisition precedence (env vars →
  git-ignored `.env` → interactive prompt, per research.md §9) — no example credential
  values anywhere, per FR-019/FR-020
- [X] T043 [US5] Write the License section of `README.md` stating "MIT" and linking to
  `LICENSE`, per FR-021 (finalize the link once T045 creates `LICENSE`, if not already
  present)
- [x] T044 [US5] Validate `README.md` per `quickstart.md` §4: confirm zero real
  credentials/account/financial values appear (FR-020/SC-012), confirm the
  install/testing instructions match the actual repository structure (SC-010), and
  confirm a reader unfamiliar with the project can describe its scope in under 2
  minutes (SC-008/SC-009) — **done**. Grepped for credential/email/numeric-amount
  patterns: only match was the placeholder `you@example.com` (expected, not a real
  credential). Cross-checked every referenced path (`extension/GoAndGrow.lua`,
  `harness/run.lua`, `harness/mm_compat.lua`, `test.sh`, `.gitignore`) against the
  actual filesystem — all present and correctly described.

**Checkpoint**: `README.md` exists and accurately documents the project — User Story 5
is independently functional.

---

## Phase 9: User Story 6 - Understand usage rights via the license (Priority: P3)

**Goal**: Anyone who opens `LICENSE` finds the complete, unmodified MIT License text
with a correctly filled-in copyright line, recognizable by standard license-detection
tooling.

**Independent Test**: Open `LICENSE` and confirm it contains the complete MIT License
text with a correctly filled-in copyright line, and that a standard license-detection
tool (where available) recognizes it as "MIT".

### Implementation for User Story 6

- [X] T045 [US6] [P] Create `LICENSE` at the repository root with the complete,
  unmodified MIT License text from `research.md` §8, copyright line filled in as
  `Copyright (c) 2026 Conrad Reisch`, per FR-022/FR-023 and `data-model.md` → LICENSE
- [X] T046 [US6] Confirm `README.md`'s License section (T043) correctly links to
  `LICENSE`, per FR-021 — confirmed: "MIT — see [LICENSE](LICENSE)."
- [x] T047 [US6] Validate `LICENSE` per `quickstart.md` §5: confirm the text matches
  `research.md` §8 verbatim outside the copyright line (FR-022/SC-011), and if a
  license-detection tool is available locally (e.g. `licensee detect .`), confirm it
  reports "MIT" — **done**. Programmatic diff against research.md §8's canonical text
  (with `[year]`/`[fullname]` filled in) confirmed an exact match. `licensee` is not
  installed locally, so the tooling check is best-effort/unavailable per
  quickstart.md §5's own note — the file-content match is the primary check and it
  passes.

**Checkpoint**: `LICENSE` exists and is correct — all six user stories are
independently functional.

---

## Phase 10: Polish & Cross-Cutting Concerns

**Purpose**: Verification and cleanup spanning all stories.

- [X] T025 [P] Capture outbound traffic during a harness run and confirm every request targets only `goandgrow.eu`/subdomains or `sso.bondora.com`, per Constitution Principle II, FR-009, spec SC-005, and `quickstart.md` §2 — confirmed via `curl -v`: only `app.goandgrow.eu` and `sso.bondora.com` contacted for the login page fetch
- [X] T026 Audit `extension/GoAndGrow.lua` and `harness/*.lua` for any credential logging, persistence, or inclusion in error strings, and fix anything found, per Constitution "Security & Credential Handling" — audited: password only ever flows into the POST body (written to a chmod-600 temp file, deleted immediately after each request); never printed, logged, or included in an error string; no leaked temp files after a run
- [X] T027 Review `extension/GoAndGrow.lua` and `harness/*.lua` for Lua 5.1–5.4 portability (no `goto`, no native `//`/bitwise operators) per `research.md` §4, and record the harness's actual `_VERSION` there — reviewed, none found; actual version (Lua 5.5.1) recorded in `research.md` §4
- [X] T028 Add/verify code comments at the genuinely non-obvious points (the OIDC `form_post` relay, the pattern-based field extraction) in `extension/GoAndGrow.lua`, per Constitution Principle IV
- [ ] T029 **BLOCKED on real credentials + MoneyMoney app — not done.** Run the full `quickstart.md` validation guide end-to-end (harness + MoneyMoney) and confirm spec.md Success Criteria SC-001 through SC-012 all pass

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: No dependencies — start immediately.
- **Foundational (Phase 2)**: Depends on Setup — BLOCKS all user stories.
- **User Story 1 (Phase 3)**: Depends on Foundational only.
- **User Story 2 (Phase 4)**: Depends on Foundational; builds on `ListAccounts` from US1 (same file, sequential — not independent of US1's code, though its *value* is independently testable per spec).
- **User Story 3 (Phase 5)**: Depends on Foundational; builds on `InitializeSession`/`RefreshAccount`/harness orchestration from US1 (same file, sequential).
- **User Story 4 (Phase 6)**: Depends on Foundational; builds on `RefreshAccount`/harness orchestration from US1 and the retry wrapper from US3 (same file, sequential) — added later (2026-08-26) as a scope addition, independent of US2/US3's own content otherwise.
- **User Story 5 (Phase 8)**: Depends on Foundational only — documents the extension's existing behavior (User Stories 1-4) but doesn't require them to be freshly re-verified; not code, so no file dependency on `extension/GoAndGrow.lua`/`harness/*.lua` beyond reading them for accuracy.
- **User Story 6 (Phase 9)**: Depends on Foundational only — no dependency on any other user story's code. T046 (linking README → LICENSE) has a soft ordering preference for T045/T043 to both exist, but neither blocks the other's creation.
- **Polish (Phase 10)**: Depends on all six user stories being complete.

### Within Each User Story

- All of US1's implementation tasks (T006-T013) edit the same file (`extension/GoAndGrow.lua`) and build on each other in sequence — no `[P]` within that block.
- All of US4's implementation tasks (T031-T037) likewise edit `extension/GoAndGrow.lua` (and T037, `harness/run.lua`) in sequence — no `[P]` within that block either.
- All of US5's implementation tasks (T040-T044) edit the same file (`README.md`) in sequence — no `[P]` within that block.
- Validation tasks always come after the implementation they validate.

### Parallel Opportunities

- T002 (Setup) can run in parallel with nothing else in its phase but has no blocking dependency once T001 is done.
- T004 and T005 (Foundational) touch different files and can be done in parallel.
- T025 (Polish) requires no file edits and can run in parallel with the start of T026/T027.
- T045 (`LICENSE`, US6) touches a different file than T040-T044 (`README.md`, US5) and has no dependency on them — can run in parallel with User Story 5's work.
- Because this feature is a single small extension script (Constitution Principle V), most implementation tasks share one file and are intentionally sequential — parallelism here is limited by design, not an oversight.

---

## Parallel Example: Foundational Phase

```bash
# After T003 (WebBanking{} + SupportsBank) is done, these two can run together:
Task: "Implement harness/mm_compat.lua: curl-backed Connection() shim with cookie jar"
Task: "Implement harness/run.lua: credential acquisition + orchestration skeleton"
```

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Complete Phase 1: Setup
2. Complete Phase 2: Foundational (CRITICAL — blocks all stories)
3. Complete Phase 3: User Story 1
4. **STOP and VALIDATE**: run `./test.sh` and the MoneyMoney-side check (T015, T016)
5. This is a usable extension at this point — US2/US3 harden it further

### Incremental Delivery

1. Setup + Foundational → skeleton ready
2. User Story 1 → balance shows up correctly → **MVP**
3. User Story 2 → refreshing repeatedly no longer risks duplicate accounts
4. User Story 3 → failures are reported clearly instead of silently/incorrectly
5. User Story 4 → trailing-30-day transactions show up, without duplicates on repeat refreshes
6. User Story 5 → a newcomer can understand and install the project from `README.md` alone
7. User Story 6 → `LICENSE` makes usage rights unambiguous
8. Polish → network-boundary, security, portability, and documentation checks

---

## Notes

- `[P]` tasks touch different files with no dependency on incomplete tasks.
- `[Story]` labels map every user-story-phase task back to spec.md for traceability.
- T010 is a real discovery step, not a formality: the authenticated balance page's exact structure is only knowable by running the harness against a real account, and per Constitution Principle III that must happen through the user's own local harness run, not by anyone/anything else. T030 is the same kind of step for the transaction-history source.
- User Story 4 (T030-T039) was added 2026-08-26 as an explicit scope addition (spec.md Clarifications, Session 2026-08-26; Constitution Principle V's own explicit-request exception) — its task IDs continue after the original Polish phase's IDs (T025-T029) rather than renumbering already-completed tasks; phase order in this document, not numeric ID order, reflects execution order.
- User Story 5 and User Story 6 (T040-T047) were likewise added 2026-08-26 — originally planned as separate feature `002-readme-mit-license`, then merged into this feature and that feature directory removed at the user's request. Same non-renumbering convention as above.
- Commit after each task or logical group; stop at any checkpoint to validate a story independently.
