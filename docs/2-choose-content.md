# 2. Choosing content

A node serves two kinds of content: **library collections** (`.zim` files
from Kiwix) and **one map** (`area.pmtiles`, cut from OpenStreetMap). Both
are chosen with one command, on any Mac or Linux computer with internet:

```
./setup content
```

The menu offers a ready-made set, a search of the Kiwix library, and a map
for any area. Everything below can also be typed directly.

## Where files go

| Run on | Saves into | Then |
| --- | --- | --- |
| A Mac or Linux computer | the kit's `content/zim` and `content/map` | `./setup install` copies them onto a new node; `./setup drive` copies them onto a USB drive |
| A node (with internet) | the node's `/srv/library` | The library restarts and shows them straight away |

`--to FOLDER` saves anywhere else, such as a USB drive.

## Ready-made sets

```
./setup content sets             # what's in each
./setup content set starter      # or: reference, everything
```

| Set | About | Holds |
| --- | --- | --- |
| starter | 2 GB | Water, food, cooking, knots, first aid, repair, post-disaster guides, rebuilding technology, OpenWrt router docs |
| reference | 11 GB | starter, plus MedlinePlus, Ready.gov, WikiProjectMed and iFixit |
| everything | 28 GB | reference, plus preparedness guides and Wikipedia (first section of every article) |

The newest version of each collection is looked up at download time. The
list lives in `content/sets.txt`; adding a line there adds a collection to a
set.

## Searching the Kiwix library

```
./setup content search medicine
./setup content search wikipedia --lang spa     # 3-letter language codes
```

Results show each collection's title, size and file name. Typing their
numbers downloads them. Most collections come in up to three variants:

| Variant | Holds | Size |
| --- | --- | --- |
| maxi | Everything, with pictures | Largest |
| nopic | All the text, no pictures | Much smaller |
| mini | The first section of each article | Smallest |

Collections can also be added by name (newest version) or by a download link
copied from [library.kiwix.org](https://library.kiwix.org):

```
./setup content add wikipedia_en_all_nopic
./setup content add https://download.kiwix.org/zim/...zim
```

## The map

```
./setup content map "Boulder County, Colorado"
./setup content map --bbox -105.30,39.95,-105.18,40.07     # west,south,east,north
```

A place name is looked up with Nominatim, OpenStreetMap's search: one lookup
per search, as its [usage policy](https://operations.osmfoundation.org/policies/nominatim/)
requires. The area is then cut from the newest
[Protomaps daily build](https://docs.protomaps.com/basemaps/downloads) of
OpenStreetMap; only that area is downloaded. The size is shown before
anything downloads.

- **One map per node.** A new map replaces the old one. A county or small
  region usually covers what visitors need.
- **Detail:** `--maxzoom 15` (the default) shows every street. `--maxzoom 13`
  makes a much smaller file with less street detail.
- **Size guide:** a city is usually tens to a few hundred MB; the whole of
  Colorado came to 495 MB.
- The `pmtiles` tool is fetched automatically from
  [GitHub](https://github.com/protomaps/go-pmtiles/releases) the first time.
- The map page zooms to the map's area by itself. Map data © OpenStreetMap
  contributors; the credit stays visible on the map.

## The Kiwix app for Android

```
./setup content app
```

This fetches the official Kiwix for Android from
[Kiwix's GitHub releases](https://github.com/kiwix/kiwix-android/releases):
the standalone version, which opens collections saved anywhere on the
phone, in the build that runs on every phone type (about 95 MB). Its source
code comes too, since Kiwix is GPL-3.0 software, and the download is checked
against the fingerprint Kiwix publishes. Visitors find it on the
**kiwix download** page at the top of media. iPhone apps can only come from the App Store, so
iPhone visitors need Kiwix before they arrive.

## Getting content onto a node

| Situation | Way |
| --- | --- |
| A new node | Content in the kit's `content/` folder (collections, map, Android app) is copied during `./setup install` |
| A running node with internet | `./setup content` on the node itself |
| A running node with no internet and no SSH | `./setup update-stick /Volumes/LDUPDATE --with-content`, then plug the stick in ([Running a node](6-running.md)) |
| Copying from another node | `NODE=live@othernode.local ./content/fetch-from-node.sh` (that node needs SSH on) |

## Your own local content

[zimit](https://github.com/openzim/zimit) turns a website into a `.zim` file:
local emergency pages, transit schedules, a library's site. It runs on a
computer with internet and Docker:

```
docker run --rm -v "$PWD":/output ghcr.io/openzim/zimit zimit \
  --seeds https://www.example.org/ --name example-org
```

The resulting file goes in `content/zim/` (or `/srv/library/zim/` on a node).
Only public information that may be shared belongs on a node, with its date
noted, since archived pages go stale.

## Keeping content fresh

Re-running a set fetches newer versions where they exist. Newer files have a
newer date in their name and sit beside the old ones, so the library would
show both; `./setup content list` and `./setup content remove FILE` tidy up.

## Licenses

Each collection keeps its publisher's license (Wikipedia's text is CC BY-SA,
for example), shown on its page in the library. Map data is © OpenStreetMap
contributors under the ODbL.
