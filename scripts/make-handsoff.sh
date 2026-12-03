#!/usr/bin/env bash
# make-handsoff.sh: put this kit on a USB stick that sets up a node by itself.
#
#   ./scripts/make-handsoff.sh /Volumes/Ventoy      (x86: a Ventoy stick)
#   ./scripts/make-handsoff.sh /Volumes/LIVEDROP    (Pi: plain stick, label LIVEDROP)
#
# Before running: copy node.conf.example to node.conf and edit it, and for
# full offline installs run scripts/prepare-offline.sh first.
set -euo pipefail
KIT="$(cd "$(dirname "$0")/.." && pwd)"
USB="${1:?usage: make-handsoff.sh /path/to/usb}"
[ -f "$KIT/node.conf" ] || { echo "Create node.conf first (cp node.conf.example node.conf)."; exit 1; }
. "$KIT/node.conf"

# The login for the machine's own keyboard. Only a one-way hash is stored.
read -r -s -p "Password for user 'live' (console login): " PW; echo
HASH="$(openssl passwd -6 "$PW" 2>/dev/null || true)"
[ -n "$HASH" ] || HASH="$(python3 -c 'import crypt,sys;print(crypt.crypt(sys.argv[1],crypt.mksalt(crypt.METHOD_SHA512)))' "$PW" 2>/dev/null || true)"
case "$HASH" in '$6$'*) ;; *) echo "Couldn't make a SHA-512 hash here; run this on Linux (or the Pi)."; exit 1;; esac

echo "Copying kit to $USB/livedrop-kit ..."
rsync -a --exclude '.DS_Store' --exclude '._*' --exclude '*.pre-*' "$KIT/" "$USB/livedrop-kit/"

render() {   # fill the __VALUES__ in a template
  sed -e "s|__HOSTNAME__|${HOSTNAME:-livedrop}|" -e "s|__PASSWORD_HASH__|$HASH|" \
      -e "s|__SSH__|$([ "${SSH:-n}" = y ] && echo true || echo false)|" "$1"
}
render "$KIT/handsoff/x86/user-data" > "$USB/livedrop-kit/handsoff/x86/user-data"
render "$KIT/handsoff/pi/user-data"  > "$USB/pi-user-data"

# Ventoy: link the Ubuntu ISO on the stick to the autoinstall file
ISO="$(cd "$USB" && ls ubuntu-*-live-server-amd64.iso 2>/dev/null | head -1 || true)"
if [ -n "$ISO" ]; then
  mkdir -p "$USB/ventoy"
  cat > "$USB/ventoy/ventoy.json" <<JSON
{
  "auto_install": [
    { "image": "/$ISO", "template": "/livedrop-kit/handsoff/x86/user-data" }
  ]
}
JSON
  echo "x86 ready: boot this stick, choose $ISO, then the livedrop template."
else
  echo "x86: copy an Ubuntu Server 24.04 amd64 ISO onto this Ventoy stick and run again."
fi
echo "Pi: copy $USB/pi-user-data over 'user-data' on the Pi card's boot partition,"
echo "    and keep this stick (label LIVEDROP) plugged in at first boot."
command -v dot_clean >/dev/null && dot_clean "$USB" || true
