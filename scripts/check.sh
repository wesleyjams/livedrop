#!/usr/bin/env bash
# check.sh: a health report for this node. Reads only; changes nothing.
#   ./setup check
set -uo pipefail
[ -f /etc/default/livedrop ] || { echo "This machine isn't a livedrop node yet. Set one up with: ./setup install"; exit 1; }
. /etc/default/livedrop                       # LIVEDROP_DIR, MODE, IFACE, NODE_IP
DEST="${LIVEDROP_DIR:-/opt/livedrop}"
pass=0; fail=0
ok()   { echo "  ok    $*"; pass=$((pass+1)); }
bad()  { echo "  FAIL  $*"; fail=$((fail+1)); }
info() { echo "  info  $*"; }

echo "livedrop check: $(hostname), $MODE mode on $IFACE, address $NODE_IP"
echo
echo "Network"
ip -br addr show "$IFACE" 2>/dev/null | grep -q "$NODE_IP/" \
  && ok "$IFACE has $NODE_IP" \
  || bad "$IFACE doesn't have $NODE_IP ($([ "$MODE" = ap ] && echo 'sudo livedrop-ap on' || echo 'sudo netplan apply'))"
if [ "$MODE" = ap ]; then
  pgrep -x hostapd >/dev/null && ok "Wi-Fi access point is up" || bad "Wi-Fi access point is down (sudo livedrop-ap on)"
fi
if systemctl is-enabled --quiet dnsmasq 2>/dev/null || [ "$MODE" = ap ]; then
  systemctl is-active --quiet dnsmasq && ok "dnsmasq is handing out addresses (portal on)" \
    || bad "dnsmasq is not running: phones get no address (systemctl status dnsmasq)"
else
  info "portal is off: the router hands out addresses; visitors type http://$NODE_IP"
fi

echo "Services"
for s in caddy kiwix board copyparty; do
  st=$(docker compose -f "$DEST/docker-compose.yml" ps --format '{{.Service}} {{.State}}' 2>/dev/null | awk -v s="$s" '$1==s {print $2}')
  [ "$st" = running ] && ok "$s is running" || bad "$s is ${st:-not running} (cd $DEST && docker compose logs $s)"
done
code=$(curl -s -o /dev/null -w '%{http_code}' -H 'Host: livedrop.lan' http://127.0.0.1/)
[ "$code" = 200 ] && ok "welcome page answers" || bad "welcome page answered ${code:-nothing}"
code=$(curl -s -o /dev/null -w '%{http_code}' -H 'Host: livedrop.lan' http://127.0.0.1/library/)
case "$code" in 200|302) ok "library answers";; *) bad "library answered ${code:-nothing} (docker compose logs kiwix)";; esac

echo "Content and storage"
for d in library drop; do
  if grep -q "LABEL=$d" /etc/fstab 2>/dev/null; then
    findmnt "/srv/$d" >/dev/null && ok "$d drive is mounted" || bad "$d drive is not mounted (lsblk -f; sudo mount -a)"
  fi
done
n=$(ls /srv/library/zim/*.zim 2>/dev/null | wc -l | tr -d ' ')
[ "$n" -gt 0 ] && ok "$n library collections ($(du -sh /srv/library/zim | cut -f1))" || bad "the library is empty (./setup content)"
[ -f /srv/library/map/area.pmtiles ] && ok "map is present ($(du -h /srv/library/map/area.pmtiles | cut -f1))" || info "no map yet (./setup content)"
ls /srv/library/apps/*.apk >/dev/null 2>&1 && info "Kiwix app for Android is offered on the kiwix download page" \
  || info "no Kiwix app for Android yet (./setup content app)"
info "free space for uploads: $(df -h /srv/drop | awk 'NR==2 {print $4}')"
if dmesg 2>/dev/null | grep -qi 'under-voltage'; then
  bad "under-voltage seen since boot: the power supply is too weak"
fi

echo
echo "$pass ok, $fail failed"
[ "$fail" -eq 0 ]
