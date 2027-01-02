// Plays the recording back. What is shown depends only on the place in it, so it can be moved to anywhere.
type Step = { title: string; command: string; code: number; pieces: [after: number, html: string][] };
const one = <T extends Element>(name: string): T => document.querySelector<T>(name)!;
const steps: Step[] = JSON.parse(one("#steps").textContent!);
const term = one<HTMLElement>(".term"), play = one<HTMLButtonElement>("#play"), place = one<HTMLInputElement>("#place"), whole = one<HTMLInputElement>("#whole"), clock = one("#clock");
const buttons = [...document.querySelectorAll<HTMLButtonElement>("[data-step]")];
const TYPED = 0.9, REST = 2.2;

const wait = (seconds: number): number => (whole.checked ? seconds : Math.min(seconds, 2));
const length = (step: Step): number => TYPED + step.pieces.reduce((sum, [after]) => sum + wait(after), 0) + REST;
const start = (index: number): number => steps.slice(0, index).reduce((sum, step) => sum + length(step), 0);

let now = 0, playing = false, before = 0, seen = "";

const show = (): void => {
  let index = 0, inside = now;
  while (index < steps.length - 1 && inside >= length(steps[index])) inside -= length(steps[index++]);
  const step = steps[index], text = document.createElement("span");
  text.className = "cmd";
  text.textContent = step.command.slice(0, Math.ceil((inside / TYPED) * step.command.length));
  let left = inside - TYPED, real = 0, html = "", done = left >= 0;
  for (const [after, piece] of step.pieces) {
    if (left < wait(after)) { real += Math.max(0, left) * (after / wait(after)); done = false; break; }
    left -= wait(after); real += after; html += piece;
  }
  const end = done ? `\n<span class="code${step.code ? "" : " ok"}">${step.code ? "failed" : "done"}, exit code ${step.code}</span>` : "";
  const view = `${text.outerHTML}\n\n${html}${end}`;
  if (view !== seen) term.innerHTML = seen = view;
  clock.textContent = `${real.toFixed(1)} s`;
  place.value = String((now / start(steps.length)) * 1000);
  buttons.forEach((button, at) => (at === index ? button.setAttribute("aria-current", "step") : button.removeAttribute("aria-current")));
};
const turn = (on: boolean): void => { playing = on; play.textContent = on ? "Pause" : "Play"; if (on) { before = performance.now(); requestAnimationFrame(tick); } };
const tick = (time: number): void => {
  if (!playing) return;
  now = Math.min(now + Math.max(0, time - before) / 1000, start(steps.length) - 0.01); before = time; show();
  if (now >= start(steps.length) - 0.02) turn(false); else requestAnimationFrame(tick);
};
play.onclick = () => { if (!playing && now >= start(steps.length) - 0.02) now = 0; turn(!playing); };
place.oninput = () => { now = Math.min((Number(place.value) / 1000) * start(steps.length), start(steps.length) - 0.01); show(); };
whole.onchange = () => { const index = buttons.findIndex((button) => button.hasAttribute("aria-current")); now = start(index); show(); };
// A step that is chosen shows all that it wrote, and plays on from its start when it was playing.
buttons.forEach((button, index) => (button.onclick = () => { now = playing ? start(index) : start(index + 1) - REST + 0.01; show(); }));
now = start(1) - REST + 0.01;
show();
