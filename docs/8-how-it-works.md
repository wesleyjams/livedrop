# 8. How it works

livedrop is a handful of well-known open-source programs, each filling one
role, connected by plain folders. Any program that fills a role the same way
can replace the one used here.

```
phone ── Wi-Fi (router with DHCP off, or the node's own card)
            │
            ▼
 ┌──────────────────────────── the node ─────────────────────────────┐
 │ dnsmasq: addresses, and every name points at the node             │
 │                                                                    │
 │ Caddy, port 80: the only open door ──┬── /library   → Kiwix        │
 │   pages, /media, /maptiles, /docs    ├── /board/api → board        │
 │                                      └── /share     → copyparty    │
 │                                                                    │
 │ /srv/library  zim/, map/        /srv/drop  media/ uploads/          │
 │                                            board/ folded/          │
 └────────────────────────────────────────────────────────────────────┘
        ▲
 USB stick labelled LDUPDATE: updates, logged publicly
```

## The roles

| Role | Job | Program here | Files and ports | Could also be |
| --- | --- | --- | --- | --- |
| Wi-Fi | Broadcast an open network | A router with DHCP off, or hostapd on the node | `net/ap/` | Any access point |
| Addresses and names | Give phones addresses; point every name at the node | dnsmasq | UDP 67 and 53; `net/dnsmasq-livedrop.conf` | The router's DHCP (no welcome page); openNDS on OpenWrt |
| Front door | Pages, files (open or save), Kiwix downloads, map, docs; send unknown names to the welcome page; pass the rest on | Caddy | TCP 80; `core/Caddyfile` | nginx, or any server with a reverse proxy and range requests |
| Library | Serve `.zim` collections at `/library` | kiwix-serve | `/srv/library/zim`; port 8080 inside | kiwix-serve without Docker |
| Map | Draw the map at `/map/` | MapLibre and one PMTiles file | `/srv/library/map/area.pmtiles` | Any static server with range requests |
| Board and files | Posts of five kinds, events, replies, check-ins, map pins, flags, the log, the file list, publishing uploads | `core/board/server.js` (Node, no dependencies) | `/srv/drop/board/` (`posts.json`, `checkins.json`, `log.json`, `fileflags.json`); port 3000 inside | Anything that keeps the same JSON files |
| Uploads | A write-only inbox at `/share` | copyparty | `/srv/drop/uploads`; port 3923 inside | Any upload tool writing finished files there |
| Admin | Updates | udev rule and systemd service | A stick labelled `LDUPDATE` | SSH, if switched on |

All data lives in plain files (`.zim`, `.pmtiles`, JSON and ordinary files),
never in a database, so nothing is locked into one program.

## Building one by hand

Any system that provides these matches a kit-built node:

1. The folders above, with `/srv/drop` writable by the board and upload services.
2. A web server on port 80 with these routes: `/library` → kiwix-serve;
   `/board/api` → the board; `/share` → the upload tool; `/media/` →
   `/srv/drop/media` as a folder listing; `/maptiles/` → `/srv/library/map`
   with range requests; `/collections/` → `/srv/library/zim` as downloads;
   `/apps/` → `/srv/library/apps` (the Kiwix Android app);
   `/docs/` → this folder; everything else → `core/site`.
3. DHCP and wildcard DNS on the visitors' network only, plus a redirect of
   unknown names to the welcome page.
4. Node.js for `core/board/server.js`; `DROP_DIR` and `BOARD_DATA` point it at
   other folders.

The parts travel well: [kiwix-serve runs on Linux, FreeBSD, macOS and
Windows](https://get.kiwix.org/en/faq/), [copyparty needs only
Python](https://github.com/9001/copyparty), and [PMTiles works from any web
server that supports range requests](https://docs.protomaps.com/pmtiles/).
The smallest possible node is kiwix-serve alone on a laptop, reached by
address: no welcome page, board or uploads, but a working library.

## Open by design

livedrop trades control for openness on purpose: anyone nearby can post,
upload, flag and update, and the public log is the safeguard.

| Choice | Why | Risk accepted | What limits it |
| --- | --- | --- | --- |
| Open Wi-Fi, plain HTTP | Anyone joins in one tap | Nearby traffic can be read | There are no logins or personal data to read |
| No accounts | Nothing personal is stored | Flags can't fully tell people apart | Three flags are needed to act |
| Uploads publish themselves | The share stays live, with no gatekeeper | Anything can appear until three flags withdraw it | 5 GB per file; uploads stop under 2 GB free; withdrawn files are never served; names reaching outside media are refused |
| Check-ins with names | People can say they're safe | Anyone can type any name; a check-in is a message, not proof | Each check-in stands alone, so none can be overwritten; they expire after 3 days; three flags hide one completely |
| Map pins | Needs, offers and events show where they are | A pin is a public location | The pin form says "places, not people's homes"; pins fold with their post |
| Collections offered as downloads | Visitors leave with the library, and it spreads | A multi-GB download slows the node for everyone else | Smallest listed first; the page warns about size; easy to switch off |
| The Kiwix Android app offered | Visitors without Kiwix can still take the library home | An app installer from an open network asks for trust | Official build only, checked against Kiwix's published fingerprint; a read-only folder uploads can't reach; the fingerprint is shown on the page |
| Updates by USB stick, no keys | No passwords to lose or leak | Anyone who can plug in can change the node | Checksums catch broken sticks; every update is logged publicly; placement in watched spots |
| SSH optional, off in `node.conf.example` | No remote door | Fixes need the keyboard or a stick | n/a |

**Built-in limits:** only Caddy is reachable from the network; the board and
upload services run as an ordinary user, not root; code and settings are
read-only inside the containers; nothing is deleted automatically; with
separate drives, the drop drive can't run programs (`noexec`).

**For anyone hosting a node:** the host is the person physically responsible
for what it serves, and uploads are the largest exposure. A posted notice on
how to report content, and a watched location, reduce that. This isn't legal
advice; local rules differ.

Decisions and open questions are recorded in [DECISIONS.md](DECISIONS.md).
