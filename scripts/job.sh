# A real job, and the health numbers: results/PASS-SASHCORD.md, J1 to J3.
. "$HERE/scripts/helpers.sh"
part "W2 the image, onto a disk of virtax's"
sashcord load /mnt/image/windows.raw windows; ok=$?; say $ok "W2 the image is on a disk of virtax's"; [ $ok = 0 ] || exit
use "$HERE/vmm/virtax-vmm"

part "J1 part of Python's own tests, in clean Windows machines"
at=/mnt/image/python-3.14.11-amd64.exe; curl -fsSL --retry 3 -o "$at" https://www.python.org/ftp/python/3.14.11/python-3.14.11-amd64.exe
echo "6151191bc5710e215e92edd214056313415330105e563c8028b78054539dabae  $at" | sha256sum -c; say $? "J1 Python's installer is the one python.org names"
node "$HERE/dist/examples/python-tests.js" windows "$at" --network "$net" 2>&1 | tee "$OUT/python.txt"; ok=${PIPESTATUS[0]}
[ "$ok" = 0 ] && grep -q '^the same results each way' "$OUT/python.txt"; say $? "J1 the same tests gave the same results in new Windows machines, in copies one after another, and in copies at once"
whole_one=$(grep -oP '^each in a new.*?: \K[0-9.]+' "$OUT/python.txt"); once=$(grep -oP '^prepared once: \K[0-9.]+' "$OUT/python.txt"); at_once=$(grep -oP 'at once: \K[0-9.]+' "$OUT/python.txt")
awk -v a="$whole_one" -v b="$once" -v c="$at_once" 'BEGIN { exit !(a > 0 && b > 0 && c > 0 && b + c < a) }'; say $? "J2 prepared once and run at once it was faster, the preparing counted: $once s and $at_once s against $whole_one s"

part "J3 the health numbers"
sashcord create windows health --memory 3 --network "$net"; pid=$(program health)
sashcord sleep health; sashcord wake health; sashcord sleep health; node "$HERE/scripts/silence.mjs" wake health
sashcord metrics | tee "$OUT/metrics.txt"; echo "and from the worker itself:"; curl -s -m 5 http://10.64.255.200/metrics | tee "$OUT/metrics-worker.txt" | head -3
has() { grep -qF "$1" "$OUT/metrics.txt"; }
has 'sashcord_windows 1' && has 'sashcord_put_back_total{what="wake",result="silent"} 1' && has 'sashcord_recovered_total{what="wake"} 1' && has 'sashcord_put_back_total{what="wake",result="answered"} 2' && grep -q '^sashcord_windows 1' "$OUT/metrics-worker.txt"
say $? "J3 the host service counts the Windows that answer, a wake that said nothing, and that it was put back"
whole=yes
