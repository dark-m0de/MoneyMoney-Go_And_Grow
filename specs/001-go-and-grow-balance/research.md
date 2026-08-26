# Phase 0 Research: Go & Grow Balance Extension

## 1. Login flow and required hosts

**Decision**: The extension must talk to two hosts: `goandgrow.eu`/subdomains (account
data) and `sso.bondora.com` (login only). This is now codified in Constitution
Principle II (v2.0.0).

**Rationale**: Live inspection of `https://app.goandgrow.eu/en/login` (2026-08-25) shows:

1. `https://goandgrow.eu` → "Log in" links to `https://app.goandgrow.eu/en/login`.
2. `https://app.goandgrow.eu/en/login` responds `302` to
   `https://sso.bondora.com/realms/bondora/protocol/openid-connect/auth?client_id=investor-system&redirect_uri=https%3A%2F%2Fapp.goandgrow.eu%2Fsignin-oidc&response_type=code%20id_token&...&response_mode=form_post&...`
   — a standard OpenID Connect authorization-code-with-form_post flow against a
   Keycloak realm (`bondora`) hosted on `sso.bondora.com`.
3. That URL serves a server-rendered (non-JS-dependent) HTML login page: a plain
   `<form id="kc-form-login" method="post" action="https://sso.bondora.com/realms/bondora/login-actions/authenticate?session_code=...&execution=...&client_id=investor-system&tab_id=...&client_data=...">`
   with `input[name=username]` (labelled "Email") and `input[name=password]`.
4. On successful authentication, Keycloak (per `response_mode=form_post`) returns an
   HTML page containing a self-submitting `<form>` posting `code`/`id_token` back to
   `https://app.goandgrow.eu/signin-oidc`. There is no client-side JavaScript execution
   available to the extension, so this callback form must be parsed and re-submitted by
   the extension itself, exactly like the login form.
5. `app.goandgrow.eu` itself is a conventional server-rendered ASP.NET MVC app (per its
   `x-aspnetmvc-version` response header) — once the OIDC callback is completed there,
   it issues its own session cookie and the account/balance page is expected to live
   under this same host.

**Alternatives considered**:
- *Restrict to `goandgrow.eu` only, treat login as out of reach*: rejected — makes the
  feature impossible, since Go & Grow's own website does not offer a login path that
  avoids `sso.bondora.com`.
- *Allow all of `bondora.com`*: considered and explicitly rejected by the user in favor
  of the narrowest allowlist (`sso.bondora.com` only) that still makes login possible.

**Follow-up required**: the constitution (`Principle II`) and this feature's spec
(`FR-009`, `SC-005`) were amended in the same session to reflect this — see
`.specify/memory/constitution.md` v2.0.0 and `spec.md`.

## 2. HTML parsing strategy: MoneyMoney's `HTML()`/`xpath()` vs. plain Lua patterns

**Decision**: Parse the login form, the OIDC callback form, and the balance page using
plain Lua string patterns (`string.match`/`string.gmatch`) rather than MoneyMoney's
`HTML()`/`xpath()` helpers, for the handful of specific values the extension needs
(form `action` URLs, hidden field name/value pairs, the balance figure).

**Rationale**: `HTML()`/`xpath()` are MoneyMoney-only globals (per Constitution
Principle III, the local test harness must run extension code unmodified outside
MoneyMoney). Reimplementing a real XPath/HTML engine for the harness is out of
proportion for a single-purpose extension (Constitution Principle V). Plain Lua string
patterns are part of the standard library and behave identically inside MoneyMoney's
Lua VM and in a local `lua`/`luajit` interpreter, so the *same* parsing code runs in
both environments without any shim — this shrinks the harness's compatibility layer to
just HTTP and the small set of `MM.*` helpers actually used (if any).

**Alternatives considered**:
- *Use `HTML()`/`xpath()` directly, shim it for the harness*: rejected — would require
  vendoring or reimplementing a real HTML/XPath engine in the harness purely for local
  testing, adding significant, hard-to-justify complexity and a second parsing
  implementation to keep in sync with the real one.
