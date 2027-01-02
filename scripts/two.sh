# A running Windows, moved between two virtax servers. runner.sh runs it, with the image built, in place of its own R2 and R3. The second
# server is a virtual machine on the same computer, so a Windows there is three levels deep. The marks are in results/PASS-WINDOWS.md.
here=192.168.77.1; control=192.168.77.3; there=192.168.77.2; user=$USER; card=$(ip route get 1.1.1.1 | grep -oP 'dev \K\S+')
on() { ssh -o BatchMode=yes -o ConnectTimeout=5 "$user@$there" "$@"; }
mkdir -p ~/.ssh && chmod 700 ~/.ssh; [ -f ~/.ssh/id_ed25519 ] || ssh-keygen -q -t ed25519 -N '' -f ~/.ssh/id_ed25519
cat ~/.ssh/id_ed25519.pub >> ~/.ssh/authorized_keys; chmod 600 ~/.ssh/authorized_keys; chmod go-w ~

part "T0 a second server, and storage both reach"
sudo apt-get update -qq; sudo apt-get install -y -qq openssh-server qemu-system-x86 cloud-image-utils qemu-utils >/dev/null; for p in headers modules-extra; do sudo apt-get install -y -qq "linux-$p-$kernel" >/dev/null 2>&1; done; sudo systemctl start ssh
sudo ip link add two type bridge; sudo ip addr add $here/24 dev two; sudo ip addr add $control/24 dev two; sudo ip link set two up; sudo ip tuntap add two0 mode tap; sudo ip link set two0 master two up
sudo sysctl -qw net.ipv4.ip_forward=1; sudo iptables -t nat -A POSTROUTING -s 192.168.77.0/24 ! -d 192.168.77.0/24 -j MASQUERADE; sudo iptables -I FORWARD -i two -j ACCEPT; sudo iptables -I FORWARD -o two -j ACCEPT; sudo iptables -I INPUT -i two -j ACCEPT
truncate -s 256G /mnt/image/pool; loop=$(sudo losetup -f --show --direct-io=on /mnt/image/pool 2>/dev/null || sudo losetup -f --show /mnt/image/pool); nguid=5a5bc0fd000040008000000000000001
sudo modprobe nvmet; sudo modprobe nvmet-tcp; sudo modprobe nvme-tcp; mountpoint -q /sys/kernel/config || sudo mount -t configfs none /sys/kernel/config
sudo bash -ec 'c=/sys/kernel/config/nvmet; s=nqn.2027-01.sashcord:pool; mkdir -p $c/subsystems/$s/namespaces/1 $c/ports/1; echo 1 > $c/subsystems/$s/attr_allow_any_host; echo -n '"$loop"' > $c/subsystems/$s/namespaces/1/device_path
  echo '"$nguid"' > $c/subsystems/$s/namespaces/1/device_nguid; echo 1 > $c/subsystems/$s/namespaces/1/enable; echo tcp > $c/ports/1/addr_trtype; echo ipv4 > $c/ports/1/addr_adrfam; echo '"$here"' > $c/ports/1/addr_traddr; echo 4420 > $c/ports/1/addr_trsvcid; ln -s $c/subsystems/$s $c/ports/1/subsystems/$s'
ss -Hltn | grep 4420; ok=$?
curl -fsSL --retry 3 -o /mnt/image/second.img https://cloud-images.ubuntu.com/releases/26.04/release/ubuntu-26.04-server-cloudimg-amd64.img; qemu-img resize -q /mnt/image/second.img 90G # virtax keeps 20 GiB of a worker free
cat > /tmp/user-data <<C
#cloud-config
hostname: second
users: [{ name: $user, sudo: "ALL=(ALL) NOPASSWD:ALL", shell: /bin/bash, ssh_authorized_keys: ["$(cat ~/.ssh/id_ed25519.pub)"] }]
C
printf 'version: 2\nethernets: { a: { match: { macaddress: "52:54:00:77:00:02" }, set-name: eth0, addresses: [%s/24], routes: [{ to: default, via: %s }], nameservers: { addresses: [1.1.1.1] } } }\n' $there $here > /tmp/network
echo "instance-id: second" > /tmp/meta-data; cloud-localds --network-config=/tmp/network /tmp/seed.iso /tmp/user-data /tmp/meta-data
sudo qemu-system-x86_64 -name second -machine q35,accel=kvm -cpu host,migratable=off,+invtsc -smp 4 -m 7G -drive if=virtio,file=/mnt/image/second.img,cache=unsafe,discard=unmap -drive if=virtio,format=raw,file=/tmp/seed.iso \
  -netdev tap,id=n,ifname=two0,script=no,downscript=no -device virtio-net-pci,netdev=n,mac=52:54:00:77:00:02 -display none -serial "file:$OUT/second.txt" -daemonize
