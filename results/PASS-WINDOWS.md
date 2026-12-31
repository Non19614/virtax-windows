# Does Windows start on virtax?

Written before the first run, 31 December 2026. virtax's home page shows a Windows machine, and its guide for bringing your own system is about Linux. I found no report of anybody starting Windows on it, and nothing in its hypervisor made for Windows.

Each run does this for Windows Server 2022 and for Windows Server 2025, on a free GitHub runner.

- **W1** Windows installs with nobody touching it. The finished image then starts in an ordinary virtual machine (QEMU) with the same kind of disk and network card as virtax's, and without QEMU's help for Windows. A page inside it answers.
- **W2** The image is on a disk of virtax's, byte for byte, and was never on a public address.
- **W3** Windows starts on virtax, and the page inside it answers over virtax's network within 15 minutes.
- **W4** A copy of the running Windows, made from a point, answers at an address of its own.

W3 on either version decides the project. If W1 fails, the image is at fault, and the run says nothing about virtax. If W1 passes and W3 fails on both versions, Windows does not start on virtax as it is, and I stop and say so. If W3 passes and W4 fails, W4 becomes part of what has to be built.

## First run, 31 December 2026: FAILED at W1 on both

My script stopped right after the downloads, before Windows' setup began. The run says nothing about Windows or about virtax. The pass marks are the same.

## Second run, 31 December 2026: W3 FAILED on Windows Server 2025

- **2025** (Intel): W1 and W2 passed. In QEMU the image answered after 40 s. On virtax, the firmware handed over to Windows' boot manager and nothing more came in 15 minutes. **W3 FAILED.**
- **2022** (AMD): **W1 FAILED.** Windows stopped at the same place, in QEMU, on its first start from its own disk. So this run says nothing about 2022 on virtax.

So Windows does not start on virtax as it is. The next run only looks for the cause. What I think it is, before looking: neither QEMU as I ran it nor virtax tells Windows it is on a hypervisor it knows (Hyper-V's hints), and Cloud Hypervisor's own guide says a Windows machine always needs them.

- **D1, D2** Cloud Hypervisor starts the same image with the hints on (D1) and off (D2).
- **D3, D4** virtax with 2 processors and 4 GiB, and with 1 and 2 GiB, while the host counts what Windows asks for.

If D1 passes and D2 fails, the hints are the cause. If both pass, they are not, and what Windows asks for in D3 and D4 has to show it.
