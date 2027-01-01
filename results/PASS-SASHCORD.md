# Does Sashcord work in Windows on virtax?

It was called Dormer in the first run, until I saw that npm has other tools of that name.

Written before the first run, 31 December 2026. Each run does this on three free GitHub computers, for Windows Server 2025. W0 to W3 and W6 are in PASS-WINDOWS.md; W3 now asks for an answer from Sashcord in place of a page.

- **D1** A command runs in Windows and its output and exit code come back. Windows has its machine's name.
- **D2** A file of 200 MB goes into Windows and comes out, the same.
- **D3** A copy of the running Windows has a name and an address of its own, and the first one's running program with the same process number. The first keeps its own name.
- **D4** Windows sleeps for a minute and wakes with that program still running, and its clock is within 2 seconds of this computer's.
- **D5** Sashcord works in a Windows that may send nothing to the outside.
- **D6** Another machine on the same network that asks Sashcord for something is refused.
- **D7** Three machines start at once from one template, each with its own name.

A mark that fails is written here as FAILED, and stays here after it is mended.

## First run in Windows, 31 December 2026: D4 FAILED on one computer of three, D7 on two

The same on an Intel Xeon 6975P-C and an AMD EPYC 9V45.

| | Intel | AMD |
|---|---|---|
| D2, 200 MB in / out | 1.4 s / 1.4 s | 1.3 s / 0.9 s |
| D3, a template kept / a copy ready | 8.5 s / 2.7 s | 12.8 s / 7.3 s |
| D4, awake after a minute's sleep | 0.9 s, its clock put right by 60.6 s | 1.1 s, by 61.0 s |

On an AMD EPYC 7763, D1, D2, D3, D5, D6 and **D7** passed, with 27.1 s for three machines, and **D4 FAILED**: Windows woke, crashed, and started again. PASS-WINDOWS.md follows it up as W7.

**D7 FAILED** on the first two: `no worker has room for the machine`. virtax counts the whole memory of each machine against its worker's, and gives more only on a worker that may put memory away. Two of the three started. The next run sets `put_away`, as virtax's guide says for this. The mark is the same: three at once.

## Written before the next run

- **W2 and W3** now go through Sashcord: `sashcord load` puts the image on virtax and `sashcord create` starts it, each with one command.
- **D8** `sashcord run` starts a Windows from the template, puts a script in it, runs it, brings back its output and exit code, and leaves no machine and no disk behind.

## Ninth run, 1 January 2027: D1 to D8 PASSED on five AMD computers

| | EPYC 9V74 | 9V74 | 9V74 | 7763 | 9V45 |
|---|---|---|---|---|---|
| W3, from nothing to an answer | 28.2 s | 22.3 s | 25.1 s | 20.4 s | 21.1 s |
| D3, a copy ready | 5.7 s | 6.7 s | 6.6 s | 8.7 s | 7.0 s |
| D4, awake after a minute's sleep | 1.3 s | 1.0 s | 0.8 s | 1.2 s | 0.8 s |
| D7, three at once | 13.6 s | 13.1 s | 22.7 s | 21.3 s | 16.4 s |
| D8, one command in a Windows of its own | 14.8 s | 14.9 s | 16.8 s | 23.1 s | 17.8 s |

Three more **FAILED**, one each at W3, D4 and D7. PASS-WINDOWS.md says why.

## Written before the run on the branch check-every-wake, 1 January 2027

On AMD a Windows that is put back from its saved state now and then says nothing (PASS-WINDOWS.md, "the silent wake"). The same saved state is good nearly every time, so Sashcord now keeps it until Windows answers, and puts it back again when it does not.

- **D9** A Windows whose wake is made to say nothing (its machine is paused the moment it runs) is put back from the same save, with its name and the program that ran in it. So is a copy. No save is left behind.
- **D1 to D8 and W7** as before, with a check at every wake.
- **H1** On AMD, sleeps and copies for 50 minutes on each computer: no Windows lost, and none without its program. It says something only if some said nothing and were put back.

## Written before the first run of setup.sh, 1 January 2027

- **S1** On an empty computer, with no Rust, Node or virtax, `./setup.sh --yes` ends with a Windows that started, ran a command, slept, woke and answered.
- **S2** Run again, it does none of the finished steps twice, and ends well.

**S1 and S2 PASSED** in the first run, on a free GitHub computer (Ubuntu 26.04, 4 processors, 16 GiB) with its Rust, Node and protoc taken away first. From nothing to a Windows that had run a command, slept and woken: 24 minutes, of which 9 were Windows' own installation and 7 building and testing the hypervisor. The second time: 41 s for a new Windows, and 7 s to look over its packages and Sashcord's again. virtax, the hypervisor, Windows and the image were left as they were.

## Written before the first run of scripts/job.sh, 1 January 2027

Part of the test suite of Python 3.14.11 for Windows, 24 files that touch the registry, files, processes, sockets and devices, chosen before any was run. Three parts, each in a Windows of its own.

- **J1** The same tests run and the same files fail in all three ways: in new Windows machines with Python installed every time, in copies of one prepared Windows one after another, and in three copies at once. Some files may fail on a Windows Server Core for reasons of their own. They have to be the same ones each time.
- **J2** Preparing once and running three at once takes less time than three new Windows machines one after another, with the preparing counted.
- **J3** The host service's numbers show a Windows that answers, a wake that was made to say nothing, and that it was put back. The worker itself can read them too.

## Results, 1 January 2027

**D1 to D9 and W7 PASSED** on three computers, each on its first run.

| | Xeon 6975P-C | EPYC 9V45 | EPYC 9V45 |
|---|---|---|---|
| D9, a wake made to say nothing: back with its program | 12.2 s | 14.7 s | 14.6 s |
| D9, a copy made to say nothing | 31.4 s | 31.5 s | 31.7 s |
| D4, awake after a minute's sleep | 0.3 s | 0.6 s | 1.3 s |
| D7, three at once | 5.3 s | 11.7 s | 14.2 s |
| W7, a program lost in 20 sleeps | 0 | 0 | 0 |

The third computer reached its time limit later, in F3. That part runs Windows without the second change, to compare. There the wake check cannot always help: one Windows was put back twice from the same save and crashed each time. It needs both changes.

**J1, J2 and J3 PASSED** on an AMD EPYC 9V74 and an Intel Xeon 6973P-C. On both, 13,465 of Python's own tests gave the same results in all three ways, and no file failed.

| | EPYC 9V74 | Xeon 6973P-C |
|---|---|---|
| A new Windows for each part, Python installed every time | 623.3 s | 631.4 s |
| Prepare one Windows | 57.1 s | 55.6 s |
| Three copies of it at once | 256.7 s | 305.8 s |

**H1 PASSED** on the six AMD computers that finished (EPYC 9V74 and 9V45). One more was stopped by its time limit before it began, and one was an Intel computer, which has nothing to do here.

| | |
|---|---|
| Wakes | 1,530 |
| Copies | 510 |
| Said nothing | 16 |
| Put back, with their program | **16** |
| Lost | **0** |
