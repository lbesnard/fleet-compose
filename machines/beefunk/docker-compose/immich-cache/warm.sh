#!/bin/sh
# Pre-fill the immich-cache with every video, so the first playback on any
# device is served from beefunk instead of crawling in from evryfunk.
# Runs as the immich-cache-warm container (see docker-compose.yml), or by hand:
#   IMMICH_API_KEY=... ./warm.sh [base_url]
# Needs curl + jq. Safe to re-run: cached slices are HITs, so only new videos
# cost bandwidth. With WARM_INTERVAL (seconds) set it loops forever.
set -eu
BASE="${1:-${IMMICH_URL:-https://immich.funkybeefunk.duckdns.org}}"
: "${IMMICH_API_KEY:?set IMMICH_API_KEY}"

warm_all() {
  page=1
  while [ -n "$page" ] && [ "$page" != null ]; do
    resp=$(curl -fsS -H "x-api-key: $IMMICH_API_KEY" -H 'Content-Type: application/json' \
      -d "{\"type\":\"VIDEO\",\"size\":200,\"page\":$page}" "$BASE/api/search/metadata") || return 1
    for id in $(echo "$resp" | jq -r '.assets.items[].id'); do
      echo "warming $id"
      curl -fsS -o /dev/null -H "x-api-key: $IMMICH_API_KEY" \
        "$BASE/api/assets/$id/video/playback" || echo "  failed: $id"
    done
    page=$(echo "$resp" | jq -r '.assets.nextPage')
  done
}

while :; do
  warm_all || echo "warm run failed, will retry"
  [ -n "${WARM_INTERVAL:-}" ] || exit 0
  echo "done, sleeping ${WARM_INTERVAL}s"
  sleep "$WARM_INTERVAL"
done
