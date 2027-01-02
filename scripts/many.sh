# How many running Windows one computer holds, all from one template, each answering under its own name. runner.sh runs it, with the
# image built. The marks are in results/PASS-WINDOWS.md.
. "$HERE/scripts/helpers.sh"
part "W2 the image, onto a disk of virtax's"
sashcord load /mnt/image/windows.raw windows; ok=$?; say $ok "W2 the image is on a disk of virtax's"; [ $ok = 0 ] || exit
use "$HERE/vmm/virtax-vmm"; only "$HERE/vmm/virtax-vmm"; say $? "H0 every hypervisor is ours"
used() { free -m | awk '/^Mem/ {print $3}'; }
empty=$(used); sashcord create windows first --memory 2 --network "$net" || { say 1 "M1 the first machine did not start"; exit; }
pid=$(program first); sashcord template first ready; vx machine stop "$(vx machine list | grep -w first | id mch)" --force; sleep 5

part "M1 one after another, until one does not answer or the computer has no more memory to give"
began=$(date +%s%N); good=0; : > "$OUT/many.txt"
for n in $(seq "${MOST:-10}"); do
  [ "$(free -m | awk '/^Mem/ {print $7}')" -gt 700 ] || { echo "no more memory to give"; break; }
  one=$(date +%s%N); timeout 200 node "$HERE/dist/sdk/cli.js" start ready "pc-$n" > /tmp/said 2>&1; [ "$(in_windows "pc-$n" hostname)" = "PC-$n" ] || { echo "pc-$n does not answer: $(tail -1 /tmp/said)"; break; }
  good=$n; echo "$n $(since "$one") $(since "$began") $(($(used) - empty))" | tee -a "$OUT/many.txt"
done
whole_ms=$(since "$began"); memory=$(($(used) - empty))

part "M2 all of them, at the end"
right=0; for n in $(seq "$good"); do [ "$(in_windows "pc-$n" hostname)" = "PC-$n" ] && in_windows "pc-$n" tasklist /FI "PID eq $pid" | grep -qi ping && right=$((right + 1)); done
free -m; sashcord list; echo "$right of $good"
echo "$good Windows of 2 GB each on $(nproc) processors and $(free -m | awk '/^Mem/ {print $2}') MB, in $whole_ms ms, with $memory MB of memory used" | tee "$OUT/compare.txt"
[ "$good" = "${MOST:-10}" ] && [ "$right" = "$good" ]; say $? "M2 $(cat "$OUT/compare.txt"); $right of them still answer under their own name, with the program of the first"
if short; then
  # Linux can look for pages that are the same in different processes, and keep one (KSM). Does it make room for more Windows here?
  most() { # as many as answer, and the memory they use, with KSM as it is set
    local n good=0 right=0 from; for n in $(seq 15); do sashcord remove "pc-$n"; done >/dev/null 2>&1; sleep 10; from=$(used)
    for n in $(seq 15); do [ "$(free -m | awk '/^Mem/ {print $7}')" -gt 700 ] || break; timeout 200 node "$HERE/dist/sdk/cli.js" start ready "pc-$n" > /tmp/said 2>&1; [ "$(in_windows "pc-$n" hostname)" = "PC-$n" ] || break; good=$n; done
    sleep 60; for n in $(seq "$good"); do [ "$(in_windows "pc-$n" hostname)" = "PC-$n" ] && right=$((right + 1)); done
    echo "KSM $1: $good started, $right answer together, $(($(used) - from)) MB used, $(cat /sys/kernel/mm/ksm/pages_sharing) pages shared by KSM" | tee -a "$OUT/compare.txt"
  }
  part "K1 the most there is room for, with KSM off and on"
  echo 0 | sudo tee /sys/kernel/mm/ksm/run >/dev/null; most off; echo 1000 | sudo tee /sys/kernel/mm/ksm/pages_to_scan >/dev/null; echo 1 | sudo tee /sys/kernel/mm/ksm/run >/dev/null; most on
  [ "$(grep -c '^KSM' "$OUT/compare.txt")" = 2 ]; say $? "K1 counted: $(grep '^KSM' "$OUT/compare.txt" | tr '\n' ';')"
fi
whole=yes
