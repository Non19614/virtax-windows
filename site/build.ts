// Writes the site's pages: bun site/build.ts
import { readFileSync, writeFileSync } from "node:fs";

const REPO = "https://github.com/Non19614/sashcord";
const at = (x: number, y: number, z = 0): [number, number] => [420 + (x - y) * 0.866, 190 + (x + y) * 0.5 - z];
const face = (kind: string, corners: [number, number][]): string => `<path class="${kind}" d="M${corners.map(([x, y]) => `${x.toFixed(1)} ${y.toFixed(1)}`).join("L")}Z"/>`;

/** A box that stands at x, y, z. */
const box = (x: number, y: number, z: number, w: number, d: number, h: number): string =>
  face("f2", [at(x, y + d, z), at(x + w, y + d, z), at(x + w, y + d, z + h), at(x, y + d, z + h)]) +
  face("f3", [at(x + w, y, z), at(x + w, y + d, z), at(x + w, y + d, z + h), at(x + w, y, z + h)]) +
  face("f1", [at(x, y, z + h), at(x + w, y, z + h), at(x + w, y + d, z + h), at(x, y + d, z + h)]);

/** A machine: a box with a screen and a line of text on its front. */
const machine = (x: number, y: number, z: number): string => {
  const front = (a: number, c: number): [number, number] => at(x + a, y + 46, z + c);
  return `${box(x, y, z, 70, 46, 78)}<g class="screen">${face("", [front(10, 26), front(60, 26), front(60, 66), front(10, 66)])}<path d="M${front(17, 56).join(" ")}L${front(38, 56).join(" ")}M${front(17, 47).join(" ")}L${front(50, 47).join(" ")}"/></g>`;
};
const way = (...points: [number, number][]): string => `<path class="way" d="M${points.map((p) => p.map((n) => n.toFixed(1)).join(" ")).join("L")}"/>`;

const scene = `<svg class="iso" viewBox="0 -10 840 420" role="img" aria-label="One running Windows machine on a server, and three copies of it that start beside it">
${box(-190, -120, 0, 400, 300, 22)}
${machine(-150, 10, 22)}
${way(at(-76, 34, 24), at(-20, 34, 24), at(-20, -76, 24), at(28, -76, 24))}${way(at(-20, 34, 24), at(56, 34, 24))}${way(at(-20, 34, 24), at(-20, 134, 24), at(28, 134, 24))}
${[-100, 0, 100].map((y) => `<g class="new hot">${machine(90, y + 8, 22)}</g>`).join("")}
</svg>`;

const mark = `<svg width="18" height="18" viewBox="0 0 18 18" aria-hidden="true"><rect x="1" y="1" width="16" height="16" rx="4" fill="none" stroke="#f4f4f1" stroke-width="1.5"/><path d="M1 9h16" stroke="#f08264" stroke-width="2"/></svg>`;
const at53 = "36be45fa6c4e33c2e523c2658ef953a8e2035e1e"; // a commit whose results are not on main yet
const links = `<a href="measured.html">Measured</a><a href="replay.html">Watch a run</a><a href="${REPO}#how-it-works">How it works</a>`;

const write = (file: string, title: string, about: string, main: string): void =>
  writeFileSync(
    new URL(file, import.meta.url),
    `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>${title}</title>
<meta name="description" content="${about}"><link rel="stylesheet" href="style.css">
<link rel="icon" href="data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 18 18'%3E%3Crect x='1' y='1' width='16' height='16' rx='4' fill='%23191917' stroke='%23f4f4f1' stroke-width='1.5'/%3E%3Cpath d='M1 9h16' stroke='%23f08264' stroke-width='2'/%3E%3C/svg%3E"></head><body>
<header class="bar"><a class="name" href="./">${mark}Sashcord</a><nav aria-label="Pages">${links}</nav><a class="button full" href="${REPO}">GitHub</a></header>
<main>${main}</main>
<footer class="foot"><p>Sashcord is under the Apache License 2.0. I built it with Claude, an AI assistant. The look starts from the free template <a href="https://www.framer.com/marketplace/templates/gatewell/">GateWell</a> by Creative Dima.</p><nav aria-label="More">${links}<a href="${REPO}">GitHub</a></nav></footer></body></html>
`,
  );

