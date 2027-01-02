# A running Windows, moved between two virtax servers. runner.sh runs it, with the image built, in place of its own R2 and R3. The second
# server is a virtual machine on the same computer, so a Windows there is three levels deep. The marks are in results/PASS-WINDOWS.md.
here=192.168.77.1; control=192.168.77.3; there=192.168.77.2; user=$USER; card=$(ip route get 1.1.1.1 | grep -oP 'dev \K\S+')
on() { ssh -o BatchMode=yes -o ConnectTimeout=5 "$user@$there" "$@"; }
mkdir -p ~/.ssh && chmod 700 ~/.ssh; [ -f ~/.ssh/id_ed25519 ] || ssh-keygen -q -t ed25519 -N '' -f ~/.ssh/id_ed25519
cat ~/.ssh/id_ed25519.pub >> ~/.ssh/authorized_keys; chmod 600 ~/.ssh/authorized_keys; chmod go-w ~

part "T0 a second server, and storage both reach"
sudo apt-get update -qq; sudo apt-get install -y -qq openssh-server qemu-system-x86 cloud-image-utils qemu-utils >/dev/null; for p in headers modules-extra; do sudo apt-get install -y -qq "linux-$p-$kernel" >/dev/null 2>&1; done; sudo systemctl start ssh
if [[ ${ARM:-} == *box* ]]; then # the second server is a container with a system of its own, on this computer's kernel: Windows there is no deeper than on the first
  sudo docker network create --subnet 192.168.77.0/24 --gateway $here -o com.docker.network.bridge.name=two two >/dev/null; sudo ip addr add $control/24 dev two
else sudo ip link add two type bridge; sudo ip addr add $here/24 dev two; sudo ip addr add $control/24 dev two; sudo ip link set two up; sudo ip tuntap add two0 mode tap; sudo ip link set two0 master two up; fi
sudo sysctl -qw net.ipv4.ip_forward=1; sudo iptables -t nat -A POSTROUTING -s 192.168.77.0/24 ! -d 192.168.77.0/24 -j MASQUERADE; sudo iptables -I FORWARD -i two -j ACCEPT; sudo iptables -I FORWARD -o two -j ACCEPT; sudo iptables -I INPUT -i two -j ACCEPT
truncate -s 256G /mnt/image/pool; loop=$(sudo losetup -f --show --direct-io=on /mnt/image/pool 2>/dev/null || sudo losetup -f --show /mnt/image/pool); nguid=5a5bc0fd000040008000000000000001
sudo modprobe nvmet; sudo modprobe nvmet-tcp; sudo modprobe nvme-tcp; mountpoint -q /sys/kernel/config || sudo mount -t configfs none /sys/kernel/config
sudo bash -ec 'c=/sys/kernel/config/nvmet; s=nqn.2027-01.sashcord:pool; mkdir -p $c/subsystems/$s/namespaces/1 $c/ports/1; echo 1 > $c/subsystems/$s/attr_allow_any_host; echo -n '"$loop"' > $c/subsystems/$s/namespaces/1/device_path
  echo '"$nguid"' > $c/subsystems/$s/namespaces/1/device_nguid; echo 1 > $c/subsystems/$s/namespaces/1/enable; echo tcp > $c/ports/1/addr_trtype; echo ipv4 > $c/ports/1/addr_adrfam; echo '"$here"' > $c/ports/1/addr_traddr; echo 4420 > $c/ports/1/addr_trsvcid; ln -s $c/subsystems/$s $c/ports/1/subsystems/$s'
ss -Hltn | grep 4420; ok=$?
if [[ ${ARM:-} == *box* ]]; then
  mkdir -p /tmp/second /mnt/image/second; cp ~/.ssh/id_ed25519.pub /tmp/second/key
  cat > /tmp/second/Dockerfile <<C
