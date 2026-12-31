# Why does Windows stop in its boot manager on virtax? Runs inside runner.sh. It only looks: nothing of virtax is changed.
part "D1 and D2 the same image in Cloud Hypervisor, whose devices are most like virtax's, with and without Hyper-V's hints"
curl -fsSL -o ~/ch https://github.com/cloud-hypervisor/cloud-hypervisor/releases/download/v55.0/cloud-hypervisor-static; chmod +x ~/ch
curl -fsSL -o ~/ch.fd https://github.com/cloud-hypervisor/edk2/releases/download/ch-97eeb7b09/CLOUDHV.fd
other() { # name, hints on or off
  local log="$OUT/ch-$2.txt" end=$(($(date +%s) + 180)) q; : > "$log"
  cp --sparse=always /mnt/image/windows.raw /mnt/image/try.raw
  sudo timeout 200 ~/ch --cpus "boot=2,kvm_hyperv=$2" --memory size=4G --firmware ~/ch.fd --disk path=/mnt/image/try.raw,image_type=raw \
    --serial "file=$log" --console off > "$OUT/ch-$2-said.txt" 2>&1 & q=$!
  while [ "$(date +%s)" -lt "$end" ] && [ -d /proc/$q ]; do sudo grep -aqE 'SAC>|CMD command' "$log" && break; sleep 2; done
  sudo grep -aqE 'SAC>|CMD command' "$log"; say $? "$1 Windows starts in Cloud Hypervisor with Hyper-V's hints $2"
  sudo pkill -f '[c]h --cpus'; wait $q 2>/dev/null; sudo chown "$(id -u)" "$log"; tail -c 400 "$log" | tr -d '\000\033'; echo; tail -3 "$OUT/ch-$2-said.txt"; rm -f /mnt/image/try.raw
}
other D1 on; other D2 off

. "$HERE/scripts/load.sh"
. "$HERE/scripts/asked.sh"
try() { # name, processors, memory
  part "$1 Windows on virtax with $2 processors and $3"
  local d m; d=$(vx disk copy "$win" --name "try-$1" | id dsk); m=$(vx machine create "$d" --kind efi --name "try-$1" --cpus "$2" --memory "$3" --net "eth0=$net" | id mch)
  vx machine wait "$m" running; watch "$m" 200 "$OUT/$1-console.txt" & asked "$1-start.txt" 15; sleep 60; asked "$1-stuck.txt" 5
  for i in $(seq 50); do grep -aqE 'SAC>|CMD command' "$OUT/$1-console.txt" && break; sleep 2; done
  grep -aqE 'SAC>|CMD command' "$OUT/$1-console.txt"; say $? "$1 Windows starts on virtax with $2 processors and $3"
  head -45 "$OUT/$1-stuck.txt"; vx machine stop "$m" --force
}
try D3 2 4G; try D4 1 2G
