# The demo film's commands, run for real and written down as they came, each with its timing: out/film/NN.out and NN.time.
. "$HERE/scripts/helpers.sh"
sudo cp /usr/local/bin/virtax-vmm "$HERE/vmm/released"; printf '#!/bin/sh\nexec node %s/dist/sdk/cli.js "$@"\n' "$HERE" | sudo tee /usr/local/bin/sashcord >/dev/null; sudo chmod +x /usr/local/bin/sashcord; unset -f sashcord
mkdir -p "$OUT/film"; n=0; export TERM=xterm-256color COLUMNS=100 LINES=30 net
shown() { # a command line: run in a terminal, and kept with its timing
  n=$((n + 1)); local f; f="$OUT/film/$(printf %02d $n)"; echo "$1" > "$f.cmd"; echo; echo "\$ $1"
  timeout 900 script -qfe -c "stty cols 100 rows 30; cd '$HERE'; $1" -O "$f.out" -T "$f.time" </dev/null; local code=$?; echo "$code" > "$f.code"; return $code; }
if [ "$WINDOWS" = 11 ]; then
  part "W2 the image"; sashcord load /mnt/image/windows.raw windows-11; say $? "W2 the image is on a disk of virtax's"; use "$HERE/vmm/virtax-vmm"
  shown 'sashcord create windows-11 pc-1 --memory 4 --network $net'; say $? "one command started Windows 11"
  shown 'sashcord exec pc-1 -- powershell -NoProfile "(Get-CimInstance Win32_OperatingSystem).Caption; Get-Tpm | Format-List TpmPresent, TpmReady; Write-Host -NoNewline Secure Boot is on:; Confirm-SecureBootUEFI"'; say $? "its TPM was asked"
  sleep 60; sashcord put "$HERE/windows/tpm.ps1" pc-1 'C:\tpm.ps1'; shown 'sashcord exec pc-1 -- powershell -NoProfile -ExecutionPolicy Bypass -File C:/tpm.ps1 make'; say $? "a key was made"
  shown 'sashcord copy pc-1 pc-2'; say $? "a copy answers"; shown 'sashcord exec pc-2 -- powershell -NoProfile -ExecutionPolicy Bypass -File C:/tpm.ps1 ask; sashcord exec pc-2 -- hostname'; say $? "the copy was asked"
  say 0 "the film's commands were written down"; whole=yes; exit
fi
part "W2 the image"; sashcord load /mnt/image/windows.raw windows; say $? "W2 the image is on a disk of virtax's"
export DISK; DISK=$(vx disk copy "$(vx disk list | grep -w windows | id dsk)" --name as-released | id dsk)
part "as released"
shown 'vx machine create $DISK --kind efi --name as-released --cpus 2 --memory 3G --net eth0=$net'; m=$(vx machine list | grep as-released | id mch); vx machine wait "$m" running
watch "$m" 30 "$OUT/film/console.txt"; cat -v "$OUT/film/console.txt" | tail -5
answers as-released 1 && { say 1 "as released it answered"; exit; }; shown 'sleep 120; sashcord exec as-released -- hostname'; shown 'vx machine list'
part "changed"
use "$HERE/vmm/virtax-vmm"
shown 'time sashcord create windows build-1 --memory 3 --network $net'; ok=$?; say $ok "one command started Windows"; [ $ok = 0 ] || exit
shown 'sashcord exec build-1 -- powershell -NoProfile "(Get-CimInstance Win32_OperatingSystem).Caption; hostname; whoami"'
pid=$(program build-1); export pid
shown 'sashcord exec build-1 -- tasklist /FI "IMAGENAME eq ping.exe"'
shown 'sashcord template build-1 ready'
shown 'time sashcord start ready test-1 test-2 test-3'
shown 'for i in 1 2 3; do sashcord exec test-$i -- powershell -NoProfile "hostname; (Get-Process ping).Id"; done'
for i in 1 2 3; do sashcord remove "test-$i"; done
shown 'sashcord sleep build-1; sleep 60; time sashcord wake build-1'
shown 'sashcord exec build-1 -- tasklist /FI "IMAGENAME eq ping.exe"'
shown 'sashcord sleep build-1; node scripts/silence.mjs wake build-1'
shown 'sashcord exec build-1 -- tasklist /FI "IMAGENAME eq ping.exe"'
shown 'sashcord sleep build-1; AGAIN=1 node scripts/silence.mjs wake build-1'
shown 'sashcord exec build-1 -- tasklist /FI "IMAGENAME eq ping.exe"'
sashcord put "$HERE/windows/page.ps1" build-1 'C:\page.ps1'; in_windows build-1 powershell -NoProfile -Command 'Start-Process powershell -ArgumentList "-NoProfile","-ExecutionPolicy","Bypass","-File","C:\page.ps1" -WindowStyle Hidden'; sleep 15
shown '(sashcord tunnel build-1 18080:8080 & sleep 6; curl -s http://127.0.0.1:18080/; echo; kill %1)'
shown 'time sashcord run ready -- hostname'
shown 'sashcord metrics | grep -v "^#"'
say 0 "the film's commands were written down"; whole=yes
