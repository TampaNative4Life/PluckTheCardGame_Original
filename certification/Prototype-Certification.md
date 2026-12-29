# Pluck prototype certification
Certification date: 2026-12-29 (Eastern Time).
Approved production Arena asset commit: `29d81a40633d446526fa4675dd546ddaed95614c`.

## Task 19A: Arena layout
PASS. Three-file atomic change: docs/demo2.html, docs/css/arena.css, docs/js/demo2.js.
JavaScript edits confined to presentation metadata and comments. No rules, scoring, timing, sync, auth, or database changes.
The exact approved candidate was verified before commit and served from GitHub Pages afterward. The local API's three static Arena files were upgraded, backed up, and independently verified. The API remains ready; protected routes deny guests.

| Asset | SHA-256 |
| --- | --- |
| demo2.html | 12ea44af8cc5244f4d873fa89fe6875abe4b1c3c2a271b94abb77a5beb1fb4f7 |
| css/arena.css | 94d896bda48948c2931a3709c15b4e0f6bc5d6033e3aa508bab3d7a57f1b3fbd |
| js/demo2.js | c60204108c727888a5f8a8a651e26d87216e8dfa2aad3a238c03c0a706917e0b |

## Task 20: UI certification
PASS (automated Chrome browser viewport emulation; not physical device lab).
12 screen sizes per deployment: 1920×1080, 1366×768, 1024×600, 1000×650, 820×1180, 1180×820, 390×844, 844×390, 320×568, 568×320, 414×896, 896×414.
All 17 rank corners visible in one row, no page horizontal overflow, no played-card/hand/label/scoreboard intersections; no long-score-message clipping.
Actual pointer input validated after rotation, setup and pause/resume.
Public Arena: 4 full matches, 19 hands, 323 tricks, independent rule/timing and scoreboard verification.
Local Arena: 2 full matches, 11 hands, 187 tricks, equivalent verification.
Public Practice: 6 viewport/mode cases; local Practice: 2 cases. Dealer/trump/card action, timer and pause/resume passed.
No unhandled browser exceptions observed. Browser clocks accelerated for completed-match tests.
Approved visual revision preserved. Physical touchscreen and founder's final play approval are separate acceptance steps.

## Task 21: Stress certification
Executed the shipped engine, journal and session JavaScript, unchanged, in an isolated simulated DOM, clock and storage with seeded deals and actual event handlers.
Each match completed and its terminal journal was independently checked (rules, deal uniqueness, scoring totals, timing and final record/archive integrity). Every field of all 6,000 match-player summaries was independently recomputed from hand and exchange journals. Eight isolated workers, 250 matches per worker.
| Metric | Classic | High Stakes | Total |
| --- | ---: | ---: | ---: |
| Completed matches | 1,000 | 1,000 | 2,000 |
| Hands | 5,460 | 5,401 | 10,861 |
| Tricks | 92,820 | 91,817 | 184,637 |
| Card plays | 278,460 | 275,451 | 553,911 |
| Match-player rows | 3,000 | 3,000 | 6,000 |
| Hand-player rows | 16,380 | 16,203 | 32,583 |
| Successful pluck exchanges | 11,382 | 11,909 | 23,291 |
| Tiebreaker hands | 27 | 45 | 72 |

All thresholds (8/10/12), difficulties (Easy/Normal/Hard), follow-suit, trump, jokers, exchange rejection/void, dealer rotation and match tie-breaks exercised.
2,000 unique match identifiers and deal sequences. Zero independent oracle failures, rule/scoring discrepancies, duplicate IDs or leaked scheduled timers. Worker wall time <=46.4 s, peak sampled worker heap <=235.4 MB; largest local test storage <=229.8 KB. These are simulated workload measurements, not production latency or real-device performance figures.
The stress test used virtual timestamps; guest/test journals were never uploaded to the production player database.

