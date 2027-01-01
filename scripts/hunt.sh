# Looks for the restore after which Windows says nothing: results/PASS-WINDOWS.md, "the silent wake". Four groups of AMD computers:
# now (virtax with both changes), noshadow (Windows is shown no shadow stacks), one (one processor instead of two), and filled (all the
# machine's memory is in place before it runs). In each: three copies of one template at once, over and over, and a new template from a
# new Windows after every twelve rounds.
. "$HERE/scripts/helpers.sh"
arm=$(echo "${ARM:-hunt-now-1}" | cut -d- -f2); build=virtax-vmm; cpus=2
case $arm in noshadow | filled) build=virtax-vmm-$arm ;; one) cpus=1 ;; esac
part "W2 the image, onto a disk of virtax's"
sashcord load /mnt/image/windows.raw windows; ok=$?; say $ok "W2 the image is on a disk of virtax's"; [ $ok = 0 ] || exit
use "$HERE/vmm/$build"; only "$HERE/vmm/$build"; say $? "H0 every hypervisor is $build"

restores=0; lost=0; again=0; kept=0
check() { # a copy's name: whether it answers, with the program that ran before the template was taken
  restores=$((restores + 1))
  if answers "$1" 40; then
    in_windows "$1" tasklist /FI "PID eq $pid" | grep -qi ping && return 0
    again=$((again + 1)); echo "  $1 answers, and its program is gone: it started at $(in_windows "$1" powershell -NoProfile -Command '(Get-CimInstance Win32_OperatingSystem).LastBootUpTime.ToString("s")'), now $(date -u +%FT%T)"
    sleep 60; why "$1"; return 1
  fi
  lost=$((lost + 1)); echo "  $1 says nothing"
  if [ $kept -lt 2 ]; then kept=$((kept + 1)); for other in $names; do [ "$other" = "$1" ] || sashcord remove "$other" >/dev/null 2>&1; done; . "$HERE/scripts/asked.sh"; asked "asked-$1.txt" 5; return 2; fi
  return 1
}

part "H1 restores, one after the other"
until=$(($(date +%s) + ${MINUTES:-50} * 60)); round=0; from=0
while [ "$(date +%s)" -lt "$until" ]; do
  if [ $((round % 12)) = 0 ]; then
    from=$((from + 1)); sashcord create windows "first-$from" --memory 2 --cpus $cpus --network "$net" || { echo "  first-$from did not start"; sashcord remove "first-$from"; [ $from -lt 9 ] && continue; break; }
    pid=$(program "first-$from"); sashcord template "first-$from" "ready-$from"; vx machine stop "$(vx machine list | grep -w "first-$from" | id mch)" --force
  fi
  round=$((round + 1)); names="copy-$round-1 copy-$round-2 copy-$round-3"
  timeout 90 node "$HERE/dist/sdk/cli.js" start "ready-$from" $names > /tmp/started 2>&1 || grep -v answers /tmp/started | tail -2
  for n in $names; do check "$n"; [ $? = 2 ] && break; done
  for n in $names; do sashcord remove "$n" >/dev/null 2>&1; done; echo "$(date +%T) round $round: $restores restores, $lost said nothing, $again started again"
  if [ $((round % 4)) = 0 ]; then echo "$arm: $restores restores, $lost said nothing, $again started again (so far)" > "$OUT/compare.txt"; bash "$HERE/scripts/keep.sh" "$OUT" "${ARM:-hunt-now-1}"; fi
done
echo "$arm: $restores restores, $lost said nothing, $again started again" | tee "$OUT/compare.txt"
[ $restores -gt 0 ] && [ $((lost + again)) = 0 ]; say $? "H1 $arm: $restores restores, $lost said nothing, $again started again"
whole=yes
