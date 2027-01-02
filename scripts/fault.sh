# Why does KVM give up on Windows with the third change? Its last moments, from a start that is recorded.
. "$HERE/scripts/helpers.sh"
sashcord load /mnt/image/windows.raw windows; use "$HERE/vmm/virtax-vmm"; T=/sys/kernel/tracing
sudo sh -c "echo 0 > $T/tracing_on; echo > $T/trace; echo 65536 > $T/buffer_size_kb; for e in kvm_exit kvm_mmio kvm_emulate_insn kvm_page_fault kvm_inj_exception; do echo 1 > $T/events/kvm/\$e/enable; done; echo 1 > $T/tracing_on"
sashcord create windows pc --memory 3 --network "$net"; ok=$?; sudo sh -c "echo 0 > $T/tracing_on; cat $T/trace" > /mnt/image/trace.txt
grep -E "kvm_mmio|kvm_emulate_insn|kvm_inj_exc" /mnt/image/trace.txt | tail -400 > "$OUT/insn.txt"; tail -60 /mnt/image/trace.txt > "$OUT/last.txt"; grep -c . /mnt/image/trace.txt
sudo journalctl -u 'virtax-*' --no-pager | grep -iE "internal error|the TPM" | cut -c1-900 | tee "$OUT/why.txt"; tail -25 "$OUT/insn.txt"; say $ok "it started"; whole=yes
