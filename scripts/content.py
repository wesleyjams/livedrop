#!/usr/bin/env python3
"""
livedrop content: choose the library collections and the map a node serves.

    ./setup content                          a menu
    ./setup content sets                     list the ready-made sets
    ./setup content set starter              add a ready-made set
    ./setup content search medicine          search the Kiwix library
    ./setup content add NAME [NAME ...]      add collections by name, newest version
    ./setup content map "Boulder, Colorado"  cut the map for a place
    ./setup content map --bbox W,S,E,N       ...or for a box: west,south,east,north
    ./setup content app                      add the Kiwix app for Android
    ./setup content list                     what's here, and how big
    ./setup content remove FILE              remove a collection

Options: --lang CODE (3 letters, default eng), --maxzoom N (map detail,
default 15), --to FOLDER (save somewhere else), --yes (don't ask).

Runs on any computer with internet: a Mac, Linux, or a node itself. On a
node it saves straight into /srv/library; anywhere else it saves into this
kit's content/ folder, which './setup install' and './setup drive' carry on.

Where things come from:
  library  the Kiwix catalog at library.kiwix.org (its OPDS API)
  map      Protomaps daily builds of OpenStreetMap, cut with the pmtiles tool
  app      Kiwix for Android, official release from GitHub (kiwix/kiwix-android)
  places   Nominatim, OpenStreetMap's place search. One lookup per search,
           as its usage policy asks:
           https://operations.osmfoundation.org/policies/nominatim/
Needs only Python 3 and curl.
"""
import argparse, datetime, hashlib, json, os, platform, re, shutil, subprocess, sys
import tarfile, tempfile, time, urllib.parse, urllib.request, zipfile
import xml.etree.ElementTree as ET
from pathlib import Path

UA = "livedrop-setup/1.0 (offline community library kit)"
CATALOG = "https://library.kiwix.org/catalog/v2/entries"
BROWSE = "https://library.kiwix.org/#lang={lang}&q={q}"
BUILDS = "https://build.protomaps.com"
NOMINATIM = "https://nominatim.openstreetmap.org/search"
PMTILES_LATEST = "https://api.github.com/repos/protomaps/go-pmtiles/releases/latest"
PMTILES_FALLBACK = "1.31.2"           # used if GitHub's API can't be reached
KIWIX_ANDROID = "https://api.github.com/repos/kiwix/kiwix-android/releases/latest"
KIWIX_APK = "app-universal-standalone.apk"   # every phone type; the full version,
                                             # which opens files saved anywhere
FLAVOURS = {"mini", "nopic", "maxi"}  # Kiwix variants: first section / no pictures / everything

KIT = Path(__file__).resolve().parent.parent
NODE_CONF = Path("/etc/default/livedrop")
ON_NODE = NODE_CONF.exists()
YES = False


# ---- small helpers -----------------------------------------------------------
def say(*a): print(*a, flush=True)

def human(n):
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if n < 1024 or unit == "TB":
            return f"{n:.1f} {unit}" if unit not in ("B", "KB") else f"{n:.0f} {unit}"
        n /= 1024

def ask(prompt, default=""):
    if YES: return default
    try:
        a = input(f"{prompt}{f' [{default}]' if default else ''} ").strip()
    except EOFError:
        a = ""
    return a or default

def confirm(prompt):
    return YES or ask(f"{prompt} (y/n)", "y").lower().startswith("y")

class NetError(Exception): pass

def fetch(url, params=None, timeout=60):
    """GET a URL and return its bytes. curl is used when present, because it
    uses the system's certificates (Python on macOS often lacks them)."""
    if params:
        url += "?" + urllib.parse.urlencode(params)
    if shutil.which("curl"):
        r = subprocess.run(["curl", "-fsSL", "--max-time", str(timeout), "-A", UA, url],
                           capture_output=True)
        if r.returncode:
            raise NetError(f"{url}\n  {r.stderr.decode().strip() or 'request failed'}")
        return r.stdout
    try:
        req = urllib.request.Request(url, headers={"User-Agent": UA})
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return resp.read()
    except Exception as e:
        raise NetError(f"{url}\n  {e}")

