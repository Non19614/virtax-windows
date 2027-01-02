// Sashcord end to end on one computer: the real host service, the real SDK and the real Windows program (on Mono), with
// only virtax itself stood in for. What needs Windows and virtax is tested by scripts/windows.sh.
import { afterAll, beforeAll, expect, test } from "bun:test";
import { spawn, type ChildProcess } from "node:child_process";
import { createHash, randomBytes } from "node:crypto";
import { request } from "node:http";
import { mkdtempSync, readFileSync, writeFileSync, existsSync, readdirSync } from "node:fs";
import { connect, createServer, type AddressInfo, type Server, type Socket } from "node:net";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { Client, Duplex, EfiMachine } from "virtax";
import { computerName } from "../host/names.js";
import { DOOR, service, type Caller } from "../host/service.js";
import { Sashcord } from "../sdk/index.js";

const folder = mkdtempSync(join(tmpdir(), "sashcord-"));
const windows = { id: "mch_1", name: "build one", kind: "efi", phase: "running" } as Caller & { name: string };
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

/** A program inside Windows that listens, for one test. */
async function listening(serve: (socket: Socket) => void): Promise<{ at: number; open: Set<Socket>; close: () => void }> {
  const open = new Set<Socket>();
  const inside = createServer({ allowHalfOpen: true }, (socket) => {
    open.add(socket.on("error", () => {}).on("close", () => open.delete(socket)));
    serve(socket);
  }).listen(0, "127.0.0.1");
  await new Promise((resolve) => inside.once("listening", resolve));
  return { at: (inside.address() as AddressInfo).port, open, close: () => void inside.close() };
}
/** All a side says. To iterate over it instead would close it both ways at its end. */
const all = (from: NodeJS.ReadableStream): Promise<Buffer> =>
  new Promise((resolve, reject) => {
    const parts: Buffer[] = [];
    from.on("data", (part: Buffer) => parts.push(part)).on("end", () => resolve(Buffer.concat(parts))).on("error", reject);
  });

test("a connection to a program in Windows carries both ways at once, and its end", async () => {
  // It speaks first, as SSH does, and answers only once it has been told that nothing more comes.
  const program = await listening((socket) => {
    socket.write("hello\n");
    void all(socket).then((heard) => socket.end(createHash("sha256").update(heard).digest("hex")));
  });
  const link = await sashcord.connect(machine, program.at);
  const sent = randomBytes(5_000_000);
  const first = await new Promise<Buffer>((resolve) => link.once("data", resolve));
  expect(first.toString()).toBe("hello\n");
  const rest = all(link);
  link.end(sent);
  expect((await rest).toString()).toBe(createHash("sha256").update(sent).digest("hex"));
  program.close();
}, 20_000);

test("much comes out of it whole, and each word as it is said", async () => {
  const much = randomBytes(20_000_000);
  const program = await listening((socket) => void socket.end(much));
  const link = await sashcord.connect(machine, program.at);
  link.end();
  expect(createHash("sha256").update(await all(link)).digest("hex")).toBe(createHash("sha256").update(much).digest("hex"));
  program.close();

  const echo = await listening((socket) => void socket.pipe(socket));
  const talk = await sashcord.connect(machine, echo.at);
  const began = performance.now();
  for (let each = 0; each < 50; each++) {
    const back = new Promise<Buffer>((resolve) => talk.once("data", resolve));
    talk.write(`word ${each}`);
    expect((await back).toString()).toBe(`word ${each}`);
  }
  expect(performance.now() - began).toBeLessThan(2000);
  talk.end();
  await all(talk);
  echo.close();
}, 30_000);

test("thirty connections at once do not mix", async () => {
  const echo = await listening((socket) => void socket.pipe(socket));
  const back = await Promise.all(Array.from({ length: 30 }, async (_, each) => {
    const link = await sashcord.connect(machine, echo.at);
    link.end(`${each} `.repeat(1000));
    return (await all(link)).toString();
  }));
  expect(back).toEqual(Array.from({ length: 30 }, (_, each) => `${each} `.repeat(1000)));
  echo.close();
}, 30_000);

test("a port nothing listens on is an error with its reason, and no port is no port", async () => {
  const gone = await listening(() => {});
  gone.close();
  expect(sashcord.connect(machine, gone.at)).rejects.toThrow(`nothing in Windows answers on port ${gone.at}`);
  await Bun.sleep(100);
  for (const port of [0, 65536, 1.5]) expect(sashcord.connect(machine, port)).rejects.toThrow("no port");
});

