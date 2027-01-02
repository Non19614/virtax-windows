#!/bin/bash
# Makes a disk image of Windows that virtax can start: build-image.sh 2022|2025|11 FOLDER
# Windows comes from Microsoft, as the evaluation version (Server 180 days, Windows 11 Enterprise 90). Running this means you accept Microsoft's terms for it.
# The image is for your own use: never publish it.
set -euo pipefail
trap 'echo "stopped at line $LINENO: $BASH_COMMAND"' ERR
which=$1; to=$2; here="$(cd "$(dirname "$0")/.." && pwd)"; out="${OUT:-$to}"
case $which in
  2022) iso='https://go.microsoft.com/fwlink/p/?LinkID=2195280&clcid=0x409&culture=en-us&country=US'; drivers=2k22 ;;
  2025) iso='https://go.microsoft.com/fwlink/?linkid=2293312&clcid=0x409&culture=en-us&country=us'; drivers=2k25 ;;
  11) iso='https://go.microsoft.com/fwlink/?LinkId=2382600&clcid=0x409&culture=en-us&country=us'; drivers=w11 ;;
  *) echo "2022, 2025 or 11"; exit 2 ;;
esac
virtio=https://fedorapeople.org/groups/virt/virtio-win/direct-downloads/archive-virtio/virtio-win-0.1.302-1/virtio-win-0.1.302.iso
sudo mkdir -p "$to"; sudo chown "$(id -u)" "$to"; cd "$to"
sudo apt-get update -qq; sudo apt-get install -y -qq qemu-system-x86 qemu-utils ovmf genisoimage libarchive-tools netpbm pigz python3 swtpm >/dev/null
echo "getting Windows $which from Microsoft, and the drivers"
[ -s windows.iso ] || curl -fsSL --retry 3 -o windows.iso "$iso"
[ -s virtio.iso ] || curl -fsSL --retry 3 -o virtio.iso "$virtio"
ls -l ./*.iso; sha256sum ./*.iso

# A small CD with the answers, the drivers and what runs at the first start.
rm -rf cd virtio; mkdir -p cd/drivers virtio; bsdtar -xf virtio.iso -C virtio
for d in viostor NetKVM; do mkdir -p "cd/drivers/$d"; cp virtio/$d/$drivers/amd64/* "cd/drivers/$d/"; done
chmod -R u+w cd virtio; rm -rf virtio cd/drivers/*/*.pdb
word="Vx-$(openssl rand -hex 12)"; umask 077; echo "$word" > administrator.txt; umask 022
sed "s/@WORD@/$word/g" "$here/windows/autounattend.xml" > cd/autounattend.xml
# Windows 11's own setup asks more of a person, and its administrator is off.
[ "$which" != 11 ] || sed -i -e 's|<HideEULAPage>true</HideEULAPage>|&<HideOnlineAccountScreens>true</HideOnlineAccountScreens><HideWirelessSetupInOOBE>true</HideWirelessSetupInOOBE>|' -e "/<settings pass=\"specialize\">/r $here/windows/eleven.xml" -e "/<settings pass=\"oobeSystem\">/r $here/windows/eleven-first.xml" cd/autounattend.xml
cp "$here/windows/first.ps1" "$here/windows/Sashcord.cs" cd/
genisoimage -quiet -J -r -V ANSWERS -o answers.iso cd

truncate -s 64M spare.raw
code=/usr/share/OVMF/OVMF_CODE_4M.fd; [ -f "$code" ] || code=/usr/share/OVMF/OVMF_CODE.fd
size=24G; machine=q35; tpm=()
if [ "$which" = 11 ]; then
  # What Windows 11's setup asks for, and looks at: a TPM 2.0, Secure Boot, 64 GB of disk, 4 GB of memory. None of its checks is turned off.
  size=64G; machine=q35,smm=on; code=$(ls /usr/share/OVMF/OVMF_CODE_4M.ms.fd /usr/share/OVMF/OVMF_CODE_4M.secboot.fd 2>/dev/null | head -1)
  tpm=(-global driver=cfi.pflash01,property=secure,value=on -chardev "socket,id=t,path=$to/tpm/socket" -tpmdev emulator,id=t,chardev=t -device tpm-crb,tpmdev=t)
  cp "$(command -v swtpm)" swtpm-here # under another name, for the system lets the first write only to folders of its own