FROM ubuntu:26.04
RUN apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq systemd systemd-sysv dbus openssh-server sudo kmod iproute2 iptables nftables curl ca-certificates procps dkms linux-headers-$kernel nvme-cli udev >/dev/null
RUN useradd -m -u $(id -u) -s /bin/bash $user && echo "$user ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/it && systemctl enable ssh && systemctl mask getty.target console-getty.service systemd-udevd.service systemd-udevd-control.socket systemd-udevd-kernel.socket systemd-resolved.service
COPY --chown=$user key /home/$user/.ssh/authorized_keys
CMD ["/sbin/init"]
C
  sudo docker build -q -t second /tmp/second && sudo docker run -d --name second --hostname second --privileged --cgroupns=private --tmpfs /run --tmpfs /tmp -v /dev:/dev -v /lib/modules:/lib/modules -v /mnt/image/second:/var/lib/virtax --network two --ip $there second
else
curl -fsSL --retry 3 -o /mnt/image/second.img https://cloud-images.ubuntu.com/releases/26.04/release/ubuntu-26.04-server-cloudimg-amd64.img; qemu-img resize -q /mnt/image/second.img 90G # virtax keeps 20 GiB of a worker free
cat > /tmp/user-data <<C
#cloud-config
hostname: second
users: [{ name: $user, sudo: "ALL=(ALL) NOPASSWD:ALL", shell: /bin/bash, ssh_authorized_keys: ["$(cat ~/.ssh/id_ed25519.pub)"] }]
C
printf 'version: 2\nethernets: { a: { match: { macaddress: "52:54:00:77:00:02" }, set-name: eth0, addresses: [%s/24], routes: [{ to: default, via: %s }], nameservers: { addresses: [1.1.1.1] } } }\n' $there $here > /tmp/network
echo "instance-id: second" > /tmp/meta-data; cloud-localds --network-config=/tmp/network /tmp/seed.iso /tmp/user-data /tmp/meta-data
sudo qemu-system-x86_64 -name second -machine q35,accel=kvm -cpu host -smp 4 -m 7G -drive if=virtio,file=/mnt/image/second.img,cache=unsafe,discard=unmap -drive if=virtio,format=raw,file=/tmp/seed.iso \
  -netdev tap,id=n,ifname=two0,script=no,downscript=no -device virtio-net-pci,netdev=n,mac=52:54:00:77:00:02 -display none -serial "file:$OUT/second.txt" -daemonize
fi
for i in $(seq 90); do ssh-keyscan -H $there 2>/dev/null > /tmp/keys; [ -s /tmp/keys ] && break; sleep 2; done; { cat /tmp/keys; ssh-keyscan -H $here 2>/dev/null; ssh-keyscan -H $control 2>/dev/null; } >> ~/.ssh/known_hosts
on 'cloud-init status --wait >/dev/null 2>&1; uname -r; ls -l /dev/kvm; grep -m1 "model name" /proc/cpuinfo; free -m | head -2; sudo apt-get update -qq; for p in headers modules-extra; do sudo apt-get install -y -qq linux-$p-$(uname -r) >/dev/null 2>&1; done; sudo modprobe nvme-tcp && echo nvme' | tee "$OUT/there.txt"; grep -q '/dev/kvm' "$OUT/there.txt"; say $((ok + $?)) "T0 a second server runs, with KVM of its own, and storage is served to both"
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
where() { vx machine get "$1" | grep -oE 'worker-[01]' | head -1; }
net=$(vx network create --name try | id net)
firmware=$(ls "$HERE/vmm/CLOUDHV.fd" 2>/dev/null); bash "$HERE/scripts/install-vmm.sh" "$HERE/vmm/virtax-vmm" $firmware
scp -q "$HERE/vmm/virtax-vmm" $firmware "$HERE/scripts/install-vmm.sh" "$user@$there:"; on "bash install-vmm.sh ./virtax-vmm ${firmware:+./CLOUDHV.fd}"; sleep 10; vx node list

part "T2 a small Linux machine, there and back"
disk=$(vx disk from-image docker.io/library/busybox:1.37 --name small | id dsk); timeout 300 vx disk wait "$disk"
vx node drain worker-0; m=$(vx machine create "$disk" --name client --net "eth0=$net" -- sleep 100000 | tee /dev/stderr | id mch); timeout 120 vx machine wait "$m" running; vx node undrain worker-0; a=$(where "$m")
vx machine move "$m" --to worker-0 --wait 2>&1 | tail -3 || true; sleep 5; b=$(where "$m"); echo "$a, then $b"; [ "$a" = worker-1 ] && [ "$b" = worker-0 ]; ok=$?
on 'sudo journalctl -u "virtax-*" --no-pager -n 3000; sudo dmesg | tail -60; free -m; df -h /' > "$OUT/second.log" 2>&1; vx machine get "$m"; grep -iE "WARN|ERROR" "$OUT/second.log" | tail -25 | cut -c1-500
say $ok "T2 a small machine moved from $a to $b while it ran"; client=$m; [ $ok = 0 ] || exit

