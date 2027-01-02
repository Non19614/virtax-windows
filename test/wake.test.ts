// Every wake and every copy is checked: with the real host service and the real SDK, a virtax that is stood in for, and a Windows that
// says nothing when the test wants it to.
import { afterAll, beforeAll, beforeEach, expect, test } from "bun:test";
import { request } from "node:http";
import { connect, type AddressInfo, type Server } from "node:net";
import type { Client, Duplex, EfiMachine, EfiPoint } from "virtax";
import { computerName } from "../host/names.js";
import { DOOR, service, type Caller } from "../host/service.js";
import { Sashcord } from "../sdk/index.js";

interface Made { id: string; name: string; kind: "efi"; phase: string; from?: string; labels?: Record<string, string>; ip: string }

let server: Server;
let port = 0;
let machines = new Map<string, Made>();
let points = new Map<string, unknown>();
/** What happens when a machine is put back, in turn: whether Windows speaks, or says one word and no more, or has started again. It speaks once the list is empty. */
let speaks: (boolean | "one word" | "started again")[] = [];
let asked: string[] = [];
/** How the network of every machine is marked, and who is still on it. */
let own: Record<string, string> = {};
let members: object[] = [];
const voices = new Map<string, Timer>();
const who = (address: string): Caller | undefined =>
  address === "127.0.0.2" ? { id: "mch_door", name: DOOR, kind: "oci" } : ([...machines.values()].find((each) => each.ip === address) as Caller | undefined);

function quiet(id: string): void {
  clearInterval(voices.get(id));
  voices.delete(id);
}
function run(machine: Made): void {
  machine.phase = "running";
  const how = speaks.shift();
  if (how === false) return;
  // Its one word is from before its name and its clock were put right.
  const [computer, clock] = how === "one word" ? ["WIN-OLD", (): number => Date.now() - 60_000] : [computerName(machine.name, machine.id), Date.now];
  const booted = new Date(Date.now() - (how === "started again" ? 0 : 3_600_000)).toISOString();
  const say = (): void => void request({ host: "127.0.0.1", port, localAddress: machine.ip, path: `/me?computer=${computer}&booted=${booted}&clock=${clock()}` }, (answer) => answer.resume()).on("error", () => {}).end();
  say();
  if (how === "one word") return;
  voices.set(machine.id, setInterval(say, 100));
}
function add(name: string, described: object = {}): Made {
  const number = machines.size + 10;
  const machine: Made = { ...described, id: `mch_${number}`, name, kind: "efi", phase: "stopped", ip: `127.0.0.${number}` };
  machines.set(machine.id, machine);
  return machine;
}
const gone = new Set<string>();
const at = (machine: string | { id: string }): Made => {
  const found = machines.get(typeof machine === "string" ? machine : machine.id);
  if (found === undefined || gone.has(found.id)) throw new Error("no such machine");
  return found;
};
const client = {
  point: { remove: async (point: { id: string }) => void (asked.push(`remove ${point.id}`), points.delete(point.id)) },
  network: {
    get: async (id: string) => ({ id, labels: own }),
    members: async () => members,
    remove: async (id: string) => void asked.push(`remove ${id}`),
  },
  disk: { copy: async () => ({ id: "dsk_copy" }), remove: async () => {} },
  image: { point: async (point: { id: string }) => ({ point: point.id }) },
  machine: {
    device: { net: (net: object) => net, block: (block: object) => block },
    list: async () => [{ id: "mch_door", name: DOOR, kind: "oci" }],
    get: async (id: string) => ({ devices: [{ kind: "net", name: "eth0", network: "net_1" }], ...at(id), on: "worker-0" }),
    until: async () => {},
    update: async (machine: { id: string }, described: { name: string }) => Object.assign(at(machine), described),
    capture: async (machine: { id: string }, { name }: { name: string }) => {
      asked.push(`capture ${at(machine).phase} ${machine.id}`);
      const point = { id: `pnt_${points.size + 1}`, name, shape: { devices: [{ kind: "net", name: "eth0", network: "net_1" }, { kind: "block", name: "boot" }] }, disks: { boot: "dsk_1" } };
      points.set(point.id, point);
      return point;
    },
    hibernate: async (machine: { id: string }) => void (asked.push(`hibernate ${machine.id}`), quiet(at(machine).id), (at(machine).phase = "hibernated")),
    wake: async (machine: { id: string }) => void (asked.push(`wake ${machine.id}`), run(at(machine))),
    create: async ({ name, from, labels }: { name: string; from: { point: string }; labels?: Record<string, string> }) => {
      const machine = add(name, { from: from.point, ...(labels ? { labels } : {}) });
      asked.push(`create ${machine.id} from ${from.point}`);
      run(machine);
      return machine;
    },
    stop: async (machine: string | { id: string }) => void (quiet(at(machine).id), (at(machine).phase = "stopped")),
    remove: async (machine: string | { id: string }) => {
      const { id } = at(machine);
      asked.push(`remove ${id}`);
      gone.add(id);
      return { left: [] };
    },
    tunnel: async (): Promise<Duplex> => {
      const socket = connect({ port, host: "127.0.0.1", localAddress: "127.0.0.2", allowHalfOpen: true });
      return {
        output: socket,
        write: (bytes) => new Promise((done, failed) => socket.write(bytes, (error) => (error ? failed(error) : done()))),
        end: async () => void socket.end(),
        close: async () => void socket.destroy(),
      };
    },
  },
} as unknown as Client;
const sashcord = new Sashcord(client);