PASS. Reconciled 34 representative complete journals from the 2,000-match stress run in a separately restored SQL Server copy, covering both modes, every threshold and difficulty, including 16 samples with tiebreaker hands. 190 hands, 3,230 tricks, 9,690 card plays. Compared 34,433 normalized table and timing-view rows field by field (and again after exact duplicate retry), including empty-table assertions, for every sample. All previews, imports, retries, rollbacks and two authenticated synchronization/identity/revocation tests passed. Source table counts, user/title/history and module fingerprints stayed unchanged; no production test match was inserted. Scratch database removed; copy-only backup retained locally. Initial backup path and PowerShell replacement compatibility were corrected during testing; the connector's 600-second cutoff after sample 28 required resuming at sample 29. No production object or security policy was changed. This is representative SQL reconciliation, not 2,000 SQL imports. All 2,000 journals were independently validated in the engine stress run.

## Task 22: Live deployment
Public homepage Play Now opens the verified standalone Test Arena. Public Real Players Arena remains informational. No public database exposure or password collection.
Local API health ready, matching static asset digests, guest GETs to protected Arena/Practice redirected to account page, unauthenticated admission/check requests return HTTP 401.
Independent full game/viewport tests on both deployments passed.
Automated deployment checks passed for the public and local guest game. Existing account and title records were preserved. Authenticated production gameplay and owner acceptance remain an explicit release gate; no account activation or verification bypass was performed. Public Real Players Arena is not yet publicly accessible.
Live registration-confirm returned HTTP 503 registration_unavailable, as expected. New-account registration and live mail recovery remain disabled under the previously approved email deferral. No changes to ranks, founder seat, session security or multiplayer.
Do not tag v1.0.0-prototype until the founder completes personal play/visual acceptance and approves certification; do not begin multiplayer without explicit approval.

## Task 22: Manual acceptance exception and corrective regression (2026-12-29)

Release **pending**. The founder reported a blocked pluck exchange in the local Test Arena. Test Arena sessions do not write personal statistics to SQL Server. The authenticated account history contained no completed Arena matches at the time of the read-only check; the only staged record was an in-progress Practice session. Do not infer a completed match from a user report or create substitute player records.

Root cause: a prior resolved pluck event stayed visible when the next queue entry was the human player. The desktop CSS intentionally hides the chooser while the event overlay is visible; earlier automated tests dispatched DOM clicks and missed the inaccessible controls. The correction dismisses the stale event in the existing human chooser render path, including a restored saved game. Only docs/js/demo2.js (one conditional and comment) and docs/demo2.html (script cache-version) changed; the approved CSS, rules, scoring, timing, session, synchronization and backend code remain unchanged.

Corrected candidate SHA-256:
- demo2.html: `10039095f3dbf9209f8d2ddcb884e39f31c78dd31a8e7075da54e9833219bf96`
- js/demo2.js: `3f43a53eb474234dcbfe81cf70e69562112955cc5b9252a760ce8258f4a12a21`
- css/arena.css: unchanged from Task 19A.

Pre-commit browser regression: reproduced inaccessible pluck controls on the original desktop implementation. Resumed the actual stuck browser save in the corrected copy with cards and pluck queue unchanged, selected the human suit using pointer input and completed the match (5 hands, 85 tricks). Completed four additional matches with real pointer input on every human pluck: Classic desktop 8 hands/136 tricks, High Stakes desktop 7 hands/119 tricks, Classic portrait 8 hands/136 tricks, High Stakes landscape 7 hands/119 tricks. Independent rules and timing checks passed, with no unhandled browser exceptions. One initial mobile test seed produced no human plucks and was replaced with a seed known to exercise the chooser; a separate attempted original AI-specific reproduction did not encounter that specific order with its tested seeds. The original hidden-control mechanism was reproduced and corrected; the simulated stress journals include 450 AI-to-human pluck transitions. Browser match clocks were accelerated.

Reran the entire Task 21 deterministic 2,000-match regression, with 184,637 tricks, 553,911 plays and all 6,000 player summaries independently validated; every aggregate exactly matched the original stress summary apart from execution duration. No production SQL records were inserted by these tests. The local two-file deployment script passed preview, application and idempotence tests in an isolated folder; installing to the protected local API directory requires an administrator. Live deployment verification and the two genuine authenticated owner matches remain required before the prototype tag/release. Repository cleanup was independently certified in [repository-cleanup.md](repository-cleanup.md).
