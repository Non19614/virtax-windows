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

## Third run, 31 December 2026: the cause is found

The same on an Intel and on an AMD computer:

- **D1 PASSED**: Cloud Hypervisor starts this image with Hyper-V's hints on. **D2 FAILED**: with them off, it stops where virtax does.
- **D3 and D4 FAILED**: on virtax, Windows' kernel stops in a loop of a few instructions and asks nothing more of its host. The loop is at the same place on both computers.

So Windows Server 2025 needs a hypervisor to say it is one Windows knows, and virtax does not say so. QEMU without the hints did start it, on both computers: it also gives old timers that neither virtax nor Cloud Hypervisor has.

## The fourth run, written before it

`virtax/0.1.29-windows.patch` makes virtax say it, for machines started through firmware only, and carries what that adds when a machine is saved.

- **W0** virtax as released still does not start Windows, in the same run.
- **F1** is only a question: is it enough to give the hints without Hyper-V's timers?
- **W3** as before: Windows starts on virtax, with the change, and the page inside it answers.
- **W4** as before, and the copy goes on from the first one's memory: the page is the same process.
- **W5** Windows sleeps (hibernate), wakes, and goes on counting.
- **W6** Debian still starts with the change.

## Fourth run, 31 December 2026: Windows starts on virtax

On an Intel computer, all passed. **W0**: as released, nothing came in 3 minutes. **W3**: with the change, Windows answered after 29.7 s. **W4**: a copy of it answered 2.4 s after it was asked for, with the first one's memory. **W5**: asleep and awake, it answered 0.4 s after it was woken. **W6**: Debian still starts. **F1**: without Hyper-V's timers it does not start, so they stay.

On an AMD computer, **W1 FAILED**: Windows' setup fell over in QEMU and started again from nothing, before virtax was there. So this run says nothing about AMD. The script now tries the setup up to three times.

The run also showed two faults that no pass mark asked about. After its sleep Windows' clock was 21 s behind, and stayed behind. And a copy kept the first one's name.

## Fifth run, 31 December 2026: W3 FAILED on AMD, and the fourth run read again

W3 failed on three AMD computers: Windows stopped where it stops as released. It did run on the hypervisor as released. virtax's worker keeps one hypervisor started ahead, and a restarted worker takes it over, so the first machine after my change of the program did not get the changed one.

The process numbers in the fourth run's log show the same there:

- **F1 is void.** It ran on the hypervisor as released, so it says nothing about Hyper-V's timers.
- **W3 to W5 stand, for another build than I wrote.** Windows had started on the build *without* the timers.

The script now ends every old hypervisor, and each mark compares the program behind every running machine with the one it is meant to test. The change now leaves the timers out, and F1 asks what they add.

## Sixth run, 31 December 2026: Windows starts on Intel and on AMD

On an Intel Xeon 6975P-C and an AMD EPYC 9V45, with the program behind every machine compared each time:

- **W0**: on the hypervisor as released, nothing came in 120 s, on both.
- **F1**: with the change and Hyper-V's timers, Windows answered after 15.2 s and 19.2 s.
- **W3**: with the change and no timers, it answered after **16.4 s and 13.4 s**. So the timers add nothing that shows here, and the change leaves them out for good: it is now two files of virtax's.
- **W6**: Debian still starts, on both.

On a third computer, an AMD EPYC 7763, W3 passed after 17.6 s, and then **D4 FAILED** (see PASS-SASHCORD.md): Windows woke, and started again from nothing 9 seconds later. It is the only time in the 4 wakes and 10 copies of all the runs so far. I do not know why yet.

## Written before the next run

- **W7** A program in Windows lives through twenty sleeps, of 2 to 47 seconds. When Windows starts again instead, its own record of why is kept.
- **F2** is a question: is it any different with Hyper-V's timers?

## Seventh run, 31 December 2026: W7 PASSED on two Intel computers and FAILED on AMD

| | W7, twenty sleeps | F2, with Hyper-V's timers |
|---|---|---|
| Intel Xeon Platinum 8573C | 0 lost | 0 lost |
| Intel Xeon 6973P-C | 0 lost | 0 lost |
| **AMD EPYC 9V45** | **6 lost** | **7 lost** |

The timers make no difference, so that question is closed.

All 13 times Windows gave the same reason: stop code 0x50, a page fault at address -8, by an access of kind 0x44. I read that kind as an access to a shadow stack, from a program. A shadow stack is a second stack of return addresses that the processor keeps and checks. At -8, its pointer would have been 0.

KVM gives that pointer in a register of its own (`KVM_REG_GUEST_SSP`, since Linux 6.18). KVM's list of MSRs does not name it. virtax reads that list and not the register, so a machine wakes with the pointer at 0.

`virtax/2-shadow-stack.patch` reads it with the rest and puts it back. virtax's saved state already had a place for such registers, which its arm64 side uses.

## Written before the next run

