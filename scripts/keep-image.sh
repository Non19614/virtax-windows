#!/bin/bash
# The installed Windows image, for the next run on this repository: keep-image.sh keep|back IMAGE-FOLDER LOG-FOLDER
# It goes into the repository's own Actions cache (see runner.yml) and nowhere else. Never put it in an artifact, a release or a registry.
set -euo pipefail
command -v zstd >/dev/null || sudo apt-get install -y -qq zstd >/dev/null
to=${KEPT:-/mnt/kept}; began=$(date +%s)
case $1 in
  keep)
    zstd -T0 -3 -q -f "$2/windows.raw" -o "$to/windows.raw.zst"; sudo cp "$2/administrator.txt" "$to/"; sudo chown "$(id -u)" "$to/administrator.txt"; cp "$3/build.log" "$to/"; cp "$3"/install-*.png "$to/" 2>/dev/null || true
    echo "run ${GITHUB_RUN_NUMBER:-0} (${GITHUB_RUN_ID:-none})" > "$to/made.txt"; size=$(du -sb "$to" | cut -f1); took=$(($(date +%s) - began))
    # A free repository keeps 10 GB in all.
    if [ "$size" -lt 9000000000 ]; then echo "C1 passed: the image is $size bytes, compressed in $took s, under 9 GB"; echo "keep=yes" >> "${GITHUB_OUTPUT:-/dev/null}"; else echo "C1 FAILED: the image is $size bytes, compressed in $took s, and 9 GB is the most"; fi | tee -a "$3/compare.txt" ;;
  back)
    sudo mkdir -p "$2"; sudo chown "$(id -u)" "$2"; zstd -d -q -f --sparse "$to/windows.raw.zst" -o "$2/windows.raw"; cp "$to/administrator.txt" "$2/"; cp "$to/build.log" "$3/"; cp "$to"/install-*.png "$3/" 2>/dev/null || true
    rm -f "$to/windows.raw.zst"; ls -ls "$2/windows.raw" ;;
esac
