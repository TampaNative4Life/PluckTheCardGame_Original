# Pluck The Card Game

Three-player Pluck, with a Classic 7-6-4 Arena, High Stakes 9-5-3 Arena, and Practice mode.

- [Play the public Test Arena](https://tampanative4life.github.io/PluckTheCardGame_Original/)
- [Prototype certification](certification/Prototype-Certification.md)
- [Backend setup and migration history](backend/README.md)
- [Rules](docs/rules.html) and [Learn Pluck](docs/learn-pluck.html)

## Project structure

| Path | Purpose |
| --- | --- |
| `docs/` | GitHub Pages website and active game pages |
| `docs/css/` | Active shared and Arena styles |
| `docs/js/` | Active game engines, statistics, session and sync modules |
| `docs/images/` | Website images |
| `backend/` | Local API source and deployment scripts |
| `backend/Auth/`, `backend/Data/`, `backend/Sync/` | Authentication, database access and authenticated synchronization |
| `backend/sql/` | Ordered database schema and procedure migrations |
| `backend/tests/` | Integration tests and test-only fixtures |
| `backend/wwwroot/` | Local account and operator pages |
| `certification/` | Certification reports and reproducible regression harness |

The public site is a guest Test Arena. The authenticated Real Players Arena runs on the configured local API; the public website does not host the database or collect passwords. New account registration and email recovery remain disabled until live email delivery is certified. Multiplayer is outside the current prototype scope.

For installation and upgrades, follow the backend README in order. Preserve its migration scripts and test fixtures even when they are not referenced by the public site.

## Historical files

The pre-cleanup source is preserved on [archive/pre-prototype-cleanup-20261229](https://github.com/TampaNative4Life/PluckTheCardGame_Original/tree/archive/pre-prototype-cleanup-20261229). See [repository cleanup](certification/repository-cleanup.md) for the retired paths. Do not restore obsolete scripts into the published site unless deliberately recovering an earlier version.
