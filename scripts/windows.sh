# The Windows part of runner.sh: it runs inside it, once virtax is up and /mnt/image/windows.raw is built.
. "$HERE/scripts/load.sh"
sashcord() { node "$HERE/dist/sdk/cli.js" "$@"; }
address() { vx machine get "$1" | grep -oE '\b10\.[0-9]+\.[0-9]+\.[0-9]+\b' | head -1; }
since() { echo $((($(date +%s%N) - $1) / 1000000)); }
use() { # a build of virtax's hypervisor, for every machine started from now on
  # The worker keeps one hypervisor started ahead, and a new worker takes over the old one's: it has to go too, or the next machine runs on it.
  for i in $(vx machine list | awk '/running/ {print $1}'); do vx machine stop "$i" --force; vx machine wait "$i" stopped; done
  sudo systemctl stop virtax-worker; sudo pkill -x virtax-vmm; sleep 1; pgrep -x virtax-vmm && echo "an old hypervisor is still there"
  sudo install -m 755 "$1" /usr/local/bin/virtax-vmm; sudo systemctl start virtax-worker; sleep 5
  for i in $(seq 30); do vx node list 2>/dev/null | grep -q worker-0 && break; sleep 2; done; vx node list
}
only() { # a build: whether every hypervisor that runs is this one
  local want got; want=$(sha256sum "$1" | cut -d' ' -f1); got=$(for i in $(pgrep -x virtax-vmm); do sudo sha256sum "/proc/$i/exe" | cut -d' ' -f1; done | sort | uniq -c); echo "$want is wanted, and these run:"; echo "$got"
  [ "$(echo "$got" | awk '{print $2}')" = "$want" ]
}
answers() { # name, seconds: whether Windows in it answers Sashcord
  local end=$(($(date +%s) + $2)); while [ "$(date +%s)" -lt "$end" ]; do sashcord exec "$1" -- hostname </dev/null >/dev/null 2>&1 && return 0; sleep 0.5; done; return 1
}
start() { # name, seconds: starts Windows from a new copy of the image, in $m
  local d; d=$(vx disk copy "$win" --name "$1" | id dsk); began=$(date +%s%N)
  m=$(vx machine create "$d" --kind efi --name "$1" --cpus 2 --memory 3G --net "eth0=$net" | tee /dev/stderr | id mch); vx machine wait "$m" running
  watch "$m" "$2" "$OUT/$1-console.txt" & answers "$1" "$2"
}
in_windows() { local name=$1; shift; sashcord exec "$name" -- "$@" </dev/null 2>&1 | tr -d '\r'; }
vx host-service list

sudo cp /usr/local/bin/virtax-vmm "$HERE/vmm/released"

part "W0 as virtax is released"
start as-released 120; ok=$?; took=$(since "$began"); only "$HERE/vmm/released" && [ $ok != 0 ]; say $? "W0 on the hypervisor as released, Windows does not start (no answer in $took ms)"

part "F1 with the change and Hyper-V's timers"
use "$HERE/vmm/virtax-vmm-timers"; start with-timers 180; timers=$?; took=$(since "$began"); only "$HERE/vmm/virtax-vmm-timers"; mine=$?
echo "F1 with the timers: $([ $timers = 0 ] && echo "it answered after $took ms" || echo "no answer in $took ms"), on that build: $([ $mine = 0 ] && echo yes || echo no)" | tee "$OUT/timers.txt"
tail -c 300 "$OUT/with-timers-console.txt" | tr -d '\000\033'

part "W3 Windows on virtax, with the change"
build="$HERE/vmm/virtax-vmm"; use "$build"; start build-1 300; ok=$?; took=$(since "$began")
if [ $ok != 0 ] && [ $timers = 0 ]; then echo "without the timers it does not start, and with them it does: the rest runs with them"; build="$HERE/vmm/virtax-vmm-timers"; use "$build"; vx machine remove "$m"; start build-1 300; ok=$?; took=$(since "$began"); fi
only "$build" && [ $ok = 0 ]; ok=$?
say $ok "W3 Windows started on virtax with $(basename "$build") and answered Sashcord ($took ms)"
tail -c 1000 "$OUT/build-1-console.txt" | tr -d '\000\033'; sudo tail -20 /var/lib/virtax/services/host/sashcord/log; vx machine list
if [ $ok != 0 ]; then
  echo "from the host, the service says: $(curl -s -m 5 http://10.64.255.200/me)"; . "$HERE/scripts/asked.sh"; asked stuck.txt 5; head -40 "$OUT/stuck.txt"; exit
fi

part "D1 a command"
in_windows build-1 powershell -NoProfile -Command '"$(whoami) on $(hostname), $((Get-CimInstance Win32_OperatingSystem).Caption)"' | tee "$OUT/command.txt"
sashcord exec build-1 -- cmd /c 'exit 7' </dev/null; code=$?; echo "exit code $code"
[ "$(in_windows build-1 hostname)" = BUILD-1 ] && [ $code = 7 ] && grep -qi 'nt authority\\system on BUILD-1' "$OUT/command.txt"; say $? "D1 a command runs in Windows, which has its machine's name: $(cat "$OUT/command.txt")"