- **W7** as before: twenty sleeps, none lost, now with both changes. An AMD computer has to be among those that pass. If AMD still loses any, the reading above is wrong, or not the whole of it.
- **F3** compares: ten sleeps with the first change only, on the same computer.
- On KVM, a processor saved with its shadow stack in use has it back after a restore (a new test in virtax's own suite).


## Eighth run, 1 January 2027: both changes, on AMD

An AMD EPYC 9V74, which has shadow stacks:

| | |
|---|---|
| W3, one command starts Windows | 28.2 s |
| D4, awake after a minute's sleep | 1.3 s, its clock put right by 61.5 s |
| **W7, twenty sleeps with both changes** | **0 lost**, the slowest wake 1.7 s |
| F3, the first change only | Windows was lost at its first sleep and did not come back |

F3's own line says "10 of 10 sleeps lost it". **That line is wrong, and the mistake was in my script**: Windows never answered again after the first sleep, and the other nine found the same dead machine. It is one loss and not ten. The script now puts a lost machine on its feet before the next sleep, and says whether Windows started again or said nothing.

Two more AMD EPYC 9V74 computers **FAILED**:

- **W3** on one: `sashcord create` asked its door before anything listened there. Sashcord now waits for that.
- **D4** on the other: the silent wake, below. The script then fell over, and the run was counted as a success. A run that does not reach its end now fails.

## Ninth run, 1 January 2027: W7 PASSED on six AMD computers and FAILED on one

| | Twenty sleeps with both changes | Ten sleeps with the first change only |
|---|---|---|
| AMD EPYC 9V74 | 0 lost | lost at the first, said nothing |
| AMD EPYC 9V74 | 0 lost | 2 lost: 1 crashed, 1 said nothing |
| AMD EPYC 9V74 | 0 lost | 2 crashed |
| AMD EPYC 7763 | 0 lost | 3 crashed |
| AMD EPYC 9V45 | 0 lost | 1 crashed |
| AMD EPYC 7763 | 0 lost | 3 crashed, then 1 said nothing at the ninth |
| AMD EPYC 7763 | **FAILED**: said nothing at the seventeenth | 2 crashed |

**No crash in 137 sleeps with both changes, and one silent wake.** The first row is the eighth run's. Without the second change every crash had the same stop: 0x50 at 0xfffffffffffffff8, access 0x44.

D7 also **FAILED** on one EPYC 7763. Three machines were started from one template. Two answered, and the third said nothing.

## The silent wake

Windows with both changes woke from its first sleep and said nothing for five minutes. virtax had woken it as always. Twice the same was seen with the first change only, so the second does not cause it. I do not know the cause yet.

Seen so far: two machines at their first sleep, one at its ninth, one at its tenth, one at its seventeenth, and one copy of three. All were on AMD, on EPYC 9V74 and 7763, and none on Intel.

The three copies came from one saved state, and two of them were well. So what was saved was good, and it is the putting back that goes wrong now and then.

## Written before the next run

- **H1** On every AMD computer GitHub gives: a new Windows, asleep as soon as it answers, four times, then the next new Windows, for 70 minutes. Every second one has both processors busy. None may be lost. When one says nothing, its processors, its interrupts, its network and Windows' own record are kept.

## Tenth run, 1 January 2027: H1 FAILED, and what the silent wake is

GitHub gave five AMD computers. One **FAILED** at W1: Windows was not installed in 84 minutes. The other four:

| | First sleeps of new machines | Said nothing |
|---|---|---|
| AMD EPYC 7763 | 120 | 1 |
| AMD EPYC 7763 | 63 | 4 |
| AMD EPYC 9V74 | 124 | 0 |
| AMD EPYC 9V74 | 124 | 0 |

Two more came late: an EPYC 9V74 with 1 of 118, and an EPYC 7763 with 0 of 64, whose run was cut short.

**6 of 613.** On one more EPYC 7763 every other check passed: W7 lost none of 20 with both changes, and Windows crashed in 3 of 10 without the second.

Windows is not dead in any of the five. Both its processors run, and each waits for a lock that never opens: 80,000 to 90,000 times in 5 seconds Windows told its host that it waits long for one (hypercall 8). Its timer still ticks. Another sleep does not help, and Windows has no crash on record.

A lock that one processor has opened and the other still sees shut would look like this. It would mean that a processor goes on using an old page of memory. Two things could do that, and both are in KVM on AMD:

1. **KVM's answer to Windows' own flush requests.** Windows may ask its host by hypercall to make the other processors forget old addresses. Linux before 7.2 does that on AMD with an instruction, INVLPGA, that was seen to corrupt Windows' memory ([the change to Linux](https://lkml.iu.edu/2607.2/15363.html)). These computers run 7.0. My first change is what tells Windows to ask in that way.
2. **Hyper-V under KVM.** GitHub's computers are Hyper-V machines, and KVM then uses a shortcut of Hyper-V's to flush its guests' page tables. A server of one's own has none of this.

## Written before the next run

Three groups of AMD computers, with the same image and the same rounds of copies and sleeps (`scripts/hunt.sh`):

- **now**: virtax with both changes, as before
- **plain**: the same, and KVM without Hyper-V's shortcut
- **noflush**: Windows is no longer told to ask for its flushes by hypercall

**H1** in a group: none lost. A group answers the question only if **now** loses some again. If plain and noflush both lose some, neither reading is right.

## Eleventh run, 1 January 2027: H1 FAILED in every group

| | Restores | Said nothing | Started again |
|---|---|---|---|
| now: EPYC 9V74 | 273 | 3 | 1 |
| plain: EPYC 9V74, 9V74, 7763, 9V45 | 1,223 | 11 | 1 |
| noflush: EPYC 9V45, 9V45, 9V74 | 1,098 | 3 | 3 |

**Neither reading is right.** Windows is lost without Hyper-V's shortcut, and it is lost when it is not told to flush by hypercall. noflush lost the fewest, but on other processors than the rest, so that says little. The first change stays as it was. (`scripts/hunt.sh` of this run, and the small module for plain, are at commit c200026.)

What it did show: 12 of the 22 were copies of a template that other copies started from without harm, so one saved state is good nearly every time and bad now and then.

In the same run W7 passed on an EPYC 9V45, 0 of 20 lost with both changes, and Windows crashed in 5 of 10 without the second.

## Written before the next run

Every AMD computer so far gave Windows shadow stacks, and no Intel one did. Four groups on AMD, each starting copies of one template over and over:

- **now**: virtax with both changes
- **noshadow**: Windows is shown no shadow stacks (`virtax/compare/noshadow.patch`)
- **one**: one processor instead of two
- **filled**: all of the machine's memory is put in place before it runs (`virtax/compare/filled.patch`)

**H1** in a group: none lost. Again it says something only if **now** loses some.

## Twelfth run, 1 January 2027: H1 FAILED in every group

Stopped once every group had lost a Windows, since that was the question.

| | Restores | Said nothing | Started again |
|---|---|---|---|
| now: EPYC 7763 | 70 | 1 | 1 |
| noshadow: EPYC 9V74, 7763 | 82 | 1 | 0 |
| one: EPYC 9V45, 9V74 | 252 | 1 | 2 |
| filled: EPYC 9V45, 7763 | 192 | 0 | 3 |

So it is not the shadow stacks, not two processors waiting for each other, and not pages that come in while Windows runs. **I do not know the cause, and I stop looking for it here.** What can be said is that it happens on AMD, as a machine is put back, in about 1 restore of 100, and that the same saved state is good the next time. Sashcord is built on that last part: see PASS-SASHCORD.md, D9 and H1.

## The run on the branch silent-wake, 1 January 2027: no cause found

On virtax 0.1.29, two groups of AMD computers, with the same image and rounds as before. The patches and what each outcome would mean are on the branch [silent-wake](https://github.com/Non19614/sashcord/tree/silent-wake).

| | Restores | Said nothing | Started again |
|---|---|---|---|
| **nohelper**: virtax makes no hidden processor beside the machine's own | 508 | 9 | 2 |
| **marks**: a mark of every 2 MiB of a copy's memory is written down before it runs | 506 | 1 | 4 |

- **The hidden processor is not the cause.** Without it the fault came as often.
- **The memory looked right before the machine ran.** Copies of one template start from the same memory. In 4 of the 5 bad copies it was the same as in the good ones, but for the one part of 1,024 that differs in every copy. The fifth had one more part of its own, and so had some of the good ones. So the fault seems to come after the start, and five cases are not proof.

## Written before the run on virtax 0.1.30, 1 January 2027

virtax 0.1.30 came out on 1 January at 05:47 UTC, after all the runs above. Both changes are still needed there, and both still fit: the first as it was, the second with one line in another place. Two of virtax's own changes touch what a wake goes through:

- A processor's nested state is now saved and put back. 0.1.29 left it out without saying so.
- A machine that is held still now finishes what its processors had begun, such as a write across two pages. 0.1.29 stopped in the middle.

So the silent wake may be gone. The same sleeps and copies as in the run of the wake check (`scripts/hunt.sh`), on as many AMD computers as GitHub gives. On 0.1.29 they said nothing 16 times of 2,040.

- **G1** At least 1,500 wakes and copies, and **none** says nothing: 0.1.30 mended it. At the old rate, that would come by chance less than once in 100,000 times.
- **G2** If one or more say nothing, neither change was the cause, and the README goes on saying that it is not known.
- **G3** Whether Windows was ever seen to run a hypervisor of its own, which 0.1.30 writes down. If it never was, the nested state cannot have been the cause, whatever G1 says.
- **W0 to W7, D1 to D9** all pass on 0.1.30, on Intel and on AMD. On 0.1.30 as released, Windows still does not start (W0).
- **S1 and S2** setup.sh passes on an empty computer with 0.1.30.

### What 0.1.30 gave (1 January 2027, run 53153993154)

| | wakes | copies | silent, and put back | lost |
|---|---|---|---|---|
| `hunt-30`, 8 AMD computers | 1,953 | 651 | 21 | 1 |

- **G1 FAILED.** 21 of 2,604 were silent. 0.1.30 does not cure it.
- **G3** virtax never saw Windows run a hypervisor of its own, so its nested state had nothing to do with it.
- **W0 to W7, D1 to D9** passed in all three `checks`, and **S1, S2** in `One command`.
- **One wake was lost, and that fault was Sashcord's.** The Windows said one word after it was put back, and nothing after that. Sashcord took the one word for an answer, waited five minutes for the rest and gave up. What was saved was still there, and the caller got an error. Now a Windows counts as back only once it speaks under its own name with the right time, and one that falls silent before that is put back (`#settles` in `sdk/index.ts`, two tests in `test/wake.test.ts`).
- **G4** (written before the run that tries it) At least 1,500 wakes and copies with that change, and none lost. **Passed** (run 53169177460): 2,340 wakes and 780 copies on ten AMD computers, 24 silent, all put back, none lost. All three `checks` passed again with it.

## The shortcut (written 1 January 2027, before its first run)

Our AMD computers are virtual machines on Hyper-V, and their kernels say `Hyper-V enlightened NPT TLB flush enabled`. With it, a flush by KVM clears what a guest's own page tables gave, and leaves the mappings from the guest's memory to the computer's to the Hyper-V below. A Windows that has just been put back has its shared pages swapped for its own as it writes to them, and each swap needs that second kind cleared. If one were missed, a processor would go on reading the old page, and could wait for ever on a lock that is free. That would be on AMD only, at random, and with nothing wrong in the saved state. **This is an idea. Nothing yet shows it.**

`host/full-flush` takes the shortcut back before `kvm_amd` is loaded. Nothing else differs from the `hunt-30` group.

- **F1** In each `hunt-full` computer the shortcut was on offer, and KVM was loaded again without it.
- **F2** At least 1,000 wakes and copies in `hunt-full`, with none silent and none without its program.
- **F3** `hunt-30`, with the shortcut, has silent ones at about the old rate (16 of 2,040).

F2 and F3 together say the shortcut is the cause. F2 without F3 says nothing about it. If F2 fails, the idea is wrong, and that is written here.

### What it gave (run 53157543319)

| | wakes | copies | silent |
|---|---|---|---|
| `hunt-full`, 5 AMD computers, without the shortcut | 1,170 | 390 | 11 |
| `hunt-30`, 8 AMD computers, with it | 1,953 | 651 | 21 |

**F1 passed, F3 passed, F2 FAILED.** Windows was silent as often without the shortcut. The idea was wrong. The code is on the branch `full-flush`, and not in Sashcord.

## The first moments (written 1 January 2027, before its run)

In the records of silent machines the processor that spins is asked again and again to take its clock's interrupt (vector 209) and is not given it, where the record shows that processor at all; the other processor takes its own. Something holds interrupts back from it. What, and since when, those records cannot say: they were begun a minute too late.

`scripts/watch.sh` writes down every exit and interrupt from before three copies start until they answer, and `virtax/compare/watch.patch` what each processor's local APIC held when it was kept and when it was put back. This is a look and not a fix, so it has one mark:

- **V1** At least one silent machine whose stuck processor can be followed from its first instruction to the moment its interrupts stop.

One thing to look for: an interrupt whose delivery a missing page cut short, and that was not given again. It would stay "in service" for ever, and hold back the clock's.

## The processor's own paging (written 1 January 2027, before its run)

Two of the recordings are in: machines that started again within a minute of being put back. What was put back into their processors was clean: no interrupt in service, none half given. Of 97 interrupts whose delivery a missing page cut short, in those and in healthy copies, all 97 were given again. So the guess above was wrong too. Memory, registers and interrupts are right when the machine starts, and it goes wrong a moment later.

What is left between Windows and its memory is the processor's nested paging, and KVM's use of it. Reports to KVM's developers in 2026 tell of guests on AMD that read old translations after a page was given up, one of them cured by `npt=0` alone. Two groups, each with one thing changed:

- **npt0**: KVM does without the processor's nested paging (`npt=0`), and keeps shadow page tables itself.
- **oldmmu**: nested paging stays, and KVM uses its older code for it (`tdp_mmu=0`).

Marks, each for a group by itself:

- **P1** The setting holds from before virtax is installed until the end.
- **P2** At least 1,000 wakes and copies, none silent and none without its program.

npt0 passing says the fault is in nested paging on these computers, or in KVM's use of it, and not in what virtax saves or in my two changes. oldmmu passing as well says it is KVM's newer code. npt0 failing says it is neither.

### What it gave (run 53178076719, stopped when oldmmu had failed)

- **oldmmu: P1 passed, P2 FAILED.** 7 of 408 were silent.
- **npt0: no answer.** P1 passed, and then not even Debian started on virtax within four minutes, so Windows was never tried.

## Found: an interrupt that Windows was holding back (1 January 2027, run 53168968264)

**V1 passed.** One of the two silent machines recorded, copy 12-3 of `hunt-watch-4`, went wrong inside the recording, 77 ms after its first processor began. Its first processor was in a stretch of the kernel that the clock's interrupt must not enter. Windows holds interrupts back by writing a priority to CR8, and lowers it at the end of that stretch. Before it got there:

1. A write in that stretch had to wait for a page.
2. The clock's interrupt (vector 209) came, and KVM gave it to Windows at that same instruction.
3. The clock's handler waited for a lock, and the processor never left that wait.

What the lock is I take from where the code goes, and not from Windows' source.

In the 28 recordings a clock's interrupt came four times while a processor was in that stretch:

| Did KVM look at the write to CR8 that began the stretch? | Interrupt held back | Interrupt given |
|---|---|---|
| yes (`write_cr8` is in the record) | 2 | 0 |
| no | 0 | 2 |

The second one given was to a copy that went on well: its write had not happened yet.

On AMD, KVM looks at a guest's writes to CR8 only while an interrupt waits. Otherwise the guest writes unseen, and KVM reads the value from the processor's VMCB at the next exit (`sync_cr8_to_lapic` in `arch/x86/kvm/svm/svm.c`). Here that value seems not to arrive. Who loses it I cannot see: KVM's code for it reads right to me, and under it is the Hyper-V these computers run on. Intel's processors do this another way.

## Every write looked at (written before its run)

`host/cr8-watch` is a small kernel module. It makes KVM look at every write to CR8 and changes nothing else. Three groups on AMD:

- **C1** The module is loaded before virtax is, and was used more than 1,000 times by the end.
- **C2** `hunt-cr8`: at least 1,500 wakes and copies, none silent, none lost. On 0.1.30 without it, 55 of about 7,200 were silent, so by chance this comes about once in 100,000 times.
- **C3** `hunt-watchcr8`, three copies at once: at least 600 restores, none silent, and none that started again. Without the module there were 2 and 7 in 1,379.
- **C4** `checks-cr8`: every check W and D passes with the module, and what it costs in time is written down.

C1 to C3 together say that this is the cause, and that looking mends it. If C2 fails, it is not, or not the only one.

### Stopped, and made cheaper (written before its run)

That run (53184249393) was stopped after 76 minutes and answered nothing. The module held, and none of its `hunt` computers had got as far as its first round, which takes about 12 minutes without it: the image alone is an installation, and every write to CR8 had become an exit. A mending that costs this much is not one.

I had also claimed too much above. Over all recordings, the value a guest wrote unseen was there at the next exit in hundreds of cases, some of which look like the two that went wrong. So it is lost seldom, and the two cases do not prove the cause.

Every silent Windows was so within seconds of being put back. So now the module looks only for a processor's first 60 seconds. Marks C1 to C4 stay as they are, with one more:

- **C5** The image, the copies and the wakes take no more than a quarter longer than without the module, by the middle of `checks` and `hunt`.

### What it gave (run 53193826167)

| | wakes | copies | silent | the middle round of 12 took |
|---|---|---|---|---|
| `hunt-cr8`, 7 AMD computers, with the module | 963 | 321 | **0** | 212 s |
| `hunt-30`, 9 of its 10 computers, without it | | | 24 of 3,120 in all ten | 111 s |

- **C1 passed.** The module was there to the end on each computer that finished.
- **C2 is not met as written.** None of 1,284 was silent, and the mark asked for 1,500: the computers were too slow to get there. At the rate without the module there would have been about 10, and none by chance once in 20,000 times.
- **C3 is not met either:** 93 restores by the time I stopped reading, none silent and none started again. The mark asked for 600.
- **C4** had no answer from an AMD computer when I stopped reading.
- **C5 FAILED.** A round took 1.9 times as long, where the mark allowed 1.25.

So the silent wake seems to be this: an interrupt given to a Windows that was holding it back. The mending is not worth its price. It slows every wake by seconds, to spare about 1 in 130 of them the 13 seconds of being put back. **Sashcord does not use it**, and goes on putting silent machines back. The module stays on the branch `tpr`, for whoever wants to follow this into KVM or Hyper-V.

## A Windows that started again (written before its run)

On `main`, `hunt-1` met the other face of this fault: 1 copy of 369 wakes and copies crashed as it was put back (stop code 0xA), started again by itself and answered, with its name and the right time. Sashcord took it for good, and its program was gone. In the recordings above this came as often as silence.

It can be seen without knowing the cause. Windows says when it started. One that has been up for no longer than since it was put back has started again, and is now put back from the save like a silent one.

- **D10** A wake after which Windows is started again from its disk on purpose is put back, with its program.
- **G5** `hunt`: at least 1,500 wakes and copies, none lost and **none without its program**.

### What it gave (run 53205977668)

- **D10 passed** on all three computers, one with Intel and two with AMD: back with its program after 15 to 19 seconds. So did every other check, W and D.
- **G5 passed.** 1,593 wakes and 531 copies on six AMD computers: 10 put back, **none lost and none without its program**.
- The two AMD `checks` were cut off by their time limit after all of that, in F3, which takes the second change away to compare. Without it every try from the same save fails, so putting back does not help there, and the script waited long each time. F3 now ends at the first loss.

### The last round (2 January 2027, run 53224393381)

Every check, W0 to W7 and D1 to D10, passed to its end on three AMD computers: one EPYC 7763 and two EPYC 9V74. In F3, without the second change, Windows was lost at the first sleep on all three, and putting it back from that save did not help. So both changes are still needed on 0.1.30.

## A tunnel (written before its first run)

`sashcord tunnel MACHINE PORT` opens what listens inside Windows at an address of one's own computer. Sashcord reaches it from the inside, so Windows' firewall can stay shut to the network. Until now Sashcord's image opened the port of Remote Desktop to the network, and nothing used it. It no longer does.

- **D11** A page served inside Windows, on Windows' own address only, opens through the tunnel. A port nothing listens on is an error with its reason.
- **D12** 200 MB through it comes out and goes in with the same SHA-256, and 50 connections at once each get their own right answer.
- **D13** Windows' own screen opens through it, and a command typed there is done in Windows. From the network the same port is not reached, though it is once Windows' firewall is opened, so the refusal is the firewall's.
- **D14** After a sleep and a wake the same tunnel, never restarted, opens the same page.
- Every older check, W and D, passes as before.

### What it gave (run 53264045508)

D11 to D14 and every older check **passed** on both computers that ran them, an Intel Xeon 6975P-C and a Xeon 8573C. 200 MB came out in 1.6 and 4.4 s and went in in 1.3 and 2.1 s, the same, and 50 connections of 50 were right. Both were Intel, by chance: AMD is still to try. So there are checks now that take nothing but AMD, and one more mark, written before their run:

- **D15** The same page served inside a copy says the copy's name, while the first says its own. The time to the first byte is written down.

### What it gave (run 53270345166)

**D15 and every other check, W and D, passed** on two AMD EPYC 9V45 and an Intel Xeon 6975P-C, whose results are kept in [runs/53270345166](runs/53270345166). The first byte of an answer over a new connection came after 0.08 s on Intel, and 0.22 and 0.31 s on AMD, the middle of 21 tries each. One job, `hunt-3`, failed before it began: its download of Windows broke off.

## Windows 11, with a TPM and Secure Boot (written before its first run)

virtax's own comparison with VMware names "Windows 11 guests with a virtual TPM" as a reason to take vSphere. virtax has no TPM, and its firmware has Secure Boot and the TPM's part turned off. The third change to its hypervisor gives each machine that starts through firmware a TPM 2.0 (`virtax/3-tpm.patch`), and `scripts/build-firmware.sh` builds the same firmware with both on.

What the TPM holds is in the machine's saved state, and so is the place its random numbers come from. Two copies of one machine would draw the same numbers and make the same keys. Without the stirring at each restore, the test of the patch shows just that.

- **E1** Windows 11 installs with nobody at the keyboard, on a computer with a TPM and Secure Boot, and **none of its setup's checks is turned off**.
- **E2** That image starts on virtax, and answers Sashcord.
- **E3** `Get-Tpm` says present and ready, `Confirm-SecureBootUEFI` says true, and a key made by the Microsoft Platform Crypto Provider, which never leaves the TPM, signs.
- **E4** After a sleep the same key signs.
- **E5** In a copy the same key signs, in a TPM of the copy's own, and in the first it still does.
- **E6** After Windows restarts itself the same key signs.
- **E7** Windows Server 2025 and Debian pass every check they passed before, W and D, with the new hypervisor and firmware.
- **E8** (added after the third try, before its first run) Windows' own task for Secure Boot's keys runs, which changes them in the firmware while Windows runs, and Windows goes on, not started again.

If Windows 11 does not start, E2 FAILED, with what stopped it, and this stops there.

### The first try (runs 53272949578 and 53283186437, 2 January 2027)

- **E1 passed**, on an AMD EPYC 7763: Windows 11 Enterprise installed itself in 1,006 seconds. At its first start it says that its TPM is ready and Secure Boot is on, and that no check was turned off. The tries before it stopped at a page that asks for the country, which now has its answer.
- **E2 FAILED.** Windows 11 fell over 14 seconds after its start on virtax. KVM gave up on it, at a fetch of an instruction from 0xc0000000, which is no memory. **E7 FAILED** with it: Windows Server 2025 fell over at the same place, on three AMD computers, and had not without the third change.

**Why** (run 53285736413). My first idea was that Windows starts Microsoft's own hypervisor under itself once it has a TPM and Secure Boot. That was wrong. On three AMD computers, Windows Server started on virtax's own firmware, and on none of four built by `build-firmware.sh`: with both parts, with one of them, and with neither. The processor's registers were the same each time. The fault came before Windows: the firmware's first part looks for the next one by walking down from itself, and takes the first volume it meets. I had put the variables in between. They are now below both.

### The second try (run 53289896108)

- Windows Server 2025 started with the TPM and Secure Boot, in 22.7 and 25.1 seconds on two AMD computers (W3). Then **D1 FAILED, and E7 with it**: seconds after its first answer it stopped with 0x1E, at a read of a physical address in the firmware's own memory.
- **Why.** After it has started, Windows gives the firmware's services new addresses, and goes on using them. It also renews Secure Boot's keys while it runs, and the firmware's driver checks who signed the change. The read was in `get_and_lock`, which is OpenSSL's: the driver is built with OpenSSL 3, which keeps pointers of its own from before. EDK II has the same functions on Mbed TLS, which keeps none, and the driver is now built with that.

### The third try (run 53293302924)

- **E2 passed.** Windows 11 Enterprise, build 26300, started on virtax and answered after 72 seconds, on an AMD EPYC 7763. It also slept, woke, and was copied.
- **E3 to E6 FAILED**, each at `Get-Tpm`, which ended with "an internal error". Windows' own `tpmtool` said of the same TPM that it is there, initialized, ready for storage and for attestation, and that its version of the Physical Presence Interface is empty. That is a table through which a system asks its firmware to do something with the TPM at the next start, and `Get-Tpm` asks it first. The machine had none. It now has one, which says that this firmware does none of it.
- **E7 FAILED** again, on one AMD computer in the fourth run (53299397887): the same stop, 0x1E, at a read of 0xBF7359E0, later than before. It was in `InternalAllocatePool`. EDK II's Mbed TLS for drivers that outlive the start has a pool of memory for that time, and does not use it in Mbed TLS itself and in five of its own files: they ask the firmware's allocator, which is gone by then. `firmware/runtime-memory.py` has them all use the pool.

### The fourth try (run 53299397887), stopped for the change above

- **E2 and E3 passed** on three AMD computers, two EPYC 7763 and a 9V45: `Get-Tpm` says present and ready, `Confirm-SecureBootUEFI` says true, and a key made by the Microsoft Platform Crypto Provider signs. **E4 passed** on the three: after a sleep the same key signs.
- **E5 passed on one and FAILED on one.** On the first the copy was silent once, was put back, and then its key signed, and so did the first one's. On the second all three tries said nothing. That is far oftener than the 1 in 130 of Windows Server.

### Windows Server with the TPM and Secure Boot: E7 passed

With Mbed TLS in the firmware **E7 passed: every check, W and D, with the TPM and Secure Boot on**, 25 of 25 on an EPYC 9V45 and on an EPYC 9V74 (run 53318691235: [checks-1.txt](runs/53318691235/checks-1.txt), [checks-amd-1.txt](runs/53318691235/checks-amd-1.txt)), and before that on a 9V74 and a 7763 (run 53305148157). The full run on main has passed them since on an Intel Xeon too.

## A running Windows, moved between two servers (written before its first run)

virtax's second server here is a virtual machine on the same free computer, and the storage both need is served by Linux itself (`scripts/two.sh`). So on that server Windows is three levels deep.

- **T1** virtax runs on both servers, as one cluster.
- **T2** A small Linux machine moves from one to the other while it runs.
- **T3** Windows starts on the second server and answers.
- **T4** That running Windows moves to the first server. Its program goes on, a connection that was open from another machine stays open with no word lost, its name is right, and its clock is within 2 seconds.

If Windows does not run on the second server, T3 FAILED, with what happened, and this stops there.

### What it gave (run 53300649124, results in [runs/53300649124](runs/53300649124))

| | T1, one cluster of two | T2, a small Linux machine moves while it runs | T3, Windows on the second server |
|---|---|---|---|
| AMD EPYC 9V74 | passed | passed | **FAILED**, no answer in 300 s |
| Intel Xeon 6975P-C | passed | passed | **FAILED**, no answer in 300 s |

A third computer passed T1 and T2 and had not reached T3 when this was written. **T3 FAILED, so T4 was never tried and this stops here.** I did not find out whether Windows there was only slow or had stopped. A running Windows that moves between two servers is not something Sashcord can claim.

## Many on one computer (written before its first run)

- **M1** From one template, at least **6** running Windows of 2 GB each answer under their own name at once on one free computer with 4 processors and 16 GB, each with the program of the first. The most that do, the time and the memory used are written down.

### What it gave (run 53285787648, results in [runs/53285787648](runs/53285787648))

| | started, one after another | answered together at the end | time | memory used |
|---|---|---|---|---|
| AMD EPYC 9V45 | 15, when virtax had no more room to give | **15 of 15** | 246 s | 8.1 GB |
| AMD EPYC 7763 | 15 | 6 of 15 | 860 s | 12.6 GB |
| AMD EPYC 7763 | 13 | 12 of 13 | 843 s | 12.4 GB |

**M1 passed on one computer and FAILED on two.** The check asks that every one that was started still answers, and there it did not. 13 to 15 are too many for 4 of those processors. So the next mark has a number of its own:

- **M2** (written before its run) **Ten** running Windows of 2 GB each, 20 GB in all, on one free computer with 16 GB: all ten answer under their own name at the end, each with the program of the first, on **every** computer that runs it.

**M2 passed** on all four computers that ran it (run 53291013233, results in [runs/53291013233](runs/53291013233)). On two Intel Xeon 6975P-C in 56 and 59 seconds, on an AMD EPYC 9V74 in 113, and on an EPYC 7763 in 370. They used 5.7 to 8.0 GB of memory.

**M2 FAILED in the full run on main** (run 53332639531, [many-1.txt](runs/53332639531/many-1.txt)), on an EPYC 9V74. All ten started and answered, one after another, in 287 seconds. Asked again at the end, **4 of 10 did**, with 5.5 GB of memory still free. That computer was slow: Windows took 34 minutes to install on it, and 6 to 9 on the four that ran the checks. Ten Windows share its 4 processors, and I think six were too slow to answer in time. I did not check whether they would have answered later. So ten hold on five computers of six, and not on every one.

## Shorter runs (written before the first of them)

A run of everything took 17 to 41 minutes on each computer, after a build of 6 to 10. These marks are for the runs while something is being built. The full run on main still installs its own Windows in every job, and stays the proof.

- **C1** The installed image, compressed, is under **9 GB**, for Windows Server 2025 and for Windows 11. Otherwise it is not kept.
- **C2** From the start of the job, a run that takes the image from the cache reaches W3's answer (E2's for Windows 11) at least **6 minutes** sooner than one that installs it, in the same kind of short run.
- **C3** A build job that finds the hypervisor in the cache ends at least **4 minutes** sooner than one that builds it.
- **C4** A short run on Windows Server 2025, with both in the cache, has W3's answer within **10 minutes** of the start of its job.
- **C5** A short run stops at its first FAILED, and what the failed check wrote about itself is in its log.
- **C6** A second start of the same run on the same branch ends the first, and one of another kind does not.

If C1 or C2 fails, the image is not kept, and only Microsoft's two files are.

### What it gave

- **C1 passed.** Windows Server 2025 is 4.18 GB, compressed in 17 to 22 s, and Windows 11 is **8.90 GB**, in 59 s. Both together are more than a free repository keeps, so one of them may have to be installed again.
- **C1 FAILED for Windows 11 later the same day** (run 53332639531): that image came to **9.48 GB**. It had installed itself anew, and is not the same size each time. As the mark says, it was not kept. Runs on Windows 11 may have to install it.
- **C2 passed for Windows 11**: installing took 713 and 810 s, and taking it from the cache 65 s. For Windows Server 13 to 28 s, where installing took 345 to 756.
- **C3 passed.** The build job took 13 min 5 s, and 1 min 32 s with the hypervisor in the cache.
- **C6** is how runs 69 to 73 were ended and started.

## The silent wake, beside Cloud Hypervisor (written before its first run)

What stopped Windows from starting was found by running the same image in Cloud Hypervisor. The same question again: does the silent wake need virtax at all?

First, the order in which a processor is put back. Cloud Hypervisor gives its reasons: the special registers before the local APIC, the APIC before the MSRs because of the TSC deadline, the events last. virtax's `restore_processor` keeps every one of these (registers, special registers, APIC, the TSC first and its deadline last among the MSRs, then events). So there is nothing in the order to change.

- **V1** `scripts/beside.sh`: Cloud Hypervisor 55.0 saves and restores the same Windows on AMD, at least **600** times over all computers. What is counted is how often nothing is heard from Windows within 20 seconds. At virtax's rate, 1 in 130, about 5 would be. **None** would say that the fault is in what virtax does. **Two or more** would say that it is below both, in KVM or in the Hyper-V under these computers. One says neither.

**What it gave** (run 53313909311, results in [runs/53313909311](runs/53313909311)): on one AMD computer Cloud Hypervisor restored the same Windows **1,053 times, and once nothing was heard from it**. That Windows did not speak later either, and the next try from the same save did. By the mark, one says neither. So it is run again, with the same script and the same mark, counted from nothing.

The second time (run 53321515235) one AMD computer came to **55 restores and then FAILED**: from the 53rd on, nothing was heard, in three tries of one save. The 52nd had answered, and was saved a moment later. So that Windows had gone wrong after its restore and before its save, and the three are one fault and not three.

Together that is two faults in 1,108 restores with no virtax anywhere. The mark wanted 600 restores in a run with two or more, so it is **not met**, and I do not claim it. It is a hint that the fault is below virtax.

## Memory, and KSM (written before its first run)

- **K1** On one free computer, the most copies of one template that answer together, up to 15, and the memory they use, with Linux's KSM off and then on. This is a count and has no mark to pass. What I expect: no change, for KSM looks only at memory a program offers to it, and virtax's machines get theirs from virtax's own kernel module, where the copies of one point share its pages already.

**What it gave** (run 53310283847, results in [runs/53310283847](runs/53310283847)), on an Intel Xeon 6973P-C: with KSM off 15 of 15 answered together, in 10,179 MB. With KSM on 15 of 15, in 10,022 MB, and Linux said that it shared **0** pages. So KSM does nothing here, as expected, and Sashcord leaves it alone. 15 Windows of 2 GB, 30 GB in all, ran in 10 GB because the copies of one point share its pages in virtax's own kernel module.

## A move between two servers, again (written before its first run)

T3 FAILED where the second server was a virtual machine, and Windows three levels deep. Two things are tried now:

- The same again, with its mark as it was (300 s), and then a wait of 15 minutes more, only to tell slow from stopped.
- The second server as a container with a system of its own, on the kernel of the first. Windows there is no deeper than on the first. T0 to T4 are as they were. virtax does not say that two workers may share a kernel. If they cannot, that is FAILED and this way ends.

## Why a copy of Windows 11 is slow (written before its run)

In run 53305148157 copies of Windows 11 answered after 88 and 172 seconds, with one and two tries given up before. The tries were given up after 30 and 60 seconds, so those Windows may have been slow and not silent. A wake of the same Windows takes 2 seconds. A copy differs in one thing: its network card is another, which Windows takes for a new device. I think that Windows 11 then looks for a driver at Windows Update, though it has one.

- **E9** Told to look for drivers only at home, three copies of three answer within **30 seconds** of the first try, on every computer that runs it. What Windows wrote down of a slow copy is kept, and if it shows another cause, this guess is wrong and is written down as such.

## A command that restarts Windows (written before its run on Windows)

Three computers of run 53305148157 stood still for 20 minutes at E6, where a command restarts Windows. The fault was Sashcord's own: the program that ran the command was gone with the Windows before, so nobody ever said how it ended, and whoever had asked waited for ever. Any installer that restarts Windows would have done this. Now Windows' next word, with another start time, ends such calls with an error that says so. There is a test for it, which failed before the change.

- **D16** A command that restarts Windows ends, within 5 minutes, with the error "Windows started again before this ended", and the next command works.

### What it gave (runs 53310281092 and 53314724182), and a PASS that was false

With the second server as a container the log says **PASS for T2 and T4, and both are false. They FAILED.** virtax called both moves off: "the other worker did not hold round 0: Invalid argument". My check took the first worker it found named in what virtax says of a machine, and after a move that was called off that is the one it did not reach. Nothing had moved. Two workers on one kernel share virtax's kernel module, which then holds the same memory twice, and refuses. So this way ends here.

Where the second server was a virtual machine, virtax itself said that the small machine was on the other worker, so T2 stands there.

The check now reads the line that says where a machine is, and virtax's own answer to the move.

## A move between two servers, the other way round (written before its first run)

Windows did not start on a second server that is itself a virtual machine. Starting is the hard part of Windows' life there, and a move does not need it. So:

- **T5** Windows starts on the first server and answers.
- **T6** That running Windows moves to the second one. virtax says it is done, and that the machine is there. Its program goes on, a connection that was open from another machine stays open with no word lost, its name is right, and its clock is within 2 seconds.
- **T7** And back, with the same marks.

**What it gave** (run 53318903855): T5 passed on an EPYC 7763 and an EPYC 9V74. **T6 FAILED on both**, and virtax says why: the second server's processor "cannot show the machine all it is shown where it runs". As a virtual machine, that server lacks three features the first one has. virtax shows a machine the processor of the server it is made on, and refuses a move to one with less.

So Windows has to be made on the lesser one. It does not finish its start there, but it need not (written before its run):

- **T5** Windows is made on the second server, moves to the first while its firmware still runs, finishes its start there, and answers.
- **T6** and **T7** as before.

Run 53322980503: **T5 FAILED** on an Intel Xeon 8370C, by my script: it asked for the move before virtax had started the machine, and was refused. But that Windows, made on the second server and left there, **answered after 165 seconds**, three levels deep. So on that computer it was slow, and not stopped. The script now waits until the machine runs, and the marks are the same.

Run 53325694339, on two Intel Xeon 8573C:

- **T5 passed on both.** Windows was made on the second server, moved to the first in its first seconds, finished its start there and answered after 59 and 52 seconds.
- **T6 FAILED on both.** virtax moved the running Windows each time, and held it still for 41 ms on the first computer. There it said nothing more once it was on the second server. On the second computer **it went on**: the same program, 130 words in a row over the connection that was open before, with no pause longer than 3.0 seconds, and the right name. Its clock was 2,595 ms off, and the mark allows 2,000.

How I measured the clock was wrong for a server this slow: a command asked Windows for the time, and the time its answer took on its way was counted as the clock's error. Sashcord measures the clock itself, once a second, by a question that is timed. The next run uses that. The mark is still 2 seconds.

Run 53327847427, on an EPYC 7763 and an EPYC 9V45 (results in [runs/53327847427](runs/53327847427)):

- **T5 passed on both.**
- **T6 FAILED on both.** virtax moved Windows in 4.0 and 1.9 seconds, and on the second server it said nothing for the five minutes I waited.
- **T7 passed on both.** virtax moved that same Windows back, and it went on: the same program, the connection that was open before the first move with no word lost (after a pause of 398 and 355 seconds), its name, and its clock right to 0.06 seconds.

A Windows that had crashed or locked itself up would not come back. So it was waiting for something the second server did not give it. What I think: time. Linux on that server, a virtual machine, does not trust its processor's clock, because QEMU does not say that it is invariant. KVM then keeps time for its machines another way, and Windows, which had read the clock itself on the first server, waits. So the second server is now told that its clock is invariant, as it is (`-cpu host,migratable=off,+invtsc`). The marks are the same. If T6 fails again, the guess is wrong.

Run 53330414507, on two Intel Xeon 6975P-C ([runs/53330414507](runs/53330414507)): **T2 FAILED on both**, so Windows was never moved and the guess about the clock was not tried. virtax called the move of the small Linux machine off: on these computers the *first* server cannot show a machine "leaf 0x80000001.0 Edx 0x183f3ff", bits that the second one, a virtual machine on it, does show. Those bits repeat others, and only AMD's processors have them. So on these computers the two servers differ in the other direction, and virtax refuses, as it should.

The next run is on AMD computers only, where T2, T5 and T7 passed before. Nothing else changes, and the marks are the same.

Run 53333900746 found one such computer, an EPYC 7763, and **T1 FAILED** there: the connection to the second server was lost while virtax was being installed on it ([runs/53333900746](runs/53333900746)).

Run 53336480013, on two EPYC 7763 ([runs/53336480013](runs/53336480013)), where Linux on the second server now says that its clock is the processor's own:

- **T5 passed on both**, after 44 and 40 seconds.
- **T6 FAILED on both.** virtax moved the running Windows in 4.7 and 3.7 seconds, and on the second server nothing more was heard from it in more than six minutes. So **the guess about the clock is wrong**.
- **T7 passed on both.** Moved back, it went on: the same program, the same connection with no word lost after 411 and 386 seconds of silence, its name, and its clock within 0.2 seconds.

It is not the processors' features either: virtax looks at those before a move, and allowed this one. What is left is the second server itself, a virtual machine in a virtual machine, where Windows runs a third level down. I did not find out whether it stands still there or is only very slow. Two servers side by side would tell, and I do not have them. So this stops here, and **Sashcord does not claim that a running Windows can be moved.**

### What it gave (run 53311554986), and a wrong guess

On an AMD EPYC 9V45, E5 passed after 187 seconds and two tries given up. Then a copy that was given 200 seconds answered after **32.6 seconds**, at its first try, and three copies that look for drivers only at home after 21.4, 29.6 and 28.7. So **E9's mark is met there, and its guess is wrong**: looking at home changed little. What Windows wrote down says where the time goes. Its new network card was there at once and was taken up 23 seconds later. In between it was busy with itself, as Windows 11 is in its first minutes: a survey of its programs, pictures and properties of its devices. The earlier the copy is taken, the longer it takes. So those tries were slow and not silent, and Sashcord gave up too soon.

In run 53313858207 **E5 FAILED** on an AMD EPYC 7763: all three tries, of 30, 60 and 120 seconds, were given up.

Two things change. Sashcord's Windows 11 image no longer does that work (search index, survey, files read ahead, pictures of devices). And a template of Windows 11 says that its copies may take 150 seconds.

- **E10** (written before its run) Ten copies of one Windows 11, one after another, on each computer: **ten answer at their first try**, each under its own name, with its TPM ready and the key in it.

**E10 passed** (run 53318693973, results in [runs/53318693973](runs/53318693973)) on both computers: **20 of 20 copies answered at their first try**, after 20 to 41 seconds.

## The silent wake, with a short watch (written before its run)

The module on the branch `tpr` has KVM look at each of Windows' writes to CR8 for the first 60 seconds after it is put back. None was silent with it, and everything took 1.9 times as long (C5 FAILED). The one Windows whose fault was recorded from its first instruction went wrong 77 ms after it. So here the module looks for 250 ms in one arm and for 1,000 ms in the other. To put the value back once, at the restore, would not help: the write that is lost comes after it.

Each arm is tried on the AMD computers GitHub gives of nine, with `scripts/hunt.sh`, beside two without the module. In each arm:

- **S1** At least 1,500 wakes and copies, **none silent**, none lost and none without its program. At the rate without it, 1 in 130, about 11 would be.
- **S2** The middle round of sleeps and copies takes no more than 5% longer than without the module, on the same model of processor.

If an arm does not meet both, it FAILED, and Sashcord stays as it is.

Two tries were stopped after minutes, to give their computers to other runs: in 516 wakes and copies with the watch, none was silent. From here only the arm of 250 ms is run, for longer on each computer. Its marks are the same.

### What it gave (run 53289971089, results in [runs/53289971089](runs/53289971089))

- **S1 passed.** 2280 wakes and copies on four AMD computers (two EPYC 9V74, one 7763, one 9V45), **none silent**, none lost and none without its program. At 1 in 130 about 17 would have been.
- **S2 cannot be told from this.** Two computers of the same model, both with the watch, differed by a fifth between themselves. So it has to be seen on one computer. The next run has the watch on in every other round, and off in between:
- **S2** (written before that run) On each computer the middle round with the watch is set against the middle round without it. Over all computers, the middle of those ratios is at most **1.05**.

### What it gave (run 53302383622, results in [runs/53302383622](runs/53302383622))

| | rounds with and without | the middle round with the watch, against without | silent with | silent without |
|---|---|---|---|---|
| EPYC 7763 | 26 and 25 | 0.994 | 0 of 312 | 0 of 300 |
| EPYC 9V45 | 32 and 32 | 1.002 | 0 of 384 | 4 of 384 |
| EPYC 9V74 | 28 and 28 | 1.003 | 0 of 336 | 1 of 336 |
| EPYC 9V74 | 27 and 27 | 1.002 | 0 of 324 | 3 of 324 |

**S2 passed**, with a middle of 1.002 where the mark allows 1.05. These are the first four computers, each to its end. I ended three more after an hour, to give their computers to other runs: 0 of 180 silent with the watch there, and 2 of 180 without, which is not counted here. None of 1,356 was silent with the watch, and 8 of 1,344 were without it. With the run before, **none of 3,636 was silent with it**, where about 21 would have been.

So Sashcord now brings the watch along, for workers with AMD processors (`scripts/install-watch.sh`), and goes on checking every wake as before.

What this does not prove: that I know whose fault it is. All of these computers are virtual machines on Hyper-V. The write that is lost may be lost in KVM, or under it.

## The long run (written before its run)

- **L1** At least **10,000** wakes and copies on AMD, over all computers GitHub gives, with everything as `setup.sh` installs it: **none lost, and none without its program**. How many were silent and put back is counted. With the watch I expect none.

**L1 FAILED** (run 53322398638, results in [runs/53322398638](runs/53322398638)). On 13 AMD computers, after 2,754 wakes and 918 copies, **one Windows was lost**. I ended the run there, short of its 10,000.

- **The one that was lost** (`hunt-12`, EPYC 9V45) woke and answered, and its program was there. It was put to sleep seconds later, and said nothing at its next wake, in three tries from that save. So it had frozen between the two, after the 250 ms that are watched, and was saved frozen. Cloud Hypervisor's second run ended the same way.
- **One copy was silent** (`hunt-16`, EPYC 7763), and was put back from the same save.

Both had the watch in place. So S1 and S2 stand as they were measured, and what I had read into them was too much: the watch makes the fault rare and does not end it. Over all runs, 2 faults in 7,308 with it, and 18 in 3,468 without (10 of 2,124 in G5, 8 of 1,344 in S2).

Sashcord now asks a Windows whether it still answers before it puts it to sleep, and leaves one that does not as it is, with an error. That finds a frozen one sooner. It does not bring it back, and nothing here shows that it prevents a loss.

- **D17** (written before its run on Windows) A Windows that is held still on purpose is asked to sleep. Sashcord refuses within 30 seconds and says why, and the machine is not hibernated. Once it runs again it answers, with the program that ran in it, and then it sleeps and wakes as before.

**D17 passed** on all four computers of run 53332639531 ([runs/53332639531](runs/53332639531)): refused after 15.1 to 15.2 seconds and left paused. Let go, it slept and woke, and its program was still there. This is a Windows that I held still. None that froze by itself has come to it yet.

## The full run on main (run 53332639531)

Everything once, on nine computers, each of which installed its own Windows. Results in [runs/53332639531](runs/53332639531).

- Windows Server: **every check passed** on an Intel Xeon 6975P-C, an AMD EPYC 9V45 and two EPYC 7763.
- Windows 11: every check passed on one computer. On the other, an EPYC 7763, **E5 FAILED**: the copy answered after 74 seconds, and the command after that got no answer for 40 minutes, when I ended the run. I do not know whether that Windows had frozen or only its command.
- Python's tests: J1 to J3 passed on one computer (4 min 48 s, the preparing counted, against 9 min 50 s). The other was slow at everything and had not ended J1 when I ended the run.
- Ten Windows at once: M2 FAILED, as written above.

What E5 showed of Sashcord itself: a command in a Windows that freezes was waited for without end. So now a call ends, and says why, when its machine runs and nothing at all has been heard from its Windows for two minutes. A command that is only quiet goes on, since Windows itself speaks every second. Both have a test. The full run is started again with this change, with every mark as it was.

### The second full run on main (run 53344440235)

Results in [runs/53344440235](runs/53344440235). Everything passed on eight computers of nine:

- Windows Server: every check, on an EPYC 9V74, a 9V45 and a 7763. Windows 11: every check, E5 too, on a 9V45 and a 7763. M2: 10 of 10 on an Intel Xeon 6975P-C. Python's tests on one such: 4 min 24 s against 9 min 49 s.
- **J1 and J2 FAILED on an EPYC 9V45.** A copy froze while it ran the tests. The new limit of two minutes ended the call and said so.
- One of the computers wanted for AMD was not one, and had nothing to do.

## virtax 0.1.31 (written before its run)

virtax released 0.1.31 on 2 January. Its code now keeps the shadow-stack pointer in a saved state, which is the fault of #3274 and of my second change. I read no change in it that shows Windows the leaves of Hyper-V.

- **N1** On virtax 0.1.31 as released, on two computers, the same Windows Server 2025 is started as in W0 and given 120 seconds. Whether it answers is written down here and in the README, either way.

**What it gave** (run 53348927436, results in [runs/53348927436](runs/53348927436)): on virtax 0.1.31 as released, **Windows did not answer within 120 seconds, on both computers**. So 0.1.31 mends the crash after a sleep in its code, and Windows still does not start on it.

## Copies that work (written before its run)

The wakes and copies counted above were of a Windows with little to do. In the second full run on main (53344440235) a copy on an EPYC 9V45 froze **while it ran Python's tests**: for two minutes nothing was heard from it, and the call ended and said so. In the full run before, a copy of Windows 11 on an EPYC 7763 stopped answering too. So the rate of an idle Windows may not be the rate of one at work.

- **N2** `scripts/work.sh` on six computers, for 50 minutes each: three copies at once, each with a third of Python's tests, again and again. What is counted is how many copies freeze before their tests end. There is no number to pass: it goes into the README's limits as it comes out, with Intel and AMD apart.

## What a review by AI found (2 January 2027)

The reviewers were AI, and so are these scores. They are out of ten, and say nothing about what the judges will think.

| | What it does with virtax | How hard the problem is | How well it is built |
|---|---|---|---|
| First round | 8.5 | 8 | 7 |
| Second round, three new reviewers | 8.5 | 8 | 7.5 |

Three AI reviewers, one for each of the hackathon's points, read the repository without knowing it. I checked each fault at its source before I mended it. Among them:

- A call waited for ever when Sashcord's own program in Windows was ended, or its machine was removed. Each now ends with its reason, and has a test.
- A command longer than about 12,000 letters failed without a word. An exit code of 256 became 0. `run` left its Windows behind when it was cancelled. `copy` left a template behind.
- In the changes to virtax: one bit told Windows to flush its own TLB by a call to the hypervisor, which is slower and was not meant. A TPM command that lied about its length turned the TPM off until the next start.
- This README said too much in places: about moves, about what "every wake" means, and about which run a number came from.

A second round, with three new reviewers, found more, which I checked and mended the same way:

- Only commands ended when their machine was gone. A file on its way and a tunnel waited for ever. They end now too, and the test above has them.
- `run` removed its Windows after a cancel only once its files were in. Output could be cut short, with exit code 0, when its reader was slow: 2,981,888 of 3,000,000 bytes came. Each has a test, or ends at once.
- A question to Sashcord's host service had no time limit of its own. A door that runs and passes nothing on was picked again each time.
- The image of the host service was passed on by a name that anybody can give away in that registry. It is taken by its digest now.
- `install-vmm.sh` could say that all was well when no hypervisor ran.
- The README gave one number the wrong run, and said that copies do not share a TPM's keys, where they do share the ones from before. Both are corrected.
