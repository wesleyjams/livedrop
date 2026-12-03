#!/usr/bin/env bash
# =====================================================================
# install.sh: turn an Ubuntu Server 24.04 machine into a livedrop node.
# Raspberry Pi (ARM) or old laptop / mini PC (x86), with or without a router.
# Usually started through the setup command:
#
#   ./setup install                     asks what node.conf doesn't answer
#   ./setup install --dry-run           shows every change, makes none
#   ASSUME_DEFAULTS=1                   no questions (hands-off installs)
#
# Answers can be written ahead in node.conf (see node.conf.example).
# If offline/<arch>/ holds packages and images, no internet is needed.
# =====================================================================
set -euo pipefail
KIT="$(cd "$(dirname "$0")/.." && pwd)"
[ -f "$KIT/node.conf" ] && . "$KIT/node.conf"

NODE_IP="${NODE_IP:-192.168.2.250}"
POOL="${POOL:-192.168.2.10,192.168.2.200}"
DEST="${LIVEDROP_DIR:-/opt/livedrop}"
OWNER="${OWNER:-1000:1000}"
SSID="${SSID:-livedrop}"; COUNTRY="${COUNTRY:-US}"; CHANNEL="${CHANNEL:-6}"
[ "${MODE:-}" = auto ] && MODE=""
ARCH="$(dpkg --print-architecture 2>/dev/null || uname -m)"
OFFLINE="$KIT/offline/$ARCH"
PKGS="docker.io docker-compose-v2 dnsmasq rsync ufw hostapd iw"

# ---- Helpers -----------------------------------------------------------
run()   { if [ -n "${DRY_RUN:-}" ]; then echo "  + $*"; else "$@"; fi; }
write() { if [ -n "${DRY_RUN:-}" ]; then echo "  + write $1:"; sed 's/^/      /'; else cat > "$1"; fi; }
ask()   { if [ -n "${ASSUME_DEFAULTS:-}" ]; then echo "$2"; return; fi
          local a; read -r -p "$1 [$2] " a </dev/tty; echo "${a:-$2}"; }
pick()  { [ -n "$1" ] && echo "$1" || ask "$2" "$3"; }   # node.conf value, else ask
step()  { echo; echo "== $*"; }

# ---- 0. This machine -----------------------------------------------------
step "Checking this machine"
[ -n "${DRY_RUN:-}" ] || [ "$(id -u)" = 0 ] || { echo "Run with sudo."; exit 1; }
. /etc/os-release 2>/dev/null || true
echo "  System: ${PRETTY_NAME:-unknown}   Architecture: $ARCH"
[ "${ID:-}" = ubuntu ] || echo "  Warning: not Ubuntu; continuing, untested."

# ---- 1. Network mode -------------------------------------------------------
# wired: a router in plain-Wi-Fi mode makes the network; this machine plugs in.
# ap:    this machine's own Wi-Fi card is the network. No router at all.
step "Network mode"
WIRED=$(ls /sys/class/net | grep -E '^(eth|en)' || true)   # wired names: eth0, enp3s0, eno1
WIFI=$(ls /sys/class/net | grep -E '^wl' || true)          # Wi-Fi names: wlan0, wlp2s0
echo "  Wired ports: ${WIRED:-none}   Wi-Fi cards: ${WIFI:-none}"
MODE=$(pick "${MODE:-}" "Mode: 'wired' (router) or 'ap' (this machine's Wi-Fi)?" "$([ -n "$WIRED" ] && echo wired || echo ap)")
if [ "$MODE" = ap ]; then
  IFACE="${IFACE:-$(ask "Wi-Fi card to broadcast from?" "$(echo "$WIFI" | head -1)")}"
else
  IFACE="${IFACE:-$(ask "Wired port connected to the router?" "$(echo "$WIRED" | head -1)")}"
fi
[ -n "$IFACE" ] || { echo "  No usable network port found."; exit 1; }
echo "  Mode: $MODE on $IFACE"

