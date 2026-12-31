# asked FILE SECONDS: counts what the running machines ask of their host.
T=/sys/kernel/tracing
asked() { # file, seconds: what the machine asks of its host, counted
  sudo sh -c "echo 0 > $T/tracing_on; echo > $T/trace; echo 32768 > $T/buffer_size_kb; echo 1 > $T/events/kvm/enable; echo 1 > $T/tracing_on; sleep $2; echo 0 > $T/tracing_on; echo 0 > $T/events/kvm/enable; cat $T/trace" > /mnt/image/trace.txt
  { echo "## events"; grep -oE ' kvm_[a-z_]+:' /mnt/image/trace.txt | sort | uniq -c | sort -rn | head -25
    echo "## why it left the guest, and where"; grep ' kvm_exit:' /mnt/image/trace.txt | grep -oE 'reason [A-Z_0-9a-z]+ rip 0x[0-9a-f]+' | sort | uniq -c | sort -rn | head -40
    echo "## ports"; grep ' kvm_pio:' /mnt/image/trace.txt | sed -E 's/.*kvm_pio: //' | sort | uniq -c | sort -rn | head -40
    echo "## memory of devices"; grep ' kvm_mmio:' /mnt/image/trace.txt | sed -E 's/.*kvm_mmio: //' | sort | uniq -c | sort -rn | head -25
    echo "## msrs"; grep ' kvm_msr:' /mnt/image/trace.txt | sed -E 's/.*kvm_msr: //' | sort | uniq -c | sort -rn | head -40
    echo "## cpuid"; grep ' kvm_cpuid:' /mnt/image/trace.txt | sed -E 's/.*kvm_cpuid: //' | sort | uniq -c | sort -rn | head -60
    echo "## faults"; grep -E ' kvm_inj_exception:|kvm_page_fault:.*error' /mnt/image/trace.txt | sed -E 's/.*(kvm_[a-z_]+: )/\1/' | sort | uniq -c | sort -rn | head -20
    echo "## the last of it"; tail -60 /mnt/image/trace.txt; } > "$OUT/$1"
}
