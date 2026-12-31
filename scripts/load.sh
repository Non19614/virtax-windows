# Puts /mnt/image/windows.raw on a disk of virtax's, in $win. Runs inside runner.sh, once virtax is up.
# virtax fetches an image from a public address only, and a Windows image must never be on one. So the image is written to an
# empty disk from inside a small machine, over virtax's own channel, and never leaves this computer.
part "W2 the image, onto a disk of virtax's"
raw=/mnt/image/windows.raw; began=$(date +%s)
# A new disk holds an empty file system. Made small and then grown, it is zeros past its first 256 MiB, and the image's own zeros need not be sent.
win=$(vx disk create 256M --name windows | tee /dev/stderr | id dsk); timeout 120 vx disk wait "$win"; vx disk grow "$win" 24G
small=$(vx disk from-image docker.io/library/alpine:3.22 --name writer | id dsk); timeout 300 vx disk wait "$small"
w=$(vx machine create "$small" --name writer --cpus 2 --memory 1G --block "windows=$win" -- sleep 7200 | id mch); vx machine wait "$w" running
in_w() { vx machine exec "$w" --no-terminal "$@"; }
size=$(($(stat -c %s "$raw") / 1024)); to=$(in_w -- cat /proc/partitions | tr -d '\r' | awk -v s="$size" '$3==s {print "/dev/"$4}' | head -1); echo "the disk is $to"
in_w -- umount "$to" 2>/dev/null
python3 "$HERE/scripts/pieces.py" list "$raw" | in_w --input -- sh -c 'cat > /tmp/pieces'
python3 "$HERE/scripts/pieces.py" bytes "$raw" | pigz -1 | in_w --input -- sh -c "gunzip -c | while read at count <&3; do dd of=$to bs=1M seek=\$at count=\$count iflag=fullblock conv=notrunc 2>/dev/null; done 3< /tmp/pieces; sync"
echo "written after $(($(date +%s) - began)) s"
here=$(sha256sum "$raw" | cut -d' ' -f1); there=$(in_w -- sha256sum "$to" | cut -d' ' -f1 | tr -d '\r'); echo "$here here"; echo "$there there"
[ "$here" = "$there" ]; say $? "W2 the whole image is on a disk of virtax's, byte for byte ($(($(date +%s) - began)) s)"
vx machine stop "$w" --force; vx machine wait "$w" stopped; vx machine remove "$w"
[ "$here" = "$there" ] || exit