// The drawings of the four things it does: 600 by 340, on the same grid.
const draw = (label: string, body: string): string => `<svg class="iso" viewBox="130 4 580 366" role="img" aria-label="${label}">${body}</svg>`;
const floor = box(-150, -110, 0, 300, 250, 16);
const hot = (body: string): string => `<g class="hot">${body}</g>`;
const asleep = draw("A machine, and the thin save it wakes from", `${floor}${hot(box(-110, 0, 16, 76, 52, 10))}${way(at(-30, 26, 17), at(34, 26, 17))}${machine(40, 4, 16)}`);
const once = draw("A file goes into a machine, and its output comes out", `${floor}${box(-20, -90, 16, 50, 40, 8)}${way(at(5, -46, 17), at(5, 4, 17))}${hot(machine(-30, 8, 16))}${way(at(44, 30, 17), at(84, 30, 17))}${box(88, 10, 16, 42, 40, 8)}`);
const through = draw("Your computer, joined to a program inside a machine behind a wall", `${floor}${hot(machine(-120, 0, 16))}${way(at(-46, 24, 17), at(70, 24, 17))}${box(0, -100, 16, 10, 230, 46)}${way(at(12, 24, 17), at(70, 24, 17))}${box(74, 0, 16, 56, 50, 6)}`);
const checked = draw("A machine that fell silent, and the one that took its place", `${floor}<g opacity=".38">${machine(-110, -40, 16)}</g>${way(at(-36, -16, 17), at(0, -16, 17), at(0, 46, 17), at(36, 46, 17))}${hot(machine(40, 22, 16))}`);
const cell = (picture: string, title: string, text: string, code: string): string => `<div class="cell">${picture}<h3>${title}</h3><p>${text}</p><pre>${code}</pre></div>`;
const ask = (question: string, answer: string): string => `<details><summary>${question}</summary><p>${answer}</p></details>`;
const file = (path: string, name: string): string => `<a href="${REPO}/blob/main/${path}">${name}</a>`;

const HERO = `<section class="hero"><p class="label">WINDOWS ON VIRTAX</p><h1>Running Windows, copied in seconds.</h1>
<p class="lead">As released, virtax does not start Windows. Sashcord changes that, and lets your code start it, copy it, put it to sleep and reach inside.</p>
<div class="actions"><a class="button full" href="https://youtu.be/9oQ-w1TC488">Watch the demo</a><a class="button" href="replay.html">Step through a real run</a></div>
<div class="scene">${scene}<span class="fact hot" style="left:-10%;top:26%">A copy answers after <b>3.0 to 7.9 s</b></span><span class="fact" style="right:-6%;top:3%">Wakes without a fault <b>7,306 of 7,308</b></span><span class="fact" style="left:3%;bottom:9%">Ten running at once <b>on 6 of 7 computers</b></span><span class="fact" style="right:0;bottom:13%">Its clock is right to <b>0.06 s</b></span></div></section>
<section class="proof"><p>virtax's own team confirmed both faults: that Windows <a href="https://github.com/boxd-sh/virtax/issues/3356">does not start</a>, and that it <a href="https://github.com/boxd-sh/virtax/issues/3274">crashes after a sleep</a>.</p><a href="measured.html">Every number, and where to check it</a></section>`;
write(
  "index.html",
  "Sashcord: running Windows, copied in seconds",
  "Windows machines on virtax that your code can start, copy, put to sleep and reach into.",
  `HERO
<section class="part"><h2>What your code can do with a Windows</h2><p>One command each, or one call from TypeScript. The times were measured on free GitHub computers.</p></section>
<div class="pair">${cell(asleep, "Put it to sleep, and wake it", "After a minute away it is back in <b>0.6 to 1.5 s</b>. Its programs go on where they were, and its clock is put right.", "sashcord sleep build-1\nsashcord wake build-1")}${cell(once, "Use one once", "A Windows of its own runs your command, gives back the output and is removed: <b>11.4 to 21.8 s</b> in all.", "sashcord run ready -- hostname")}</div>
<div class="pair">${cell(through, "Reach a program inside", "A website, a database or Windows' own screen opens at a port of your computer, while Windows' firewall stays shut.", "sashcord tunnel build-1 8080 13389:3389")}${cell(checked, "Know that it woke", "On AMD a wake could fall silent. With Sashcord's watch it went wrong <b>2 times in 7,308</b>. Sashcord notices, and starts a silent one again from the same save.", "sashcord metrics")}</div>
<section class="part"><h2>What had to be mended first</h2><p>virtax's team has since confirmed the first two.</p></section>
<div class="pair"><div class="cell"><h3>Windows did not start</h3><p>virtax did not show a machine the signs of Hyper-V that Windows looks for. Without them its kernel ends in a loop of a few instructions. My change shows them, and keeps KVM's own beside them for Linux.</p><p>${file("virtax/1-windows-starts.patch", "Read the change")}, or ${file("README.md#why-windows-did-not-start", "how I found it")}</p></div>
<div class="cell"><h3>It crashed after a sleep</h3><p>Newer AMD processors keep a second stack of return addresses. virtax did not save a processor's place in it. <b>25 of 99</b> sleeps crashed without my change, and <b>0 of 137</b> with it.</p><p>${file("virtax/2-shadow-stack.patch", "Read the change")}, or ${file("README.md#why-it-crashed-after-a-sleep", "how I found it")}</p></div></div>
<div class="pair"><div class="cell"><h3>Windows 11 had no TPM</h3><p>It asks for one, and for Secure Boot. I built both into virtax's hypervisor and firmware, and Windows 11 installs with none of its checks turned off. What the TPM holds goes into each sleep and copy.</p><p>${file("virtax/3-tpm.patch", "Read the change")}, or ${file("README.md#windows-11-a-tpm-and-secure-boot", "how it works")}</p></div>
<div class="cell"><h3>A wake could fall silent</h3><p>On AMD, Windows was now and then given an interrupt it was holding back. A small module has the processor watched for the first 250 ms. That makes it rare, from about 1 in 190 to about <b>1 in 3,650</b>. It does not end it.</p><p>${file("host/cr8-watch/cr8_watch.c", "Read the module")}, or ${file("README.md#every-wake-through-sashcord-is-checked", "how I found it")}</p></div></div>
<section class="part" id="run"><h2>Run it yourself</h2><p>On a Linux server with KVM, Linux 6.17 or later, 12 GiB of memory and 90 GB free. It took 27 minutes on a free GitHub computer.</p><pre>git clone https://github.com/Non19614/sashcord &amp;&amp; cd sashcord
./setup.sh --check   # only looks whether the server will do
./setup.sh</pre><p>No server? Fork the repository and start the workflow "Windows on virtax". It needs no secret.</p></section>
<section class="part" style="padding-bottom:0"><h2 style="margin:0 auto;text-align:center">Questions</h2></section>
<div class="questions">${ask("Does it work on virtax as released?", "No. Windows does not start there, so each worker needs my changed hypervisor. virtax's team is building its own change for a later release.")}${ask("Why not use SSH or WinRM?", "Both need a port open in Windows, a password, and a network that lets you in. They also do not put the name and the clock right after a copy or a sleep.")}${ask("What does it not do?", `Moving a running Windows to another server failed its test. Commands run as SYSTEM only. A TPM is new and empty again once its machine is stopped and started. ${file("README.md#what-it-does-not-do", "All the limits")}`)}${ask("Were the computers real servers?", "No. They were free GitHub computers, which are cloud machines themselves. I have not measured a server of its own.")}</div>`.replace("HERO", HERO),
);

