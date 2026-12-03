#!/usr/bin/env bash
# fetch-from-node.sh: copy a running node's library and map into this kit,
# so the next node (or a drive made with './setup drive') gets the same content.
#
#   ./content/fetch-from-node.sh                         from live@livedrop.local
#   NODE=live@drop.local ./content/fetch-from-node.sh    from another node
#
# Needs SSH turned on for that node. Files already here are skipped.
set -euo pipefail
cd "$(dirname "$0")"
NODE="${NODE:-live@livedrop.local}"
rsync -rt --progress --ignore-existing "$NODE:/srv/library/zim/" zim/
rsync -rt --progress --ignore-existing "$NODE:/srv/library/map/" map/
du -sh zim map