beforeAll(async () => {
  server = service(async (address) => who(address)).listen(0, "0.0.0.0");
  await new Promise((resolve) => server.once("listening", resolve));
  port = (server.address() as AddressInfo).port;
});
afterAll(() => {
  for (const id of [...voices.keys()]) quiet(id);
  server.close();
});
beforeEach(() => {
  for (const id of [...voices.keys()]) quiet(id);
  speaks = [];
  asked = [];
  own = {};
  members = [];
  points = new Map();
});
const asleep = (name: string): EfiMachine => Object.assign(add(name, { labels: { team: "red" } }), { phase: "hibernated" }) as unknown as EfiMachine;
const short = { patience: 0.5, again: 0.5 };

test("a wake that goes well keeps its machine, and leaves nothing behind", async () => {
  const machine = asleep("well");
  const woken = await sashcord.wake(machine, short);
  expect(woken.tries).toBe(1);
  expect(woken.machine.id).toBe(machine.id);
  expect(asked).toEqual([`capture hibernated ${machine.id}`, `wake ${machine.id}`, "remove pnt_1"]);
  expect(points.size).toBe(0);
});

test("a Windows that says nothing after its wake is put back from the same save", async () => {
  const machine = asleep("silent");
  speaks = [false];
  const woken = await sashcord.wake(machine, short);
  expect(woken.tries).toBe(2);
  expect(woken.machine.id).not.toBe(machine.id);
  expect(woken.machine.name).toBe("silent");
  expect(woken.machine.labels).toEqual({ team: "red" });
  expect(woken.computer).toBe("SILENT");
  // The save goes last, and the silent machine only once another answers.
  expect(asked).toEqual([`capture hibernated ${machine.id}`, `wake ${machine.id}`, `create ${woken.machine.id} from pnt_1`, `remove ${machine.id}`, "remove pnt_1"]);
});

test("a Windows that says one word after its wake and no more is put back too", async () => {
  const machine = asleep("one-word");
  speaks = ["one word"];
  const woken = await sashcord.wake(machine, short);
  expect(woken.tries).toBe(2);
  expect(woken.computer).toBe("ONE-WORD");
  expect(asked).toEqual([`capture hibernated ${machine.id}`, `wake ${machine.id}`, `create ${woken.machine.id} from pnt_1`, `remove ${machine.id}`, "remove pnt_1"]);
});

test("a Windows that crashed and started again after its wake is put back too, for its programs are gone", async () => {
  const machine = asleep("crashed");
  speaks = ["started again"];
  const woken = await sashcord.wake(machine, short);
  expect(woken.tries).toBe(2);
  expect(asked).toEqual([`capture hibernated ${machine.id}`, `wake ${machine.id}`, `create ${woken.machine.id} from pnt_1`, `remove ${machine.id}`, "remove pnt_1"]);
});

test("when it never answers, what was saved stays and is named", async () => {
  const machine = asleep("never");
  speaks = [false, false, false];
  await expect(sashcord.wake(machine, short)).rejects.toThrow('Windows said nothing in "never", 3 times. What was saved is still there: pnt_1');
  expect(points.has("pnt_1")).toBe(true);
  expect(gone.has(machine.id)).toBe(false);
}, 15_000);

