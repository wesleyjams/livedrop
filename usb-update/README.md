# usb-update

Keyless updates: plugging a stick labelled `LDUPDATE` into a node applies it
and announces it in the public log. `./setup install` sets this up; sticks
are made with `./setup update-stick`. See
[docs/6-running.md](../docs/6-running.md).

| File | Job |
| --- | --- |
| `make-update.sh` | Builds a stick: services, docs, optionally content, plus checksums |
| `99-livedrop-update.rules` | Notices the stick being plugged in |
| `livedrop-usb-update@.service` | Runs the updater for that stick |
| `livedrop-usb-update` | Checks, applies, logs and restarts |
