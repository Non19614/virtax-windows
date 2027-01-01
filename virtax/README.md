# Two changes to virtax 0.1.30

Both are to its hypervisor, `virtax-vmm`, in `worker/vmm`. That is virtax's core and stays under virtax's own licence. `scripts/build-vmm.sh` gets virtax's source, applies them, runs its tests, and builds it.

1. **`1-windows-starts.patch`** Machines that start through firmware are shown Hyper-V's CPUID leaves, with KVM's own beside them. Without them, Windows Server 2025 stops as its kernel starts.
2. **`2-shadow-stack.patch`** A machine's saved state carries where each processor's shadow stack is. KVM names that register apart from its MSRs, and virtax did not read it. Windows uses shadow stacks where the processor has them, and crashed after a wake.

How each was found and what was tried is in [results/PASS-WINDOWS.md](../results/PASS-WINDOWS.md).

The patches in `compare/` are for 0.1.29, on which those runs were made. Both changes as they were for 0.1.29 are at commit c324cfc.
