#!/bin/bash
# Builds the firmware virtax starts efi machines with, CLOUDHV.fd, with a TPM and Secure Boot: build-firmware.sh FOLDER
# It is the Cloud Hypervisor build of EDK II that virtax itself takes, at the same commit. Both parts are in its source and off.
# Cloud Hypervisor's image has no place for the variables a machine starts with, so Secure Boot would have no keys. The image has an empty
# stretch of nearly their size. They go to its front, and the code moves up by as much. EDK II takes them from there at each start, before
# it measures anything into the TPM. They must not lie between the code and SECFV: there, SECFV looks for the code and takes them for it.
set -euo pipefail
to=$(mkdir -p "$1" && cd "$1" && pwd); here="$(cd "$(dirname "$0")/.." && pwd)"; release=ch-97eeb7b09; work="${WORK:-$(mktemp -d)}"; cd "$work"
sudo apt-get update -qq; sudo apt-get install -y -qq uuid-dev iasl build-essential nasm python3-pip libbrotli-dev ovmf >/dev/null
pip install -q --break-system-packages virt-firmware==26.12.1
[ -d edk2 ] || git clone -q --depth 1 --branch "$release" https://github.com/cloud-hypervisor/edk2; cd edk2; git log -1 --format='edk2 %H'
git submodule update --init --recursive --depth 1 -q

# Microsoft's keys, of 2011 and of 2023, as on any computer sold with Windows, and a platform key whose private half was never kept:
# so nobody can sign a change to them. Nothing else may start.
virt-fw-vars --input /usr/share/OVMF/OVMF_VARS_4M.fd --output "$to/vars.fd" --enroll-cert "$here/firmware/platform-key.pem" --microsoft-kek all --microsoft-db all --secure-boot >/dev/null
[ "$(stat -c %s "$to/vars.fd")" = $((0x84000)) ]; cp "$to/vars.fd" OvmfPkg/CloudHv/Vars.bin

git checkout -q OvmfPkg/CloudHv CryptoPkg/Library; cd OvmfPkg/CloudHv # the image is loaded at 1 MiB, so 0x1000 in it is 0x101000 in the machine
sed -i 's/^DEFINE FVMAIN_SIZE  .*0x00348000/DEFINE FVMAIN_SIZE       = 0x00347000/; s/\(PcdOvmfFlashNvStorageVariableBase = \)$(FW_BASE_ADDRESS)/\10x00101000/' CloudHvDefines.fdf.inc
sed -i 's/^0x00001000|$(FVMAIN_SIZE)/0x00001000|$(VARS_SIZE)\r\nFILE = OvmfPkg\/CloudHv\/Vars.bin\r\n\r\n0x00085000|$(FVMAIN_SIZE)/' CloudHvX64.fdf
# Windows changes Secure Boot's keys while it runs, and the firmware's driver checks who signed the change. OpenSSL 3, which it is built with,
# keeps pointers that are wrong once Windows has given the firmware new addresses: Windows fell over in its get_and_lock. Mbed TLS keeps none,
# once it takes its memory from where a running system still has it (firmware/runtime-memory.py).
sed -i 's|^  BaseCryptLib.CryptoPkg/Library/BaseCryptLib/RuntimeCryptLib.inf|  BaseCryptLib\|CryptoPkg/Library/BaseCryptLibMbedTls/RuntimeCryptLib.inf\r\n  MbedTlsLib\|CryptoPkg/Library/MbedTlsLib/MbedTlsLib.inf|' CloudHvX64.dsc
cd ../..; git --no-pager diff --stat; [ "$(git diff --numstat | awk '{a+=$1; d+=$2} END {print a" "d}')" = "8 4" ]
python3 "$here/firmware/runtime-memory.py" .
set +eu; . edksetup.sh >/dev/null; set -eu; make -s -C BaseTools -j"$(nproc)" >/dev/null 2>&1
OvmfPkg/build.sh -p OvmfPkg/CloudHv/CloudHvX64.dsc -a X64 -b "${BUILD:-RELEASE}" -n "$(nproc)" -D SECURE_BOOT_ENABLE=TRUE -D TPM2_ENABLE=TRUE -D TPM1_ENABLE=FALSE -D NETWORK_ENABLE=FALSE > "$to/firmware-build.log" 2>&1 || { tail -40 "$to/firmware-build.log"; exit 1; }
cp "$(ls Build/CloudHvX64/*/FV/CLOUDHV.fd | head -1)" "$to/CLOUDHV.fd"
cmp "$to/vars.fd" <(tail -c +$((0x1000 + 1)) "$to/CLOUDHV.fd" | head -c $((0x84000))); sha256sum "$to/CLOUDHV.fd"