- *Depend on a third-party pure-Lua HTML parser library*: rejected — adds an external
  dependency of unclear availability inside MoneyMoney's sandboxed VM (only the
  documented MoneyMoney globals and Lua stdlib can be assumed available there), and is
  unnecessary for the small number of well-known fields this extension needs to read.

## 3. HTTP transport for the local test harness

**Decision**: Inside MoneyMoney, use the real `Connection()` object as documented.
Outside MoneyMoney (the local harness), shim the same call surface (`request`, `get`,
`post`, with automatic cookie persistence across calls in one session) by shelling out
to the system `curl` binary with a per-session cookie jar file.

**Rationale**: `curl` is present by default on macOS (MoneyMoney's only platform) and on
essentially every developer machine, so it introduces no new dependency to install.
Keycloak's login flow depends on session cookies set across multiple redirects/hops, so
the shim must persist cookies across requests within one refresh — `curl -c <jar> -b
<jar>` gives this for free without hand-rolling cookie-header logic.

**Alternatives considered**:
- *LuaSocket + LuaSec*: rejected as the default — would require the harness user to
  have (or install) Lua rocks/OpenSSL bindings, which is more setup friction than a
  `curl` shell-out for a small local testing tool. Not precluded as a future
  improvement if `curl` proves insufficient.

## 4. Target Lua version

**Decision**: Write the extension and harness using only Lua syntax/stdlib functions
that behave identically under Lua 5.1 through 5.4 (e.g. avoid `goto`, avoid native `//`
integer division and bitwise operators, prefer `string.format`/`tonumber` over
version-specific numeric coercions).

**Rationale**: MoneyMoney's own API documentation does not state which Lua version its
embedded VM implements. Since this can't be confirmed without runtime access, the safe
approach is to avoid version-specific features rather than guess. The local harness
will print `_VERSION` on first run so the actual interpreter version used for local
testing is visible; if MoneyMoney's embedded VM ever surfaces its own `_VERSION` (e.g.
via a debug print during manual testing inside the app), that should be recorded here.

**Alternatives considered**: None — this is a portability precaution, not a hard
technical blocker either way.