# ---- 2. Remote login -------------------------------------------------------
SSH=$(pick "${SSH:-}" "Allow SSH remote login? Keyless nodes use USB updates instead. (y/n)" "y")
if [ "$SSH" != y ] && [ -n "${SSH_CONNECTION:-}" ] && [ -z "${DRY_RUN:-}" ]; then
  echo "  You're connected over SSH; turning it off would lock this session out."
  echo "  Run at the machine's own keyboard, or answer y."; exit 1
fi

# ---- 3. Storage --------------------------------------------------------------
# Separate drives (typical on a Pi) or folders on the one disk (typical on a
# laptop). Both end up with the same folders, so the rest is identical.
step "Storage"
DRIVES=$(pick "${DRIVES:-}" "Content on separate drives labelled 'library' and 'drop'? (y/n)" "n")
run mkdir -p /srv/library /srv/drop
if [ "$DRIVES" = y ]; then
  grep -q 'LABEL=library' /etc/fstab 2>/dev/null || echo 'LABEL=library /srv/library auto defaults,nofail 0 2' | run tee -a /etc/fstab
  grep -q 'LABEL=drop'    /etc/fstab 2>/dev/null || echo 'LABEL=drop    /srv/drop    auto defaults,nofail,noexec 0 2' | run tee -a /etc/fstab
  run mount -a
fi
run mkdir -p /srv/library/zim /srv/library/map /srv/library/apps /srv/drop/media/uploads /srv/drop/uploads /srv/drop/board /srv/drop/folded
run chown -R "$OWNER" /srv/drop

# ---- 4. Software ----------------------------------------------------------------
if ls "$OFFLINE"/debs/*.deb >/dev/null 2>&1; then
  step "Software, offline ($OFFLINE)"
  run apt-get install -y --no-download "$OFFLINE"/debs/*.deb
else
  step "Software (needs internet once; or run scripts/prepare-offline.sh)"
  run apt-get update
  run apt-get install -y $PKGS
fi
run systemctl stop dnsmasq || true            # off until this script decides
run systemctl disable dnsmasq || true
if [ -f "$OFFLINE/images.tar" ]; then run docker load -i "$OFFLINE/images.tar"; fi

# ---- 5. Network ------------------------------------------------------------------
sed -e "s/^interface=eth0/interface=$IFACE/" -e "s/192\.168\.2\.250/$NODE_IP/g" \
    -e "s/^dhcp-range=.*/dhcp-range=$POOL,255.255.255.0,2h/" \
    "$KIT/net/dnsmasq-livedrop.conf" | write /etc/dnsmasq.d/livedrop.conf

if [ "$MODE" = ap ]; then
  step "This machine's Wi-Fi as the network ($SSID)"
  if [ -z "${DRY_RUN:-}" ] && ! iw list 2>/dev/null | grep -A12 'Supported interface modes' | grep -q '\* AP'; then
    echo "  Warning: this Wi-Fi card doesn't list access-point (AP) mode; it may not work."
  fi
  run mkdir -p /etc/hostapd
  sed -e "s/__IFACE__/$IFACE/" -e "s/__SSID__/$SSID/" -e "s/__COUNTRY__/$COUNTRY/" -e "s/__CHANNEL__/$CHANNEL/" \
      "$KIT/net/ap/hostapd-livedrop.conf" | write /etc/hostapd/livedrop.conf
  run install -m 755 "$KIT/net/ap/livedrop-ap" /usr/local/bin/
  run install -m 644 "$KIT/net/ap/livedrop-ap.service" /etc/systemd/system/
  run systemctl daemon-reload
  run systemctl enable livedrop-ap          # starts at every boot; it runs dnsmasq itself
else
  step "Fixed address $NODE_IP on $IFACE"
  # netplan reads /etc/netplan/*.yaml in order; 60- overrides 50-cloud-init.
  write /etc/netplan/60-livedrop.yaml <<NETPLAN
network:
  version: 2
  ethernets:
    $IFACE:
      dhcp4: false
      addresses: [$NODE_IP/24]
