# The Windows part of runner.sh: it runs inside it, once virtax is up and /mnt/image/windows.raw is built.
# virtax fetches an image from a public address only, and a Windows image must never be on one. So the image is written to an
# empty disk from inside a small machine, over virtax's own channel, and never leaves this computer.
part "W2 the image, onto a disk of virtax's"
raw=/mnt/image/windows.raw; began=$(date +%s)
win=$(vx disk create 24G --name windows | tee /dev/stderr | id dsk); timeout 120 vx disk wait "$win"
small=$(vx disk from-image docker.io/library/alpine:3.22 --name writer | id dsk); timeout 300 vx disk wait "$small"
w=$(vx machine create "$small" --name writer --cpus 2 --memory 1G --block "windows=$win" -- sleep 7200 | id mch); vx machine wait "$w" running
in_w() { vx machine exec "$w" --no-terminal "$@"; }
in_w -- sh -c 'cat /proc/partitions; mount | grep /dev/' | tee "$OUT/writer.txt"
size=$(($(stat -c %s "$raw") / 1024)); to=$(in_w -- cat /proc/partitions | tr -d '\r' | awk -v s="$size" '$3==s {print "/dev/"$4}' | head -1); echo "the disk is $to"
[ -n "$to" ] && in_w -- umount "$to" 2>/dev/null
pigz -1 -c "$raw" | in_w --input -- sh -c "gunzip -c | dd of=$to bs=1M && sync" 2>&1 | tail -3
here=$(sha256sum "$raw" | cut -d' ' -f1); there=$(in_w -- sha256sum "$to" | cut -d' ' -f1 | tr -d '\r'); echo "$here here"; echo "$there there"
[ "$here" = "$there" ]; say $? "W2 the whole image is on a disk of virtax's, byte for byte ($(($(date +%s) - began)) s)"
vx machine stop "$w" --force; vx machine wait "$w" stopped; vx machine remove "$w"
[ "$here" = "$there" ] || exit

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
