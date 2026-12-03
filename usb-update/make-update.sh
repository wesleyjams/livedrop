#!/usr/bin/env bash
# make-update.sh: turn a USB stick into a livedrop update stick.
#
#   ./setup update-stick /Volumes/LDUPDATE                 stack and docs
#   ./setup update-stick /Volumes/LDUPDATE --with-content  also content/ (collections, map, Android app)
#
# The stick must be named LDUPDATE. Format it as exFAT: FAT32 can't hold
# files over 4 GB, and most large libraries are bigger than that.
# Plugging it into a node applies it; every update shows in the public log.
set -euo pipefail
KIT="$(cd "$(dirname "$0")/.." && pwd)"
USB="${1:?usage: make-update.sh /path/to/LDUPDATE [--with-content]}"
OUT="$USB/livedrop-update"
mkdir -p "$OUT"
SKIP=(--exclude '.DS_Store' --exclude '._*' --exclude '*.part' --exclude '.gitkeep')

# The stack, plus the docs (they live at /docs on the node)
rsync -rt --delete "${SKIP[@]}" "$KIT/core/" "$OUT/core/"
rsync -rt --delete "${SKIP[@]}" "$KIT/docs/" "$OUT/core/docs/"

if [ "${2:-}" = --with-content ]; then
  mkdir -p "$OUT/content"
  rsync -rt --delete "${SKIP[@]}" "$KIT/content/zim/" "$OUT/content/zim/"
  rsync -rt --delete "${SKIP[@]}" "$KIT/content/map/" "$OUT/content/map/"
  rsync -rt --delete "${SKIP[@]}" "$KIT/content/apps/" "$OUT/content/apps/"
else
  rm -rf "$OUT/content"
fi

# Service images, if an offline bundle exists, so offline nodes can take
# new versions: images-arm64.tar (Pi), images-amd64.tar (PC)
rm -f "$OUT"/images-*.tar
for tarball in "$KIT"/offline/*/images.tar; do
  [ -f "$tarball" ] && cp "$tarball" "$OUT/images-$(basename "$(dirname "$tarball")").tar"
done

date -u +%Y%m%d-%H%M > "$OUT/VERSION"
cd "$OUT"
echo "Writing checksums (large libraries take a few minutes)..."
find core VERSION $([ -d content ] && echo content) $(ls images-*.tar 2>/dev/null) -type f -print0 | sort -z | xargs -0 shasum -a 256 > SHA256SUMS
command -v dot_clean >/dev/null && dot_clean "$OUT" || true   # macOS: remove ._ files
echo "Update stick ready: version $(cat VERSION), $(wc -l < SHA256SUMS | tr -d ' ') files$([ -d content ] && echo ', with content')."
