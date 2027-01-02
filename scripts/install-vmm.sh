#!/bin/bash
# Puts a changed virtax-vmm on this worker: install-vmm.sh FILE [FIRMWARE]. Without FIRMWARE, the released one is put back. Run it on the worker, with no machine running there.
# The worker keeps one hypervisor started ahead, and takes it over when it starts again. So the old ones are ended too: without
# that, the next machine would run on the old program.
set -euo pipefail
[ -x "$1" ] || chmod +x "$1"; "$1" --help >/dev/null 2>&1 || true
at=/usr/local/bin/virtax-vmm
[ -f "$at" ] || { echo "there is no virtax worker here"; exit 1; }
[ -f "$at.released" ] || sudo cp -p "$at" "$at.released"
sudo systemctl stop virtax-worker; sudo pkill -x virtax-vmm || true
for _ in $(seq 20); do pgrep -x virtax-vmm >/dev/null || break; sleep 0.5; done
sudo install -m 755 "$1" "$at"
firmware=$(systemctl cat virtax-worker | grep -oP -- '--firmware[ =]\K\S+' | head -1)
[ -f "$firmware.released" ] || sudo cp -p "$firmware" "$firmware.released"; sudo install -m 644 "${2:-$firmware.released}" "$firmware"; sudo systemctl start virtax-worker; sleep 3
want=$(sha256sum "$1" | cut -d' ' -f1)
for each in $(pgrep -x virtax-vmm); do [ "$(sudo sha256sum "/proc/$each/exe" | cut -d' ' -f1)" = "$want" ] || { echo "process $each still runs another hypervisor"; exit 1; }; done
echo "every machine started here from now on runs on $want. The released one is kept as $at.released"