**Confirmed local harness version**: `lua -v` on the development machine (installed via
`brew install lua`) reports `Lua 5.5.1`. `extension/GoAndGrow.lua`, `harness/run.lua`,
and `harness/mm_compat.lua` were reviewed and contain no `goto`, no native `//`
division, and no bitwise operators, so they remain portable to 5.1–5.4 despite being
developed/tested against 5.5. MoneyMoney's own embedded VM version is still unconfirmed
(the API docs don't state it) — if it ever surfaces during real in-app testing, record
it here too.

## 5. Real balance source: `api.prd.goandgrow.eu` JSON API

**Status**: Resolved (2026-08-25), via live runs against a real account using the
`.env`-based credential support added in Constitution v2.1.0. The user supplied real
credentials for this investigation; they were written only to the git-ignored local
`.env` file, never logged, and every temporary file created during the investigation
(raw page dumps, JS bundles, debug scripts) was deleted immediately after use. No
personal data (name, account reference numbers, tokens) is recorded below — only
structure and field names.

**What was found**:
- After a full, successful login, the extension lands on
  `https://app.goandgrow.eu/<locale>/gogrow` — a server-rendered wrapper page
  containing only navigation and legal text. **No balance figure is present anywhere
  in its raw HTML** (confirmed by exhaustive pattern search — every numeric match was
  a library version, SVG coordinate, or fingerprinting artifact, not a currency
  amount), and there are no anti-scraping tricks either (checked for split-digit
  `<span>` clusters, CSS `content:` injection, obfuscated data attributes — none
  found).
- That wrapper page embeds a separate dashboard single-page app via
  `<iframe src="https://app.goandgrow.eu/gogrowdashboardapp/#/gogrowmultigoal">`. That
  SPA's JS bundle (`/GoGrowDashboardApp/scripts/index.*.js`) is what actually fetches
  and renders the account value.
- Its data source is **`https://api.prd.goandgrow.eu/investor/api/v2/gogrow`** — a
  `goandgrow.eu` subdomain, so it's already covered by Constitution Principle II with
  **no amendment needed** (unlike `sso.bondora.com` in v2.0.0). A plain `GET` with
  `Accept: application/json`, using the same session cookies the login flow already
  establishes, returns `200` with a JSON array — no separate token/header handling
  required.
- Response shape (field names only; real values were the user's own financial data and
  were not persisted anywhere):
  ```json
  [
    {
      "Id": "<uuid>",
      "PartyId": "<uuid>",
      "CreatedOn": "<ISO 8601 timestamp>",
      "ReferenceNumber": "<string, contains the account holder's name>",
      "Name": "Go & Grow",
      "Purpose": null,
      "TargetAmount": null,
      "TargetDate": null,
      "ClientValue": 0.00,
      "TotalDeposits": 0.00,
      "TotalEarnings": 0.00,
      "AnnualTargetReturnRate": 0.06
    }
  ]
  ```
  It's an **array**, because the dashboard app supports splitting one Go & Grow
  account into multiple "goals," each with its own entry. `ClientValue` is confirmed
  to equal `TotalDeposits + TotalEarnings` and is the correct field for FR-002's "total
  balance, including anything pending" — implemented as `SUM(ClientValue)` across the
  whole array, so it stays correct even if the account has multiple goals.
  **No `Currency` field is present anywhere in the payload** — Go & Grow is a EUR-only
  product (confirmed: no multi-currency support found anywhere in the real app), so
  `"EUR"` is used as a documented constant in `ListAccounts` rather than parsed.

**Live end-to-end result**: `./test.sh` against the real account printed the correct
balance, matching the API response exactly.

**A note on rate limiting**: repeated automated login attempts during this
investigation triggered a `429 Too Many Requests` from Go & Grow's login server after
several attempts in quick succession. Real logins (whether via this harness or inside
MoneyMoney) should not be scripted in a tight loop — this is exactly the kind of
pattern their abuse-prevention is designed to catch, and continuing to hammer it risks
the real account being flagged.

## 6. Two real login-flow bugs found and fixed via live testing (2026-08-25)

The live run in §5 surfaced two real defects in the login flow that no amount of
static reading of the API docs would have caught — both are now fixed in
`extension/GoAndGrow.lua` / `harness/mm_compat.lua`:

**Bug 1 — Keycloak's OIDC relay page is UPPERCASE.** The login form on the initial
Keycloak page (`sso.bondora.com`) is written in lowercase HTML (`<form id="kc-form-login">`,
`<input name="username">`), but the second page — the `response_mode=form_post` relay
page that hands the authorization code back to `app.goandgrow.eu/signin-oidc` — is
rendered entirely in **UPPERCASE** (`<FORM METHOD="POST" ACTION="...">`,
`<INPUT TYPE="HIDDEN" NAME="code" VALUE="...">`). `parseForm`/`parseHiddenInputs`
originally matched lowercase tags only and silently found nothing on that second page.
Fixed by matching tag/attribute names case-insensitively via explicit Lua pattern
character classes (e.g. `[Ff][Oo][Rr][Mm]`), since Lua patterns have no case-insensitive
flag.

**Bug 2 — `curl -X` breaks redirect method-switching.** `harness/mm_compat.lua`'s HTTP
shim originally always passed an explicit `-X <method>` to curl. curl's documented
behavior is that an explicit `-X` is reused for *every* subsequent request in a
redirect chain when `-L` is used — it does not downgrade POST→GET across a 301/302 the
way a real browser (and MoneyMoney's own `Connection`, per its "acts like a browser"
framing) does. This broke exactly the hop that matters here: POSTing the relay form to
`app.goandgrow.eu/signin-oidc` returns a 302 to (initially) `http://app.goandgrow.eu/en/login`;
curl kept POSTing across that redirect instead of switching to GET, and the ASP.NET/IIS
backend responded `411 Length Required`. Confirmed by reproducing the same flow with
Python's `requests` library (which follows the browser-like GET-downgrade rule by
default) and observing it land correctly on the real account page. Fixed by dropping
the explicit `-X` entirely — curl infers POST from the presence of `--data-binary` and
GET otherwise, which is exactly right for the two methods this project ever uses.

