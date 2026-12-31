# Can virtax run on a free GitHub runner?

Written before the first run, 31 December 2026. I have no server of my own, so everything depends on this.

The test runs on two free runners, Ubuntu 24.04 and Ubuntu 26.04. One of them passing all four is enough.

- **R1** The runner has KVM, and a kernel of 6.17 or later.
- **R2** `virtax-install up` finishes, with virtax's kernel module built and loaded.
- **R3** A small machine starts and runs a command.
- **R4** A whole operating system (Debian 12) starts through firmware and asks for a login. Windows starts the same way.

If R2 fails on both, there is nowhere free to build this, and I stop.
