#!/usr/bin/env bash
# Pre-fill the immich-cache with every video, so the first playback on any
# device is served from beefunk instead of crawling in from evryfunk.
# Usage: IMMICH_API_KEY=... ./warm.sh [base_url]
# Needs curl + jq. Run on beefunk. Safe to re-run: cached slices are HITs.
set -euo pipefail
BASE="${1:-https://immich.funkybeefunk.duckdns.org}"
: "${IMMICH_API_KEY:?set IMMICH_API_KEY}"

page=1
while [ -n "$page" ] && [ "$page" != null ]; do
  resp=$(curl -fsS -H "x-api-key: $IMMICH_API_KEY" -H 'Content-Type: application/json' \
    -d "{\"type\":\"VIDEO\",\"size\":200,\"page\":$page}" "$BASE/api/search/metadata")
  for id in $(jq -r '.assets.items[].id' <<<"$resp"); do
    echo "warming $id"
    curl -fsS -o /dev/null -H "x-api-key: $IMMICH_API_KEY" \
      "$BASE/api/assets/$id/video/playback" || echo "  failed: $id"
  done
  page=$(jq -r '.assets.nextPage' <<<"$resp")
done
