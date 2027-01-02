# Sashcord

**Windows machines on [virtax](https://github.com/boxd-sh/virtax) that your code can start, copy while they run, put to sleep and reach into.** As released, virtax does not start Windows. I found out why and changed that, mended a second fault that crashed it after a sleep, gave it the TPM and Secure Boot that Windows 11 asks for, and built the tool to use it with.

**[Watch the demo](https://youtu.be/9oQ-w1TC488)** (2 min 40 s), [step through a real run](https://non19614.github.io/sashcord/replay.html) in your browser, or open [the site](https://non19614.github.io/sashcord/).

## What your code can do

```bash
sashcord create windows build-1                   # a Windows from the image
sashcord exec build-1 -- hostname                 # a command in it
sashcord template build-1 ready                   # keep it as it is now, running
sashcord start ready test-1 test-2 test-3         # three more, already running
sashcord sleep test-1 && sashcord wake test-1     # away, and back where it was
sashcord tunnel build-1 8080 13389:3389           # a website in it, and its screen, on this computer's own ports
```

Or all of it in one line: start a Windows that is already running, put a file in it, run a command, bring back the output and the exit code, and remove the machine.

```
$ sashcord run ready --put installer.ps1 'C:\installer.ps1' -- powershell -File 'C:\installer.ps1'
```

There is the same [from TypeScript](#from-typescript). Nothing in Windows opens a port:

```
your code ── virtax API ── door ── Sashcord's host service ── Sashcord in Windows
             (a tunnel)   (a small     (one on every worker)     (a Windows service)
                           machine)
```

**On a real job, part of Python's own tests, it cut 10 min 23 s to 5 min 14 s**, the preparing counted ([the job](#a-real-job-pythons-own-tests)).

## For judges

1. **Run it yourself, with one press.** From a fork, every check passed ([what it gave](results/runs/fork-of-2-january)). It needs no secret, no server and no money:
   1. [Fork this repository](https://github.com/Non19614/sashcord/fork).
   2. In your fork, open **Actions** and press "I understand my workflows, go ahead and enable them".
   3. Choose **For judges, one press** on the left, press **Run workflow**, and press it again in the box that opens.

   On two free computers it installs Windows Server 2025 and Windows 11, shows that virtax as released does not start Windows, changes virtax, and runs the checks. I did this from a fork in my other account on 2 January: Windows Server's checks took **42 minutes**, and Windows 11's **107**, of which that computer took 76 to install it (on others it took 12 to 21). Or use [one command](#run-it) on a Linux server with KVM.
2. **Read the three changes to virtax:** [Windows starts](virtax/1-windows-starts.patch), [shadow stacks](virtax/2-shadow-stack.patch) and [a TPM](virtax/3-tpm.patch), and [why each was needed](#how-it-works).
3. **Read what failed:** [results/PASS-WINDOWS.md](results/PASS-WINDOWS.md). Every pass mark was written before its run, and every FAILED is still there.
4. **See everything run at once:** [the last full run](https://github.com/Non19614/sashcord/actions/runs/53344440235), nine computers, each of which installs its own Windows. What it gave is kept in [results/runs](results/runs/53344440235). Eight are green. On the ninth a copy froze while it ran Python's tests, which is [a limit I do not hide](#what-it-does-not-do).

| Judged on | Where it is met |
|---|---|
| What it does with virtax | **Points** start a running Windows again and again, and keep a sleeping one until it is known to be well. **Hibernation** puts it away. A **host service** of Sashcord's on every worker is how code gets in, and how a copy learns its name and the time. **Tunnels** carry it all: [How it works](#how-it-works) |
| How hard the problem is | Two faults of the hypervisor, **both since confirmed by virtax's team** ([#3274](https://github.com/boxd-sh/virtax/issues/3274), [#3356](https://github.com/boxd-sh/virtax/issues/3356)): [Windows did not start](#why-windows-did-not-start), and [it crashed after a sleep](#why-it-crashed-after-a-sleep). [A TPM built into the hypervisor](#windows-11-a-tpm-and-secure-boot), with firmware that had to be mended twice. And [an interrupt given to Windows while it held it back](#every-wake-through-sashcord-is-checked) |
| How well it is built | Pass marks written before each run, failures kept, tests for the code and for the changes to virtax, a setup of one command that is itself tested: [What I measured](#what-i-measured-and-where-to-check-it) |

## What I measured, and where to check it

Every row is from a real run on free GitHub computers. The rows with a W or a D are from the two full runs of 2 January 2027, and each other row names its own. Those were on an Intel Xeon 6975P-C and six AMD computers (EPYC 7763, 9V45 and 9V74), whose whole results are in [runs/53332639531](results/runs/53332639531) and [runs/53344440235](results/runs/53344440235).

| Claim | Measured | How to check |
|---|---|---|
| virtax as released does not start Windows | no answer in 120 s | W0 in [checks-1.txt](results/runs/53332639531/checks-1.txt) |
| With my changes, one command starts it | Intel 13.6 s, AMD 18.8 to 29.8 s | W3 |
| A copy of a running Windows answers under its own name. Keeping the template takes 0.6 to 3.0 s first, once | Intel 3.0 s, AMD 5.2 to 7.9 s | D3 |
| Three copies at once | Intel 4.4 s, AMD 11.4 to 21.2 s | D7 |
| One command in a Windows made for it and removed after it | Intel 11.4 s, AMD 16.0 to 21.8 s | D8 |
| Awake after a minute's sleep, its clock right to 0.06 s | Intel 1.1 s, AMD 0.6 to 1.5 s | D4 |
| 200 MB into Windows, and out | 1.5 to 2.9 s, and 1.0 to 2.1 s, the same bytes | D2 |
| The same through a tunnel, out and in | 1.4 to 5.8 s, and 1.2 to 6.4 s, the same bytes. 50 connections at once, 50 right answers | D12 |
| Windows' own screen, with its firewall shut | opened, and what was typed there was done | D13 |
| A Windows that I held still on purpose is not put to sleep | refused after 15 s on each of seven computers. Let go, it went on with its program | D17 |
| Twenty sleeps in a row, with a program that has to be there after each | 140 sleeps on seven computers, none lost | W7 |
| Windows 11, ten copies one after another, each with its name, its TPM ready and the key in it | 10 of 10 at the first try on each of two computers, after 20 to 41 s | E10 in [runs/53318693973](results/runs/53318693973) |
| Running Windows at once, of 2 GB each, on 4 processors and 16 GB | 15 of 15 on a newer computer, in 10 GB. 10 of 10 on six of seven. **On the other all ten started, and 4 still answered at the end** | [K1](results/runs/53310283847/many-1.txt), [M2](results/runs/53291013233), [M2, which FAILED](results/runs/53332639531/many-1.txt) |
| The second change ends the crashes at a shadow stack (stop 0x50) on AMD | 25 of 99 sleeps crashed without it, 0 of 137 with it | [PASS-WINDOWS.md](results/PASS-WINDOWS.md) |
| The watch makes silent wakes and copies rare on AMD. It does not end them | With it 2 faults in 7,308, without it 18 in 3,468. On and off in turn, on the same computers: 0 of 1,356 against 8 of 1,344, and 1.002 times as long | [S2](results/runs/53302383622), [S1](results/runs/53289971089), [L1, which FAILED](results/runs/53322398638), [G5](results/runs/53205977668) |
| Without the watch, none is lost either | 1,593 wakes and 531 copies: 10 silent, all put back, 0 lost | G5 in [runs/53205977668](results/runs/53205977668) |
| Python's own 13,465 tests, on prepared copies | 5 min 14 s, against 10 min 23 s on new machines, on 1 January. 5 min 28 s against 10 min 51 s, 4 min 48 s against 9 min 50 s, and 4 min 24 s against 9 min 49 s, on 2 January. **One run more did not end: a copy froze at its work** | J1 to J3 in [PASS-SASHCORD.md](results/PASS-SASHCORD.md), [job-2.txt](results/runs/53270345166/job-2.txt) [job-1.txt](results/runs/53332639531/job-1.txt) and [job-2.txt](results/runs/53344440235/job-2.txt), and [the one that FAILED](results/runs/53344440235/job-1.txt) |

The workflow "Windows on virtax" runs all of this again.

## The problem

- virtax's home page shows a Windows machine. Windows Server 2025 stops there as its kernel starts, and stays stopped. I saw it on Intel and on AMD, on 0.1.29, on 0.1.30, and on [0.1.31](results/runs/53348927436), which came out on 2 January 2027.
- Once it starts, it can crash after a sleep on AMD processors that have shadow stacks: 25 sleeps of 99 on seven AMD computers, each with the same stop code.
- A machine that starts its own system runs nothing of virtax's, so `vx machine exec`, `fs` and `tunnel` do not work in it (Sashcord has its own `exec`, `put`, `get` and `tunnel`), and nothing tells it that it was copied or was asleep. A copy keeps the first one's name. A Windows that slept for 20 seconds came back 21 seconds behind, and stayed so.
- Fresh Windows machines are slow elsewhere too: Depot puts GitHub's Windows runners at [2 to 5 minutes to start](https://depot.dev/blog/windows-github-actions-runners), and SuperCI measured [about 1 minute 45 seconds](https://superci.dev/blog/github-actions-windows-runners). Sandboxes built on Firecracker [cannot start Windows at all](https://github.com/kvcache-ai/AgentENV/issues/390).

## How it works

### Why Windows did not start

virtax shows a machine KVM's own CPUID leaves, and none of Hyper-V's. Windows started through firmware needs them. Without them its kernel ends in a loop of a few instructions, at the same place on both processors, and asks nothing more of its host.

To be sure, I started the same image in Cloud Hypervisor, whose devices are much like virtax's. With `kvm_hyperv=on` it starts, and with `off` it stops the same way.

[virtax/1-windows-starts.patch](virtax/1-windows-starts.patch) shows machines that start through firmware Hyper-V's leaves, and moves KVM's own beside them, where Linux still finds them. It uses only what KVM already lists as a machine's state, so they need no more to be captured and started again. I tried Hyper-V's timers too. Windows starts as well without them, so they are left out.

**virtax's team confirmed this fault** when I reported it ([#3356](https://github.com/boxd-sh/virtax/issues/3356)), and says that what it is building "is close to what you found enough": Hyper-V's leaves for these machines, with KVM's own moved up, and no Hyper-V timers.

### Why it crashed after a sleep

Windows said why itself: stop code 0x50, at address -8, by an access to a shadow stack. That is a second stack of return addresses, which newer processors keep and check. KVM gives a processor's place in it as a register of its own, apart from the list virtax reads when it saves a machine. So a machine woke with that place at zero.

[virtax/2-shadow-stack.patch](virtax/2-shadow-stack.patch) saves it and puts it back. virtax's saved state already had room for such registers, which its arm64 side uses.

**I ran into this crash with Sashcord and fixed it in [d227acb](https://github.com/Non19614/sashcord/commit/d227acb), on 31 December 2026 at 21:57 UTC.** [Issue #3274](https://github.com/boxd-sh/virtax/issues/3274), opened by somebody else at 22:21 UTC the same day, points to this fix, and virtax's team confirmed the fault there.

### Windows 11: a TPM and Secure Boot

Windows 11 asks for both, and virtax has neither. **Windows 11 Enterprise now installs itself, with none of its own checks turned off, and runs on virtax**: its TPM is ready, Secure Boot is on, and a key that stays in the TPM still signs after a sleep, in a copy, and after Windows restarts itself ([E1 to E8](results/runs/53313858207/tpm-win11-1.txt)). Ten copies of one, on each of two computers, all answered at their first try ([E10](results/runs/53318693973)). A first copy taken minutes after Windows 11 was installed is slower: 81 and 108 seconds.

virtax's own comparison with VMware names ["Windows 11 guests with a virtual TPM"](https://virtax.dev/blog/virtax-vs-vmware/) as a reason to take vSphere.

- **The TPM is inside the hypervisor** ([virtax/3-tpm.patch](virtax/3-tpm.patch)), and not a program beside each machine. So what it holds is simply a part of the machine's saved state, and goes into a sleep, a point and a copy with no more work.
- **Copies must not share their luck.** Where a TPM's random numbers come from is in its state too. Two copies of one machine drew the same numbers, and would have made the same new keys. Now the host stirs its own into each at every restore. Take that line out, and the patch's own test fails. What the first one already had, its keys and the seeds they come from, each copy has too.
- **The firmware** is the one virtax takes, at the same commit, with the TPM's part and Secure Boot turned on ([scripts/build-firmware.sh](scripts/build-firmware.sh)). It has Microsoft's keys, and they are there before the first thing is measured into the TPM.

It took four tries. The firmware took its keys for its code, and ran off the end of memory. Then Windows crashed seconds after it had started: it renews Secure Boot's keys while it runs, and the firmware checked them with OpenSSL 3, which still held addresses from before Windows had moved it. Then `Get-Tpm` failed for want of one more table. All of it is in [results/PASS-WINDOWS.md](results/PASS-WINDOWS.md).

### How your code reaches into Windows

The drawing is [at the top](#what-your-code-can-do).

- **The host service** ([host/](host)) is one of virtax's own kind, so every machine reaches it at one address, even one that may send nothing to the outside. virtax tells it which machine is calling, so no machine can pass for another.
- **The service in Windows** ([windows/Sashcord.cs](windows/Sashcord.cs)) opens no port. It asks the host service once a second who it is and what time it is. After a copy or a sleep it puts the name and the clock right. Its commands come the same way.
- **A tunnel** goes the same way. The service in Windows connects to the program from the inside, and passes on what each side says. So a website, a database or Windows' own screen opens at a port of your computer, while Windows' firewall stays shut.
- **The door** is a small machine that passes virtax's tunnel on to the host service. Only a machine of that name may ask for anything, and only who holds an API key can make one.

### Every wake through Sashcord is checked

On AMD, a Windows that is put back from its saved state now and then says nothing, or crashes and starts again without its programs ([below](#what-it-does-not-do)). The same saved state is good nearly every time. So Sashcord takes a point of the sleeping machine before it wakes it, which copies nothing, and keeps it until Windows speaks under its own name with the right time. When nothing is heard for 10 seconds before that, it starts another machine from that point, with the same name, memory and programs, and removes the silent one. It does the same when Windows answers but has been up for no longer than since it was put back, because then it started again. A new copy is checked the same way.

On six AMD computers with virtax 0.1.30, **10 of 2,124 wakes and copies went wrong. All 10 were put back, none was lost, and each had the program that ran in it** ([G5](results/runs/53205977668)). Two runs before that each found a hole, which I closed: a Windows that said one word and fell silent, and one that had started again and answered as if nothing had happened. When I made one say nothing on purpose, it was back after 12 to 15 seconds, and a copy after 31. One that I started again on purpose was back after 15 to 19.

**The fault behind it can be made rare.** In a recording of a silent one, the clock's interrupt was given to Windows while it was holding interrupts back, 77 ms after it had been put back. On AMD, KVM looks at Windows' writes to the register that holds them back (CR8) only while an interrupt waits, and one such write had not arrived. I reported it to virtax as [#3398](https://github.com/boxd-sh/virtax/issues/3398), with what I know of its cause and what I do not. Their team read their own saving and restoring against it and found nothing there that could do this. They think that it points below virtax, at the hypervisor under my computers or at KVM on top of that one, and say that this is not certain. They will count it on AMD servers that are not virtual. So it may be a fault of computers like mine only, **and nobody has shown that yet**. A small kernel module ([host/cr8-watch](host/cr8-watch)) has KVM look at every one of them, for the first 250 ms of a processor that was put back. **In one run that had it on in every other round, none of 1,356 wakes and copies was silent with it, and 8 of 1,344 were without.** Over every run with it, 2 of 7,308 went wrong, about 1 in 3,650. Without it, 18 of 3,468 did, about 1 in 190. It costs nothing I can measure: a round took 1.002 times as long. Looking for a whole minute had made everything take 1.9 times as long, which is why I first left it out. The 250 ms begin with a processor's thread, so a machine that is put back and stays paused, or is only paused and resumed, is not watched. `setup.sh` installs it on AMD servers ([S1 and S2](results/PASS-WINDOWS.md)).

### Is it healthy?

```
$ sashcord metrics
sashcord_windows 1
sashcord_put_back_total{what="wake",result="answered"} 2
sashcord_put_back_total{what="wake",result="silent"} 1
sashcord_recovered_total{what="wake"} 1
```

These are some of the lines from the run above, in the format Prometheus reads. They say how many Windows answer now, how far each clock is off, how many wakes and copies answered or said nothing, and how many were put back. The silent wake there was made on purpose.

## A real job: Python's own tests

I ran 24 of the test files of Python 3.14.11 in Windows, in three parts ([examples/python-tests.ts](examples/python-tests.ts)). All 13,465 tests gave the same results each way, and no file failed.

| | AMD EPYC 9V74 | Intel Xeon 6973P-C |
|---|---|---|
| A new Windows for each part, with Python installed each time | 10 min 23 s | 10 min 31 s |
| Python installed once, then three copies at once. The installing is counted | **5 min 14 s** | **6 min 1 s** |

Both computers have only 4 processors, which the three copies share. The workflow "Windows on virtax" runs it again.

## Run it

On a Linux server that does nothing else, with KVM, Linux 6.17 or later (Ubuntu 26.04 has it), 12 GiB of memory and 90 GB free:

```bash
git clone https://github.com/Non19614/sashcord && cd sashcord
./setup.sh --check   # only looks whether the server will do
./setup.sh
```

It installs virtax and Sashcord, builds the changed hypervisor, installs Windows with nobody at the keyboard, and then starts a Windows, runs a command in it, puts it to sleep and wakes it. It took 27 minutes on a free GitHub computer with 4 processors. It asks before it changes anything. If it stops halfway, run it again: it goes on from there. Windows comes from Microsoft as the 180-day evaluation version, and going on means you accept Microsoft's terms.

Then `. ~/sashcord-server/env.sh`, and every command [above](#what-your-code-can-do) works. `sashcord help` lists the rest: `put`, `get`, `copy`, `run`, `remove`.

For the screen, open `127.0.0.1:13389` in any Remote Desktop program, as `Administrator`. The password is in `~/sashcord-server/windows/administrator.txt`.

<details>
<summary>On a virtax cluster you already have</summary>

It has to be virtax 0.1.30 on x86-64, and you need Node 22 and [Rust](https://rustup.rs).

```bash
git clone https://github.com/Non19614/sashcord && cd sashcord && npm ci && npm run build && npm link

# 1. The change to virtax. Build it, then run install-vmm.sh on each worker while nothing runs there.
bash scripts/build-vmm.sh vmm && bash scripts/build-firmware.sh vmm
bash scripts/install-vmm.sh vmm/virtax-vmm vmm/CLOUDHV.fd
bash scripts/install-watch.sh   # on AMD workers

# 2. The host service. Add this to cluster.toml, then run virtax-install up.
#    [[cluster.host_services]]
#    name = "sashcord"
#    at = "10.64.255.200"
#    image = "ghcr.io/non19614/sashcord-host:0.2.0"

# 3. A Windows image, and onto virtax.
bash scripts/build-image.sh 2025 ~/windows
export VIRTAX_API=... VIRTAX_API_KEY=...
sashcord load ~/windows/windows.raw windows
```

</details>

### From TypeScript

The SDK and the command line tool are [on npm](https://www.npmjs.com/package/sashcord): `npm install sashcord`. The server they talk to still needs [the setup](#run-it).

```ts
import { connect } from "virtax";
import { Sashcord } from "sashcord";

const sashcord = new Sashcord(await connect());
const build = await sashcord.find("build-1");
const template = await sashcord.template(build);
const website = await sashcord.connect(build, 8080); // a stream, to a program that listens in Windows
const { code, output } = await sashcord.run(template, ["powershell", "-File", "C:\\test.ps1"], { files: { "C:\\test.ps1": script } });
```

## Questions

**Does it work on virtax as released?** No. Windows does not start there, so each worker needs my changed `virtax-vmm`. virtax's team writes its own changes. The shadow-stack fault is virtax's [issue #3274](https://github.com/boxd-sh/virtax/issues/3274), whose reporter points to this repository's fix and its test. virtax's team confirmed it there and its own fix is in the code of **0.1.31**, released on 2 January 2027. Windows [does not start on 0.1.31 either](results/runs/53348927436): I tried it on two computers. Sashcord is built for 0.1.30 and brings its own. The other, that Windows does not start without Hyper-V's leaves, I reported as [issue #3356](https://github.com/boxd-sh/virtax/issues/3356) on 2 January 2027. They confirmed it within the hour, and are building a change close to mine for a later release. Once both are mended there, Windows Server needs only Sashcord's host service.

**Why not use SSH or WinRM?** Both need a port open in Windows, a password, and a network that lets you in. They also do not put the name and the clock right after a copy or a sleep. Sashcord opens no port, and works in a Windows that may reach nothing outside.

**Can one Windows reach another through it?** No. virtax tells the host service which machine is calling, and a machine gets only its own calls. Another machine that asks is refused, which is check D6.

**What happens to my programs in a copy or a sleep?** They go on where they were. The checks start a program first, and look for the same process afterwards.

**Is the time in the table real?** It is from free GitHub computers, with virtax running inside a cloud machine. I have not measured a server of its own.

**Can I see it run without a server?** Yes. Fork this repository and start the workflow "Windows on virtax" or "One command". The logs show each step.

## What it does not do

- **On AMD a wake or copy can still fall silent, or start again: 2 in 7,308 with the watch.** One was put back from the same save, as Sashcord does, and has a new id and a new address. **The other was lost.** It had woken and answered, froze in the seconds after, and was put to sleep frozen, so what was saved of it was silent at every try. Since then Sashcord refuses to put a Windows to sleep that has stopped answering. I tried that on seven computers with a Windows that **I held still on purpose**, and it refused after 15 seconds (D17). It has not yet met one that froze by itself. So it can tell you sooner, **it does not bring a frozen Windows back, and I have not shown that it prevents a loss**. My mark for that run was that none is lost, and it [FAILED](results/PASS-WINDOWS.md#the-long-run-written-before-its-run). My computers were themselves virtual machines on Hyper-V, which is [where virtax's team thinks the fault may be](https://github.com/boxd-sh/virtax/issues/3398). I have not tried an AMD server of its own.
- **A copy can freeze while it works.** In the last full run one on an EPYC 9V45 stopped in the middle of Python's tests. My counts of wakes and copies are of a Windows with little to do, so they do not say how often this happens. What was under way ends with an error after two minutes of silence, and another copy can be started from the template. Sashcord does not do that by itself.
- **Only a wake or a copy through Sashcord is checked.** One by `vx machine wake`, or by virtax itself when a connection comes for a sleeping machine, is not.
- **A copy of Windows 11 made soon after its first start is slow**: 74 seconds to more than 4 minutes, since Windows is still busy with itself. Ten made later took 20 to 41 seconds. In one run the copy answered and the next command got nothing for 40 minutes. I do not know why, and that check [FAILED](results/PASS-WINDOWS.md#the-full-run-on-main-run-53332639531).
- **The TPM lives as long as its machine does.** What it holds is in memory and in virtax's saved states, and not on a disk. A machine that is stopped and started has a new, empty TPM, as if the chip had been changed: keys in it are gone, and BitLocker would ask for its recovery key. A copy has the keys its first one had, and no maker's certificate says the TPM is genuine, so it cannot prove itself to a service that asks.
- **Secure Boot here stops what starts before Windows, and not Windows' own kernel.** The firmware keeps its keys in the machine's memory, without the processor mode that would guard them, and has them anew at each start.
- **A saved state with a TPM needs the changed hypervisor.** One as released takes it, and leaves the TPM out without a word. virtax has a version number in its states for this. Raising it needs a change to its worker too, which I left.
- **It needs a changed hypervisor.** virtax takes bug reports and writes its own changes, so until it does, each worker needs `install-vmm.sh`, and again after an upgrade.
- **I tried Windows Server 2025 Core and Windows 11 Enterprise, both as evaluation versions, and nothing else.** One worker, nested inside a cloud machine. Moving a running Windows to another worker has [not passed its marks](results/PASS-WINDOWS.md#a-move-between-two-servers-the-other-way-round-written-before-its-first-run). My second server was itself a virtual machine, on the first one, since I have no two servers side by side. virtax moved a running Windows there in 2 to 5 seconds, and then nothing was heard from it, on five computers of six (on the sixth it went on, and its clock was 2.6 seconds off, where the mark allowed 2). Moved back, it went on each time I tried, on four computers: the same program, the right name and clock, and nothing lost on a connection that was open all along.
- **Commands run as SYSTEM.** There is no choice of user yet.
- **A name changed while Windows runs is not whole.** What asks for the computer's name gets the new one. A program that read it before keeps the old one, and Windows takes it fully at its next start.
- **Copies share what Windows made at its first start**, such as its machine SID. Do not join copies to one domain.
- **The clock is right to about two tenths of a second**, checked once a second. A program that reads it in the first moment after a wake may still see the old time.
- **Windows images are yours to license.** Never publish one. My own test image is kept in one place, this repository's Actions cache, for the days of the evaluation at most. Somebody outside could read it only through a pull request whose workflow I let run, and the repository asks me for each one. That is why `load` exists: virtax fetches an image only from a public address.

## What is new

All of it was written for the virtax holiday hackathon, on 31 December 2026 and after. It builds on virtax 0.1.30 and its TypeScript SDK, and on the virtio-win drivers. I built it with Claude, an AI assistant. The look of [its site](https://non19614.github.io/sashcord/) starts from the free template [GateWell](https://www.framer.com/marketplace/templates/gatewell/) by Creative Dima ([what I took from it](docs/design/system.md)).

Sashcord is under the Apache License 2.0. The patches change virtax's own core, which stays under [virtax's licence](https://github.com/boxd-sh/virtax/blob/main/LICENSE).
