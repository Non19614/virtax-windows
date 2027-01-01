// Sashcord end to end on one computer: the real host service, the real SDK and the real Windows program (on Mono), with
// only virtax itself stood in for. What needs Windows and virtax is tested by scripts/windows.sh.
import { afterAll, beforeAll, expect, test } from "bun:test";
import { spawn, type ChildProcess } from "node:child_process";
import { createHash, randomBytes } from "node:crypto";
import { mkdtempSync, readFileSync, writeFileSync, existsSync, readdirSync } from "node:fs";
import { connect, type AddressInfo, type Server } from "node:net";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { Client, Duplex, EfiMachine } from "virtax";
import { computerName } from "../host/names.js";
import { DOOR, service, type Caller } from "../host/service.js";
import { Sashcord } from "../sdk/index.js";

const folder = mkdtempSync(join(tmpdir(), "sashcord-"));
const windows = { id: "mch_1", name: "build one", kind: "efi" } as Caller & { name: string };
const who: Record<string, Caller> = { "127.0.0.1": { ...windows }, "127.0.0.2": { id: "mch_9", name: DOOR, kind: "oci" }, "127.0.0.3": { id: "mch_7", name: "web", kind: "oci" } };
let server: Server;
let agent: ChildProcess;
let port: number;
let from = "127.0.0.2";
const machine = "mch_1" as EfiMachine["id"];

function tunnel(): Duplex {
  const socket = connect({ port, host: "127.0.0.1", localAddress: from, allowHalfOpen: true });
  return {
    output: socket,
    write: (bytes) => new Promise((done, failed) => socket.write(bytes, (error) => (error ? failed(error) : done()))),
    end: async () => void socket.end(),
    close: async () => void socket.destroy(),
  };
}
const client = {
  machine: {
    get: async (id: string) => ({ ...who["127.0.0.1"], id, on: "worker-0" }),
    list: async () => [{ id: "mch_9", name: DOOR, kind: "oci" }],
    tunnel: async () => tunnel(),
  },
} as unknown as Client;
const sashcord = new Sashcord(client);

beforeAll(async () => {
  server = service(async (address) => who[address]).listen(0, "0.0.0.0");
  await new Promise((resolve) => server.once("listening", resolve));
  port = (server.address() as AddressInfo).port;
  agent = spawn("mono", ["out/sashcord.exe", `http://127.0.0.1:${port}`, "here"], { stdio: "inherit" });
  await sashcord.ready(machine, { timeout: 20 });
}, 30_000);
afterAll(() => {
  agent.kill("SIGKILL");
  server.close();
});

test("a command's output, errors and code come back", async () => {
  const said = await sashcord.exec(machine, ["sh", "-c", 'echo "to $1 and $2"; echo wrong >&2; exit 7', "sh", "two words", 'a "quote" \\'], { env: { A: "b" } });
  expect(said).toEqual({ code: 7, output: 'to two words and a "quote" \\\n', errors: "wrong\n" });
});

test("what a command writes is there as it comes", async () => {
  const at: number[] = [];
  const began = performance.now();
  await sashcord.exec(machine, ["sh", "-c", "echo one; sleep 1; echo two"], { onOutput: () => at.push(performance.now() - began) });
  expect(at).toHaveLength(2);
  expect(at[1]! - at[0]!).toBeGreaterThan(700);
});

test("a command reads what it is sent", async () => {
  const input = randomBytes(3_000_000);
  const { output } = await sashcord.exec(machine, ["sha256sum"], { input });
  expect(output.slice(0, 64)).toBe(createHash("sha256").update(input).digest("hex"));
});

test("a command that does not exist is an error with its reason", async () => {
  expect(sashcord.exec(machine, ["no-such-program"])).rejects.toThrow("no-such-program");
});

test("a command is ended when its time is up, and when its caller leaves", async () => {
  expect(sashcord.exec(machine, ["sleep", "30"], { timeout: 1 })).rejects.toThrow("longer than it was given");
  const mark = join(folder, "left");
  const leave = new AbortController();
  const asked = sashcord.exec(machine, ["sh", "-c", `echo $$ > ${mark}; exec sleep 30`], { signal: leave.signal }).catch(() => "left");
  while (!existsSync(mark) || readFileSync(mark, "utf8") === "") await Bun.sleep(20);
  leave.abort();
  expect(await asked).toBe("left");
  await Bun.sleep(1500);
  expect(existsSync(`/proc/${readFileSync(mark, "utf8").trim()}`)).toBe(false);
}, 10_000);

