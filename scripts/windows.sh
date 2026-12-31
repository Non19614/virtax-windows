# The Windows part of runner.sh: it runs inside it, once virtax is up and /mnt/image/windows.raw is built.
. "$HERE/scripts/load.sh"
address() { vx machine get "$1" | grep -oE '\b10\.[0-9]+\.[0-9]+\.[0-9]+\b' | head -1; }
answer() { # machine, seconds: what the page inside it says
  local at said end=$(($(date +%s) + $2)); at=$(address "$1")
  while [ "$(date +%s)" -lt "$end" ]; do said=$(curl -s -m 5 "http://$at/"); [ -n "$said" ] && { echo "$said"; return 0; }; sleep 0.2; done; return 1
}
of() { echo "$1" | jq -r ".$2" 2>/dev/null; } # what a page said, a field
since() { echo $((($(date +%s%N) - $1) / 1000000)); }
use() { # a build of virtax's hypervisor: machines started from now on run on it
  sudo install -m 755 "$1" /usr/local/bin/virtax-vmm; sudo systemctl restart virtax-worker; sleep 5
  for i in $(seq 30); do vx node list 2>/dev/null | grep -q worker-0 && break; sleep 2; done; vx node list; sha256sum /usr/local/bin/virtax-vmm
}
start() { # name, a build's name: starts a new copy of the image, in $m, and what its page said in $said
  local d; d=$(vx disk copy "$win" --name "$1" | id dsk); began=$(date +%s%N)
  m=$(vx machine create "$d" --kind efi --name "$1" --cpus 2 --memory 4G --net "eth0=$net" | tee /dev/stderr | id mch); vx machine wait "$m" running
  watch "$m" "$2" "$OUT/$1-console.txt" & said=$(answer "$m" "$2")
}


part "W0 as virtax is released"
start as-released 180; [ -z "$said" ]; say $? "W0 as released, virtax does not start Windows (nothing in $(since "$began") ms)"; vx machine stop "$m" --force

part "F1 with the change, but without the timers"
use "$HERE/vmm/virtax-vmm-no-timers"; start no-timers 240
echo "F1 with Hyper-V's hints but not its timers: ${said:-nothing}" | tee "$OUT/no-timers-said.txt"; vx machine stop "$m" --force

part "W3 Windows on virtax, with the change"
use "$HERE/vmm/virtax-vmm"; start windows-1 600; ok=$?; [ -n "$said" ]; ok=$?
say $ok "W3 Windows started on virtax and answered over the network ($(since "$began") ms): $said"
tail -c 1500 "$OUT/windows-1-console.txt" | tr -d '\000\033'; vx machine get "$m"
if [ $ok != 0 ]; then . "$HERE/scripts/asked.sh"; asked stuck.txt 5; head -60 "$OUT/stuck.txt"; exit; fi

part "W4 a copy of it while it runs"
began=$(date +%s%N); p=$(vx machine capture "$m" --name windows-ready | tee /dev/stderr | id pnt); timeout 600 vx point wait "$p"; taken=$(since "$began")
frozen=$(vx point get "$p" --json | tee "$OUT/point.json" | grep -oE 'dsk_[0-9a-z]+' | head -1)
began=$(date +%s%N); c=$(vx disk copy "$frozen" --name windows-2 | id dsk)
m2=$(vx machine create "$c" --point "$p" --name windows-2 --net "eth0=$net" | tee /dev/stderr | id mch); vx machine wait "$m2" running; run=$(since "$began")
said2=$(answer "$m2" 300); all=$(since "$began"); first=$(answer "$m" 20); echo "the first: $first"; echo "the copy:  $said2"
[ -n "$said2" ] && [ "$(of "$said2" process)" = "$(of "$said" process)" ] && [ "$(address "$m")" != "$(address "$m2")" ]
say $? "W4 a copy of the running Windows answered at its own address, with the first one's memory (saved in $taken ms, copy running after $run ms, answered after $all ms): $said2"
vx machine get "$m2"

part "W5 asleep and awake"
before=$(answer "$m" 20); vx machine hibernate "$m"; timeout 300 vx machine wait "$m" hibernated; vx machine get "$m" | head -6; sleep 20
began=$(date +%s%N); vx machine wake "$m"; vx machine wait "$m" running; after=$(answer "$m" 120); took=$(since "$began"); echo "before: $before"; echo "after:  $after"
[ -n "$after" ] && [ "$(of "$after" process)" = "$(of "$before" process)" ] && [ "$(of "$after" asked)" -gt "$(of "$before" asked)" ]
say $? "W5 Windows slept, woke and went on counting (answered $took ms after it was woken): $after"
sleep 60; still=$(answer "$m" 20); echo "a minute later: $still, host $(date -u +%FT%T)"; vx machine stop "$m" --force; vx machine stop "$m2" --force

part "W6 Linux is as it was"
d=$(vx disk copy "$disk" --name debian-2 | id dsk); m=$(vx machine create "$d" --kind efi --name debian-2 --cpus 2 --memory 2G --net "eth0=$net" | id mch); vx machine wait "$m" running
watch "$m" 120 "$OUT/debian-2-console.txt" & for i in $(seq 120); do grep -aq 'login:' "$OUT/debian-2-console.txt" 2>/dev/null && break; sleep 1; done
grep -aq 'login:' "$OUT/debian-2-console.txt"; say $? "W6 Debian still starts with the change"; free -m