for i in $(seq 90); do ssh-keyscan -H $there 2>/dev/null > /tmp/keys; [ -s /tmp/keys ] && break; sleep 2; done; { cat /tmp/keys; ssh-keyscan -H $here 2>/dev/null; ssh-keyscan -H $control 2>/dev/null; } >> ~/.ssh/known_hosts
on 'cloud-init status --wait >/dev/null 2>&1; uname -r; ls -l /dev/kvm; grep -m1 "model name" /proc/cpuinfo; free -m | head -2; echo "its clock is $(cat /sys/devices/system/clocksource/clocksource0/current_clocksource)"; sudo apt-get update -qq; for p in headers modules-extra; do sudo apt-get install -y -qq linux-$p-$(uname -r) >/dev/null 2>&1; done; sudo modprobe nvme-tcp && echo nvme' | tee "$OUT/there.txt"; grep -q '/dev/kvm' "$OUT/there.txt"; say $((ok + $?)) "T0 a second server runs, with KVM of its own, and storage is served to both"
grep -q '/dev/kvm' "$OUT/there.txt" || { tail -40 "$OUT/second.txt"; exit; }

part "T1 one cluster of two servers"
mkdir -p ~/one && cd ~/one; curl -fsSL https://storage.googleapis.com/virtax-releases/install-virtax-install.sh | sh >/dev/null
worker() { printf '[[worker]]\nname = "%s"\nssh = "%s"\nat = "%s"\noutside = "%s"\nspare = 1\n[worker.storage.target]\nhost_nqn = "nqn.2027-01.sashcord:%s"\nhost_id = "%s"\n' "$1" "$user@$2" "$2" "$3" "$1" "$(cat /proc/sys/kernel/random/uuid)"; }
cat > cluster.toml <<T
[release]
url = "https://storage.googleapis.com/virtax-releases"
version = "0.1.30"
[cluster]
name_servers = ["1.1.1.1", "8.8.8.8"]
[[cluster.host_services]]
name = "sashcord"
at = "10.64.255.200"
image = "$SASHCORD"
[cluster.worker]
put_away = { file = "/var/lib/virtax/put-away", size = "12GiB" }
[cluster.worker.storage]
local = "/var/lib/virtax/storage"
[cluster.worker.storage.target]
paths = ["$here:4420"]
subsystem = "nqn.2027-01.sashcord:pool"
[cluster.worker.storage.pools.shared]
nguid = "$nguid"
[[control]]
name = "ctl-0"
ssh = "$user@$control"
at = "$control"
$(worker worker-0 $here "$card")
$(worker worker-1 $there eth0)
T
./virtax-install up cluster.toml 2>&1 | tee "$OUT/install.log"; ok=${PIPESTATUS[0]}
curl -fsSL https://storage.googleapis.com/virtax-releases/install-vx.sh | sh >/dev/null; export PATH="$HOME/.local/bin:$PATH"
VIRTAX_API="$control"; VIRTAX_API_KEY="$(cat .virtax-state/api-key)"; export VIRTAX_API VIRTAX_API_KEY; echo "::add-mask::$VIRTAX_API_KEY"
vx node list | tee "$OUT/nodes.txt"; [ "$ok" = 0 ] && grep -q worker-0 "$OUT/nodes.txt" && grep -q worker-1 "$OUT/nodes.txt"; ok=$?; say $ok "T1 virtax runs on both, as one cluster"; [ $ok = 0 ] || exit
id() { grep -oE "$1_[0-9a-z]+" | head -1; }; watch() { :; }
. "$HERE/scripts/helpers.sh"
where() { vx machine get "$1" | sed -n 's/^ *Worker: *\(worker-[01]\).*/\1/p'; } # that line and no other: a move that was called off names the other worker too
move() { timeout 900 vx machine move "$1" --to "$2" --wait 2>&1; } # and it says whether it was done
net=$(vx network create --name try | id net)
firmware=$(ls "$HERE/vmm/CLOUDHV.fd" 2>/dev/null); bash "$HERE/scripts/install-vmm.sh" "$HERE/vmm/virtax-vmm" $firmware
scp -q "$HERE/vmm/virtax-vmm" $firmware "$HERE/scripts/install-vmm.sh" "$user@$there:"; on "bash install-vmm.sh ./virtax-vmm ${firmware:+./CLOUDHV.fd}"; sleep 10; vx node list

part "T2 a small Linux machine, there and back"
disk=$(vx disk from-image docker.io/library/busybox:1.37 --name small | id dsk); timeout 300 vx disk wait "$disk"
vx node drain worker-0; m=$(vx machine create "$disk" --name client --net "eth0=$net" -- sleep 100000 | tee /dev/stderr | id mch); timeout 120 vx machine wait "$m" running; vx node undrain worker-0; a=$(where "$m")
move "$m" worker-0 | tail -6; moved=${PIPESTATUS[0]}; sleep 5; b=$(where "$m"); echo "$a, then $b"; [ $moved = 0 ] && [ "$a" = worker-1 ] && [ "$b" = worker-0 ]; ok=$?
on 'sudo journalctl -u "virtax-*" --no-pager -n 3000; sudo dmesg | tail -60; free -m; df -h /' > "$OUT/second.log" 2>&1; vx machine get "$m"; grep -iE "WARN|ERROR" "$OUT/second.log" | tail -25 | cut -c1-500
say $ok "T2 a small machine moved from $a to $b while it ran"; client=$m; [ $ok = 0 ] || exit

