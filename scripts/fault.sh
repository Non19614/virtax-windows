# Which firmware does Windows fall over on, and where?
. "$HERE/scripts/helpers.sh"
sashcord load /mnt/image/windows.raw windows
tryone() { # name, hypervisor, firmware
  for i in $(vx machine list | awk '/running/ {print $1}'); do vx machine stop "$i" --force; done; sleep 5
  bash "$HERE/scripts/install-vmm.sh" "$2" ${3:+"$3"}; for i in $(seq 30); do vx node list 2>/dev/null | grep -q worker-0 && break; sleep 2; done
  since=$(date +%T); timeout 90 node "$HERE/dist/sdk/cli.js" create windows "$1" --memory 3 --network "$net"; say $? "$1"; sleep 2
  sudo journalctl -u 'virtax-*' --no-pager --since "$since" -o cat | grep -aE "internal error|STACK" -A100 | grep -aE "internal error|STACK" | cut -c1-3000 > "$OUT/why-$1.txt"; wc -l "$OUT/why-$1.txt"; }
tryone stock "$HERE/vmm/virtax-vmm-debug"
for f in none tpm sb; do tryone "$f" "$HERE/vmm/virtax-vmm-debug" "$HERE/vmm/CLOUDHV-$f.fd"; done
tryone both "$HERE/vmm/virtax-vmm-debug" "$HERE/vmm/CLOUDHV.fd"
cp "$HERE/vmm/vmm-efi.tgz" "$OUT/"; sudo cp $(sudo ls -t $(sudo find /run/virtax /var/log/virtax /var/lib/virtax -name "vmm*.log" 2>/dev/null) | head -3) "$OUT/" 2>/dev/null; sudo chmod a+r "$OUT"/*; whole=yes
