# Can virtax run on a free GitHub runner?

Written before the first run, 31 December 2026. I have no server of my own, so everything depends on this.

The test runs on two free runners, Ubuntu 24.04 and Ubuntu 26.04. One of them passing all four is enough.

- **R1** The runner has KVM, and a kernel of 6.17 or later.
- **R2** `virtax-install up` finishes, with virtax's kernel module built and loaded.
- **R3** A small machine starts and runs a command.
- **R4** A whole operating system (Debian 12) starts through firmware and asks for a login. Windows starts the same way.

If R2 fails on both, there is nowhere free to build this, and I stop.

## First run, 31 December 2026: FAILED on both

At least one step failed on each runner. GitHub shows that run's log only to people who are signed in, so from the second run on, each run keeps its log on the branches `log-ubuntu-24.04` and `log-ubuntu-26.04`. The pass marks are the same.

## Second run, 31 December 2026: R1, R2 and R3 PASSED on both. R4 FAILED on both

Installing virtax took 70 s on Ubuntu 24.04 and 93 s on Ubuntu 26.04. R4 failed because of my script: it opened the console while virtax still said the machine was stopped, was refused, and never looked again. So the run shows nothing about whether Debian started. The script now waits until the machine runs. The pass mark is the same.