## 7. Transaction history source: `v2/statements` API (2026-08-26)

**Status**: Resolved, via a live investigation against the real account (user
explicitly approved this specific re-login — see conversation; same `.env`-based
credential handling and no-persistence discipline as §5). Every temporary probe script
was deleted immediately after use; no personal data (name, amounts, running balances,
account reference numbers) is recorded below — only endpoint structure and field
*names*.

**What was found**:
- The dashboard SPA bundle (`/GoGrowDashboardApp/scripts/index.<hash>.js`, same bundle
  §5 already inspects for the balance endpoint) also references
  **`https://api.prd.goandgrow.eu/investor/api/v2/statements`** — a `goandgrow.eu`
  subdomain, so, like the balance endpoint, it's already covered by Constitution
  Principle II with **no amendment needed**.
- A plain `GET` with `Accept: application/json`, reusing the same session cookies
  established at login, returns `200` with a JSON array of statement/transaction
  entries. An optional `?indexId=<goalId>` query parameter scopes the result to one
  "goal" (mirrors the balance endpoint's multi-goal array, §5); omitting it (as this
  extension does, since FR-002/FR-011 both want the whole account) returns entries
  across all goals combined.
- Response shape (field names only):
  ```json
  [
    {
      "Type": "Return",
      "Description": "<string>",
      "Amount": 0.00,
      "Date": "2026-08-25T00:00:00",
      "AnnualTargetReturnRate": 0.06,
      "Balance": 0.00
    }
  ]
  ```
  - `Date` is day-granularity (always `T00:00:00`), most-recent-first in the live
    response observed.
  - `Type` is an enum; the bundle's own UI code enumerates exactly these values and
    maps each to a user-facing label: `Withdrawal`, `Deposit`, `Return` (daily interest
    accrual — the only type that populates `AnnualTargetReturnRate`),
    `InternalTransfer`, `GoalTransferDeposit`, `GoalTransferWithdrawal`. This directly
    satisfies FR-012's "human-readable description of the transaction's type" — the
    extension can map `Type` to a fixed, human-readable label without needing to parse
    `Description` (whose exact content/localization is not load-bearing).
  - `Amount` is signed per the UI's row styling (`tr-withdraw` vs `tr-deposit` classes
    keyed off `Type`), consistent with FR-012's "signed amount" requirement.
  - `Balance` is the running account balance immediately after that entry — not needed
    by this feature's requirements (only `Type`/`Date`/`Amount`/description are), but
    available if a future feature wants it.
- **No server-side date-range filter was found on this endpoint** — the dashboard's own
  "recent activity" widget calls it bare (no `from`/`to`/`days` parameter), and a
  separate, unrelated `/statements` export flow (CSV/PDF "statement"/"tax report"
  generation via `api/v2/statements/file?...`) is what owns date-range/tax-year
  selection in the UI, not this JSON endpoint. **Decision**: the extension MUST fetch
  the full array from `v2/statements` and filter client-side to entries with `Date`
  within the trailing 30 days (FR-011/FR-013), rather than relying on any
  server-side window.

**Residual unknown**: the test account only had 10 days of history at investigation
time, so it wasn't possible to observe whether the raw (unfiltered) array is itself
capped at some size/window by the server once an account has months or years of
history. If it turns out to be capped below 30 days, the extension's client-side filter
degrades gracefully (fewer transactions reported, never an error) — this should be
re-confirmed once real multi-month history is available, but does not block
implementation, since FR-013 ("MUST NOT report transactions older than 30 days") is
satisfied either way; only the edge case of "the account has >30 days of history but
the API silently truncates below that" would under-report, which is a data-completeness
risk, not a correctness/safety one.

