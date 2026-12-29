# Pluck API (Tasks 13 and 14)

This isolated Windows-only .NET 11 API is a local integration layer for the existing PluckGame SQL Server database. It uses Task 12's `dbo.usp_ImportPluckMatchJson`; it does not duplicate game or scoring logic. GitHub Pages and all Arena/Practice files remain unchanged. This is not a public deployment and is not player authentication or automatic synchronization.

## Task 14: local player accounts

Task 14 adds a local player account screen at **http://127.0.0.1:5178/account.html**. It does not connect GitHub Pages to the local API, introduce public hosting, change game timing, associate gameplay with accounts, or grant players operator/ranking privileges.

- Registration uses the existing `dbo.usp_RegisterUser`, unique username/email constraints and immutable database-generated PlayerID. The existing mandatory account fields are retained; new profiles default to private. The current VARCHAR schema uses ASCII registration input to avoid lossy conversions until a separately reviewed Unicode migration.
- Passwords use versioned PBKDF2-HMAC-SHA256 (600,000 iterations, random 128-bit salt and 256-bit hash). Unsupported legacy hashes fail closed. A forced-reset account with a valid temporary credential must change it before receiving a session. Player 202 and other existing credentials are never reset by this migration; initial founder credential provisioning requires separate administrator authorization.
- Sessions use a random 256-bit token, a hashed SQL token lookup, an eight-hour absolute expiry, HttpOnly/Secure/SameSite=Strict browser cookies, exact same-origin JSON POST requests and server-side invalidation on logout. Credential or active-status/reset changes revoke all player sessions. Local account responses return only PlayerID and username; email, names, birth date, postal code and hashes are not returned.
- A bounded global local authentication budget and hash concurrency limit protect this development listener. HTTPS deployment, verified email/recovery, public-service rate limiting and privacy/age policy remain launch prerequisites.

| Method and route | Purpose |
| --- | --- |
| POST /api/v1/auth/register | Create a database player and return identity, no session |
| POST /api/v1/auth/login | Verify password and issue a new session |
| GET /api/v1/auth/me | Return the authenticated player identity |
| POST /api/v1/auth/logout | Revoke session and clear cookie |
| POST /api/v1/auth/change-password | Verify current password; change it and invalidate sessions |
| GET /account.html | Local browser registration/sign-in/password-change screen |

The Task 14 schema is additive: one session table, five narrow procedures and a session-revocation trigger on PluckUsers. The trigger only reacts to changes of active status, reset status and credential hash. Attaching it changes the parent table's SQL metadata timestamp; the table's columns/indexes/constraints and all existing module definitions remain intact. Six extra explicit EXECUTE grants (five new procedures and the existing registration procedure) are issued to the Task 13 restricted API service principal. No direct data access or administrative password-reset grant is added.

### Upgrade an existing verified Task 13 installation

1. Take and verify a pre-migration SQL backup. Run `sql/Task14_AuthSchema.sql` with SQLCMD `-v Apply=0` and verify `TASK14_SCHEMA_PREVIEW_PASSED`. Then run with `-v Apply=1`; check `TASK14_SCHEMA_COMMITTED`. The SQL script creates and rolls back synthetic account/session fixtures, verifies all existing user and title/history rows, and commits only the new objects and grants. Identity sequences can advance.
2. Build/publish this version using the locked dependencies and generate the publish manifest below. Generate its SHA256 hash. Keep the manifest and source under the development user's workspace. Do not publish the generated binaries or manifest.
3. Run `Upgrade-Task14.ps1` with the verified publish path, manifest path, and manifest SHA256 in an elevated Windows administrator session. The upgrade uses the existing Task 13 service-account scheduled tasks (no new account or password). It stages and verifies the candidate files, runs both HTTP and real Chromium suites in the existing limited test task, verifies the live database after rollback, and switches only on passing results. This upgrade script targets the current founder-only development database baseline. It preserves the old app directory as a backup and attempts to restore it if the new listener fails.
4. Check `TASK14_LOCAL_API_READY`, `TASK14_ROLLBACK_VERIFIED`, both test markers and `GET /health`. The account screen should work only on the local laptop. Use a new test credential, never a password reused from another service.

