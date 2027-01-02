#!/bin/bash
# From an empty Linux server to a Windows your code can use, with one command: ./setup.sh
# It installs virtax and Sashcord on this server, installs Windows with nobody at the keyboard, and runs a command in it.
# A step that is done is not done again, so after a failure run it again.
#   --yes          do not ask first. It says yes to Microsoft's terms for Windows too
#   --windows 11   Windows 11 Enterprise, with a TPM and Secure Boot, in place of Windows Server 2025
#   --folder DIR   where it keeps its files (~/sashcord-server)
#   --check        only look whether this server will do
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; folder="$HOME/sashcord-server"; yes=; only_check=; windows=
release=0.1.30; image="${SASHCORD_IMAGE:-ghcr.io/non19614/sashcord-host:0.2.0}"; releases=https://storage.googleapis.com/virtax-releases
while [ $# -gt 0 ]; do
  case $1 in
    --yes) yes=1 ;; --check) only_check=1 ;; --windows) windows="${2:?--windows needs 11 or 2025}"; shift ;; --folder) folder="${2:?--folder needs a folder}"; shift ;;
    -h | --help) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;; *) echo "setup.sh does not know $1: see ./setup.sh --help"; exit 2 ;;
  esac; shift
done
# A server that was begun for one Windows goes on with that one.
windows="${windows:-$(cat "$folder/which" 2>/dev/null || echo 2025)}"; case $windows in 11) called="Windows 11" ;; 2025) called="Windows Server 2025" ;; *) echo "--windows takes 11 or 2025"; exit 2 ;; esac
[ ! -f "$folder/which" ] || [ "$(cat "$folder/which")" = "$windows" ] || { echo "$folder is for Windows $(cat "$folder/which"). Name another with --folder, on another server."; exit 2; }

began=$(date +%s); step=0; steps=7; doing="looking at this server"
next() { step=$((step + 1)); doing=$1; printf '\n[%s/%s] %s\n' "$step" "$steps" "$1"; at=$(date +%s); }
done_() { echo "      $1 ($(($(date +%s) - at)) s)"; }
stop() { printf '\nIt stopped: %s\n' "$1" >&2; [ -n "${2:-}" ] && echo "$2" >&2; trap - EXIT; exit 1; }
code=0; trap 'code=$?; [ $code = 0 ] || { printf "\nIt stopped while %s. The end of %s:\n\n" "$doing" "${log:-what it said}" >&2; [ -n "${log:-}" ] && [ -f "$log" ] && tail -25 "$log" >&2; echo; echo "When that is put right, run ./setup.sh again: it goes on from there." >&2; }' EXIT
# quiet NAME COMMAND...: runs it with what it says kept in a file, and a sign of life every half minute.
quiet() {
  log="$folder/logs/$1.log"; shift; "$@" > "$log" 2>&1 & local job=$! from; from=$(date +%s)
  while kill -0 $job 2>/dev/null; do sleep 1; (( ($(date +%s) - from) % 30 )) || echo "      still at it: $(tail -1 "$log" | tr -d '\r' | cut -c1-110)"; done
  wait $job
}

