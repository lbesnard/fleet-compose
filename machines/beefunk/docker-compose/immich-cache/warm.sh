#!/bin/sh
# Pre-fill the immich-cache with every video, so the first playback on any
# device is served from beefunk instead of crawling in from evryfunk.
# Runs as the immich-cache-warm container (see docker-compose.yml), or by hand:
#   IMMICH_API_KEY=... ./warm.sh [base_url]
# Needs curl + jq. Safe to re-run: cached slices are HITs, so only new videos
# cost bandwidth. With WARM_INTERVAL (seconds) set it loops forever.
# WARM_MAX_BYTES (default 35 GB) caps how much it warms, newest videos first, so
# it never tries to cache more than the nginx cache can hold (max_size in
# nginx.conf, 50g, shared with thumbnails/photos). Older videos are then only
# cached when someone actually plays them. Sizes are the originals' sizes.
set -eu
BASE="${1:-${IMMICH_URL:-https://immich.funkybeefunk.duckdns.org}}"
: "${IMMICH_API_KEY:?set IMMICH_API_KEY}"
MAX_BYTES="${WARM_MAX_BYTES:-37580963840}"

warm_all() {
  page=1; total=0
  while [ -n "$page" ] && [ "$page" != null ]; do
    resp=$(curl -fsS -H "x-api-key: $IMMICH_API_KEY" -H 'Content-Type: application/json' \
      -d "{\"type\":\"VIDEO\",\"size\":200,\"page\":$page,\"order\":\"desc\",\"withExif\":true}" \
      "$BASE/api/search/metadata") || return 1
    echo "$resp" | jq -r '.assets.items[] | "\(.id) \(.exifInfo.fileSizeInByte // 0)"' > /tmp/page.txt
    while read -r id size; do
      total=$((total + size))
      if [ "$total" -gt "$MAX_BYTES" ]; then
        echo "budget of $MAX_BYTES bytes reached, older videos are cached on demand only"
        return 0
      fi
      echo "warming $id ($((total / 1048576)) MiB so far)"
      curl -fsS -o /dev/null -H "x-api-key: $IMMICH_API_KEY" \
        "$BASE/api/assets/$id/video/playback" || echo "  failed: $id"
    done < /tmp/page.txt
    page=$(echo "$resp" | jq -r '.assets.nextPage')
  done
}

while :; do
  warm_all || echo "warm run failed, will retry"
  [ -n "${WARM_INTERVAL:-}" ] || exit 0
  echo "done, sleeping ${WARM_INTERVAL}s"
  sleep "$WARM_INTERVAL"
done