part "D2 files"
head -c 200000000 /dev/urandom > /mnt/image/file; sum=$(sha256sum /mnt/image/file | cut -d' ' -f1)
began=$(date +%s%N); sashcord put /mnt/image/file build-1 'C:\data\a new folder\file.bin' && in=$(since "$began")
inside=$(in_windows build-1 powershell -NoProfile -Command '(Get-FileHash "C:\data\a new folder\file.bin").Hash.ToLower()')
began=$(date +%s%N); sashcord get build-1 'C:\data\a new folder\file.bin' /mnt/image/back && out=$(since "$began")
echo "$sum here"; echo "$inside in Windows"; [ "$sum" = "$inside" ] && cmp /mnt/image/file /mnt/image/back; say $? "D2 a file of 200 MB went into Windows in $in ms and came out in $out ms, the same"

part "D3 a copy of it while it runs"
pid=$(in_windows build-1 powershell -NoProfile -Command '(Start-Process ping -ArgumentList "-t","127.0.0.1" -WindowStyle Hidden -PassThru).Id'); echo "a program runs in the first, as $pid"
began=$(date +%s%N); sashcord template build-1 ready; kept=$(since "$began")
began=$(date +%s%N); sashcord start ready copy-1; took=$(since "$began")
first=$(in_windows build-1 hostname); second=$(in_windows copy-1 hostname); same=$(in_windows copy-1 powershell -NoProfile -Command "(Get-Process -Id $pid).ProcessName")
echo "the first is $first at $(address "$m"), the copy is $second, and $pid in it is $same"; in_windows copy-1 cmd /c 'type C:\Sashcord\sashcord.log'; in_windows copy-1 ipconfig
[ "$first" = BUILD-1 ] && [ "$second" = COPY-1 ] && [ "$same" = PING ]; say $? "D3 a copy of the running Windows has a name of its own and the first one's running program (kept in $kept ms, copy ready after $took ms)"

part "D4 asleep for a minute, and awake"
sashcord sleep build-1; sleep 60; sashcord wake build-1 | tee "$OUT/wake.txt"
said=$(in_windows build-1 powershell -NoProfile -Command '[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()'); off=$((said - $(date +%s%3N))); echo "its clock is $off ms from this computer's"
still=$(in_windows build-1 powershell -NoProfile -Command "(Get-Process -Id $pid).ProcessName"); in_windows build-1 cmd /c 'type C:\Sashcord\sashcord.log'
[ "${off#-}" -lt 2000 ] && [ "$still" = PING ]; say $? "D4 Windows slept, and woke with its program and the right time: $(cat "$OUT/wake.txt")"

part "D5 no way out"
c=$(vx machine list | grep copy-1 | id mch); vx machine egress "$c" eth0 --none
in_windows copy-1 powershell -NoProfile -Command '$t = New-Object Net.Sockets.TcpClient; try { if ($t.ConnectAsync("1.1.1.1", 443).Wait(5000)) { "out" } else { "shut in" } } catch { "shut in" }' | tee "$OUT/shut.txt"
grep -q 'shut in' "$OUT/shut.txt"; say $? "D5 Sashcord works in a Windows that can reach nothing else"

part "D6 others are refused"
d=$(vx disk copy "$(vx disk list | grep -w small | id dsk)" --name stranger | id dsk); s=$(vx machine create "$d" --name stranger --net "eth0=$net" -- sleep 600 | id mch); vx machine wait "$s" running
other=$(vx machine exec "$s" --no-terminal -- wget -S -qO- "http://10.64.255.200/machines/$m" 2>&1); echo "$other"; echo "$other" | grep -q 403; say $? "D6 another machine may not ask Sashcord for anything"
vx machine stop "$s" --force; vx machine stop "$c" --force; vx machine stop "$m" --force

part "D7 three at once"
began=$(date +%s%N); sashcord start ready three-1 three-2 three-3 | tee "$OUT/three.txt"; all=$(since "$began"); names=$(for i in 1 2 3; do in_windows three-$i hostname; done | tr '\n' ' '); echo "$names"; sashcord list; free -m
[ "$names" = "THREE-1 THREE-2 THREE-3 " ]; say $? "D7 three Windows machines from one template, each with its own name, after $all ms"
for i in 1 2 3; do vx machine stop "$(vx machine list | grep three-$i | id mch)" --force; done

part "W6 Linux is as it was"
d=$(vx disk copy "$disk" --name debian-2 | id dsk); m=$(vx machine create "$d" --kind efi --name debian-2 --cpus 2 --memory 2G --net "eth0=$net" | id mch); vx machine wait "$m" running
watch "$m" 120 "$OUT/debian-2-console.txt" & for i in $(seq 120); do grep -aq 'login:' "$OUT/debian-2-console.txt" 2>/dev/null && break; sleep 1; done
grep -aq 'login:' "$OUT/debian-2-console.txt"; say $? "W6 Debian still starts with the change"
