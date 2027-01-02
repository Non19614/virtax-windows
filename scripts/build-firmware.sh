#!/bin/bash
# Builds the firmware virtax starts efi machines with, CLOUDHV.fd, with a TPM and Secure Boot: build-firmware.sh FOLDER
# It is the Cloud Hypervisor build of EDK II that virtax itself takes, at the same commit. Both parts are in its source and off.
# Cloud Hypervisor's image has no place for the variables a machine starts with, so Secure Boot would have no keys. They go into the
# empty stretch between the code and SECFV, from where EDK II takes them at each start, before it measures anything into the TPM.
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

git checkout -q OvmfPkg/CloudHv; cd OvmfPkg/CloudHv # the image is loaded at 1 MiB, so 0x348000 in it is 0x448000 in the machine
sed -i 's/^DEFINE FVMAIN_SIZE  .*0x00348000/DEFINE FVMAIN_SIZE       = 0x00347000/; s/\(PcdOvmfFlashNvStorageVariableBase = \)$(FW_BASE_ADDRESS)/\10x00448000/' CloudHvDefines.fdf.inc
sed -i '0,/^$(SECFV_OFFSET)|$(SECFV_SIZE)/s//0x00348000|$(VARS_SIZE)\r\nFILE = OvmfPkg\/CloudHv\/Vars.bin\r\n\r\n&/' CloudHvX64.fdf
cd ../..; git --no-pager diff --stat; [ "$(git diff --numstat | awk '{a+=$1; d+=$2} END {print a" "d}')" = "5 2" ]
set +eu; . edksetup.sh >/dev/null; set -eu; make -s -C BaseTools -j"$(nproc)" >/dev/null 2>&1
OvmfPkg/build.sh -p OvmfPkg/CloudHv/CloudHvX64.dsc -a X64 -b "${BUILD:-RELEASE}" -n "$(nproc)" -D SECURE_BOOT_ENABLE=TRUE -D TPM2_ENABLE=TRUE -D TPM1_ENABLE=FALSE -D NETWORK_ENABLE=FALSE > "$to/firmware-build.log" 2>&1 || { tail -40 "$to/firmware-build.log"; exit 1; }
cp "$(ls Build/CloudHvX64/*/FV/CLOUDHV.fd | head -1)" "$to/CLOUDHV.fd"
cmp "$to/vars.fd" <(tail -c +$((0x348000 + 1)) "$to/CLOUDHV.fd" | head -c $((0x84000))); sha256sum "$to/CLOUDHV.fd"
(cd Build/CloudHvX64/RELEASE_*/X64 && tar czf "$to/vmm-efi.tgz" $(find . -maxdepth 1 -name '*.efi'))
for v in "tpm FALSE TRUE" "sb TRUE FALSE" "none FALSE FALSE"; do set -- $v
  OvmfPkg/build.sh -p OvmfPkg/CloudHv/CloudHvX64.dsc -a X64 -b RELEASE -n "$(nproc)" -D SECURE_BOOT_ENABLE=$2 -D TPM2_ENABLE=$3 -D TPM1_ENABLE=FALSE -D NETWORK_ENABLE=FALSE > "$to/firmware-$1.log" 2>&1 || { tail -40 "$to/firmware-$1.log"; exit 1; }
  cp Build/CloudHvX64/RELEASE_*/FV/CLOUDHV.fd "$to/CLOUDHV-$1.fd"; mkdir -p "$to/map"; done
