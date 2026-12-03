# 6. Running a node

A running node needs very little: updates and new content arrive on a USB
stick, and every change shows in the public log on the board page.

## Health check

```
./setup check
```

A read-only report: the address, dnsmasq, the access point (in `ap` mode),
the four services, the web pages, the drives, the content and free space.
Each line says `ok`, `info` or `FAIL`, and every `FAIL` names the next
command to try. The services live in `/opt/livedrop` (the first Pi node,
`drop`, keeps them in `~/livedrop`).

## USB updates: no keys, no passwords

Physical access is the admin key: whoever can plug in a stick can update the
node, and the update is announced in the public log.

**Making a stick**, on any Mac or Linux computer, from a stick formatted as
**exFAT** and named `LDUPDATE`:

```
./setup update-stick /Volumes/LDUPDATE                  # services and docs
./setup update-stick /Volumes/LDUPDATE --with-content   # also content/zim and content/map
```

**Plugging it in:** the node reads the stick without writing to it, and
checks every file against its checksum; a single mismatch means nothing is
applied (large content takes a few minutes to check). Then it:

1. saves the running services as `/opt/livedrop.prev`,
2. copies the new files (the node's address settings in `.env` are kept),
3. copies any new collections and map into `/srv/library`,
4. logs an "updated" entry with the stick's version, and restarts.

Making and checking a stick is tested; the automatic start on plug-in has not
yet run on real hardware. By hand: `sudo livedrop-usb-update /dev/sda1`.

**Rollback:**

```
sudo cp -a /opt/livedrop.prev/. /opt/livedrop/
cd /opt/livedrop && sudo docker compose up -d
```

## Comms

The comms page (`/board.html`) is the node's meeting point. Everything on it
is written by visitors except the welcome text at the top, which comes from
`core/site/board.md` and changes as soon as that file is saved.

| Part | How it works |
| --- | --- |
| Posts | Up to 280 characters, of five kinds: note, need, offer, event, notice. Filter buttons show one kind at a time. The newest 200 are kept |
| Coming up | Events need a date (a time is optional). Those from today on are listed at the top, soonest first, five at most |
| Replies | One level under each post, up to 50 per post, each with its own flag |
| Check-ins | A first name and a short status ("safe at the library"). They disappear after 3 days. A new check-in never replaces an old one, because with no accounts anyone could otherwise overwrite someone else's status |
| Map pins | A post can be pinned to a spot from the map's **Pin a post** button. Pins are coloured by kind and link back to the post |
| Freshness | The page checks for news every 30 seconds. New posts get a "new" mark; while someone is typing a reply, a bar offers the update instead |

Times are counted by the node's own clock, which can drift when it has no
internet, so "5 min ago" stays right even if the clock doesn't. Event dates
are compared with each visitor's phone, which is usually right.

Check-ins and pins are public. Anyone can type any name, so a check-in is a
message, not proof; pins are meant for places, not people's homes. Three
flags hide a check-in completely, since it carries a name.

## Kiwix download

At the top of **media**, **kiwix download** offers every library collection as a download, so
visitors leave with copies they can read anywhere in the free
[Kiwix app](https://get.kiwix.org/en/solutions/applications/kiwix-reader/)
(Kiwix's own instructions: choose **Open file** and pick the saved file).
The page lists collections smallest first and tells iPhone users to save
from Safari, since the sign-in window can't download.

- **The cost:** collections are often several GB, and a download in progress
  slows the node for everyone else on it.
- **The app:** Android visitors can install Kiwix from the same page, if the
  node carries it (`./setup content app`). It sits in its own read-only
  folder, `/srv/library/apps`, apart from uploads, so nobody can swap in a
  fake installer, and the page shows its fingerprint. iPhone visitors need
  Kiwix from the App Store before they arrive.
- **Switching it off:** delete the `/collections` block in
  `core/Caddyfile` and the "kiwix download" row in `core/site/files.html`,
  then ship both on an update stick.

## Moderation

- Anyone can flag a post, a reply, a check-in or a file. Three flags fold a
  post or reply (still readable behind "show anyway"), hide a check-in, or
  withdraw a file to `/srv/drop/folded`, which is never served. Nothing is
  deleted automatically; check-ins simply expire.
- The board page shows the public log: folds, withdrawals, published uploads
  and USB updates.
- No restore button exists yet. A post or reply comes back by editing
  `/srv/drop/board/posts.json` (a check-in: `checkins.json`), a file by moving it back from
  `/srv/drop/folded`, then `sudo docker compose restart board`.

## Backups

Only two folders are made on the node: `/srv/drop/board` (posts with their
replies and pins, check-ins, the log, file flags)
and `/srv/drop/media` (shared files). Everything else can be copied again
from the kit or another node.

## Upgrading the software

Service versions are pinned in `core/docker-compose.yml`, so every node runs
the same thing. An upgrade is a changed version number there, tested on one
node, then shipped on an update stick.

A new version means new service images, which an offline node can't
download. The updater checks first and changes nothing if an image is
missing. Two ways through: the node goes online once while the stick is
applied, or the stick is made after `./setup offline`, which puts the images
on it (`images-arm64.tar`, `images-amd64.tar`).
