// Writes the site's pages: bun site/build.ts
import { writeFileSync } from "node:fs";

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

const scene = `<svg viewBox="0 -10 840 420" role="img" aria-label="One running Windows machine on a server, and three copies of it that start beside it">
${box(-190, -120, 0, 400, 300, 22)}
${machine(-150, 10, 22)}
${way(at(-76, 34, 24), at(-20, 34, 24), at(-20, -76, 24), at(28, -76, 24))}${way(at(-20, 34, 24), at(56, 34, 24))}${way(at(-20, 34, 24), at(-20, 134, 24), at(28, 134, 24))}
${[-100, 0, 100].map((y) => `<g class="new">${machine(90, y + 8, 22)}</g>`).join("")}
</svg>`;

const page = `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Sashcord: running Windows, copied in seconds</title>
<meta name="description" content="Windows machines on virtax that your code can start, copy, put to sleep and reach into."><link rel="stylesheet" href="style.css">
<link rel="icon" href="data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 18 18'%3E%3Crect x='1' y='1' width='16' height='16' rx='4' fill='%23191917' stroke='%23f4f4f1' stroke-width='1.5'/%3E%3Cpath d='M1 9h16' stroke='%23f08264' stroke-width='2'/%3E%3C/svg%3E"></head><body>
<header class="bar"><a class="name" href="./"><svg width="18" height="18" viewBox="0 0 18 18" aria-hidden="true"><rect x="1" y="1" width="16" height="16" rx="4" fill="none" stroke="#f4f4f1" stroke-width="1.5"/><path d="M1 9h16" stroke="#f08264" stroke-width="2"/></svg>Sashcord</a>
<nav aria-label="Pages"><a href="measured.html">Measured</a><a href="replay.html">Watch a run</a><a href="${REPO}#how-it-works">How it works</a></nav><a class="button full" href="${REPO}">GitHub</a></header>
<main><section class="hero"><p class="label">WINDOWS ON VIRTAX</p><h1>Running Windows, copied in seconds.</h1>
<p class="lead">As released, virtax does not start Windows. Sashcord changes that, and lets your code start it, copy it, put it to sleep and reach inside.</p>
<div class="actions"><a class="button full" href="replay.html">Watch a real run</a><a class="button" href="${REPO}#run-it">Run it yourself</a></div>
<div class="scene">${scene}<span class="fact hot" style="left:-10%;top:26%">A copy answers after <b>2.9 to 5.5 s</b></span><span class="fact" style="right:-6%;top:3%">Wakes and copies lost <b>0 of 2,124</b></span><span class="fact" style="left:3%;bottom:9%">Running at once <b>10 of 10</b></span><span class="fact" style="right:0;bottom:13%">Its clock is right to <b>0.03 s</b></span></div></section>
<section class="proof"><p>virtax's own team confirmed both faults: that Windows <a href="https://github.com/boxd-sh/virtax/issues/3356">does not start</a>, and that it <a href="https://github.com/boxd-sh/virtax/issues/3274">crashes after a sleep</a>.</p><a href="measured.html">Every number, and where to check it</a></section></main></body></html>
`;
writeFileSync(new URL("index.html", import.meta.url), page);
