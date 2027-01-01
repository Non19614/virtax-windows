#!/bin/bash
# Builds virtax's hypervisor (virtax-vmm) with the change Windows needs: build-vmm.sh FOLDER
# virtax's source is its own, under its own licence (the hypervisor: PolyForm Noncommercial 1.0.0 with virtax's exception for small companies).
set -euo pipefail
to=$(mkdir -p "$1" && cd "$1" && pwd); here="$(cd "$(dirname "$0")/.." && pwd)"; release=0.1.29; zig=0.17.1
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
cargo build --release --locked -p virtax-vmm; cp target/release/virtax-vmm "$to/"
# To compare, in scripts/hunt.sh: Windows is not told to ask for its TLB flushes by hypercall.
sed -i 's/^        1 << 1 | 1 << 2 | 1 << 3 | 1 << 5/        1 << 3 | 1 << 5/' worker/vmm/src/vm/arch/x86_64/cpu.rs; git diff | grep -c '^+        1 << 3 | 1 << 5'
cargo build --release --locked -p virtax-vmm; cp target/release/virtax-vmm "$to/virtax-vmm-no-flush"
sha256sum "$to"/*