// The measured table is the README's own, so that the two never differ.
const readme = readFileSync(new URL("../README.md", import.meta.url), "utf8");
const own = readme.split("## What I measured, and where to check it")[1].split("\n## ")[0];
const inline = (text: string): string =>
  text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/\[([^\]]+)\]\(([^)]+)\)/g, (_, name: string, to: string) => `<a href="${to.startsWith("http") ? to : to.startsWith("#") ? `${REPO}${to}` : `${REPO}/blob/main/${to}`}">${name}</a>`);
const rows = own.split("\n").filter((line) => line.startsWith("| ") && !line.startsWith("| Claim")).map((line) => line.slice(2, -2).split(" | ").map(inline));
if (rows.length < 12 || rows.some((row) => row.length !== 3)) throw new Error("the README's table has changed");
const checks = `<a href="${REPO}/tree/main/results/runs/53332639531">runs/53332639531</a> and <a href="${REPO}/tree/main/results/runs/53344440235">runs/53344440235</a>`;
const shown = rows.map(([claim, measured, where]) => [claim, measured, /^[WD]\d+$/.test(where) ? `${where} in ${checks}` : where]);
const marks = `${REPO}/blob/${at53}/results/PASS-WINDOWS.md`;
write(
  "measured.html",
  "Sashcord: what I measured, and where to check it",
  "Every number of Sashcord, with the file it comes from, and what failed.",
  `<section class="top"><h1>Every number, and where to check it</h1><p>Each row is from a real run on free GitHub computers, and links to what that run wrote. Each pass mark was written down before its run.</p></section>
<div class="table"><table><thead><tr><th scope="col">What</th><th scope="col">Measured</th><th scope="col">Check it</th></tr></thead><tbody>${shown.map((row) => `<tr>${row.map((text) => `<td>${text}</td>`).join("")}</tr>`).join("\n")}</tbody></table></div>
<section class="part"><h2>What failed</h2><p>I kept the failures beside the passes, in <a href="${marks}">the same file</a>.</p></section>
<section class="fails"><ul><li><b>Moving a running Windows between two servers</b><span>On the second server, itself a virtual machine, nothing more was heard from Windows on five computers of six. Moved back, it went on with its program and nothing lost. I do not know why yet.</span></li>
<li><b>Many Windows at once</b><span>Ten of ten answered on six computers of seven. On the other, which was slow at everything, all ten started and 4 still answered at the end. Fifteen answered on two computers, and not on two older ones.</span></li>
<li><b>A long run with no Windows lost</b><span>One was lost in 3,672 wakes and copies. It froze after it had woken, and was saved frozen. The run was meant to go on to 10,000, and I ended it there.</span></li>
<li><b>The first mending of silent wakes</b><span>It watched for a whole minute, and everything took 1.9 times as long. Watching for 250 ms costs nothing I can measure.</span></li></ul></section>`,
);

