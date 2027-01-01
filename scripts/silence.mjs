// Makes a real Windows say nothing, to see Sashcord deal with it: its machine is paused the moment it runs, the first time.
// silence.mjs wake MACHINE, or silence.mjs start TEMPLATE NAME
import { connect } from "virtax";
import { Sashcord } from "../dist/sdk/index.js";

const [what, from, to] = process.argv.slice(2);
const client = await connect();
let paused = false;
const hush = async (machine) => {
  if (paused) return;
  paused = true;
  const arrival = await client.machine.pause(machine, { wait: true });
  console.log(`${arrival.arrived?.id ?? "it"} is paused`);
};
const machines = new Proxy(client.machine, {
  get: (all, key) => {
    if (key === "wake") return async (machine, waiting) => { const said = await all.wake(machine, waiting); await hush(machine); return said; };
    if (key === "create" && what === "start") return async (wanted) => { const made = await all.create(wanted); if (wanted.name === to) { await all.until(made, "running"); await hush(made); } return made; };
    if (key === "until") return async (machine, phase, options) => (paused && phase === "running" && (await all.get(machine)).phase === "paused" ? machine : all.until(machine, phase, options));
    const value = all[key];
    return typeof value === "function" ? value.bind(all) : value;
  },
});
const sashcord = new Sashcord(new Proxy(client, { get: (all, key) => { const value = key === "machine" ? machines : all[key]; return typeof value === "function" ? value.bind(all) : value; } }));
const began = performance.now();
let silent = 0;
const onSilent = (machine) => { silent++; console.log(`${machine.id} said nothing`); };
if (what === "wake") {
  const woken = await sashcord.wake(await sashcord.find(from), { onSilent });
  console.log(`awake after ${Math.round(performance.now() - began)} ms in ${woken.machine.id}, at try ${woken.tries}, its clock right to ${Math.abs(woken.drift)} ms`);
} else {
  const point = (await client.point.list()).find((each) => each.name === from);
  const made = await sashcord.start(point, to, { onSilent });
  console.log(`ready after ${Math.round(performance.now() - began)} ms in ${made.id}, at try ${silent + 1}`);
}
await client.close();
