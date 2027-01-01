# What does a processor get in the first moments after it is put back? results/PASS-WINDOWS.md, "the first moments". Three copies of one template at
# once, over and over, on AMD, with every interrupt and every exit written down from before the copies start until they answer.
. "$HERE/scripts/helpers.sh"
part "W2 the image, onto a disk of virtax's"
sashcord load /mnt/image/windows.raw windows; ok=$?; say $ok "W2 the image is on a disk of virtax's"; [ $ok = 0 ] || exit
use "$HERE/vmm/virtax-vmm-watch"; only "$HERE/vmm/virtax-vmm-watch"; say $? "H0 every hypervisor is the one that writes down"
T=/sys/kernel/tracing; raw=/mnt/image/first.txt
record() { # the first of it is kept, and not the last
  sudo sh -c "echo 0 > $T/tracing_on; echo 0 > $T/options/overwrite; echo 65536 > $T/buffer_size_kb; echo > $T/trace; for e in kvm_exit kvm_entry kvm_inj_virq kvm_eoi kvm_pv_eoi kvm_apic_accept_irq kvm_apic kvm_apic_ipi kvm_page_fault kvm_inj_exception kvm_mmio kvm_msr; do echo 1 > $T/events/kvm/\$e/enable; done; echo 1 > $T/tracing_on"; }
said() { sudo sh -c "grep -H 'watch' /run/virtax/vmm/*.log /run/virtax/*/*.log 2>/dev/null" | sed 's/\x1b\[[0-9;]*m//g' | grep -E 'put back|kept' | sort -u; }
keep() { # a name for it, a hypervisor's pid: the first moments of each of its processors
  for thread in $(ls "/proc/$2/task"); do name=$(cat "/proc/$2/task/$thread/comm"); case $name in virtax-cpu*) grep -E -- "-$thread +\[" $raw | head -${3:-40000} | gzip > "$OUT/$1-${name##*-}.txt.gz" ;; esac; done; }
restores=0; lost=0; again=0; healthy=0
part "H1 restores, one after the other"
until=$(($(date +%s) + ${MINUTES:-60} * 60)); round=0; from=0
while [ "$(date +%s)" -lt "$until" ]; do
  if [ $((round % 12)) = 0 ]; then
    from=$((from + 1)); sashcord create windows "first-$from" --memory 2 --cpus "${CPUS:-2}" --network "$net" || { echo "  first-$from did not start"; sashcord remove "first-$from"; [ $from -lt 9 ] && continue; break; }
    pid=$(program "first-$from"); sashcord template "first-$from" "ready-$from"; vx machine stop "$(vx machine list | grep -w "first-$from" | id mch)" --force
  fi
  round=$((round + 1)); names="copy-$round-1 copy-$round-2 copy-$round-3"; record
  timeout 90 node "$HERE/dist/sdk/cli.js" start "ready-$from" $names > /tmp/started 2>&1 || grep -v answers /tmp/started | tail -2
  sleep 1; sudo sh -c "echo 0 > $T/tracing_on"
  [ $round = 1 ] && { said | tee "$OUT/first-said.txt" | head -4 | cut -c1-600; [ -s "$OUT/first-said.txt" ]; ok=$?; say $ok "H2 what each processor was put back with can be read"; [ $ok = 0 ] || { sudo ls -lR /run/virtax | head -40; exit; }; }
  bad=
  for n in $names; do restores=$((restores + 1))
    if ! answers "$n" 40; then lost=$((lost + 1)); bad="$n silent"; echo "  $n says nothing"; break; fi
    in_windows "$n" tasklist /FI "PID eq $pid" | grep -qi ping || { again=$((again + 1)); bad="$n again"; echo "  $n started again"; break; }
  done
  if [ -n "$bad" ] || [ $healthy = 0 ]; then
    [ -n "$bad" ] || bad="copy-$round-1 healthy"; set -- $bad; all=$(pgrep -x virtax-vmm | tr '\n' ' '); sudo cat $T/trace > $raw; said > "$OUT/$2-$1-said.txt"
    for other in $names; do [ "$other" = "$1" ] || sashcord remove "$other" >/dev/null 2>&1; done; sleep 4
    # Every machine of the round is kept, and this one is told by its being the last that runs.
    left=$(pgrep -x virtax-vmm | tr '\n' ' '); echo "of $all these are left: $left" | tee -a "$OUT/$2-$1-said.txt"
    for p in $left; do keep "$2-$1-$p" "$p"; done
    if [ "$2" != healthy ] && [ "$(echo "$left" | wc -w)" = 1 ]; then # its state now, as it stands
      m=$(vx machine list | grep -w "$1" | id mch); (for i in $(seq 200); do said | grep -w kept; sleep 0.1; done | sort -u >> "$OUT/$2-$1-said.txt") & vx machine hibernate "$m" >/dev/null; wait $!; fi
    [ "$2" = healthy ] && healthy=1
    told="watch: $restores restores, $lost said nothing, $again started again (so far)"; echo "$told" > "$OUT/compare.txt"; bash "$HERE/scripts/keep.sh" "$OUT" "${ARM:-hunt-watch-1}"
  fi
  for n in $names; do sashcord remove "$n" >/dev/null 2>&1; done; echo "$(date +%T) round $round: $restores restores, $lost said nothing, $again started again"
done
echo "watch: $restores restores, $lost said nothing, $again started again" | tee "$OUT/compare.txt"; say 0 "H1 $(cat "$OUT/compare.txt")"
whole=yes
