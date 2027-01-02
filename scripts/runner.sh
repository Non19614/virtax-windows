#!/bin/bash
# Installs virtax on this computer and tries it, from nothing to a full operating system. For a throwaway computer only: it changes the system.
set -uo pipefail
cd "$(dirname "$0")/.." && mkdir -p out && HERE="$PWD" OUT="$PWD/out"
exec > >(tee -a "$OUT/all.log") 2>&1
# STAGE=image makes the Windows image, or takes it from the cache, and ends there. STAGE=rest goes on from it. Without a STAGE it does both.
# ONLY says what a short run is for (see runner.yml). A short run leaves out the checks it is not about, and stops at its first FAILED.
bad=0; short() { [ "${ONLY:-all}" != all ]; }; export KEPT=/mnt/kept
at() { echo "$(($(date +%s) - $(cat /tmp/began 2>/dev/null || date +%s))) s  $1" >> "$OUT/times.txt"; } # seconds since the job began
say() { if [ "$1" = 0 ]; then echo "PASS    $2"; else echo "FAILED  $2"; bad=1; fi | tee -a "$OUT/result.txt"; [ "$1" = 0 ] || bad=1; at "${2:0:60}"; [ -z "${ARM:-}" ] || bash "$HERE/scripts/keep.sh" "$OUT" "$ARM" >/dev/null 2>&1 || true; }
finish() {
  # A script that fell over on its way has passed nothing it did not reach.
  [ ! -d /sys/module/cr8_watch ] || echo "KVM was made to look $(cat /sys/module/cr8_watch/parameters/asked) times" | tee -a "$OUT/compare.txt"
  [ -z "${WINDOWS:-}" ] || [ -n "${whole:-}${stopped:-}" ] || say 1 "the run did not reach its end"
  sudo journalctl -u 'virtax-*' --no-pager -n 6000 > "$OUT/virtax.log" 2>&1; sudo dmesg | tail -300 > "$OUT/dmesg.log"; { echo '### Result'; echo '```'; cat "$OUT/result.txt"; echo '```'; } >> "${GITHUB_STEP_SUMMARY:-/dev/null}"; echo; cat "$OUT/result.txt"; exit "$bad"; }
trap finish EXIT
part() { if short && [ "$bad" != 0 ]; then echo "a short run stops at its first FAILED"; stopped=yes; exit; fi; echo; echo "== $*"; } # here, so that what the failed check wrote about itself is kept

kernel=$(uname -r)
if [ "${STAGE:-}" != rest ]; then
part "R1 the computer"
. /etc/os-release
echo "$PRETTY_NAME, kernel $kernel, $(nproc) processors, $(free -g | awk '/Mem/{print $2}') GiB, $(df -h / | awk 'END{print $4}') free, $(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2)" | tee "$OUT/computer.txt"
sudo modprobe kvm_amd 2>/dev/null || sudo modprobe kvm_intel 2>/dev/null
grep -H . /sys/module/kvm*/parameters/nested 2>/dev/null
test -c /dev/kvm && [ "$(printf '%s\n' 6.17 "$kernel" | sort -V | head -1)" = 6.17 ]; say $? "R1 it has KVM and a kernel of 6.17 or later: $kernel"

if [ -n "${WINDOWS:-}" ]; then
  part "W1 a Windows image"
  began=$(date +%s); name="Windows $([ "$WINDOWS" = 11 ] || echo "Server ")$WINDOWS"
  if [ "${HAVE:-}" = true ]; then
    bash "$HERE/scripts/keep-image.sh" back /mnt/image "$OUT"; ok=$?; say $ok "W1 $name, which installed itself in $(cat "$KEPT/made.txt"), came back from the cache ($(($(date +%s) - began)) s)"
  else
    OUT="$OUT" bash "$HERE/scripts/build-image.sh" "$WINDOWS" /mnt/image 2>&1 | tee "$OUT/build.log"; ok=${PIPESTATUS[0]}
    say "$ok" "W1 $name was installed by itself, and is ready ($(($(date +%s) - began)) s)"
    [ "$ok" = 0 ] && [ "${KEEP:-}" = true ] && bash "$HERE/scripts/keep-image.sh" keep /mnt/image "$OUT"
  fi
  [ "$ok" = 0 ] || exit
fi
if [ "${STAGE:-}" = image ]; then trap - EXIT; exit "$bad"; fi
fi

