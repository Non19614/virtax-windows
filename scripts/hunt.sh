# Looks for the wake after which Windows says nothing: results/PASS-WINDOWS.md, "the silent wake". Both times it was the first sleep of
# a machine that had been busy. So: a new machine each round, asleep as soon as it answers, four times, and the next round.
. "$HERE/scripts/helpers.sh"
part "W2 the image, onto a disk of virtax's"
sashcord load /mnt/image/windows.raw windows; ok=$?; say $ok "W2 the image is on a disk of virtax's"; [ $ok = 0 ] || exit
use "$HERE/vmm/${BUILD:-virtax-vmm}"

part "H1 first sleeps, one after the other"
until=$(($(date +%s) + ${MINUTES:-70} * 60)); round=0; slept=0; dumb=0; again=0
while [ "$(date +%s)" -lt "$until" ] && [ $dumb -lt 4 ]; do
  round=$((round + 1)); name="hunt-$round"
  sashcord create windows "$name" --memory 3 --network "$net" || { echo "$name did not start"; silent "$name" "start-$name.txt"; sashcord remove "$name"; continue; }
  # Every second machine is kept busy on both processors.
  [ $((round % 2)) = 0 ] && for i in 1 2; do in_windows "$name" powershell -NoProfile -Command 'Start-Process powershell -ArgumentList "-NoProfile","-Command","while(1){[math]::Sqrt(2)}" -WindowStyle Hidden' ; done
  pid=$(program "$name")
  for i in 1 2 3 4; do
    slept=$((slept + 1)); sashcord sleep "$name" >/dev/null; sleep $((i * 4)); timeout 45 node "$HERE/dist/sdk/cli.js" wake "$name" > /tmp/woke 2>&1; ok=$?; [ $ok = 0 ] && sleep 10
    if [ $ok = 0 ] && in_windows "$name" tasklist /FI "PID eq $pid" | grep -qi ping; then continue; fi
    echo "round $round, sleep $i: $(cat /tmp/woke)"
    if answers "$name" 60; then again=$((again + 1)); echo "  Windows started again"; why "$name"; else dumb=$((dumb + 1)); echo "  Windows says nothing"; silent "$name" "silent-$round-$i.txt"; fi
    break
  done
  sashcord remove "$name" >/dev/null 2>&1; echo "$(date +%T) round $round: $slept sleeps so far, $dumb said nothing, $again started again"
done
[ $((dumb + again)) = 0 ]; say $? "H1 $slept sleeps of $round new machines: $dumb said nothing, $again started again"
whole=yes