# What the server needs. All that is missing is said at once.
missing=(); lacks() { missing+=("$1"); }
[ "$(uname -m)" = x86_64 ] || lacks "an x86-64 processor: this one is $(uname -m)"
command -v apt-get >/dev/null || lacks "Ubuntu or Debian: this has no apt-get"
[ "$(id -u)" != 0 ] || lacks "a user that is not root, with sudo"
sudo -n true 2>/dev/null || { [ -t 0 ] && sudo -v; } || lacks "sudo without a password, or a terminal to type it in"
kernel=$(uname -r); [ "$(printf '%s\n' 6.17 "$kernel" | sort -V | head -1)" = 6.17 ] || lacks "Linux 6.17 or later, which virtax asks for: this is $kernel. Ubuntu 26.04 has it"
sudo modprobe kvm_amd 2>/dev/null || sudo modprobe kvm_intel 2>/dev/null || true
[ -c /dev/kvm ] || lacks "KVM: there is no /dev/kvm. In a rented machine, nested virtualization has to be on"
ram=$(awk '/MemTotal/{print int($2 / 1048576 + 0.5)}' /proc/meminfo); [ "$ram" -ge 12 ] || lacks "12 GiB of memory: this has $ram"
mkdir -p "$folder/logs"; free=$(df -BG --output=avail "$folder" | tail -1 | tr -dc 0-9)
[ -f "$folder/installed" ] || [ "$free" -ge 90 ] || lacks "90 GB free where $folder is: there are $free"
if [ -f /usr/local/bin/virtax-vmm ] && [ ! -f "$folder/one/cluster.toml" ]; then lacks "a server without a virtax of its own: this one has one. README.md says how to add Sashcord to it"; fi
if [ ${#missing[@]} -gt 0 ]; then printf 'This server will not do yet. It needs:\n' >&2; printf '  - %s\n' "${missing[@]}" >&2; trap - EXIT; exit 1; fi
echo "This server will do: $(. /etc/os-release; echo "$PRETTY_NAME"), Linux $kernel, $(nproc) processors, $ram GiB of memory, $free GB free."
[ -z "$only_check" ] || { trap - EXIT; exit 0; }

if [ -z "$yes" ] && [ ! -f "$folder/agreed" ]; then
  cat <<T

It is going to:
  - install virtax $release on this server as a cluster of one, with its kernel module, and a changed virtax-vmm and firmware in place of its own
  - let this user reach this server over SSH with a new key, which virtax's installer needs
  - install packages with apt-get, and Rust and Node in $folder
  - fetch $called from Microsoft, as its evaluation version, and install it. Going on means you accept
    Microsoft's terms for it: https://www.microsoft.com/evalcenter

Use a server that does nothing else. It takes half an hour, and Windows 11 about 20 minutes more.
T
  read -r -p "Go on? [y/N] " answer; [[ $answer =~ ^[Yy] ]] || { echo "Nothing was changed."; trap - EXIT; exit 0; }
fi
touch "$folder/agreed"; echo "$windows" > "$folder/which"; export PATH="$folder/node/bin:$HOME/.cargo/bin:$HOME/.local/bin:$PATH" DEBIAN_FRONTEND=noninteractive

next "what the rest needs"
packages() {
  sudo apt-get update -qq
  sudo apt-get install -y -qq curl git ca-certificates xz-utils build-essential pkg-config openssh-server openssl "linux-headers-$kernel"
  sudo apt-get install -y -qq "linux-modules-extra-$kernel" || echo "this kernel has no extra modules"
  sudo systemctl start ssh
  [ -x "$HOME/.cargo/bin/cargo" ] || command -v cargo || curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal
  if ! node -e 'process.exit(Number(process.versions.node.split(".")[0]) >= 22 ? 0 : 1)' 2>/dev/null; then
    name=$(curl -fsSL https://nodejs.org/dist/latest-v22.x/SHASUMS256.txt | grep -o 'node-v[0-9.]*-linux-x64.tar.xz' | head -1); cd "$folder"
    curl -fsSLO "https://nodejs.org/dist/latest-v22.x/$name"; curl -fsSL https://nodejs.org/dist/latest-v22.x/SHASUMS256.txt | grep " $name\$" | sha256sum -c
    rm -rf node; mkdir node; tar xJf "$name" -C node --strip-components=1; rm "$name"; cd - >/dev/null
  fi
  node --version; cargo --version
}
quiet packages packages; done_ "there"

next "Sashcord itself"
ours() { cd "$here"; npm ci --no-audit --no-fund; npm run build; }
quiet sashcord ours
mkdir -p "$HOME/.local/bin"; printf '#!/bin/sh\n. "%s/env.sh"\nexec node "%s/dist/sdk/cli.js" "$@"\n' "$folder" "$here" > "$HOME/.local/bin/sashcord"; chmod +x "$HOME/.local/bin/sashcord"
done_ "the command sashcord is in ~/.local/bin"

next "virtax, with Sashcord's host service"
virtax() {
  address=$(ip route get 1.1.1.1 | grep -oP 'src \K\S+'); card=$(ip route get 1.1.1.1 | grep -oP 'dev \K\S+'); user=$(id -un)
  mkdir -p ~/.ssh && chmod 700 ~/.ssh; [ -f ~/.ssh/id_ed25519 ] || ssh-keygen -q -t ed25519 -N '' -f ~/.ssh/id_ed25519
  touch ~/.ssh/authorized_keys; grep -qF "$(cat ~/.ssh/id_ed25519.pub)" ~/.ssh/authorized_keys || cat ~/.ssh/id_ed25519.pub >> ~/.ssh/authorized_keys; chmod 600 ~/.ssh/authorized_keys; chmod go-w ~
  ssh-keygen -F "$address" >/dev/null || ssh-keyscan -H "$address" >> ~/.ssh/known_hosts 2>/dev/null
  ssh -o BatchMode=yes "$user@$address" 'sudo -n true' || { echo "virtax's installer has to reach this server as $user@$address over SSH, with sudo and no password"; return 1; }
  mkdir -p "$folder/one"; cd "$folder/one"; curl -fsSL "$releases/install-virtax-install.sh" | sh
  cat > cluster.toml <<T
[release]
url = "$releases"
version = "$release"
[cluster]
ssh = "$user@$address"
at = "$address"
name_servers = ["1.1.1.1", "8.8.8.8"]
[[cluster.ranges]]
name = "ports"
use = "ports"
blocks = ["$address/32"]
only = [{ from = 30000, to = 32767 }]
[[cluster.ranges]]
name = "hosts"
use = "hosts"
blocks = ["$address/32"]
[[cluster.host_services]]
name = "sashcord"
at = "10.64.255.200"
image = "$image"
[cluster.worker]
outside = "$card"
put_away = { file = "/var/lib/virtax/put-away", size = "${PUT_AWAY:-24GiB}" }
[[control]]
name = "ctl-0"
[[worker]]
name = "worker-0"
[worker.storage.pools.local]
file = "/var/lib/virtax/pool.img"
size = "${POOL:-$([ "$windows" = 11 ] && echo 80 || echo 50)GiB}"
[[ingress]]
name = "ingress-0"
addresses = ["$address"]
T
  ./virtax-install up cluster.toml
  curl -fsSL "$releases/install-vx.sh" | sh
  printf 'export VIRTAX_API=%s\nVIRTAX_API_KEY="$(cat "%s/one/.virtax-state/api-key")"; export VIRTAX_API_KEY\nexport PATH="%s/node/bin:$HOME/.local/bin:$PATH"\n' "$address" "$folder" "$folder" > "$folder/env.sh"
  . "$folder/env.sh"; vx node list; touch "$folder/installed"
}
if [ -f "$folder/installed" ]; then done_ "was there"; else quiet virtax virtax; done_ "virtax $release runs here"; fi
. "$folder/env.sh"

next "the changes to virtax that let Windows start, and give it a TPM"
vmm="$folder/vmm/virtax-vmm"; want=$(cat "$here"/virtax/*.patch "$here/scripts/build-vmm.sh" "$here/scripts/build-firmware.sh" "$here"/firmware/* | sha256sum | cut -d' ' -f1)
same() { [ -f "$vmm" ] && [ "$(sha256sum "$vmm" | cut -d' ' -f1)" = "$(sha256sum /usr/local/bin/virtax-vmm | cut -d' ' -f1)" ] && cmp -s "$folder/vmm/CLOUDHV.fd" /usr/share/virtax/guest/firmware.fd; }
if [ "$(cat "$folder/vmm/of" 2>/dev/null)" != "$want" ]; then
  rm -rf "$folder/build"; mkdir -p "$folder/build"; quiet vmm env TMPDIR="$folder/build" bash "$here/scripts/build-vmm.sh" "$folder/vmm"; quiet firmware env TMPDIR="$folder/build" bash "$here/scripts/build-firmware.sh" "$folder/vmm"; rm -rf "$folder/build"; echo "$want" > "$folder/vmm/of"; fi
if same; then done_ "was there"; else
  running=$(vx machine list | grep -c running || true); [ "$running" = 0 ] || stop "machines run on this server, and a new virtax-vmm would end them." "Stop them, then run ./setup.sh again."
  quiet install-vmm bash "$here/scripts/install-vmm.sh" "$vmm" "$folder/vmm/CLOUDHV.fd"; done_ "built, tested on this server's KVM, and in place"
fi
[ -d /sys/module/cr8_watch ] || quiet watch bash "$here/scripts/install-watch.sh"

next "$called, installed with nobody at the keyboard"
if [ -f "$folder/windows/ready" ]; then done_ "was there"; else
  quiet windows env OUT="$folder/logs" LONGEST="$([ "$windows" = 11 ] && echo 3600 || echo 1500)" bash "$here/scripts/build-image.sh" "$windows" "$folder/windows"; touch "$folder/windows/ready"; rm -f "$folder/windows/"*.iso; done_ "installed. The administrator's password is in $folder/windows/administrator.txt"
fi

next "the image, onto a disk of virtax's"
if [ -f "$folder/loaded" ]; then done_ "was there"; else
  for _ in $(seq 30); do vx node list >/dev/null 2>&1 && break; sleep 2; done
  half=$(vx disk list | grep -w windows | grep -oE 'dsk_[0-9a-z]+' || true); [ -z "$half" ] || stop "there is a disk called windows that this did not finish: $half." "Remove it with: . $folder/env.sh && vx disk remove $half, and run ./setup.sh again."
  quiet load sashcord load "$folder/windows/windows.raw" windows; touch "$folder/loaded"; done_ "there, and the same on both sides"
fi

next "a Windows, to see that it works"
try="hello-$(date +%s)"; log="$folder/logs/try.log"
sashcord create windows "$try" --memory "$([ "$windows" = 11 ] && echo 4 || echo 3)" 2>&1 | tee "$log" | sed 's/^/      /'
said=$(sashcord exec "$try" -- powershell -NoProfile -Command '(Get-CimInstance Win32_OperatingSystem).Caption + " on " + $env:COMPUTERNAME' < /dev/null | tr -d '\r'); echo "      it says: $said"
[[ $said == *"$called"* ]] || stop "Windows did not answer as it should: $said"
sashcord sleep "$try" | sed 's/^/      /'; sashcord wake "$try" 2>&1 | sed 's/^/      /'
[ "$(sashcord exec "$try" -- cmd /c 'echo still here' < /dev/null | tr -d '\r')" = "still here" ] || stop "Windows did not answer after its sleep."
sashcord remove "$try"; done_ "it started, ran a command, slept, woke and is removed"

cat <<T

Ready after $((($(date +%s) - began) / 60)) min $((($(date +%s) - began) % 60)) s. In a new terminal:

  . $folder/env.sh
  sashcord create windows build-1
  sashcord exec build-1 -- hostname
  sashcord template build-1 ready
  sashcord start ready test-1 test-2
  sashcord help
T