rm -f /mnt/image/*.iso; df -h / | tail -1
case "${THEN:-}" in two | beside) . "$HERE/scripts/$THEN.sh"; exit ;; esac # these two set up their own
part "R2 virtax"
card=$(ip route get 1.1.1.1 | grep -oP 'dev \K\S+'); at=$(ip route get 1.1.1.1 | grep -oP 'src \K\S+')
sudo apt-get update -qq; sudo apt-get install -y -qq openssh-server "linux-headers-$kernel" >/dev/null 2>&1 || echo "could not install the kernel's headers"
sudo apt-get install -y -qq "linux-modules-extra-$kernel" >/dev/null 2>&1 || echo "no extra modules for this kernel"
sudo systemctl start ssh
mkdir -p ~/.ssh && chmod 700 ~/.ssh; [ -f ~/.ssh/id_ed25519 ] || ssh-keygen -q -t ed25519 -N '' -f ~/.ssh/id_ed25519
cat ~/.ssh/id_ed25519.pub >> ~/.ssh/authorized_keys; chmod 600 ~/.ssh/authorized_keys; chmod go-w ~
ssh-keyscan -H "$at" >> ~/.ssh/known_hosts 2>/dev/null
ssh -o BatchMode=yes "$USER@$at" 'sudo -n true' && echo "ssh and sudo work" || echo "ssh to this computer does not work"
mkdir -p ~/one && cd ~/one
curl -fsSL https://storage.googleapis.com/virtax-releases/install-virtax-install.sh | sh >/dev/null
services=; [ -n "${SASHCORD:-}" ] && services='[[cluster.host_services]]
name = "sashcord"
at = "10.64.255.200"
image = "'"$SASHCORD"'"'
cat > cluster.toml <<T
[release]
url = "https://storage.googleapis.com/virtax-releases"
version = "$([ "${ONLY:-}" = released ] && echo 0.1.31 || echo 0.1.30)"
[cluster]
ssh = "$USER@$at"
at = "$at"
name_servers = ["1.1.1.1", "8.8.8.8"]
[[cluster.ranges]]
name = "ports"
use = "ports"
blocks = ["$at/32"]
only = [{ from = 30000, to = 32767 }]
[[cluster.ranges]]
name = "hosts"
use = "hosts"
blocks = ["$at/32"]
$services
[cluster.worker]
outside = "$card"
put_away = { file = "/var/lib/virtax/put-away", size = "24GiB" }
[[control]]
name = "ctl-0"
[[worker]]
name = "worker-0"
[worker.storage.pools.local]
file = "/var/lib/virtax/pool.img"
size = "${POOL:-40GiB}"
[[ingress]]
name = "ingress-0"
addresses = ["$at"]
T
[ -n "${DRY:-}" ] && { ./virtax-install up cluster.toml --dry-run; say $? "dry run"; exit; }
began=$(date +%s); ./virtax-install up cluster.toml 2>&1 | tee "$OUT/install.log"; ok=${PIPESTATUS[0]}
say "$ok" "R2 virtax is installed, with its kernel module ($(($(date +%s) - began)) s)"
[ "$ok" = 0 ] || { sudo cat /var/lib/dkms/virtax*/*/build/make.log > "$OUT/dkms.log" 2>/dev/null; tail -40 "$OUT/dkms.log" 2>/dev/null; exit; }
curl -fsSL https://storage.googleapis.com/virtax-releases/install-vx.sh | sh >/dev/null; export PATH="$HOME/.local/bin:$PATH"
VIRTAX_API="$at"; VIRTAX_API_KEY="$(cat .virtax-state/api-key)"; export VIRTAX_API VIRTAX_API_KEY; echo "::add-mask::$VIRTAX_API_KEY"
vx node list
id() { grep -oE "$1_[0-9a-z]+" | head -1; }

net=$(vx network create --name try | id net)
watch() { (while sleep 5; do printf '\r' || break; done 2>/dev/null) | script -qfc "timeout $2 vx machine console $1" "$3" >/dev/null 2>&1; }
if ! short || [ "$ONLY" = server ]; then
part "R3 a small machine"
disk=$(vx disk from-image docker.io/library/busybox:1.37 --name small | id dsk); timeout 300 vx disk wait "$disk"
m=$(vx machine create "$disk" --name small --net "eth0=$net" -- sleep 3600 | tee /dev/stderr | id mch); timeout 90 vx machine wait "$m" running
said=$(timeout 60 vx machine exec "$m" --no-terminal -- hostname 2>&1); echo "$said"
[ "$(echo "$said" | tr -d '\r')" = small ]; say $? "R3 a small machine ran a command: $said"
vx machine remove "$m" >/dev/null 2>&1 || { vx machine stop "$m" --force; vx machine remove "$m"; } >/dev/null 2>&1

part "R4 a whole operating system, started through firmware"
disk=$(vx disk from-url https://cloud.debian.org/images/cloud/bookworm/latest/debian-12-nocloud-amd64.raw --name debian | id dsk); timeout 900 vx disk wait "$disk"
m=$(vx machine create "$disk" --kind efi --name whole --cpus 2 --memory 2G --net "eth0=$net" | tee /dev/stderr | id mch)
vx machine wait "$m" running; began=$(date +%s) # the console refuses a machine that has not started, which is what failed the second run
watch "$m" 240 "$OUT/console.txt" &
for i in $(seq 240); do grep -aq 'login:' "$OUT/console.txt" 2>/dev/null && break; sleep 1; done
grep -aq 'login:' "$OUT/console.txt"; say $? "R4 Debian started by itself and asked for a login ($(($(date +%s) - began)) s)"
tail -c 1500 "$OUT/console.txt" | tr -d '\033'; vx machine get "$m"
vx machine stop "$m" --force >/dev/null 2>&1
fi

if [ -n "${WINDOWS:-}" ] && grep -q AuthenticAMD /proc/cpuinfo; then part "C1 KVM looks at the first moments of a wake"; bash "$HERE/scripts/install-watch.sh" 2>&1 | tail -4; grep -q '^cr8_watch ' /proc/modules; say $? "C1 the module is in place"; fi
[ -n "${WINDOWS:-}" ] && . "$HERE/scripts/${THEN:-windows}.sh"
