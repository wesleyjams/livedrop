#!/usr/bin/env bash
# prepare-offline.sh: fill offline/<arch>/ so install.sh needs no internet.
#
# Packages: run on a FRESH Ubuntu Server 24.04 of the target architecture
# (arm64 = Pi, amd64 = PCs), with internet. apt downloads only what the
# machine lacks, and a fresh machine lacks exactly what a new node lacks,
# so the download is complete for any new node of that kind.
#
# Docker images can be fetched for either architecture from any machine
# with Docker:   IMAGES_ONLY=1 ARCH=amd64 ./scripts/prepare-offline.sh
set -euo pipefail
KIT="$(cd "$(dirname "$0")/.." && pwd)"
ARCH="${ARCH:-$(dpkg --print-architecture)}"
OUT="$KIT/offline/$ARCH"
PKGS="docker.io docker-compose-v2 dnsmasq rsync ufw hostapd iw"
# Read the image list from the compose file, so the two never drift apart
IMAGES=$(awk '/^[[:space:]]+image:/ {print $2}' "$KIT/core/docker-compose.yml")

if [ -z "${IMAGES_ONLY:-}" ]; then
  [ "$ARCH" = "$(dpkg --print-architecture)" ] || { echo "Packages must be downloaded on a $ARCH machine."; exit 1; }
  mkdir -p "$OUT/debs/partial"
  sudo apt-get update
  sudo apt-get install -y --download-only -o Dir::Cache::archives="$OUT/debs" $PKGS
  rm -rf "$OUT/debs/partial" "$OUT/debs/lock"
  # Install from the downloaded files: proves the set is complete, and
  # provides Docker for the next step.
  sudo apt-get install -y --no-download "$OUT"/debs/*.deb
fi

for i in $IMAGES; do docker pull --platform "linux/$ARCH" "$i"; done
docker save -o "$OUT/images.tar" $IMAGES
echo "Offline bundle for $ARCH: $(ls "$OUT"/debs/*.deb 2>/dev/null | wc -l) packages, images.tar $(du -h "$OUT/images.tar" | cut -f1)"
