# The demo film's commands, run for real and written down as they came, each with its timing: out/film/NN.out and NN.time.
. "$HERE/scripts/helpers.sh"
sudo cp /usr/local/bin/virtax-vmm "$HERE/vmm/released"; printf '#!/bin/sh\nexec node %s/dist/sdk/cli.js "$@"\n' "$HERE" | sudo tee /usr/local/bin/sashcord >/dev/null; sudo chmod +x /usr/local/bin/sashcord; unset -f sashcord
mkdir -p "$OUT/film"; n=0; export TERM=xterm-256color COLUMNS=100 LINES=30 net
shown() { # a command line: run in a terminal, and kept with its timing
  n=$((n + 1)); local f; f="$OUT/film/$(printf %02d $n)"; echo "$1" > "$f.cmd"; echo; echo "\$ $1"
  script -qfe -c "stty cols 100 rows 30; cd '$HERE'; $1" -O "$f.out" -T "$f.time" </dev/null; local code=$?; echo "$code" > "$f.code"; return $code; }
part "W2 the image"; sashcord load /mnt/image/windows.raw windows; say $? "W2 the image is on a disk of virtax's"
export DISK; DISK=$(vx disk copy "$(vx disk list | grep -w windows | id dsk)" --name as-released | id dsk)
part "as released"
shown 'vx machine create $DISK --kind efi --name as-released --cpus 2 --memory 3G --net eth0=$net'; m=$(vx machine list | grep as-released | id mch); vx machine wait "$m" running
watch "$m" 30 "$OUT/film/console.txt"; cat -v "$OUT/film/console.txt" | tail -5
shown 'timeout 120 sashcord exec as-released -- hostname || echo "no answer in 120 seconds"'; shown 'vx machine list'
part "changed"
use "$HERE/vmm/virtax-vmm"
shown 'time sashcord create windows build-1 --memory 3 --network $net'; ok=$?; say $ok "one command started Windows"; [ $ok = 0 ] || exit
shown 'sashcord exec build-1 -- powershell -NoProfile "(Get-CimInstance Win32_OperatingSystem).Caption; hostname; whoami"'
pid=$(program build-1); export pid
shown 'sashcord exec build-1 -- tasklist /FI "IMAGENAME eq ping.exe"'
shown 'sashcord template build-1 ready'
shown 'time sashcord start ready test-1 test-2 test-3'
shown 'for i in 1 2 3; do sashcord exec test-$i -- cmd /c "hostname & tasklist /NH /FI \"IMAGENAME eq ping.exe\""; done'
for i in 1 2 3; do sashcord remove "test-$i"; done
shown 'sashcord sleep build-1; sleep 60; time sashcord wake build-1'
shown 'sashcord exec build-1 -- tasklist /FI "IMAGENAME eq ping.exe"'
shown 'sashcord sleep build-1; node scripts/silence.mjs wake build-1'
shown 'sashcord exec build-1 -- tasklist /FI "IMAGENAME eq ping.exe"'
shown 'sashcord sleep build-1; AGAIN=1 node scripts/silence.mjs wake build-1'
shown 'sashcord exec build-1 -- tasklist /FI "IMAGENAME eq ping.exe"'
shown 'time sashcord run ready -- powershell -NoProfile "\"hello from $(hostname)\""'
shown 'sashcord metrics | grep -v "^#"'
say 0 "the film's commands were written down"; whole=yes