NETPLAN
  run chmod 600 /etc/netplan/60-livedrop.yaml
  ISOLATED=$(pick "${ISOLATED:-}" "Does $IFACE go ONLY to a router with its DHCP off? (y/n)" "n")
  if [ "$ISOLATED" = y ]; then run systemctl enable dnsmasq
  else echo "  Captive portal left off (two DHCP servers break a network). Later: sudo systemctl enable --now dnsmasq"; fi
fi

# ---- 6. Firewall --------------------------------------------------------------------
step "Firewall"
[ "$SSH" = y ] && run ufw allow 22/tcp
run ufw allow 80/tcp
run ufw allow in on "$IFACE" to any port 53
run ufw allow in on "$IFACE" to any port 67 proto udp
run ufw --force enable

# ---- 7. The livedrop stack -------------------------------------------------------------
step "livedrop stack in $DEST"
run mkdir -p "$DEST"
run rsync -a --exclude backup --exclude '*.bak' --exclude '*.pre-*' \
    --exclude README-kit.md --exclude '.DS_Store' --exclude '._*' "$KIT/core/" "$DEST/"
# The docs travel with the node and are served at /docs
run mkdir -p "$DEST/docs"
run rsync -a --exclude '.DS_Store' --exclude '._*' "$KIT/docs/" "$DEST/docs/"
# This node's address and name, read by docker compose and the Caddyfile.
# USB updates never overwrite this file.
printf 'NODE_IP=%s\nNODE_HOSTNAME=%s\n' "$NODE_IP" "$(hostname)" | write "$DEST/.env"
run chown -R "$OWNER" "$DEST"
# Content chosen with './setup content' (files the node already has are kept)
step "Content from the kit"
if ls "$KIT"/content/zim/*.zim >/dev/null 2>&1; then run cp -n "$KIT"/content/zim/*.zim /srv/library/zim/; fi
if ls "$KIT"/content/map/*.pmtiles >/dev/null 2>&1; then run cp -n "$KIT"/content/map/*.pmtiles /srv/library/map/; fi
if ls "$KIT"/content/apps/kiwix-android-* >/dev/null 2>&1; then run cp -n "$KIT"/content/apps/kiwix-android-* /srv/library/apps/; fi
echo "  Library: $(ls /srv/library/zim/*.zim 2>/dev/null | wc -l | tr -d ' ') collections. Map: $([ -f /srv/library/map/area.pmtiles ] && echo yes || echo 'none yet (./setup content)')"
run docker compose -f "$DEST/docker-compose.yml" up -d

# ---- 8. Settings + USB updates ---------------------------------------------------------
step "USB updates (plug in a stick labelled LDUPDATE)"
printf 'LIVEDROP_DIR=%s\nMODE=%s\nIFACE=%s\nNODE_IP=%s\n' "$DEST" "$MODE" "$IFACE" "$NODE_IP" | write /etc/default/livedrop
run install -m 755 "$KIT/usb-update/livedrop-usb-update" /usr/local/bin/
run install -m 644 "$KIT/usb-update/livedrop-usb-update@.service" /etc/systemd/system/
run install -m 644 "$KIT/usb-update/99-livedrop-update.rules" /etc/udev/rules.d/
run systemctl daemon-reload
run udevadm control --reload

# ---- 9. Switch on -------------------------------------------------------------------
step "Done"
if [ "${START_NOW:-n}" = y ]; then
  if [ "$MODE" = ap ]; then run systemctl start livedrop-ap
  else run netplan apply; [ "${ISOLATED:-n}" = y ] && run systemctl start dnsmasq; fi
  echo "  livedrop is on. Join '$SSID' (ap) or the router's Wi-Fi (wired)."
elif [ "$MODE" = ap ]; then
  echo "  Start with: sudo systemctl start livedrop-ap   (this drops any home Wi-Fi)"
else
  echo "  Apply the address: sudo netplan try ; router: DHCP off, plug $IFACE into a LAN port"
fi
echo "  Check it any time:  ./setup check"
echo "  Docs on the node:   http://$NODE_IP/docs/"
