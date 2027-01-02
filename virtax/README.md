# Three changes to virtax 0.1.30

All are to its hypervisor, `virtax-vmm`, in `worker/vmm`. That is virtax's core and stays under virtax's own licence. `scripts/build-vmm.sh` gets virtax's source, applies them, runs its tests, and builds it.

1. **`1-windows-starts.patch`** Machines that start through firmware are shown Hyper-V's CPUID leaves, with KVM's own beside them. Without them, Windows Server 2025 stops as its kernel starts.
2. **`2-shadow-stack.patch`** A machine's saved state carries where each processor's shadow stack is. KVM names that register apart from its MSRs, and virtax did not read it. Windows uses shadow stacks where the processor has them, and crashed after a wake.
3. **`3-tpm.patch`** Machines that start through firmware have a TPM 2.0. It is [libtpms](https://github.com/stefanberger/libtpms), the same code swtpm and QEMU use, built into the hypervisor behind the registers of a Command Response Buffer. What it holds is a part of the machine's saved state, so it goes into points, sleeps, copies and moves. At each restore the host stirs fresh random numbers into it: without that, two copies of one machine draw the same ones, and would make the same keys. The patch has a test that shows it. KVM's own errors are also said in full.

The TPM needs firmware that knows it. virtax takes Cloud Hypervisor's build of EDK II, where that and Secure Boot are turned off. `scripts/build-firmware.sh` builds the same commit with both on, Microsoft's keys in place, and one driver on Mbed TLS. `scripts/install-vmm.sh` puts it beside the hypervisor.

How each was found and what was tried is in [results/PASS-WINDOWS.md](../results/PASS-WINDOWS.md).

The patches in `compare/` are for 0.1.29, on which those runs were made. Both changes as they were for 0.1.29 are at commit c324cfc.
