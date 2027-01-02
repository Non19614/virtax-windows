#!/bin/bash
# Puts a changed virtax-vmm on this worker: install-vmm.sh FILE [FIRMWARE]. Without FIRMWARE, the released one is put back. Run it on the worker, with no machine running there.
# The worker keeps one hypervisor started ahead, and takes it over when it starts again. So the old ones are ended too: without
# that, the next machine would run on the old program.
set -euo pipefail
[ -x "$1" ] || chmod +x "$1"; at=/usr/local/bin/virtax-vmm
ldd "$1" 2>&1 | grep -q 'not found' && { echo "$1 does not run here: $(ldd "$1" 2>&1 | grep 'not found' | head -1)"; exit 1; }
[ -f "$at" ] || { echo "there is no virtax worker here"; exit 1; }
firmware=$(systemctl cat virtax-worker | grep -oP -- '--firmware[ =]\K\S+' | head -1)
sum() { sha256sum "$1" | cut -d' ' -f1; }
# keep FILE: a copy of it as virtax released it, and a new one once an upgrade of virtax has put another there.
keep() { [ -f "$1.released" ] && { [ ! -f "$1.ours" ] || [ "$(sum "$1")" = "$(cat "$1.ours")" ] || [ "$(sum "$1")" = "$(sum "$1.released")" ]; } || sudo cp -p "$1" "$1.released"; }
keep "$at"; keep "$firmware"; new="${2:-$firmware.released}"; want=$(sum "$1")
sudo systemctl stop virtax-worker; sudo pkill -x virtax-vmm || true
for _ in $(seq 20); do pgrep -x virtax-vmm >/dev/null || break; sleep 0.5; done
sudo install -m 755 "$1" "$at"; sudo install -m 644 "$new" "$firmware"; echo "$want" | sudo tee "$at.ours" >/dev/null; sum "$firmware" | sudo tee "$firmware.ours" >/dev/null
sudo systemctl start virtax-worker
for _ in $(seq 60); do pgrep -x virtax-vmm >/dev/null && break; sleep 0.5; done; sleep 2
systemctl is-active -q virtax-worker || { echo "virtax's worker does not run with it: journalctl -u virtax-worker"; exit 1; }
running=$(pgrep -x virtax-vmm || true); [ -n "$running" ] || { echo "the worker started no hypervisor ahead, so it cannot be seen which one it uses"; exit 1; }
for each in $running; do [ "$(sudo sha256sum "/proc/$each/exe" | cut -d' ' -f1)" = "$want" ] || { echo "process $each still runs another hypervisor"; exit 1; }; done
echo "every machine started here from now on runs on $want. The released one is kept as $at.released"