The Task 13 initial installer below is historical. For a fresh installation, first build and install the known Task 13 source at commit `b806109b566447b0c885aa6dd80662404426ad6f`, then perform the Task 14 schema migration and upgrade. Do not run the Task 13 installer using the Task 14 publish output or overwrite an existing installation.

## Task 13 local endpoints

The production listener binds **only** to `127.0.0.1:5178`. No CORS access is enabled. The test listener uses port 5179 and shuts down after tests.

| Method and path | Purpose |
| --- | --- |
| GET /health | Check the database and restricted SQL identity; 200 ready or 503 unavailable |
| POST /api/v1/matches/preview | Validate a journal with no changes; 200 PREVIEW_OK or DUPLICATE |
| POST /api/v1/matches/import | Explicit operator-approved write; 201 IMPORTED or 200 DUPLICATE |
| GET /api-test.html | Manual local browser test client |

POST requests require uncompressed JSON, a 10 MiB maximum request body, and the `X-Pluck-Operator-Key` header. Responses return a status and an optional match ID as a decimal string, avoiding JavaScript bigint precision loss. Validation, conflict, unauthorized, malformed, unsupported media, body size and unavailable-database responses use 422, 409, 401, 400, 415, 413 and 503. SQL errors and payloads are not echoed to the client. Origin and Host restrictions block non-local browser origins and DNS rebinding. There is no anonymous write access or public database endpoint.

The Windows account `PluckApiService` is separate from the SQL administration account. It is not a Windows administrator or SQL sysadmin. It receives only the SQL user's explicit EXECUTE grant on the one Task 12 procedure, in addition to ordinary SQL public permissions. The application refuses to run under any other Windows identity and checks its SQL identity and privileges on each connection. Local SQL transport is shared memory (lpc:), with Windows integrated authentication; no SQL password is required. TrustServerCertificate is enabled **only for this local shared-memory connection**. A future remote connection needs a separately approved TLS configuration.

## Build and generate manifest (and historical Task 13 initial install)

Requires the installed .NET 11 SDK/runtime, SQL Server named instance `SRROMANDO`, database `PluckGame`, and the committed Task 12 procedure.

From the backend directory, use Windows PowerShell:

```powershell
$env:DOTNET_CLI_TELEMETRY_OPTOUT='1'
dotnet restore --locked-mode
dotnet publish Pluck.Api.csproj -c Release --no-restore -o .\publish
$publish = (Resolve-Path .\publish).Path
@(Get-ChildItem -LiteralPath $publish -File -Recurse | ForEach-Object {
    [pscustomobject]@{
        Path=$_.FullName.Substring($publish.Length+1)
        Hash=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
    }
}) | ConvertTo-Json -Depth 4 | Set-Content .\publish-manifest.json -Encoding UTF8
```

The first package restore is subject to NuGet vulnerability audit; the patched Microsoft.Bcl.Cryptography dependency is pinned and warnings are treated as errors. Use the committed lock file. Do not disable audit or silently update package versions.

