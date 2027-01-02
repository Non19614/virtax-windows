#!/bin/bash
# On an AMD worker, has KVM look at each write to CR8 for the first 250 ms after a processor is put back, which is when a Windows could be
# given an interrupt it was holding back, and fall silent (README, "Every wake is checked"). On Intel there is nothing to do.
# It is a module of Linux's, kept by DKMS, so that a new kernel gets it too. To take it out: sudo dkms remove sashcord-cr8-watch/1 --all
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"; name=sashcord-cr8-watch ms=${1:-250}
grep -q AuthenticAMD /proc/cpuinfo || { echo "not an AMD processor: nothing to do"; exit 0; }
sudo modprobe kvm_amd; sudo grep -q svm_update_cr8_intercept /proc/kallsyms || { echo "this kernel's KVM has nothing of that name to look at. Sashcord puts silent machines back without it"; exit 0; }
command -v dkms >/dev/null && [ -d "/lib/modules/$(uname -r)/build" ] || { sudo apt-get update -qq; sudo apt-get install -y -qq dkms "linux-headers-$(uname -r)" >/dev/null; }
sudo rmmod cr8_watch 2>/dev/null || true; sudo dkms remove "$name/1" --all >/dev/null 2>&1 || true
sudo rm -rf "/usr/src/$name-1"; sudo cp -r "$here/host/cr8-watch" "/usr/src/$name-1"; sudo dkms install "$name/1"
echo "options cr8_watch ms=$ms" | sudo tee /etc/modprobe.d/sashcord-cr8-watch.conf >/dev/null; echo cr8_watch | sudo tee /etc/modules-load.d/sashcord-cr8-watch.conf >/dev/null
sudo modprobe cr8_watch; [ "$(cat /sys/module/cr8_watch/parameters/ms)" = "$ms" ]; echo "KVM looks at the first $ms ms"
