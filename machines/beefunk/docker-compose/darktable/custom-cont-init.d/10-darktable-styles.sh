#!/usr/bin/with-contenv bash
# linuxserver/darktable custom init (runs as root on every container start, before darktable).
# Runs the same full darktable-store-sync as the desktop (dotfiles bin/darktable-store-sync):
#   - styles: store packs + t3mujinpack in /config/darktable-styles-import, imported
#     automatically at darktable start by a generated Lua script (lua/user/dotfiles_import_styles.lua)
#   - module presets: /config/darktable-presets-import (import from a module's presets menu)
#   - store themes and the official lua-scripts (script_manager) in /config/.config/darktable
# Never blocks container start: any failure (no network, ...) is logged and ignored.
# The script + pins in /opt/darktable-store are copies of dotfiles bin/darktable-store-sync
# and config/darktable/store.pins; re-copy them to update.

echo "[darktable-styles] running darktable-store-sync"

# the sync needs git, perl, unzip and rsync; install only what is missing (image is Arch)
missing=()
for c in git perl unzip rsync; do command -v "$c" >/dev/null || missing+=("$c"); done
if [ ${#missing[@]} -gt 0 ]; then
  echo "[darktable-styles] installing: ${missing[*]}"
  if command -v pacman >/dev/null; then
    pacman -Sy --noconfirm --needed "${missing[@]}" >/dev/null 2>&1
  else
    (apt-get update -qq && apt-get install -y -qq --no-install-recommends "${missing[@]}") >/dev/null 2>&1
  fi || { echo "[darktable-styles] could not install ${missing[*]}, skipping"; exit 0; }
fi

# run as the unprivileged app user so files in /config are owned correctly
s6-setuidgid abc env \
  HOME=/config \
  DT_STORE_PINS=/opt/darktable-store/store.pins \
  DT_STORE_DIR=/config/.local/share/darktable-store \
  DT_IMPORT_DIR=/config/darktable-styles-import \
  DT_PRESETS_DIR=/config/darktable-presets-import \
  DT_EXTRA_STYLES_DIR=/nonexistent \
  bash /opt/darktable-store/darktable-store-sync 2>&1 | sed 's/^/[darktable-styles] /'
[ "${PIPESTATUS[0]}" = 0 ] || echo "[darktable-styles] sync failed, continuing without updated styles"
exit 0