fi
vars=${code/CODE/VARS}; [ "$which" != 11 ] || vars=/usr/share/OVMF/OVMF_VARS_4M.ms.fd
firmware=(-drive "if=pflash,format=raw,readonly=on,file=$code" -drive "if=pflash,format=raw,file=vars.fd")
look() { sudo python3 "$here/scripts/monitor.py" "$to/monitor" "$@" >/dev/null 2>&1 || true; }
picture() { look "screendump $to/now.ppm"; sleep 1; [ -s now.ppm ] && sudo cat now.ppm | pnmtopng > "$out/$1.png" 2>/dev/null; true; }

# Setup writes to a SATA disk, for which Windows has a driver of its own. The spare virtio disk and the virtio net are there so that
# Windows takes up virtio's drivers, and starts from a virtio disk later.

install() {
rm -f windows.raw; truncate -s "$size" windows.raw; cp "$vars" vars.fd
if [ "$which" = 11 ]; then rm -rf tpm; mkdir tpm; ./swtpm-here socket --tpm2 --tpmstate "dir=$to/tpm" --ctrl "type=unixio,path=$to/tpm/socket" --terminate --daemon; fi
echo "installing"; began=$(date +%s); : > serial.txt; chmod 666 serial.txt
sudo qemu-system-x86_64 -name install -machine "$machine,accel=${ACCEL:-kvm}" -cpu "${CPU:-host,hv_relaxed,hv_vapic,hv_time,hv_spinlocks=0x1fff}" -smp 4 -m 6G "${firmware[@]}" "${tpm[@]}" -rtc base=utc \
  -drive if=none,id=d,format=raw,file=windows.raw,cache=unsafe,discard=unmap,detect-zeroes=unmap -device ide-hd,bus=ide.0,drive=d,bootindex=0 \
  -drive if=none,id=c,media=cdrom,readonly=on,file=windows.iso -device ide-cd,bus=ide.1,drive=c,bootindex=1 \
  -drive if=none,id=a,media=cdrom,readonly=on,file=answers.iso -device ide-cd,bus=ide.2,drive=a \
  -drive if=none,id=s,format=raw,file=spare.raw -device virtio-blk-pci,drive=s,disable-legacy=on \
  -netdev user,id=n -device virtio-net-pci,netdev=n,disable-legacy=on,romfile= \
  -vga std -display none -serial "file:$to/serial.txt" -monitor "unix:$to/monitor,server,nowait" &
q=$!; sleep 2; for i in $(seq "${KEYS:-45}"); do look "sendkey ret"; sleep 1; done # "press any key to boot from CD"
while [ -d /proc/$q ]; do
  t=$(($(date +%s) - began)); picture "install-$((t / 120))"; [ -z "${ARM:-}" ] || [ $((t / 120)) = "${shown:-}" ] || { shown=$((t / 120)); bash "$here/scripts/keep.sh" "$out" "$ARM" || true; }; echo "  $t s, $(du -m windows.raw | cut -f1) MB written, $(tr -d '\r' < serial.txt | tail -1)"
  [ $t -gt 720 ] && [ "$(du -m windows.raw | cut -f1)" -lt 500 ] && { echo "setup is stuck: see the last picture"; sudo pkill -f '[q]emu-system.*-name install'; return 1; }
  grep -aq "enter the Boot Manager Menu" serial.txt && { echo "setup fell over and started again from nothing"; sudo pkill -f '[q]emu-system.*-name install'; sleep 3; return 1; }
  [ $t -gt "${LONGEST:-1500}" ] && { echo "it took too long"; sudo pkill -f '[q]emu-system.*-name install'; return 1; }; sleep 30
done
cat serial.txt; grep -q READY serial.txt || { echo "Windows was not made ready"; return 1; }
}
install || { echo "once more"; install; } || { echo "and once more"; install; }

sudo chown "$(id -u)" ./*.raw; ls -ls windows.raw