test("when either side leaves, the other is told", async () => {
  const program = await listening((socket) => {
    socket.on("end", () => socket.end()).resume();
    socket.write("hi");
  });
  const link = await sashcord.connect(machine, program.at);
  await new Promise((resolve) => link.once("data", resolve));
  expect(program.open.size).toBe(1);
  link.destroy();
  for (let wait = 0; program.open.size > 0 && wait < 40; wait++) await Bun.sleep(100);
  expect(program.open.size).toBe(0);

  const other = await sashcord.connect(machine, program.at);
  await new Promise((resolve) => other.once("data", resolve));
  const closed = new Promise((resolve) => other.on("error", () => {}).once("close", resolve));
  other.resume();
  for (const socket of program.open) socket.destroy();
  await closed;
  program.close();
}, 15_000);

test("a command as long as a whole script arrives whole", async () => {
  const long = "x".repeat(100_000);
  expect((await sashcord.exec(machine, ["sh", "-c", 'echo "${#1}"', "sh", long])).output).toBe("100000\n");
});

test("a command ends when Windows or Sashcord in it starts again, when its machine is stopped, and when nobody says that its time was up", async () => {
  // A Windows that takes a command and never says how it ended.
  who["127.0.0.5"] = { id: "mch_5", name: "mute", kind: "efi" };
  const mute = "mch_5" as EfiMachine["id"];
  const say = (path: string): Promise<void> => new Promise((done, failed) => request({ host: "127.0.0.1", port, localAddress: "127.0.0.5", path }, (answer) => answer.resume().on("end", done)).on("error", failed).end());
  const me = (run: string, year = 2030): Promise<void> => say(`/me?computer=MUTE&booted=${year}-01-01T00:00:00Z&run=${run}&clock=${Date.now()}`);
  const taken = async (options = {}): Promise<Promise<string>[]> => {
    await me("one");
    const how = sashcord.exec(mute, ["sleep", "60"], options).then(() => "it ended", (error: Error) => error.message);
    await say("/next");
    return [how]; // in a list, so that it is not waited for here
  };
  const [first] = await taken();
  await me("two");
  expect(await first!).toContain("Sashcord in Windows started again");

  const [restarted] = await taken();
  await me("three", 2031);
  expect(await restarted!).toBe("Windows started again before this ended");

  const [second] = await taken();
  who["127.0.0.1"] = { ...windows, phase: "stopped" } as Caller;
  expect(await second!).toContain("was stopped before this ended");
  who["127.0.0.1"] = { ...windows };

  // So do a file on its way in, one on its way out, and a connection.
  await me("three", 2031);
  const why = (call: Promise<unknown>): Promise<string> => call.then(() => "it ended", (error: Error) => error.message);
  const calls = [why(sashcord.write(mute, "a", "b")), why(sashcord.read(mute, "a")), why(sashcord.connect(mute, 80))];
  for (const _ of calls) await say("/next");
  who["127.0.0.1"] = { ...windows, phase: "stopped" } as Caller;
  for (const each of calls) expect(await each).toContain("was stopped before this ended");
  who["127.0.0.1"] = { ...windows };

  const [third] = await taken({ timeout: 1 });
  expect(await third!).toContain("did not say that it ended");

  // And when its Windows freezes: the machine runs, and nothing is heard from it.
  await me("three", 2031);
  const began = Date.now();
  const frozen = why(new Sashcord(client, { silence: 7 }).exec(mute, ["sleep", "60"]));
  await say("/next");
  expect(await frozen).toContain("Windows has said nothing for");
  expect(Date.now() - began).toBeGreaterThan(7_000);
}, 70_000);

test("a command that is quiet for longer than that goes on, for its Windows still speaks", async () => {
  const said = await new Sashcord(client, { silence: 3 }).exec(machine, ["sh", "-c", "sleep 12; echo done"]);
  expect(said.output).toBe("done\n");
}, 30_000);

test("all a command wrote arrives, however slow the one who reads it", async () => {
  let paused = false;
  let had = 0;
  const { code } = await sashcord.exec(machine, ["sh", "-c", "head -c 3000000 /dev/zero"], {
    onOutput: (bytes) => {
      had += bytes.length;
      if (!paused) { paused = true; Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 5000); } // nothing here is read meanwhile
    },
  });
  expect([code, had]).toEqual([0, 3_000_000]);
}, 20_000);

test("no time is no time a command can have", async () => {
  for (const timeout of [0, -1, Infinity, Number.NaN, 2_592_000]) expect(sashcord.exec(machine, ["true"], { timeout })).rejects.toThrow("number of seconds");
});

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
