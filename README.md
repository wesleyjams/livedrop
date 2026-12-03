# livedrop

**An offline Wi-Fi library built from a spare computer.** Phones join an open
network and the welcome page opens by itself: a library of reference
collections, a notice board, shared files and a map of the local area. No
internet, no accounts, nothing tracked.

| On the welcome page | What it is |
| --- | --- |
| library | Offline collections from [Kiwix](https://kiwix.org): Wikipedia, medicine, repair, water, food |
| media | Shared files to open or save; anyone can upload, anyone can flag. At the top, **kiwix download** lets visitors save library collections to read anywhere in the free Kiwix app, which Android visitors can install right there |
| map | An offline street map of the area, with pins for needs, offers and events |
| comms | Notices, needs and offers, events (with a "coming up" list), replies, and "I'm OK" check-ins; anyone can post, anyone can flag |
| /docs | These instructions, so every node can teach the next one |

## Quick start

1. **Get livedrop.** This repository downloads as a ZIP (the green **Code**
   button) or with `git clone`. A `livedrop-kit` folder copied from someone's
   USB drive works the same way. → [Getting livedrop](docs/1-get-livedrop.md)
2. **Choose content**, on any Mac or Linux computer with internet:
   ```
   ./setup content
   ```
   A ready-made set (the starter set is about 2 GB), a search of the Kiwix
   library, and a map cut for any town or region. → [Choosing content](docs/2-choose-content.md)
3. **Pick the hardware and install Ubuntu Server 24.04 LTS** on it: a
   Raspberry Pi 4 or 5, or any 64-bit laptop or mini PC. → [Hardware](docs/3-hardware.md)
4. **Turn it into a node.** With the livedrop folder copied onto that machine:
   ```
   ./setup install
   ```
   → [Installing a node](docs/4-install.md)
5. **Set the router to plain Wi-Fi**: its DHCP server off, no password, the
   node plugged into a LAN port. A phone that joins sees the welcome page.
   → [Network and joining](docs/5-network.md)

If `./setup` says "permission denied", `bash setup` does the same thing.

## The setup command

| Command | Runs on | What it does |
| --- | --- | --- |
| `./setup` | anywhere | A menu of everything below |
| `./setup content` | any computer with internet | Choose library collections and a map |
| `./setup install` | the new node | Install and configure everything (`--dry-run` shows the changes first) |
| `./setup check` | a node | Health report: network, services, content, storage |
| `./setup drive PATH` | any computer | Copy livedrop and its content onto a USB drive, with checksums |
| `./setup update-stick PATH` | any computer | Make a USB stick that updates a node when plugged in |
| `./setup handsoff PATH` | any computer | Make an install stick: plug in, power on, walk away |
| `./setup offline` | Ubuntu | Download packages so installs need no internet |

## Status

| Part | Tested how |
| --- | --- |
| Raspberry Pi 5 + consumer router, captive portal | Running on a real node |
| Board, flags, files, uploads, map | Running on a real node, plus local tests |
| Installer on a fresh Pi or PC | Dry runs only |
| `./setup content` | Parsing tested against Kiwix's catalog format; not yet run against the live catalog |
| No-router mode, offline installs, hands-off installs, USB updates | Built, not yet run on hardware |

Reports from any untested path help most. See [CONTRIBUTING.md](CONTRIBUTING.md).

## What's in this folder

| Folder | Holds |
| --- | --- |
| `setup` | The one command |
| `core/` | The services: `docker-compose.yml`, `Caddyfile`, the board, the web pages |
| `net/` | Network setup: dnsmasq (addresses and the portal) and the no-router access point |
| `scripts/` | What `./setup` runs: installer, content picker, health check, drive makers |
| `content/` | Downloaded collections and map (`zim/`, `map/`) and the ready-made sets |
| `usb-update/` | Keyless updates by USB stick |
| `handsoff/` | Templates for unattended installs |
| `routers/` | Notes on routers that have been tried |
| `docs/` | The guides, also served on every node at `/docs` |

## License

livedrop is free software under the [GNU Affero General Public License v3.0](LICENSE):
anyone can use, change and share it, and anyone who runs a changed version
for others shares their changes too. Bundled parts keep their own licenses
(MapLibre in `core/site/map/vendor/`). Map data © OpenStreetMap contributors.
Each library collection carries its own license from its publisher.
