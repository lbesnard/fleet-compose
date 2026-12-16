#!/usr/bin/with-contenv bash
# linuxserver/darktable custom init (runs as root on every container start).
# Fetches the pinned darktable-store styles and writes a flat import folder at
# /config/darktable-styles-import (in darktable: lighttable > styles > import, Ctrl+A).
# Never blocks container start: any failure (no network, ...) is logged and ignored.
# The script + pins in /opt/darktable-store are copies of dotfiles bin/darktable-store-sync
# and config/darktable/store.pins; re-copy them to update.

echo "[darktable-styles] syncing store styles"

# the sync needs git, perl and unzip; install only what is missing
missing=()
for c in git perl unzip; do command -v "$c" >/dev/null || missing+=("$c"); done
if [ ${#missing[@]} -gt 0 ]; then
  echo "[darktable-styles] installing: ${missing[*]}"
  (apt-get update -qq && apt-get install -y -qq --no-install-recommends "${missing[@]}") >/dev/null 2>&1 \
    || { echo "[darktable-styles] could not install ${missing[*]}, skipping"; exit 0; }
fi

# run as the unprivileged app user so files in /config are owned correctly
s6-setuidgid abc env \
  HOME=/config \
  DT_ONLY_STYLES=1 \
  DT_STORE_PINS=/opt/darktable-store/store.pins \
  DT_STORE_DIR=/config/.local/share/darktable-store \
  DT_IMPORT_DIR=/config/darktable-styles-import \
  DT_PRESETS_DIR=/config/darktable-presets-import \
  DT_EXTRA_STYLES_DIR=/nonexistent \
  bash /opt/darktable-store/darktable-store-sync \
  || echo "[darktable-styles] sync failed, continuing without updated styles"
exit 0