test("files go in and come out whole", async () => {
  const bytes = randomBytes(20_000_000);
  const path = join(folder, "new folder", "big file.bin");
  await sashcord.write(machine, path, bytes);
  await sashcord.write(machine, path, bytes); // over the one that is there
  expect(createHash("sha256").update(readFileSync(path)).digest("hex")).toBe(createHash("sha256").update(bytes).digest("hex"));
  const back = createHash("sha256");
  for await (const part of await sashcord.read(machine, path)) back.update(part);
  expect(back.digest("hex")).toBe(createHash("sha256").update(bytes).digest("hex"));
  expect(readdirSync(join(folder, "new folder"))).toEqual(["big file.bin"]);
  expect(sashcord.read(machine, join(folder, "nothing"))).rejects.toThrow("nothing");
});

test("a file whose sender leaves changes nothing", async () => {
  const path = join(folder, "kept");
  writeFileSync(path, "as it was");
  async function* half(): AsyncGenerator<Uint8Array> { yield randomBytes(100_000); await Bun.sleep(300); throw new Error("the sender fell over"); }
  expect(sashcord.write(machine, path, half())).rejects.toThrow();
  await Bun.sleep(1000);
  expect(readFileSync(path, "utf8")).toBe("as it was");
  expect(readdirSync(folder).filter((name) => name.includes(".sashcord"))).toEqual([]);
});

test("many at once do not mix", async () => {
  const said = await Promise.all(Array.from({ length: 20 }, (_, each) => sashcord.exec(machine, ["echo", String(each)])));
  expect(said.map((each) => each.output.trim())).toEqual(Array.from({ length: 20 }, (_, each) => String(each)));
}, 20_000);

test("only a door may ask, and no machine for another", async () => {
  from = "127.0.0.3";
  expect(sashcord.exec(machine, ["echo"])).rejects.toThrow("no door");
  await Bun.sleep(50);
  from = "127.0.0.4";
  expect(sashcord.exec(machine, ["echo"])).rejects.toThrow("no machine of this worker");
  await Bun.sleep(50);
  from = "127.0.0.2";
});

test("a machine copied from another becomes itself, and takes its own calls", async () => {
  who["127.0.0.1"] = { id: "mch_2", name: "copy", kind: "efi" };
  const status = await sashcord.ready("mch_2" as EfiMachine["id"], { timeout: 5 });
  expect(status.computer).toBe("COPY");
  expect((await sashcord.exec("mch_2" as EfiMachine["id"], ["echo", "me"])).output).toBe("me\n");
  await Bun.sleep(4100);
  expect(sashcord.exec(machine, ["echo"])).rejects.toThrow("not answering");
}, 15_000);

test("a door that has just started is waited for", async () => {
  // virtax says a machine runs before the program in it listens, and a tunnel then opens and breaks.
  let tries = 0;
  const broken = (): Duplex => ({
    output: { async *[Symbol.asyncIterator](): AsyncGenerator<Uint8Array> { throw new Error("nothing listens there inside the machine"); } },
    write: async () => {},
    end: async () => {},
    close: async () => {},
  });
  const young = {
    hostService: { get: async () => ({ address: "10.64.255.200" }) },
    network: { list: async () => [], create: async () => ({ id: "net_1" }) },
    image: { oci: async () => ({}) },
    machine: {
      ...client.machine,
      device: { net: () => ({}) },
      get: async (id: string) => ({ ...who["127.0.0.1"], id, on: "worker-0" }),
      list: async () => [],
      create: async () => ({ id: "mch_9", name: DOOR, kind: "oci" }),
      until: async () => {},
      tunnel: async () => (++tries < 5 ? broken() : tunnel()),
    },
  } as unknown as Client;
  const { output } = await new Sashcord(young).exec("mch_2" as EfiMachine["id"], ["echo", "open"]);
  expect(output).toBe("open\n");
  expect(tries).toBe(6);
});

test("a machine's name becomes one Windows takes", () => {
  expect(computerName("build one", "mch_1")).toBe("BUILD-ONE");
  expect(computerName("  Über-große maschine 12", "mch_1")).toBe("BER-GROSSE-MASC");
  expect(computerName("", "mch_00aa11bb22cc33dd44ee")).toMatch(/^VX-[0-9A-F]{12}$/);
  expect(computerName("fourteen-chars-x", "mch_1")).toBe("FOURTEEN-CHARS");
});