def exists(url):
    if shutil.which("curl"):
        return subprocess.run(["curl", "-fsIL", "--max-time", "20", "-A", UA, url],
                              capture_output=True).returncode == 0
    try:
        req = urllib.request.Request(url, method="HEAD", headers={"User-Agent": UA})
        urllib.request.urlopen(req, timeout=20)
        return True
    except Exception:
        return False

def download(url, dest_dir, size=0, name=None):
    """Download to dest_dir, resuming a partial download. Returns the path."""
    dest = dest_dir / (name or url.rsplit("/", 1)[-1])
    if dest.exists() and (not size or dest.stat().st_size == size):
        say(f"  already here: {dest.name}")
        return dest
    free = shutil.disk_usage(dest_dir).free
    if size and size > free - 512 * 1024 ** 2:
        raise SystemExit(f"Not enough space for {dest.name}: needs {human(size)}, {human(free)} free.")
    part = dest.with_name(dest.name + ".part")
    say(f"  downloading {dest.name} ({human(size) if size else 'size unknown'})")
    if shutil.which("curl"):
        r = subprocess.run(["curl", "-fL", "-#", "-C", "-", "--retry", "3", "-A", UA, "-o", str(part), url])
        if r.returncode not in (0, 33):        # 33 = server can't resume; handled below
            raise SystemExit(f"Download failed: {url} (run the same command again to resume)")
        if r.returncode == 33:
            part.unlink(missing_ok=True)
            subprocess.run(["curl", "-fL", "-#", "--retry", "3", "-A", UA, "-o", str(part), url], check=True)
    else:
        req = urllib.request.Request(url, headers={"User-Agent": UA})
        with urllib.request.urlopen(req) as resp, open(part, "wb") as out:
            shutil.copyfileobj(resp, out, 1024 * 1024)
    if size and part.stat().st_size != size:
        say(f"  note: got {human(part.stat().st_size)}, the catalog said {human(size)}")
    part.rename(dest)
    return dest


# ---- where content goes ----------------------------------------------------------
def folders(to=None):
    if to:
        base = Path(to).expanduser()
    elif ON_NODE:
        base = Path("/srv/library")
    else:
        base = KIT / "content"
    zim, mp, apps = base / "zim", base / "map", base / "apps"
    for d in (zim, mp, apps):
        d.mkdir(parents=True, exist_ok=True)
        if not os.access(d, os.W_OK):
            raise SystemExit(f"Can't write to {d}. On a node, run: ./setup content (it asks for your password).")
    return zim, mp, apps

def restart_library():
    """On a node, Kiwix reads its folder at start, so new files need a restart."""
    if not ON_NODE:
        return
    conf = dict(line.strip().split("=", 1) for line in NODE_CONF.read_text().splitlines() if "=" in line)
    dest = conf.get("LIVEDROP_DIR", "/opt/livedrop")
    say("  restarting the library so it sees the new files...")
    subprocess.run(["docker", "compose", "-f", f"{dest}/docker-compose.yml", "restart", "kiwix"])


# ---- the Kiwix catalog -----------------------------------------------------------
def tag(el):
    return el.tag.rsplit("}", 1)[-1]          # drop the XML namespace

def catalog(**params):
    """Query the Kiwix OPDS catalog. Each entry is an Atom <entry> with
    <title>, <summary>, <language>, <name>, <flavour>, <category> and an
    acquisition <link href=... length=bytes> (format: libkiwix's
    static/templates/catalog/v2/entry.xml)."""
    params.setdefault("count", 25)
    root = ET.fromstring(fetch(CATALOG, params))
    books = []
    for entry in root:
        if tag(entry) != "entry":
            continue
        b = {tag(c): (c.text or "").strip() for c in entry if tag(c) not in ("link", "author", "publisher")}
        for link in entry:
            if tag(link) == "link" and "acquisition" in link.get("rel", ""):
                href = link.get("href", "")
                b["url"] = href[:-6] if href.endswith(".meta4") else href   # direct file, not the mirror list
                b["size"] = int(link.get("length") or 0)
        if b.get("url"):
            b["file"] = b["url"].rsplit("/", 1)[-1]
            books.append(b)
    return books

