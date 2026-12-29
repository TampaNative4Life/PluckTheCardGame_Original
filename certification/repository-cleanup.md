# Repository cleanup, 2026-12-29 (Eastern Time)

Recovery branch: `archive/pre-prototype-cleanup-20261229` at `23a7caf5680644c3ce2de3380d48e3d5c6cfbbff`.

Removed from the active branch, preserved in Git history and on the recovery branch:

| Path | Reason |
| --- | --- |
| `cards` | Legacy loose HTML/CSS fragment, not used by the active site |
| `css/demo2.css` | Superseded root-level stylesheet outside GitHub Pages' docs directory |
| `js/engine.js` | Superseded root-level Arena engine |
| `js/game2.js` | Superseded root-level engine |
| `docs/css/style.demo2.rollback.css` | Historical rollback stylesheet |
| `docs/demo2.rollback.html` | Historical rollback page |
| `docs/js/demo2.rollback.js` | Historical rollback engine |
| `docs/practice. html` | Obsolete misspelled Practice page; active Practice is docs/game.html |

All active source paths are unchanged. Preserve backend migrations, deployment scripts, integration tests, test fixtures, rules, roadmap and certification artifacts. No database or installed API modifications are part of this cleanup.

The original 75-file tree was inventoried from a fresh checkout on Windows. References to the retired filenames were searched across tracked textual source. The backend project lists its active publish assets explicitly and excludes backups. The active website retains its existing URLs.

## Pre-commit verification

PASS. All 67 retained original files were byte-identical in an isolated Windows checkout. All 73 local HTML links and resources resolved. All 15 explicit API publish assets were present. Locked-mode .NET Release publish succeeded, and every published static asset matched its source bytes. No rollback file was published.

No gameplay, stylesheet, authentication, database, statistics, deployment or test source was changed. The two documentation files record the active repository structure and recovery location.
