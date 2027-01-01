# Looks for the restore after which Windows says nothing: results/PASS-WINDOWS.md, "the silent wake". Three groups of AMD computers:
# now (virtax with both changes), plain (KVM without Hyper-V's shortcut for page table flushes), and noflush (Windows is not told to ask
# for its TLB flushes by hypercall). Rounds: three copies of one template at once and a sleep of each, then a new machine and four sleeps.
. "$HERE/scripts/helpers.sh"
arm=$(echo "${ARM:-hunt-now-1}" | cut -d- -f2); build=virtax-vmm; [ "$arm" = noflush ] && build=virtax-vmm-no-flush
if [ "$arm" = plain ]; then
  part "H0 KVM without the shortcut"
  sudo systemctl stop virtax-worker; sudo pkill -x virtax-vmm; sleep 3
  make -s -C "/lib/modules/$(uname -r)/build" M="$HERE/scripts/plain" modules; sudo rmmod kvm_amd; sudo insmod "$HERE/scripts/plain/plain.ko" && sudo dmesg -C && sudo modprobe kvm_amd; sudo dmesg | grep -i kvm
  ! sudo dmesg | grep -q "enlightened NPT TLB flush enabled" && [ -d /sys/module/kvm_amd ] && [ -d /sys/module/plain ]; ok=$?
  say $ok "H0 KVM runs without Hyper-V's shortcut"; sudo systemctl start virtax-worker; sleep 5; [ $ok = 0 ] || exit
fi
part "W2 the image, onto a disk of virtax's"
sashcord load /mnt/image/windows.raw windows; ok=$?; say $ok "W2 the image is on a disk of virtax's"; [ $ok = 0 ] || exit
use "$HERE/vmm/$build"; only "$HERE/vmm/$build"; say $? "H0 every hypervisor is $build"

restores=0; lost=0; again=0
# check NAME WHAT: whether it still answers after a restore, with the program that ran before it.
check() {
  restores=$((restores + 1))
  if answers "$1" 40; then in_windows "$1" tasklist /FI "PID eq $pid" | grep -qi ping && return 0; again=$((again + 1)); echo "  $2: $1 started again"; why "$1"; return 1; fi
  lost=$((lost + 1)); echo "  $2: $1 says nothing"; return 1
}
nap() { sashcord sleep "$1" >/dev/null; sleep "$2"; timeout 30 node "$HERE/dist/sdk/cli.js" wake "$1" >/dev/null 2>&1; }

part "H1 restores, one after the other"
sashcord create windows first --memory 3 --network "$net" || { say 1 "H1 the first machine did not start"; exit; }
pid=$(program first); kept=$pid; sashcord template first ready; vx machine stop "$(vx machine list | grep -w first | id mch)" --force
until=$(($(date +%s) + ${MINUTES:-75} * 60)); round=0
while [ "$(date +%s)" -lt "$until" ]; do
  round=$((round + 1)); pid=$kept; names="copy-$round-1 copy-$round-2 copy-$round-3"
  timeout 90 node "$HERE/dist/sdk/cli.js" start ready $names >/dev/null 2>&1
  for n in $names; do check "$n" "a copy" && nap "$n" 1 && check "$n" "its first sleep"; done
  for n in $names; do sashcord remove "$n" >/dev/null 2>&1; done
  n="new-$round"; if sashcord create windows "$n" --memory 3 --network "$net" >/dev/null; then pid=$(program "$n"); for i in 1 2 3 4; do nap "$n" $i; check "$n" "sleep $i of a new machine" || break; done; else echo "  $n did not start"; fi
  sashcord remove "$n" >/dev/null 2>&1; echo "$(date +%T) round $round: $restores restores, $lost said nothing, $again started again"
done
echo "$arm: $restores restores, $lost said nothing, $again started again" | tee "$OUT/compare.txt"
[ $((lost + again)) = 0 ]; say $? "H1 $arm: $restores restores, $lost said nothing, $again started again"
whole=yes
