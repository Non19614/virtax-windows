# The Windows part of runner.sh: it runs inside it, once virtax is up and /mnt/image/windows.raw is built.
. "$HERE/scripts/load.sh"

part "W3 Windows on virtax"
address() { vx machine get "$1" | grep -oE '\b10\.[0-9]+\.[0-9]+\.[0-9]+\b' | head -1; }
answer() { # machine, seconds: what the page inside it says
  local at said end=$(($(date +%s) + $2)); at=$(address "$1")
  while [ "$(date +%s)" -lt "$end" ]; do said=$(curl -s -m 5 "http://$at/"); [ -n "$said" ] && { echo "$said"; return 0; }; sleep 0.5; done; return 1
}
m=$(vx machine create "$win" --kind efi --name windows-1 --cpus 2 --memory 4G --net "eth0=$net" | tee /dev/stderr | id mch); vx machine wait "$m" running
began=$(date +%s); watch "$m" 900 "$OUT/windows-console.txt" &
said=$(answer "$m" 900); ok=$?; echo "$said" | tee "$OUT/windows-said.txt"
say $ok "W3 Windows started on virtax and answered over the network ($(($(date +%s) - began)) s): $said"
tail -c 2500 "$OUT/windows-console.txt" | tr -d '\000\033'; vx machine get "$m"
[ $ok = 0 ] || exit

part "W4 a copy of it while it runs"
began=$(date +%s%N); p=$(vx machine capture "$m" --name windows-ready | tee /dev/stderr | id pnt); timeout 600 vx point wait "$p"
vx point get "$p"; taken=$((($(date +%s%N) - began) / 1000000))
frozen=$(vx point get "$p" --json | tee "$OUT/point.json" | grep -oE 'dsk_[0-9a-z]+' | head -1)
began=$(date +%s%N); c=$(vx disk copy "$frozen" --name windows-2 | id dsk)
m2=$(vx machine create "$c" --point "$p" --name windows-2 --net "eth0=$net" | tee /dev/stderr | id mch); vx machine wait "$m2" running
run=$((($(date +%s%N) - began) / 1000000)); said2=$(answer "$m2" 300); ok=$?; all=$((($(date +%s%N) - began) / 1000000))
echo "the first: $(answer "$m" 20)"; echo "the copy:  $said2"
say $ok "W4 a copy of the running Windows answered at an address of its own (saved in $taken ms, copy running after $run ms, answered after $all ms): $said2"
vx machine get "$m2"; free -m
