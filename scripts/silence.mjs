// Makes a real Windows say nothing, to see Sashcord deal with it: its machine is paused the moment it runs, the first time.
// silence.mjs wake MACHINE, or silence.mjs start TEMPLATE NAME. With AGAIN=1 it is started again from its disk instead, as a Windows that crashed is.
import { connect } from "virtax";
import { Sashcord } from "../dist/sdk/index.js";

const [what, from, to] = process.argv.slice(2);
const client = await connect();
const again = process.env.AGAIN === "1";
let paused = false;
const hush = async (machine) => {
  if (paused) return;
  paused = true;
  if (again) {
    await client.machine.stop(machine, { force: true });
    await client.machine.until(machine, "stopped");
    await client.machine.start(machine);
    await client.machine.until(machine, "running");
    return console.log(`${machine.id} was started again from its disk`);
  }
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
const patience = again ? 120 : undefined; // long enough for it to start and answer, so that its answer is what is judged
const onSilent = async (machine) => {
  silent++;
  if (!again) return console.log(`${machine.id} said nothing`);
  const { here, up } = await sashcord.status(machine);
  console.log(here ? `${machine.id} answers, and is up for only ${Math.round(up / 1000)} s` : `${machine.id} said nothing`);
};
if (what === "wake") {
  const woken = await sashcord.wake(await sashcord.find(from), { onSilent, patience });
  console.log(`awake after ${Math.round(performance.now() - began)} ms in ${woken.machine.id}, at try ${woken.tries}, its clock right to ${Math.abs(woken.drift)} ms`);
} else {
  const point = (await client.point.list()).find((each) => each.name === from);
  const made = await sashcord.start(point, to, { onSilent, patience });
  console.log(`ready after ${Math.round(performance.now() - began)} ms in ${made.id}, at try ${silent + 1}`);
}
await client.close();