def show(books):
    for i, b in enumerate(books, 1):
        flav = f" ({b['flavour']})" if b.get("flavour") else ""
        say(f"  {i:2}. {b.get('title', '?')}{flav}  {human(b['size'])}")
        say(f"      {b['file']}")
        if b.get("summary"):
            say(f"      {b['summary'][:90]}")

def resolve(name):
    """Find the newest file for a collection name like 'wikipedia_en_all_mini'.
    Kiwix's own 'name' leaves out the variant (mini/nopic/maxi), so try both."""
    tries = [name]
    head, _, tail = name.rpartition("_")
    if head and tail in FLAVOURS:
        tries.append(head)
    for n in tries:
        hits = [b for b in catalog(name=n, count=50) if b["file"].startswith(name + "_")]
        if hits:
            return max(hits, key=lambda b: b["file"])      # file names end in YYYY-MM
    hits = [b for b in catalog(q=name.split("_")[0], count=50) if b["file"].startswith(name + "_")]
    return max(hits, key=lambda b: b["file"]) if hits else None

def get_books(books, zim_dir):
    total = sum(b["size"] for b in books)
    free = shutil.disk_usage(zim_dir).free
    say(f"\n{len(books)} collection(s), {human(total)} in all. Free space: {human(free)}.")
    if total > free:
        raise SystemExit("Not enough space. Choose fewer collections, or a bigger drive.")
    if not confirm("Download now?"):
        return
    for b in books:
        download(b["url"], zim_dir, b["size"])
    restart_library()
    say("Done.")


# ---- ready-made sets ----------------------------------------------------------------
def load_sets():
    """content/sets.txt: 'set  name  description' per line. Each set includes
    the ones listed above it."""
    order, sets = [], {}
    for line in (KIT / "content" / "sets.txt").read_text().splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        s, name, *desc = line.split(None, 2)
        if s not in sets:
            order.append(s); sets[s] = []
        sets[s].append((name, desc[0] if desc else ""))
    return order, sets

def cmd_sets():
    order, sets = load_sets()
    for i, s in enumerate(order):
        names = [n for prev in order[: i + 1] for n in sets[prev]]
        say(f"\n{s}: {len(names)} collections" + (f" (everything in {order[i-1]}, plus:)" if i else ""))
        for name, desc in sets[s]:
            say(f"  - {desc or name}")

def cmd_set(which, zim_dir):
    order, sets = load_sets()
    if which not in sets:
        raise SystemExit(f"No set called '{which}'. Sets: {', '.join(order)}")
    names = [n for s in order[: order.index(which) + 1] for n, _ in sets[s]]
    say(f"Looking up the newest version of {len(names)} collections...")
    books, missing = [], []
    for n in names:
        b = resolve(n)
        (books.append(b) if b else missing.append(n))
        say(f"  {'ok ' if b else '?? '} {b['file'] if b else n}")
    if missing:
        say(f"\nNot in the catalog any more (renamed or retired): {', '.join(missing)}. "
            "'search' finds what replaced them.")
    get_books(books, zim_dir)


# ---- search and add -----------------------------------------------------------------
def cmd_search(query, lang, zim_dir):
    books = catalog(q=query, lang=lang)
    if not books:
        say(f"Nothing found for '{query}' in language '{lang}'. Try another word, or browse:")
        say("  " + BROWSE.format(lang=lang, q=urllib.parse.quote(query)))
        return
    show(books)
    pick = ask("\nAdd which? Numbers separated by spaces (Enter for none):")
    chosen = [books[int(n) - 1] for n in pick.split() if n.isdigit() and 0 < int(n) <= len(books)]
    if chosen:
        get_books(chosen, zim_dir)