test("a silent copy is replaced by another of the same template, which stays", async () => {
  const template = await client.machine.capture(asleep("first"), { name: "ready" });
  asked = [];
  speaks = [false];
  const copy = await sashcord.start(template as EfiPoint, "copy", { patience: 0.5 });
  expect(copy.name).toBe("copy");
  expect(asked.map((each) => each.replace(/mch_\d+/, "M"))).toEqual(["create M from pnt_1", "remove M", "create M from pnt_1"]);
  expect(points.size).toBe(1);
});

test("so is a copy that says one word and no more", async () => {
  const template = await client.machine.capture(asleep("first-of-two"), { name: "ready" });
  asked = [];
  speaks = ["one word"];
  const copy = await sashcord.start(template as EfiPoint, "second", { patience: 0.5 });
  expect(copy.name).toBe("second");
  expect(asked.map((each) => each.replace(/mch_\d+/, "M"))).toEqual(["create M from pnt_1", "remove M", "create M from pnt_1"]);
});

test("so is a copy that started again", async () => {
  const template = await client.machine.capture(asleep("first-of-three"), { name: "ready" });
  asked = [];
  speaks = ["started again"];
  await sashcord.start(template as EfiPoint, "third", { patience: 0.5 });
  expect(asked.map((each) => each.replace(/mch_\d+/, "M"))).toEqual(["create M from pnt_1", "remove M", "create M from pnt_1"]);
});

test("what was put back is counted, for a door and the worker and no other machine", async () => {
  const said = await sashcord.metrics("worker-0" as never);
  // From the tests above: a wake that went well, three put back once, and one given up after three. Three copies put back once.
  for (const line of [
    'sashcord_put_back_total{what="wake",result="answered"} 4',
    'sashcord_put_back_total{what="wake",result="silent"} 6',
    'sashcord_recovered_total{what="wake"} 3',
    'sashcord_put_back_total{what="copy",result="answered"} 3',
    'sashcord_put_back_total{what="copy",result="silent"} 3',
    'sashcord_recovered_total{what="copy"} 3',
  ]) expect(said.split("\n")).toContain(line);
  // Every series has its help and its type, and every line is one a monitor reads.
  for (const line of said.trim().split("\n")) expect(line).toMatch(/^(# (HELP|TYPE) sashcord_\w+ .+|sashcord_\w+(\{\w+="[^"]*"(,\w+="[^"]*")*\})? -?[\d.]+(e-?\d+)?)$/);
  const from = (address: string): Promise<number> => new Promise((resolve, reject) => void request({ host: "127.0.0.1", port, localAddress: address, path: "/metrics" }, (answer) => (answer.resume(), resolve(answer.statusCode ?? 0))).on("error", reject).end());
  expect(await from("127.0.0.3")).toBe(200); // the worker itself: no machine has this address
  const machine = [...machines.values()].find((each) => !gone.has(each.id))!;
  expect(await from(machine.ip)).toBe(410); // a Windows machine gets its own calls here and nothing else
});

test("a copy leaves no template behind, and a network made for a machine goes with the last one on it", async () => {
  const made = await sashcord.copy(add("first") as unknown as EfiMachine, "second");
  expect(points.size).toBe(0);
  asked = [];
  await sashcord.remove(made); // on a network somebody else made
  expect(asked).toEqual([`remove ${made.id}`]);
  own = { "sashcord.network": "first" };
  members = [{}];
  const third = await sashcord.copy(add("one more") as unknown as EfiMachine, "third");
  asked = [];
  await sashcord.remove(third); // another is on it still
  expect(asked).toEqual([`remove ${third.id}`]);
  members = [];
  const fourth = await sashcord.copy(add("and one") as unknown as EfiMachine, "fourth");
  asked = [];
  await sashcord.remove(fourth);
  expect(asked).toEqual([`remove ${fourth.id}`, "remove net_1"]);
});

test("a Windows that answers is put to sleep, and one that is silent already is not", async () => {
  const well = add("awake");
  run(well);
  await sashcord.sleep(well as unknown as EfiMachine);
  expect(asked).toEqual([`hibernate ${well.id}`]);
  const silent = add("frozen");
  speaks = [false];
  run(silent);
  asked = [];
  expect(await sashcord.sleep(silent as unknown as EfiMachine).then(() => "it slept", (error: Error) => error.message)).toContain("is not put to sleep");
  expect(asked).toEqual([]);
}, 40_000);