**Alternatives considered**:
- *Use the `/statements` export/report flow (`api/v2/statements/file`) instead*:
  rejected — it returns a generated file (CSV/PDF, via a `blob` response type) intended
  for the user to download, not a JSON list suited to MoneyMoney's transaction data
  model; it also introduces async report-generation semantics (a "generatereport" /
  polling status flow was visible in the bundle) that would add substantial complexity
  for no benefit over the plain `v2/statements` list endpoint.
- *Guess a transactions endpoint name instead of confirming it live*: rejected per the
  same reasoning as §5 — this project's own prior investigation already showed guessed
  endpoint names/shapes are not reliable for this site, and the constitution's
  Development & Verification Workflow section calls for live verification before
  treating API-dependent work as planned.

## 8. Canonical MIT License text

**Decision**: Use the standard MIT License text exactly as published by the Open
Source Initiative / choosealicense.com, with only the copyright line's `[year]` and
`[fullname]` placeholders filled in. No wording, capitalization, or paragraph
structure changes anywhere else in the file.

**Rationale**: FR-022/FR-024/SC-011 require the license file to be recognized as MIT by
standard automated license-detection tooling (e.g. GitHub's `licensee`, which most
code-hosting platforms use). These tools match file content closely against the
canonical text — even minor rewording risks the file being classified as "Other" or
unrecognized. Verified live against https://choosealicense.com/licenses/mit/
(2026-08-26) rather than relying on memory, since correctness here has a concrete,
checkable success criterion.

**Confirmed canonical text** (copyright line placeholders shown as `[year]`/`[fullname]`,
filled in at write time per data-model.md):

```text
MIT License

Copyright (c) [year] [fullname]

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

Filename: `LICENSE` (no extension) at the repository root — the most widely recognized
filename for license-detection tooling (GitHub, GitLab, and most package registries all
check for `LICENSE`/`LICENSE.txt`/`LICENSE.md` at the root, with plain `LICENSE` being
the most common convention for a small, single-purpose open-source utility like this
one). Satisfies FR-024/SC-011 without any additional metadata file.

**Alternatives considered**:
- *Paraphrase or shorten the license text*: rejected — directly conflicts with FR-022
  ("complete, standard MIT License text") and would likely fail automated detection
  (SC-011).
- *Use a different permissive license (Apache-2.0, BSD)*: rejected — the user
  explicitly asked for MIT.
- *`LICENSE.md`*: viable and also detected by most tooling, but adds Markdown
  formatting to a document conventionally kept as verbatim plain text; `LICENSE` (no
  extension) was preferred for that reason alone — both are correct.

## 9. Repository structure, install steps, and credential precedence to document in the README

**Decision**: Document exactly the files present at the repository root as of this
feature (confirmed via a live directory listing, 2026-08-26), so the README's
structure references are accurate (SC-010):

```text
extension/GoAndGrow.lua   # the MoneyMoney extension itself
harness/run.lua           # local test harness driver
harness/mm_compat.lua     # MoneyMoney-compatibility shim for the harness
test.sh                   # harness entry point
.env                      # (git-ignored, not committed) optional local credentials
.gitignore                # excludes .env, .DS_Store
```

Reuse the already-validated installation step from this same feature's own
`quickstart.md` §3 step 1: copy `extension/GoAndGrow.lua` into MoneyMoney's Extensions
folder (MoneyMoney → Help → Show Database in Finder → Extensions), or as documented at
https://moneymoney.app/extensions/.

Document the harness's real, already-implemented credential-acquisition precedence
exactly as implemented in `harness/run.lua` (per data-model.md → Credentials and
Constitution Principle III v2.1.0): `GOANDGROW_USERNAME`/`GOANDGROW_PASSWORD`
environment variables first, then the same two keys from a git-ignored `.env` file at
the project root, then an interactive prompt for whichever value is still missing
(password not echoed).

**Rationale**: SC-010 requires the README's setup/usage instructions to match the
actual repository structure and commands with no stale or broken references. Reusing
already-validated facts from elsewhere in this same feature (rather than re-deriving or
guessing) avoids introducing a second, possibly-inconsistent description of the same
install/credential behavior.

**Alternatives considered**: None — these are factual verification/reuse steps, not
new design decisions.
