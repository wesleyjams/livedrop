#!/usr/bin/env bash
# make-kit.sh: put livedrop on a USB drive, with checksums, ready to hand on.
#
#   ./setup drive /Volumes/MYDRIVE
#
# Copies the whole project, including any content chosen with
# './setup content' and any offline bundle from './setup offline', into a
# folder called livedrop-kit on the drive. Format the drive as exFAT first:
# FAT32 can't hold files over 4 GB, and most large libraries are bigger.
set -euo pipefail
KIT="$(cd "$(dirname "$0")/.." && pwd)"
DRIVE="${1:?usage: make-kit.sh /path/to/drive}"
OUT="$DRIVE/livedrop-kit"

need=$(du -sk "$KIT" | cut -f1); free=$(df -k "$DRIVE" | awk 'NR==2 {print $4}')
[ "$free" -gt "$need" ] || { echo "Not enough space on $DRIVE: need $((need/1024)) MB, have $((free/1024)) MB."; exit 1; }

mkdir -p "$OUT"
rsync -rlt --delete --exclude '.git' --exclude '__pycache__' --exclude '.DS_Store' --exclude '._*' --exclude '*.part' \
  --exclude 'SHA256SUMS' --exclude 'SHA256SUMS.minisig' "$KIT/" "$OUT/"
cd "$OUT"

# Fingerprint every file so a receiver can confirm nothing changed in transit.
echo "Writing checksums (large libraries take a few minutes)..."
find . -type f ! -name SHA256SUMS ! -name 'SHA256SUMS.minisig' -print0 \
  | sort -z | xargs -0 shasum -a 256 > SHA256SUMS

# Sign if a minisign key exists (optional). Receivers verify with the public key.
if command -v minisign >/dev/null && [ -f "${MINISIGN_KEY:-$HOME/.minisign/minisign.key}" ]; then
  minisign -S -s "${MINISIGN_KEY:-$HOME/.minisign/minisign.key}" -m SHA256SUMS
fi
command -v dot_clean >/dev/null && dot_clean "$OUT" || true
echo "livedrop is on $OUT ($(wc -l < SHA256SUMS | tr -d ' ') files, $(du -sh . | cut -f1))."
echo "To check a copy later:  cd livedrop-kit && shasum -a 256 -c SHA256SUMS"
