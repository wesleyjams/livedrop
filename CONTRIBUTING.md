# Contributing

The most useful contribution right now is a report from a path that hasn't
been tested yet: a new kind of machine, a router, no-router mode, an offline
or hands-off install, a USB update stick, or `./setup content` against the
live Kiwix catalog.

## A useful report

- The machine (model, memory) and, for no-router mode, its Wi-Fi chip
- The router, if any
- The path and answers used (`node.conf`, if written)
- What worked, what didn't, and the exact error text
- The phones tried (iPhone, Android, laptop)
- Output of `./setup check`; for hands-off installs, `/var/log/livedrop-install.log`

Router results go in [routers/README.md](routers/README.md) as well.

## Changing things

- **Keep it small.** Each part does one job; plain files over databases;
  no new service without a strong reason. Comments explain *why*.
- **Shell scripts** run with `set -euo pipefail`, support `DRY_RUN=1` where
  they change a system, and pass `bash -n`.
- **The content picker** (`scripts/content.py`) uses only Python's standard
  library and curl.
- **Versions** are pinned in `core/docker-compose.yml`; an upgrade is tested
  on one node first.
- **Docs** change in the same commit as the behavior they describe, and say
  plainly what is untested.
- Decisions that change how nodes behave for visitors go in
  [docs/DECISIONS.md](docs/DECISIONS.md).

## Known gaps

- [ ] An offline node can only take new service versions from a stick made
      after `./setup offline`
- [ ] No restore tool for folded posts or withdrawn files
- [ ] iPhone's sign-in window may need an "Open in Safari" link for uploads

By contributing, contributors agree that their work is released under the
project's [AGPL-3.0 license](LICENSE).
