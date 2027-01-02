# What windows.sh checks of `sashcord tunnel`, in build-1. The marks are in results/PASS-WINDOWS.md.
opens() { timeout 5 bash -c "exec 3<>/dev/tcp/$1/$2" 2>/dev/null; }
node "$HERE/dist/sdk/cli.js" tunnel build-1 18080:8080 13389:3389 18081:8081 > "$OUT/tunnel.txt" 2>&1 & tunnel=$!
for i in $(seq 20); do [ "$(grep -c '^127' "$OUT/tunnel.txt")" = 3 ] && break; sleep 1; done; cat "$OUT/tunnel.txt"

part "D11 a website in Windows, from outside"
sashcord put "$HERE/windows/page.ps1" build-1 'C:\page.ps1'
in_windows build-1 powershell -NoProfile -Command 'Start-Process powershell -ArgumentList "-NoProfile","-ExecutionPolicy","Bypass","-File","C:\page.ps1" -WindowStyle Hidden'
for i in $(seq 30); do page=$(curl -s -m 10 http://127.0.0.1:18080/ | tr -d '\r'); [ -n "$page" ] && break; sleep 1; done
curl -s -m 10 http://127.0.0.1:18081/; none=$?; echo "the page says $page; a port nothing listens on gave curl's error $none"; tail -2 "$OUT/tunnel.txt"
[ "$page" = BUILD-1 ] && [ $none != 0 ] && grep -q 'nothing in Windows answers on port 8081' "$OUT/tunnel.txt"; say $? "D11 a page served inside Windows opens at an address of this computer's own: $page"

part "D12 much, and many at once"
head -c 200000000 /dev/urandom > /mnt/image/page; sum=$(sha256sum /mnt/image/page | cut -d' ' -f1); sashcord put /mnt/image/page build-1 'C:\data\page.bin'
began=$(date +%s%N); down=$(curl -s -m 300 http://127.0.0.1:18080/file | sha256sum | cut -d' ' -f1); out=$(since "$began")
began=$(date +%s%N); up=$(curl -s -m 300 -T /mnt/image/page -X POST http://127.0.0.1:18080/sum | tr -d '\r\n'); in=$(since "$began")
mkdir -p /tmp/many; for i in $(seq 50); do head -c 1000000 /dev/urandom > "/tmp/many/$i"; done; began=$(date +%s%N)
all=(); for i in $(seq 50); do curl -s -m 120 --data-binary "@/tmp/many/$i" http://127.0.0.1:18080/sum > "/tmp/many/$i.said" & all+=($!); done; wait "${all[@]}"; many=$(since "$began")
right=0; for i in $(seq 50); do [ "$(tr -d '\r\n' < "/tmp/many/$i.said")" = "$(sha256sum "/tmp/many/$i" | cut -d' ' -f1)" ] && right=$((right + 1)); done
echo "$sum here"; echo "$down came out"; echo "$up went in"; echo "$right of 50 right"
[ "$down" = "$sum" ] && [ "$up" = "$sum" ] && [ $right = 50 ]; say $? "D12 200 MB came out through it in $out ms and went in in $in ms, the same, and $right of 50 connections at once were right, after $many ms"

part "D13 Windows' screen, with nothing open to the network"
# The first answer shows that this computer can reach that port at all, so that the second means something.
where=$(address "$m"); in_windows build-1 powershell -NoProfile -Command 'Enable-NetFirewallRule -DisplayGroup "Remote Desktop"'; opens "$where" 3389; open=$?
in_windows build-1 powershell -NoProfile -Command 'Disable-NetFirewallRule -DisplayGroup "Remote Desktop"'; sleep 2; opens "$where" 3389; shut=$?; echo "port 3389 from the network: $open with Windows' firewall open, $shut as Sashcord leaves it (0 is reached)"
sudo apt-get install -y -qq xvfb xdotool imagemagick freerdp3-x11 >/dev/null 2>&1 || sudo apt-get install -y -qq xvfb xdotool imagemagick freerdp2-x11; rdp=$(command -v xfreerdp3 || command -v xfreerdp); echo "$rdp"
Xvfb :7 -screen 0 1280x800x24 >/dev/null 2>&1 & screen=$!; sleep 2
DISPLAY=:7 "$rdp" /v:127.0.0.1:13389 /u:Administrator "/p:$(cat /mnt/image/administrator.txt)" /cert:ignore /size:1280x800 > "$OUT/screen.log" 2>&1 & viewer=$!
look() { DISPLAY=:7 import -window root "$OUT/screen-$1.png"; }
keys() { DISPLAY=:7 xdotool type --delay 80 "$1"; DISPLAY=:7 xdotool key Return; }
sleep 60; look 1; keys 15; sleep 15; look 2; keys 'hostname > C:\typed.txt'; sleep 5; look 3 # 15 leaves the menu Windows Server opens with
typed=$(in_windows build-1 cmd /c 'type C:\typed.txt' | tr -d '\000\n' | grep -o 'BUILD-1'); tail -5 "$OUT/screen.log"; kill $viewer $screen
[ $open = 0 ] && [ $shut != 0 ] && [ "$typed" = BUILD-1 ]; say $? "D13 Windows' own screen opened through it, and what was typed there was done: $typed. From the network its port is shut"

part "D14 the same tunnel after a sleep"
sashcord sleep build-1; sashcord wake build-1; page=$(curl -s -m 20 http://127.0.0.1:18080/ | tr -d '\r'); [ "$page" = BUILD-1 ]; say $? "D14 after a sleep the same tunnel opens the same page: $page"

part "D15 a website in a copy"
sashcord copy build-1 twin; node "$HERE/dist/sdk/cli.js" tunnel twin 18090:8080 > "$OUT/tunnel-twin.txt" 2>&1 & twin=$!; for i in $(seq 90); do grep -q '^127' "$OUT/tunnel-twin.txt" && break; sleep 1; done
page=$(curl -s -m 20 http://127.0.0.1:18090/ | tr -d '\r'); first=$(curl -s -m 20 http://127.0.0.1:18080/ | tr -d '\r')
for i in $(seq 21); do curl -s -o /dev/null -m 20 -w '%{time_starttransfer}\n' -d x http://127.0.0.1:18090/sum; done | sort -n > "$OUT/first-byte.txt"; byte=$(sed -n 11p "$OUT/first-byte.txt"); kill $twin; sashcord remove twin
[ "$page" = TWIN ] && [ "$first" = BUILD-1 ]; say $? "D15 the same page in a copy says $page, and in the first $first. The first byte of an answer came after $byte s, the middle of 21"
m=$(vx machine list | grep -w build-1 | id mch); kill $tunnel; rm -rf /tmp/many