def cmd_add(names, zim_dir):
    books = []
    for n in names:
        if n.startswith("http"):          # a download link pasted from library.kiwix.org
            books.append({"url": n[:-6] if n.endswith(".meta4") else n, "size": 0, "file": n.rsplit("/", 1)[-1]})
            continue
        b = resolve(n)
        if not b:
            raise SystemExit(f"'{n}' isn't in the catalog. Try: ./setup content search {n.split('_')[0]}")
        books.append(b)
    get_books(books, zim_dir)


# ---- the map ------------------------------------------------------------------------
def geocode(place):
    """One Nominatim lookup (its usage policy allows at most one per second)."""
    time.sleep(1)
    hits = json.loads(fetch(NOMINATIM, {"q": place, "format": "jsonv2", "limit": 5}))
    out = []
    for h in hits:
        s, n, w, e = map(float, h["boundingbox"])      # Nominatim order: south, north, west, east
        out.append((h["display_name"], (w, s, e, n)))
    return out

def latest_build():
    today = datetime.date.today()
    for back in range(10):
        url = f"{BUILDS}/{today - datetime.timedelta(days=back):%Y%m%d}.pmtiles"
        if exists(url):
            return url
    raise SystemExit(f"Couldn't find a recent map build at {BUILDS}. See https://maps.protomaps.com/builds")

def pmtiles_tool():
    """The pmtiles command: already installed, already fetched, or fetched now."""
    found = shutil.which("pmtiles")
    if found:
        return found
    system = {"Darwin": "Darwin", "Linux": "Linux", "Windows": "Windows"}.get(platform.system())
    m = platform.machine().lower()
    arch = "arm64" if m in ("arm64", "aarch64") else "x86_64" if m in ("x86_64", "amd64") else None
    if not system or not arch:
        raise SystemExit(f"No pmtiles download for {platform.system()} {m}. Get it from "
                         "https://github.com/protomaps/go-pmtiles/releases and put it on your PATH.")
    tools = KIT / "content" / ".tools"
    try:
        tools.mkdir(parents=True, exist_ok=True)
    except OSError:
        tools = Path(tempfile.gettempdir()) / "livedrop-tools"; tools.mkdir(exist_ok=True)
    exe = tools / ("pmtiles.exe" if system == "Windows" else "pmtiles")
    if exe.exists():
        return str(exe)
    suffix = f"_{system}_{arch}" + (".tar.gz" if system == "Linux" else ".zip")
    try:
        assets = json.loads(fetch(PMTILES_LATEST))["assets"]
        url = next(a["browser_download_url"] for a in assets if a["name"].endswith(suffix))
    except (NetError, StopIteration, KeyError, ValueError):
        v = PMTILES_FALLBACK
        sep = "_" if system != "Darwin" else "-"
        url = f"https://github.com/protomaps/go-pmtiles/releases/download/v{v}/go-pmtiles{sep}{v}{suffix}"
    say(f"Getting the pmtiles tool ({url.rsplit('/', 1)[-1]})...")
    archive = tools / url.rsplit("/", 1)[-1]
    archive.write_bytes(fetch(url, timeout=300))
    if archive.name.endswith(".tar.gz"):
        with tarfile.open(archive) as t:
            member = next(x for x in t.getmembers() if x.name.split("/")[-1] == "pmtiles")
            exe.write_bytes(t.extractfile(member).read())
    else:
        with zipfile.ZipFile(archive) as z:
            member = next(n for n in z.namelist() if n.split("/")[-1] in ("pmtiles", "pmtiles.exe"))
            exe.write_bytes(z.read(member))
    exe.chmod(0o755)
    archive.unlink()
    return str(exe)

def parse_bbox(text):
    try:
        w, s, e, n = (float(x) for x in text.replace(" ", "").split(","))
    except ValueError:
        raise SystemExit("A box is four numbers: west,south,east,north (for example -105.30,39.95,-105.18,40.07)")
    if not (-180 <= w < e <= 180 and -90 <= s < n <= 90):
        raise SystemExit("That box doesn't look right: west must be less than east, south less than north.")
    return w, s, e, n

