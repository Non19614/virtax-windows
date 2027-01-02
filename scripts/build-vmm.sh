#!/bin/bash
# Builds virtax's hypervisor (virtax-vmm) with the change Windows needs: build-vmm.sh FOLDER
# virtax's source is its own, under its own licence (the hypervisor: PolyForm Noncommercial 1.0.0 with virtax's exception for small companies).
set -euo pipefail
to=$(mkdir -p "$1" && cd "$1" && pwd); here="$(cd "$(dirname "$0")/.." && pwd)"; release=0.1.30; zig=0.17.1
work=$(mktemp -d); cd "$work"
sudo apt-get update -qq; sudo apt-get install -y -qq build-essential "linux-headers-$(uname -r)" xz-utils >/dev/null
curl -fsSL -o zig.tar.xz "https://ziglang.org/download/$zig/zig-x86_64-linux-$zig.tar.xz"
echo "3581863e3cbcfd0fce0efc682ce7e9e93da96668a977791d356a26d2a7e9b17a  zig.tar.xz" | sha256sum -c; mkdir zig; tar xJf zig.tar.xz -C zig --strip-components=1
git clone -q --depth 1 --branch "v$release" https://github.com/boxd-sh/virtax; cd virtax; git log -1 --format='virtax %H'
git apply "$here/virtax/1-windows-starts.patch"
export PATH="$work/zig:$PATH" VIRTAX_KERNEL_HEADERS="/lib/modules/$(uname -r)/build"
cargo build --release --locked -p virtax-vmm; cp target/release/virtax-vmm "$to/virtax-vmm-first-only" # to compare, in scripts/windows.sh
git apply "$here/virtax/2-shadow-stack.patch"; git diff --stat
cargo test --locked -p virtax-vmm --lib x86_64 2>&1 | tail -4
sudo chmod a+rw /dev/kvm; cargo test --locked -p virtax-vmm --lib x86_64 -- --ignored --nocapture 2>&1 | grep -E "^test |result|shadow|panicked"

# 3. A TPM: libtpms', built in with OpenSSL's ciphers, so that a worker needs neither.
sudo apt-get install -y -qq autoconf automake libtool pkg-config gawk libssl-dev >/dev/null; mkdir "$work/tpms"; cd "$work"
git clone -q --depth 1 --branch v0.10.1 https://github.com/stefanberger/libtpms; cd libtpms; [ "$(git rev-parse HEAD)" = 56c9f8b0b816391135f5a3112cb2feac4298caac ]
(./autogen.sh --with-openssl --with-tpm2 --without-tpm1 --disable-shared --enable-static --with-pic CFLAGS='-O2 -Wno-error' && make -j"$(nproc)") > "$to/libtpms.log" 2>&1 || { tail -30 "$to/libtpms.log"; exit 1; }
cp src/.libs/libtpms.a "$work/tpms/"
# A newer Ubuntu's OpenSSL leans on three more libraries. Where they are there, they go into the one file.
sudo apt-get install -y -qq libzstd-dev zlib1g-dev >/dev/null; sudo apt-get install -y -qq libjitterentropy3-dev >/dev/null 2>&1 || sudo apt-get install -y -qq libjitterentropy-dev >/dev/null 2>&1 || true
{ echo "CREATE $work/tpms/libcrypto.a"; for each in crypto zstd z jitterentropy; do file=$(gcc -print-file-name="lib$each.a"); [ "$file" = "lib$each.a" ] || echo "ADDLIB $file"; done; echo SAVE; echo END; } | ar -M; ls -l "$work/tpms"
export VIRTAX_LIBTPMS="$work/tpms"; cd "$work/virtax"
git apply "$here/virtax/3-tpm.patch"; cargo test --locked -p virtax-vmm --lib x86_64 2>&1 | grep -E "tpm|test result|FAILED|panicked"
cargo build --release --locked -p virtax-vmm; cp target/release/virtax-vmm "$to/"; ldd "$to/virtax-vmm"
sha256sum "$to"/*
