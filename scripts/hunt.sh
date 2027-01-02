# Sleeps and copies, over and over, on AMD, where a Windows that is put back from its saved state now and then says nothing:
# results/PASS-WINDOWS.md, "the silent wake". How many does Sashcord meet, and does it lose any?
. "$HERE/scripts/helpers.sh"
part "W2 the image, onto a disk of virtax's"
sashcord load /mnt/image/windows.raw windows; ok=$?; say $ok "W2 the image is on a disk of virtax's"; [ $ok = 0 ] || exit
use "$HERE/vmm/virtax-vmm"; only "$HERE/vmm/virtax-vmm"; say $? "H0 every hypervisor is ours"

copies=0; wakes=0; met=0; lost=0; gone=0
# check NAME WHAT FILE: what Sashcord said of it, and whether its program is still there.
check() {
  local silent; silent=$(grep -c 'another is put back from the same save' "$3"); [ "$silent" = 0 ] || { echo "  $2: $silent said nothing, and was put back"; grep -v answers "$3" | sed 's/^/    /'; }; met=$((met + silent))
  if ! answers "$1" 30; then lost=$((lost + 1)); echo "  $2: $1 LOST, it does not answer: $(tail -1 "$3")"; return 1; fi
  in_windows "$1" tasklist /FI "PID eq $pid" | grep -qi ping && return 0
  gone=$((gone + 1)); echo "  $2: $1 answers, and its program is GONE. It started at $(in_windows "$1" powershell -NoProfile -Command '(Get-CimInstance Win32_OperatingSystem).LastBootUpTime.ToUniversalTime().ToString("s")'), now $(date -u +%FT%T)"; sleep 60; why "$1"; return 1
}
told() { echo "$wakes wakes and $copies copies: $met said nothing and were put back, $lost lost, $gone without their program"; }

part "H1 sleeps and copies"
sashcord create windows first --memory 2 --network "$net" || { say 1 "H1 the first machine did not start"; exit; }
pid=$(program first); sashcord template first ready; vx machine stop "$(vx machine list | grep -w first | id mch)" --force
until=$(($(date +%s) + ${MINUTES:-50} * 60)); round=0
while [ "$(date +%s)" -lt "$until" ]; do
  round=$((round + 1)); watch=on; [[ "${ARM:-}" == *cr8* ]] && [ $((round % 2)) = 0 ] && watch=off; # every other round without the watch, only to compare
  echo "$([ $watch = off ] && echo Y || echo N)" | sudo tee /sys/module/cr8_watch/parameters/off >/dev/null; was="$met $wakes $copies"; before=$(date +%s%N); names="k$round-1 k$round-2 k$round-3"
  # watch5: the longer watch of 5 seconds, set against the one of 250 ms in every other of the first twelve rounds.
  if [[ "${ARM:-}" == *watch5* ]]; then ms=5000; watch=5000; [ $round -le 12 ] && [ $((round % 2)) = 0 ] && { ms=250; watch=250; }; echo $ms | sudo tee /sys/module/cr8_watch/parameters/ms >/dev/null; fi
  for n in $names; do copies=$((copies + 1)); sashcord start ready "$n" > /tmp/said 2>&1; check "$n" "a copy" /tmp/said || continue
    for i in 1 2 3; do wakes=$((wakes + 1)); sashcord sleep "$n" >/dev/null; sleep $i; sashcord wake "$n" > /tmp/said 2>&1; check "$n" "wake $i" /tmp/said || break; done; done; read -r m w c <<< "$was"; echo "$watch $(since "$before") $((met - m)) $((wakes - w + copies - c))" >> "$OUT/rounds.txt"
  for n in $names; do sashcord remove "$n" >/dev/null 2>&1; done; echo "$(date +%T) round $round: $(told)"
  told > "$OUT/compare.txt"; bash "$HERE/scripts/keep.sh" "$OUT" "${ARM:-hunt-kept-1}"
done
told | tee "$OUT/compare.txt"; for w in on off 5000 250; do grep "^$w " "$OUT/rounds.txt" | sort -n -k2 | awk -v w=$w '{t[NR] = $2; silent += $3; all += $4} END {print "watch " w ": " all " wakes and copies, " silent " silent, the middle round of " NR " took " t[int((NR + 1) / 2)] " ms"}'; done | tee -a "$OUT/compare.txt"; echo "left behind: $(vx point list | grep -c asleep) saves, $(vx machine list | grep -c silent) silent machines"
echo "G3 virtax saw a hypervisor inside a machine $( { sudo journalctl --no-pager; sudo find /var/lib/virtax /var/log -type f -size -50M -name '*log*' -exec cat {} + 2>/dev/null; } | grep -ac 'runs a hypervisor of its own') times" | tee -a "$OUT/compare.txt"
[ $wakes -gt 0 ] && [ $((lost + gone)) = 0 ] && [ "$(vx point list | grep -c asleep)" = 0 ]; say $? "H1 $(told)"
whole=yes