def cmd_map(place, bbox, maxzoom, map_dir):
    if bbox:
        box, label = parse_bbox(bbox), bbox
    else:
        place = place or ask("Which area? A city, county or region (for example 'Boulder County, Colorado'):")
        if not place:
            return
        hits = geocode(place)
        if not hits:
            raise SystemExit(f"No place called '{place}' found. Try a bigger area, or use --bbox.")
        for i, (name, b) in enumerate(hits, 1):
            say(f"  {i}. {name}")
        say("  (place search © OpenStreetMap contributors, via Nominatim)")
        n = ask("Which one?", "1")
        label, box = hits[int(n) - 1] if n.isdigit() and 0 < int(n) <= len(hits) else hits[0]
    w, s, e, n = box
    tool = pmtiles_tool()
    build = latest_build()
    out = map_dir / "area.pmtiles"
    tmp = map_dir / "area.new.pmtiles"           # renamed only when complete
    args = [tool, "extract", build, str(tmp), f"--bbox={w},{s},{e},{n}", f"--maxzoom={maxzoom}"]
    say(f"\nMap of {label}\n  box {w:.4f},{s:.4f},{e:.4f},{n:.4f}, detail level {maxzoom}, from {build.rsplit('/', 1)[-1]}")
    dry = subprocess.run(args + ["--dry-run"], capture_output=True, text=True)
    size = re.search(r"archive size of ([\d.]+ ?\w+)", dry.stdout + dry.stderr)
    say(f"  about {size.group(1)}" if size else "  (size unknown until it's done)")
    if not confirm("Make this map? It replaces any map already here."):
        return
    subprocess.run(args, check=True)
    tmp.replace(out)
    say(f"Map saved: {out} ({human(out.stat().st_size)}). Map data © OpenStreetMap contributors.")
    say("A smaller file: run again with --maxzoom 13 (less street detail).")


# ---- the Kiwix app for Android ------------------------------------------------------------
def cmd_app(apps_dir):
    """Fetch the official Kiwix Android app, its source code (it's GPL-3.0
    software, so the source travels with it) and a checksum visitors can see.
    Kept in its own read-only folder, apart from uploads, so nobody can swap
    in a fake installer."""
    rel = json.loads(fetch(KIWIX_ANDROID))
    ver = rel["tag_name"]
    asset = next((a for a in rel.get("assets", []) if a["name"] == KIWIX_APK), None)
    if not asset:
        raise SystemExit(f"Kiwix {ver} has no {KIWIX_APK}. See https://github.com/kiwix/kiwix-android/releases")
    apk = f"kiwix-android-{ver}.apk"
    say(f"Kiwix for Android {ver}: {human(asset['size'])}, plus its source code (about 15 MB).")
    if not confirm("Add it, for visitors who don't have Kiwix yet?"):
        return
    for old in apps_dir.glob("kiwix-android-*"):          # only ever our own older copies
        if not old.name.startswith(f"kiwix-android-{ver}"):
            old.unlink(); say(f"  removed older {old.name}")
    path = download(asset["browser_download_url"], apps_dir, asset["size"], name=apk)
    download(rel["tarball_url"], apps_dir, 0, name=f"kiwix-android-{ver}-source.tar.gz")
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    published = (asset.get("digest") or "").removeprefix("sha256:")   # GitHub's own fingerprint
    if published and published != digest:
        path.unlink()
        raise SystemExit("The download doesn't match the fingerprint Kiwix published; removed it. Try again.")
    (apps_dir / f"{apk}.sha256").write_text(f"{digest}  {apk}\n")
    say(f"Done. Fingerprint (SHA-256): {digest}")


# ---- list and remove ------------------------------------------------------------------
def cmd_list(zim_dir, map_dir):
    files = sorted(zim_dir.glob("*.zim"))
    say(f"Library ({zim_dir}):")
    for f in files:
        say(f"  {human(f.stat().st_size):>9}  {f.name}")
    if not files:
        say("  empty")
    m = map_dir / "area.pmtiles"
    say(f"Map: {human(m.stat().st_size) + '  ' + str(m) if m.exists() else 'none yet'}")
    apks = sorted((map_dir.parent / "apps").glob("*.apk"))
    say(f"Kiwix app for Android: {', '.join(a.name for a in apks) if apks else 'none yet (./setup content app)'}")
    used = sum(f.stat().st_size for f in files) + (m.stat().st_size if m.exists() else 0)
    say(f"In all: {human(used)}. Free: {human(shutil.disk_usage(zim_dir).free)}.")