part "T3 Windows on the second server"
sashcord load /mnt/image/windows.raw windows; rm -f /mnt/image/windows.raw
vx node drain worker-0; began=$(date +%s%N); sashcord create windows pc --memory 3 --network "$net"; ok=$?; took=$(since "$began"); vx node undrain worker-0
# On a server that is itself a virtual machine it may only be slow. So it is waited for a while longer, which tells slow from stopped. The mark stays at 300 s.
if [ $ok != 0 ]; then m=$(vx machine list | grep -w pc | id mch); script -qfc "timeout 30 vx machine console $m" "$OUT/pc-console.txt" </dev/null >/dev/null 2>&1; for i in $(seq 15); do on 'top -b -n 1 | grep -m1 virtax-vmm'; sashcord exec pc -- hostname </dev/null && { echo "slow, not stopped: it answered after $(since "$began") ms" | tee "$OUT/compare.txt"; break; }; sleep 60; done; fi
m=$(vx machine list | grep -w pc | id mch); a=$(where "$m"); [ $ok = 0 ] && [ "$a" = worker-1 ]; ok=$?; say $ok "T3 Windows started on $a, three levels deep, and answered ($took ms)"
if [ $ok != 0 ]; then timeout 20 vx machine console "$m" </dev/null | tail -c 2000 | tr -d '\000\033'; on 'tail -n 40 $(sudo sh -c "ls -t /run/virtax/*/vmm*.log /var/log/virtax/* 2>/dev/null" | head -2)'; exit; fi

part "T4 moved while it runs"
pid=$(program pc); sashcord put "$HERE/windows/count.ps1" pc 'C:\count.ps1'; in_windows pc netsh advfirewall firewall add rule name=count dir=in action=allow protocol=TCP localport=7000
in_windows pc powershell -NoProfile -Command 'Start-Process powershell -ArgumentList "-NoProfile","-ExecutionPolicy","Bypass","-File","C:\count.ps1" -WindowStyle Hidden'; sleep 15; at=$(address "$m")
timeout 400 vx machine exec "$client" --no-terminal -- nc "$at" 7000 > "$OUT/count.txt" 2>/dev/null & sleep 15; echo "before: $(tail -1 "$OUT/count.txt")"
began=$(date +%s%N); timeout 300 vx machine move "$m" --to worker-0 --wait 2>&1 | tee "$OUT/move.txt" | tail -5; for i in $(seq 120); do [ "$(where "$m")" = worker-0 ] && break; sleep 1; done; took=$(since "$began"); b=$(where "$m"); sleep 20; echo "after: $(tail -1 "$OUT/count.txt")"
read -r lines longest < <(awk -F'[ ]' 'NR > 1 {gap = $2 - last; if (gap > most) most = gap; if ($1 != n + 1) broken = 1} {n = $1; last = $2} END {print (broken ? "broken" : NR), most}' <(tr -d '\r' < "$OUT/count.txt" | sed '$d'))
still=$(in_windows pc powershell -NoProfile -Command "(Get-Process -Id $pid).ProcessName"); name=$(in_windows pc hostname); off=$(($(in_windows pc powershell -NoProfile -Command '[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()') - $(date +%s%3N)))
echo "on $b after $took ms; $lines words in a row over one connection, the longest gap $longest ms; program $still; name $name; clock $off ms off"
[ "$b" = worker-0 ] && [ "$still" = PING ] && [ "$name" = PC ] && [ "$lines" != broken ] && [ "${lines:-0}" -gt 100 ] && [ "${off#-}" -lt 2000 ]; say $? "T4 a running Windows moved from $a to $b in $took ms. Its program went on, a connection stayed open ($lines words in a row, the longest gap $longest ms), and its name ($name) and clock ($off ms) are right"
whole=yes