The one-time installer requires an elevated **Windows administrator** session that already has SQL sysadmin rights on the local instance. It aborts if an existing account, install directory or task would be overwritten. It verifies every published file's hash, creates the isolated account, explicitly grants only its Windows batch-logon right, and creates the SQL principal, stores the random local operator key privately, registers the limited scheduled tasks, and starts the rollback-only test task. It starts the actual listener only after the tests finish successfully. It never opens firewall ports or modifies any existing database objects. It will stop on partial installation failure; do not rerun over an existing installation.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Install-Local.ps1 -PublishPath (Resolve-Path .\publish).Path -ManifestPath (Resolve-Path .\publish-manifest.json).Path
```

The test task runs the compiled API in a restricted Windows process. It exercises real HTTP requests, five synthetic journals generated by Task 9's statistics source (Classic, High Stakes, Practice, abandoned and partial), explicitly rolled-back imports, duplicates/conflicts, rejected illicit identity/ranking/score/card data, disallowed browser origins, bad credentials and a real headless Chromium browser preview. A separate repository check exercises a failed SQL connection. Test writes are enclosed in transactions that roll back; identity sequences may advance, but no test rows remain.

The original Task 13 test exit marker is `TASK13_TESTS_PASSED`. Task 14 additionally requires `TASK14_TESTS_PASSED` after the rollback-only authentication suite finishes. The Task 13 initial installer exit marker is `TASK13_LOCAL_API_READY`; the Task 14 upgrade exit marker is `TASK14_LOCAL_API_READY`.

## Operating the installed service

Open **http://127.0.0.1:5178/api-test.html** on the Windows laptop. Use the connection check without credentials. For preview/import, enter the locally stored operator key in the password field; never send it in chat, put it in the repository, or expose the API on a public network. An elevated authorized administrator can read the local key file `C:\ProgramData\PluckApi\config\operator.key`.

The API does not start automatically after reboot. Start/stop from an elevated PowerShell:

```powershell
Start-ScheduledTask -TaskName PluckApi
Stop-ScheduledTask -TaskName PluckApi
```

Test log: `C:\ProgramData\PluckApi\logs\test.log`. API log: `C:\ProgramData\PluckApi\logs\api.log`. No player credentials or journal payloads are deliberately logged.

Use the manual preview first. The import button asks for explicit confirmation. Once imported, a changed snapshot of the same game is rejected until synchronization is implemented. This API authenticates only the local operator; no player identity or ranking eligibility is accepted from the browser.

## Out of scope

Public hosting / HTTPS deployment, player-specific timing (Task 15), automatic synchronization (Task 16), gameplay changes, app store deployment, leaderboard and ranking changes are outside Task 14.

## Task 15: player decision timing (2026-12-29)

Browser journals now use SchemaVersion 2 / EngineVersion task15. The existing
local operator-key protected /api/v1/matches/preview and /api/v1/matches/import
routes select the original v1 or new v2 stored procedure based on SchemaVersion.
No new listener, account identity claims or ranking privileges are introduced.

Apply `sql/Task15_PlayerTiming.sql` with SQLCMD only after a verified database
backup. Use `-v Apply15=0` for the rollback-only migration preview; explicitly use
`-v Apply15=1` after preview and integration tests pass. The script adds nullable
coverage, trump decision fields, a legal-card count, two aggregate views and
one versioned procedure. It grants only EXECUTE on that procedure to the
existing restricted API service account. Prior rows retain NULL timing.

Canonical timings are measured from each legal opportunity to the accepted
action, on the existing pause-aware monotonic active clock. AI timing includes
its configured response delay; Practice AI pluck timing starts on the
user-triggered action, not time waiting for the user. Undo discards pending
timings for the cancelled trick; resolved tricks retain three plays. Unresolved
plays never become fabricated trick outcomes. Participation is the sum of
accepted canonical decision times only, not total seat/table elapsed time.
Coverage and observed counts distinguish complete, partial and unavailable
timing. Unknown historical values remain NULL.

The two views provide hand and match summaries, including observed and timed
sample counts, forced and choice play timing, plucks, trump decisions, and
manual pauses. Human and AI seats remain separate; these local records are
unranked. Permanent authenticated PlayerID association and automatic sync of
the public GitHub Pages game are outside Task 15.


## Task 16: authenticated local automatic synchronization

Sign in on **http://127.0.0.1:5178/account.html**, then select Play Arena or
Practice Pluck. The exact active docs are included in the local API publish
output under `wwwroot/play`; the original public GitHub Pages layout and
gameplay engines are unchanged. The local account must be authenticated
before starting a new game. Existing guest/legacy sessions remain local and
are not silently attributed to another account. Public GitHub Pages remains
standalone; no external service, CORS permission, SQL port, operator key or
credential was published. Public synchronized play needs a separately
approved HTTPS same-origin deployment.

The browser retains canonical v2 local archives in their existing keys.
An independently keyed IndexedDB outbox stores a durable revision and exact
payload, coalescing recent progress. A local owner marker is only a guard
against account switching; SQL determines the real owner from the current
session cookie. Completed hands, pause, match completion and abandonment
queue nonblocking updates. Reload/online/focus and bounded retry recover
pending records; a 409/422 stops that revision, retains local history and
displays a rejection. A later valid journal may queue a new revision.
No attempt can acknowledge a more recent revision accidentally. Guest
records and the public static game do not transmit journals.

`POST /api/v1/sync/matches` accepts an exact JSON envelope of
`revision` (positive integer), `expectedPlayerId` (account-switch guard)
and `journal` (v2 object). SQL independently resolves session validity
and owner, invokes the existing v2 validator, rejects changed receipts,
stale unseen revisions, other owners and regression of settled facts.
In-progress records are validated and retained in **PluckSyncGames** with
immutable hash receipts in **PluckSyncReceipts**. On completion/abandonment
the original importer normalizes all canonical data into existing match,
hand, trick, play and exchange tables atomically with the receipt. The
server assigns only YOU's authenticated PlayerID; AI IDs remain NULL and
RankEligible stays false. Ongoing Practice hand data is durable staging,
not a completed match, and is normalized when the session is abandoned.
There is no client authority to change rankings or founder status.

Verify the backup, run `sql/Task16_Synchronization.sql` with SQLCMD
`-v Apply16=0`, execute rollback-only fixtures, and only then
`-v Apply16=1`. Publish with locked dependencies and use
`Upgrade-Task16.ps1` with the exact verified manifest SHA256 in an elevated
administrator window. It keeps the Task 15 service running until Tasks
13–16 HTTP/Chromium integration gates pass, checks the founder/row
baseline and restores the previous app if health or local assets fail.
The new SQL objects are additive; foreign keys on the new table change
referenced tables' metadata timestamps but no existing columns, indexes,
constraints, modules or data. Rollback tests may advance identity sequences.

## Task 16A: account and Arena access

- Local public paths `/play/demo2.html` and `/play/game.html` are Test Arena and Practice only, including when a session cookie is present. They retain their original browser-local saves.
- Protected paths `/real/demo2.html` and `/real/game.html` require an active session and server-issued, player- and game-type-bound admission. The protected game save namespace includes PlayerID. Older unsigned saves remain local test saves; existing SQL history is unchanged.
- Each account locks new password-authenticated sign-ins and password changes for five minutes after five consecutive incorrect credentials. SQL UTC and row serialization preserve the counter across callers and process restarts. Successful login or verified recovery clears it. Existing authenticated sessions remain valid until expiry/revocation; reset and change revoke all sessions. Responses do not disclose whether an account exists or is locked.
- Signup requests create only temporary pending email records. Email holder chooses a password after opening a single-use 15-minute registration link; only then does SQL allocate a permanent player identity. Existing accounts can verify their stored address while signed in. Recovery requires a verified address and uses a separate single-use 15-minute token. Token hashes, not raw tokens, are stored in SQL.
- The loopback application requires a dedicated SMTP sender configured by an administrator in `C:\ProgramData\PluckApi\config\recovery.json` (restricted file access). JSON keys: host, port (587 or 25 with mandatory STARTTLS), from, username, password. Configure through private secret entry, not GitHub or chat. No SMTP credentials are included. Without a valid configuration, new registration, email verification and email reset are disabled; existing sign-in/password change and guest play remain available. The test harness captures messages in memory and does not send real email.
- Links use the local loopback account page. Public HTTPS hosting, sender reputation, public abuse throttling, and independent authoritative multiplayer scoring remain future certification work. Verified email ownership is not proof of real-world identity.
- `Task16A_Security.sql` is additive. Preview uses rollback fixtures before apply. `Upgrade-Task16A.ps1` verifies the package, previews migration and verifies a database backup, then runs restricted HTTP/browser tests before switching applications. Failed application certification leaves the old application and existing data intact; new additive schema objects may remain installed for retry.