// The replay: the commands of a real run, as `script` wrote them down with their timing.
const FILM = "results/runs/53224393381/film-1";
const read = (name: string): Buffer => readFileSync(new URL(`../${FILM}/${name}`, import.meta.url));
const titles: [string, string?][] = [
  ["Make a Windows on virtax", "virtax as released"],
  ["Two minutes later, Windows says nothing"],
  ["virtax still says it is running"],
  ["Start one with one command", "With my changes"],
  ["Run a command in it"],
  ["A program is running: number 3004"],
  ["Keep it as it is now"],
  ["Start three copies at once"],
  ["Each has its own name and the same program"],
  ["Sleep for a minute, then wake"],
  ["The same program is still running"],
  ["Silenced on purpose, and put back"],
  ["The same program is still running"],
  ["Restarted on purpose, and put back"],
  ["The same program is still running"],
  ["Use a Windows once"],
  ["Ask how they all are"],
];
const steps = titles.map(([title, part], index) => {
  const number = String(index + 1).padStart(2, "0");
  const out = read(`${number}.out`);
  const body = out.subarray(out.indexOf(10) + 1);
  const decoder = new TextDecoder();
  let from = 0;
  let style = "";
  const pieces = read(`${number}.time`).toString().trim().split("\n").map((line): [number, string] => {
    const [after, size] = line.split(" ").map(Number);
    const text = decoder.decode(body.subarray(from, (from += size)), { stream: true });
    let html = style && `<${style}>`;
    for (const bit of text.replace(/\r/g, "").split(/(\x1b\[\d*m)/)) {
      const code = bit.match(/^\x1b\[(\d*)m$/)?.[1];
      if (code === undefined) { html += bit.replace(/&/g, "&amp;").replace(/</g, "&lt;"); continue; }
      if (style) html += `</${style.split(" ")[0]}>`;
      style = code === "1" ? "b" : code === "35" ? 'span class="id"' : "";
      if (style) html += `<${style}>`;
    }
    return [after, html + (style && `</${style.split(" ")[0]}>`)];
  });
  const rest = body.subarray(from).toString();
  if (!rest.startsWith("\nScript done")) throw new Error(`${number}: the timing does not cover what was written: ${JSON.stringify(rest.slice(0, 40))}`);
  return { title, part, command: read(`${number}.cmd`).toString().trim(), code: Number(read(`${number}.code`).toString()), pieces };
});
const player = new Bun.Transpiler({ loader: "ts" }).transformSync(readFileSync(new URL("player.ts", import.meta.url), "utf8"));
write(
  "replay.html",
  "Sashcord: watch a real run",
  "The commands of a real run on a free GitHub computer, played back as they came.",
  `<section class="top"><h1>Watch a real run</h1><p>These commands ran on a free GitHub computer on 2 January 2027, and this is what each one wrote, as it came. First virtax as released, then with my changes.</p></section>
<div class="player"><ol class="steps">${steps.map(({ title, part }, index) => `${part ? `<li class="head">${part}</li>` : ""}<li><button type="button" data-step="${index}">${title}</button></li>`).join("")}</ol>
<div class="view"><pre class="term" tabindex="0" aria-label="What the command wrote"></pre><div class="run"><button class="button full" type="button" id="play">Play</button><input type="range" id="place" min="0" max="1000" value="0" aria-label="Place in the recording"><label><input type="checkbox" id="whole"> Wait as long as it did</label><span class="clock" id="clock"></span></div></div></div>
<p class="note">Waits over 2 seconds are shortened unless you tick the box. The clock always shows the real time of the command. The computer had 4 processors, an Intel Xeon Platinum 8573C. The times differ from <a href="measured.html">the table</a>, which is from a later run on other computers. <a href="${REPO}/tree/main/${FILM}">The recording's own files</a>, and <a href="${REPO}/actions/runs/53224393381">the run</a>.</p>
<script type="application/json" id="steps">${JSON.stringify(steps).replace(/</g, "\\u003c")}</script><script type="module">${player}</script>`,
);