def cmd_remove(names, zim_dir):
    for n in names:
        f = zim_dir / Path(n).name                 # only ever inside the library folder
        if f.suffix != ".zim" or not f.exists():
            say(f"  no such collection: {n} (see ./setup content list)")
            continue
        if confirm(f"Remove {f.name} ({human(f.stat().st_size)})?"):
            f.unlink(); say(f"  removed {f.name}")
    restart_library()


# ---- menu ------------------------------------------------------------------------------
def menu(lang, maxzoom, zim_dir, map_dir, apps_dir):
    where = "this node's library" if ON_NODE and zim_dir == Path("/srv/library/zim") else "the kit's content folder"
    while True:
        n = len(list(zim_dir.glob("*.zim")))
        say(f"\nlivedrop content: saving to {where} ({zim_dir.parent})")
        say(f"Here now: {n} collection(s), map: {'yes' if (map_dir / 'area.pmtiles').exists() else 'no'}. "
            f"Free: {human(shutil.disk_usage(zim_dir).free)}\n")
        say("  1) Add a ready-made set")
        say("  2) Search the Kiwix library")
        say("  3) Make the map for an area")
        say("  4) List what's here")
        say("  5) Remove a collection")
        say("  6) Add the Kiwix app for Android (for visitors who don't have it)")
        say("  q) Done")
        c = ask("\nChoose:", "q").lower()
        if c == "1":
            cmd_sets()
            order, _ = load_sets()
            s = ask(f"\nWhich set? ({', '.join(order)})", order[0])
            cmd_set(s, zim_dir)
        elif c == "2":
            q = ask("Search for (for example: medicine, water, repair, wikipedia):")
            if q:
                cmd_search(q, ask("Language, as a 3-letter code (eng, spa, fra, ara...):", lang), zim_dir)
        elif c == "3":
            cmd_map(None, None, maxzoom, map_dir)
        elif c == "4":
            cmd_list(zim_dir, map_dir)
        elif c == "5":
            cmd_list(zim_dir, map_dir)
            cmd_remove(ask("File name to remove:").split(), zim_dir)
        elif c == "6":
            cmd_app(apps_dir)
        else:
            return


def main():
    global YES
    p = argparse.ArgumentParser(prog="./setup content", description=__doc__.split("\n\n")[0].strip(),
                                formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("command", nargs="?", default="menu",
                   choices=["menu", "sets", "set", "search", "add", "map", "app", "list", "remove"])
    p.add_argument("words", nargs="*")
    p.add_argument("--lang", default="eng")
    p.add_argument("--bbox")
    p.add_argument("--maxzoom", type=int, default=15)
    p.add_argument("--to")
    p.add_argument("--yes", action="store_true")
    a = p.parse_args()
    YES = a.yes
    zim_dir, map_dir, apps_dir = folders(a.to)
    words = " ".join(a.words)
    try:
        if a.command == "menu":     menu(a.lang, a.maxzoom, zim_dir, map_dir, apps_dir)
        elif a.command == "sets":   cmd_sets()
        elif a.command == "set":    cmd_set(words or "starter", zim_dir)
        elif a.command == "search": cmd_search(words or ask("Search for:"), a.lang, zim_dir)
        elif a.command == "add":    cmd_add(a.words, zim_dir)
        elif a.command == "map":    cmd_map(words or None, a.bbox, a.maxzoom, map_dir)
        elif a.command == "app":    cmd_app(apps_dir)
        elif a.command == "list":   cmd_list(zim_dir, map_dir)
        elif a.command == "remove": cmd_remove(a.words, zim_dir)
    except NetError as e:
        raise SystemExit(f"Couldn't reach:\n  {e}\nCheck the internet connection and try again.")
    except KeyboardInterrupt:
        raise SystemExit("\nStopped. Run the same command again to resume a download.")

if __name__ == "__main__":
    main()