part "T5 Windows made on the second server, and moved to the first as it starts"
vx node drain worker-1 # the image is written from the first server, which is far faster than from the second
sashcord load /mnt/image/windows.raw windows; rm -f /mnt/image/windows.raw; vx node undrain worker-1; vx node drain worker-0
# A machine is shown the processor of the server it is made on, and may go only where all of that is there. The second server, a virtual
# machine, has a little less than the first. So Windows is made there, and goes to the first while its firmware still runs.
began=$(date +%s%N); sashcord create windows pc --memory 3 --network "$net" & making=$!
for i in $(seq 300); do m=$(vx machine list | grep -w pc | id mch); [ -n "$m" ] && break; sleep 0.2; done; timeout 60 vx machine wait "$m" running | tail -1; vx node undrain worker-0; sleep 2; move "$m" worker-0 | tail -5; wait $making; ok=$?; took=$(since "$began")
m=$(vx machine list | grep -w pc | id mch); a=$(where "$m"); [ $ok = 0 ] && [ "$a" = worker-0 ]; ok=$?; say $ok "T5 Windows, made on worker-1, finished its start on $a and answered ($took ms)"; [ $ok = 0 ] || exit
pid=$(program pc); sashcord put "$HERE/windows/count.ps1" pc 'C:\count.ps1'; in_windows pc netsh advfirewall firewall add rule name=count dir=in action=allow protocol=TCP localport=7000
in_windows pc powershell -NoProfile -Command 'Start-Process powershell -ArgumentList "-NoProfile","-ExecutionPolicy","Bypass","-File","C:\count.ps1" -WindowStyle Hidden'; sleep 15; at=$(address "$m")
timeout 1800 vx machine exec "$client" --no-terminal -- nc "$at" 7000 > "$OUT/count.txt" 2>/dev/null & sleep 15

# goes TO MARK: moves it there while it runs, and looks at everything.
goes() {
  local from lines longest still name off moved took b; from=$(where "$m"); echo "before: $(tail -1 "$OUT/count.txt")"; sed '$d' "$OUT/count.txt" | tr -d '\r' | tail -1 | cut -d' ' -f1 > /tmp/first
  began=$(date +%s%N); move "$m" "$1" | tee "$OUT/move-$2.txt" | tail -8; moved=${PIPESTATUS[0]}; took=$(since "$began"); b=$(where "$m"); sleep 30; echo "after: $(tail -1 "$OUT/count.txt")"
  # One that is silent for now: does it come to itself? The mark is not changed by it.
  answers pc 1 || { for i in $(seq 30); do answers pc 10 && { echo "silent at first, it answered $(since "$began") ms after the move began" | tee -a "$OUT/compare.txt"; break; }; done; }
  read -r lines longest < <(tr -d '\r' < "$OUT/count.txt" | sed '$d' | awk -v f="$(cat /tmp/first)" '$1 < f {next} got {gap = $2 - last; if (gap > most) most = gap; if ($1 != n + 1) broken = 1} {got++; n = $1; last = $2} END {print (broken ? "broken" : got), most + 0}')
  still=$(timeout 200 node "$HERE/dist/sdk/cli.js" exec pc -- powershell -NoProfile -Command "(Get-Process -Id $pid).ProcessName" </dev/null 2>&1 | tr -d '\r'); name=$(timeout 100 node "$HERE/dist/sdk/cli.js" exec pc -- hostname </dev/null 2>&1 | tr -d '\r'); off=$(sashcord_off)
  echo "on $b after $took ms, and virtax's own answer was $moved; $lines words in a row over one connection, the longest gap $longest ms; program $still; name $name; clock $off ms off"
  [ "$moved" = 0 ] && [ "$from" != "$b" ] && [ "$b" = "$1" ] && [ "$still" = PING ] && [ "$name" = PC ] && [ "$lines" != broken ] && [ "${lines:-0}" -gt 60 ] && [[ $off =~ ^-?[0-9]+$ ]] && [ "${off#-}" -lt 2000 ]; say $? "$2 a running Windows moved from $from to $b in $took ms. Its program went on, a connection stayed open ($lines words in a row, the longest gap $longest ms), and its name ($name) and clock ($off ms) are right"; }
sashcord_off() { sashcord metrics 2>/dev/null | sed -n 's/^sashcord_clock_off_seconds{.*computer="PC"} \(-\{0,1\}[0-9.]*\)$/\1/p' | tail -1 | awk '{printf "%d", $1 * 1000}'; } # as Sashcord measures it each second: a command's slow way back is no error of the clock
part "T6 moved to the second server while it runs"
goes worker-1 T6
echo; echo "== T7 and back" # also when T6 failed: on the first server everything can be seen faster
goes worker-0 T7
whole=yes
