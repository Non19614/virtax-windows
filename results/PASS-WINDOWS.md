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
