import { request as ask, type IncomingMessage } from "node:http";
import { createHash } from "node:crypto";
import { open } from "node:fs/promises";
import { Duplex as NodeDuplex, PassThrough, Readable } from "node:stream";
import { createGzip } from "node:zlib";
import { SashcordError } from "./errors.js";
import { failed, GiB, MiB, type Client, type Described, type Device, type Disk, type DiskId, type Duplex, type EfiMachine, type EfiPoint, type Machine, type MachineId, type Network, type NodeName, type OciMachine, type PointId, type Ref } from "virtax";

export interface Said {
  readonly code: number;
  readonly output: string;
  readonly errors: string;
}

export interface ExecOptions {
  cwd?: string;
  env?: Record<string, string>;
  /** Seconds. The command and all it started are ended then. */
  timeout?: number;
  input?: string | Uint8Array | AsyncIterable<Uint8Array>;
  signal?: AbortSignal;
  /** Gets what the command writes as it comes. */
  onOutput?: (bytes: Uint8Array, stream: "output" | "errors") => void;
}

export interface Status {
  /** Whether Windows answers now. */
  readonly here: boolean;
  /** Its computer name. */
  readonly computer?: string;
  /** When Windows started, by its own clock at the time. */
  readonly booted?: string;
  /** Milliseconds since Windows started, where its host service says it. */
  readonly up?: number | null;
  /** Milliseconds since it last spoke. It speaks every second. */
  readonly ago?: number;
  /** By how many milliseconds its clock was ahead of its worker's then. */
  readonly drift?: number;
  /** By how many its clock was wrong when Sashcord last put it right. */
  readonly corrected?: number;
  /** "Client" for Windows 10 and 11, and "Server" or "Server Core". */
  edition?: string;
}

/** A Windows that was woken. */
export interface Woken extends Status {
  /** The machine it runs in now: the one that slept, or another with its name and a new id and address if that one said nothing. */
  readonly machine: EfiMachine;
  /** How many times it was put back from what was saved. */
  readonly tries: number;
}

export { SashcordError };

const DOOR = "sashcord-door";
const DOOR_PORT = 7411;
const DOOR_IMAGE = "docker.io/library/busybox:1.37";

/** How long to wait for a Windows that was put back from what was saved. */
export interface Checked {
  /** Seconds a Windows may say nothing before it is given up for silent: 10 after a wake, and in a new machine 30, or 150 for Windows 11, unless given. */
  patience?: number;
  /** Told of each machine that said nothing or had started again, before another takes its place. */
  onSilent?: (machine: EfiMachine) => void;
}

/** How often a Windows is put back from one saved state, before Sashcord gives up on it. */
const TRIES = 3;

/**
 * A Windows that was put back has been up since before that. One up for no longer than since then crashed and started again. Seconds, for
 * the way to it, and for a clock that was off when it started; further below 0 than this, its clock was wrong, and nothing is known.
 */
const ROUND = 2;

/** Seconds a Windows that goes on speaking may take for its name and its clock. */
const SETTLED = 300;

/** Seconds a command may take to say how it ended, after its time was up. */
const LATE = 15;
/** Milliseconds in which the host service answers a short question, or does not. */
const SOON = 15_000;
/** Seconds between two looks at whether the machine a command runs in is still there. */
const LOOK = 5;
/** Seconds a running Windows may say nothing at all while something is under way in it, before it is given up. */
const SILENCE = 120;
/** What a template is marked with whose copies need longer than 30 seconds: how many. */
const PATIENCE = "sashcord.patience";
/** What a network is marked with that was made for one machine, and goes with the last machine on it. */
const OWN = "sashcord.network";

const sleep = (ms: number): Promise<void> => new Promise((resolve) => setTimeout(resolve, ms));

const BLOCK = 1 << 20;
/** How much of a new disk its empty file system may have written on. */
const USED = 256;

/** The parts of a disk image that hold anything, and what they hold. */
async function* parts(path: string): AsyncGenerator<{ at: number; bytes: Uint8Array }> {
  const file = await open(path);
  try {
    const zeros = Buffer.alloc(BLOCK);
    for (let at = 0; ; at++) {
      const block = Buffer.allocUnsafe(BLOCK);
      let had = 0;
      for (let read = 1; had < BLOCK && read > 0; had += read) read = (await file.read(block, had, BLOCK - had, at * BLOCK + had)).bytesRead;
      if (had === 0) return;
      const bytes = block.subarray(0, had);
      if (at < USED || !bytes.equals(had === BLOCK ? zeros : zeros.subarray(0, had))) yield { at, bytes };
    }
  } finally {
    await file.close();
  }
}

/** virtax's tunnel as a stream Node can speak HTTP over. */
function streamOf(tunnel: Duplex): NodeDuplex {
  const output = tunnel.output[Symbol.asyncIterator]();
  const stream = new NodeDuplex({
    read() {
      output.next().then(({ done, value }) => this.push(done ? null : Buffer.from(value)), (error: Error) => this.destroy(error));
    },
    write(chunk: Buffer, _encoding, done) {
      tunnel.write(chunk).then(() => done(), done);
    },
    final(done) {
      tunnel.end().then(() => done(), done);
    },
    destroy(error, done) {
      tunnel.close().then(() => done(error), () => done(error));
    },
  });
  return stream;
}

/** Windows machines on a virtax cluster that has Sashcord's host service. */
export class Sashcord {
  readonly #client: Client;
  readonly #silence: number;
  readonly #service: string;
  readonly #doors = new Map<NodeName, Promise<OciMachine>>();

  /** `silence`: for how many seconds a running Windows may say nothing while a command, a file or a connection is under way in it. */
  constructor(client: Client, options: { service?: string; silence?: number } = {}) {
    this.#client = client;
    this.#silence = (options.silence ?? SILENCE) * 1000;
    this.#service = options.service ?? "sashcord";
  }

  /** The Windows machine of this id or name. */
  async find(machine: string): Promise<EfiMachine> {
    const found = (await this.#client.machine.list({ kind: "efi" })).filter((each) => each.id === machine || each.name === machine);
    if (found.length !== 1) throw new SashcordError(found.length === 0 ? `there is no machine "${machine}" that starts its own system` : `${found.length} machines are called "${machine}": give an id`);
    return found[0] as EfiMachine;
  }

  /** Runs a command in Windows, as SYSTEM, and answers once it has ended. */
  async exec(machine: EfiMachine | MachineId, command: readonly string[], options: ExecOptions = {}): Promise<Said> {
    const { input, signal, onOutput, ...rest } = options;
    if (rest.timeout !== undefined && !(rest.timeout > 0 && rest.timeout < 2_000_000)) throw new SashcordError(`a command's time is a number of seconds under 2,000,000, and not ${rest.timeout}`);
    // Windows ends the command when its time is up, and says so. If it does not, the command is given up here.
    const cut = new AbortController();
    const late = rest.timeout === undefined ? undefined : setTimeout(() => cut.abort(new SashcordError("the command took longer than it was given, and Windows did not say that it ended")), (rest.timeout + LATE) * 1000);
    try {
      return await this.#said(await this.#ask(machine, "POST", "exec", {
        headers: { "x-sashcord": Buffer.from(JSON.stringify({ command, ...rest })).toString("base64") },
        body: input ?? "",
        signal: signal ? AbortSignal.any([signal, cut.signal]) : cut.signal,
      }), onOutput);
    } finally {
      clearTimeout(late);
    }
  }

  /** Why nothing can come from this machine any more, when that is so. `heard` is when its Windows was last known to be well. */
  async #gone(machine: EfiMachine | MachineId, heard: { at: number }): Promise<string | undefined> {
    try {
      const { phase } = await this.#machine(machine);
      if (phase === "stopped") return "the machine was stopped before this ended";
      // One that is asleep or held still has nothing to say. One that runs speaks every second, whatever its programs do.
      if (phase !== "running" || (await this.status(machine)).here) heard.at = Date.now();
      else if (Date.now() - heard.at > this.#silence) return `Windows has said nothing for ${Math.round((Date.now() - heard.at) / 1000)} seconds, though its machine runs: it may be frozen`;
    } catch (error) {
      if (failed(error, "missing")) return "the machine was removed before this ended";
      heard.at = Date.now(); // no answer for a moment says nothing
    }
    return undefined;
  }

  /** What a command writes, and how it ended. */
  async #said(response: IncomingMessage, onOutput: ExecOptions["onOutput"]): Promise<Said> {
    const parts = { out: [] as Buffer[], err: [] as Buffer[] };
    let line = "";
    for await (const chunk of response) {
      line += (chunk as Buffer).toString("latin1");
      for (let at = line.indexOf("\n"); at >= 0; at = line.indexOf("\n")) {
        const said = JSON.parse(Buffer.from(line.slice(0, at), "latin1").toString("utf8")) as { out?: string; err?: string; code?: number; error?: string };
        line = line.slice(at + 1);
        for (const stream of ["out", "err"] as const) {
          if (said[stream] === undefined) continue;
          const bytes = Buffer.from(said[stream], "base64");
          parts[stream].push(bytes);
          onOutput?.(bytes, stream === "out" ? "output" : "errors");
        }
        if (said.error !== undefined) throw new SashcordError(said.error);
        if (said.code !== undefined) return { code: said.code, output: Buffer.concat(parts.out).toString("utf8"), errors: Buffer.concat(parts.err).toString("utf8") };
      }
    }
    throw new SashcordError("Windows went away before the command ended");
  }

  /** What a file in Windows holds, as it comes. */
  async read(machine: EfiMachine | MachineId, path: string, options: { signal?: AbortSignal } = {}): Promise<AsyncIterable<Uint8Array>> {
    return this.#ask(machine, "GET", `file?path=${encodeURIComponent(path)}`, options);
  }

  /** Writes a file in Windows, whole or not at all, and makes the folders it is in. */
  async write(machine: EfiMachine | MachineId, path: string, bytes: string | Uint8Array | AsyncIterable<Uint8Array>, options: { signal?: AbortSignal } = {}): Promise<void> {
    (await this.#ask(machine, "PUT", `file?path=${encodeURIComponent(path)}`, { body: bytes, ...options })).resume();
  }

  /**
   * Connects to a program that listens in Windows, at this port of its own address. It is reached from the inside, so Windows' firewall
   * and its network may be shut. What is written goes to the program, and what it says is read.
   */
  async connect(machine: EfiMachine | MachineId, port: number): Promise<NodeDuplex> {
    const up = new PassThrough();
    const left = new AbortController();
    const down = await this.#ask(machine, "POST", `connect?port=${port}`, { body: up, signal: left.signal });
    const link: NodeDuplex = new NodeDuplex({
      allowHalfOpen: true,
      read: () => void down.resume(),
      write: (chunk: Buffer, _encoding, done) => void (up.write(chunk) ? done() : up.once("drain", done)),
      final: (done) => void up.end(done),
      destroy: (error, done) => {
        left.abort();
        up.destroy();
        done(error);
      },
    });
    down.on("data", (chunk: Buffer) => void (link.push(chunk) || down.pause()));
    down.on("end", () => void link.push(null)).on("error", (error) => void link.destroy(error));
    link.once("end", () => link.destroy()); // the program has closed it: what would be written now reaches nobody
    down.pause();
    return link;
  }

  async status(machine: EfiMachine | MachineId): Promise<Status> {
    const response = await this.#ask(machine, "GET", "", { signal: AbortSignal.timeout(SOON) });
    let said = "";
    for await (const chunk of response) said += (chunk as Buffer).toString("utf8");
    return JSON.parse(said) as Status;
  }

  /** Waits until Windows answers in the machine, under the machine's own name. */
  async ready(machine: EfiMachine | MachineId, options: { timeout?: number } = {}): Promise<Status> {
    const until = Date.now() + (options.timeout ?? 300) * 1000;
    const { name, id } = await this.#machine(machine);
    const wanted = (await import("../host/names.js")).computerName(name ?? "", id);
    for (;;) {
      // No answer to one question is no answer yet. Only the last one counts.
      const status = await this.status(id).catch((error: unknown) => { if (Date.now() > until) throw error; return { here: false } as Status; });
      if (status.here && status.computer === wanted) return status;
      if (Date.now() > until) throw new SashcordError(status.here ? `Windows still calls itself ${status.computer}, not ${wanted}` : "Windows did not answer in time");
      await sleep(100);
    }
  }

  /** Keeps a running Windows machine as it is now, memory and all, to start others from. It goes on running. */
  async template(machine: EfiMachine, name = `${machine.name ?? machine.id}-template`): Promise<EfiPoint> {
    // Windows 11 is busy for minutes after its start, and a copy of it takes its new network card up only after that work.
    const client = (await this.status(machine)).edition === "Client";
    return this.#client.machine.capture(machine, { name, ...(client ? { labels: { [PATIENCE]: "150" } } : {}) }, { wait: true });
  }

  /**
   * Puts a Windows image that is on this computer onto a disk of virtax's, and compares the two. virtax fetches an image only from a
   * public address, and a Windows image must never be on one: this one goes over the API, through a small machine that writes it.
   */
  async load(path: string, name: string, onStep: (what: string) => void = () => {}): Promise<Disk> {
    const client = this.#client;
    const file = await open(path);
    const size = (await file.stat()).size;
    await file.close();
    const whole = Math.ceil(size / GiB(1)) * GiB(1);
    // A new disk holds an empty file system. Made small and then grown it is zeros past that, and the image's zeros need not be sent.
    const disk = await client.disk.create({ size: MiB(USED), name }, { wait: true });
    if (whole > MiB(USED)) await client.disk.grow(disk, { size: whole as ReturnType<typeof GiB> });
    let written = false;
    const writer = await client.machine.create({
      name: `writer of ${name}`,
      cpus: 2,
      memory: GiB(1),
      from: await client.image.oci(DOOR_IMAGE),
      args: ["sleep", "86400"],
      devices: [client.machine.device.block({ name: "image", disk })],
    });
    try {
      await client.machine.until(writer, "running");
      const find = await client.machine.exec(writer, ["sh", "-c", `awk '$3 == ${whole / 1024} {print $4}' /proc/partitions`]);
      const device = `/dev/${new TextDecoder().decode(find.output).trim()}`;
      if (device === "/dev/") throw new SashcordError("the new disk is not in the machine that writes it");
      await client.machine.exec(writer, ["umount", device]);

      const pieces: string[] = [];
      const sum = createHash("sha256");
      let start = -1;
      let next = -1;
      const zeros = Buffer.alloc(BLOCK);
      let seen = 0;
      for await (const { at, bytes } of parts(path)) {
        for (; seen < at; seen++) sum.update(zeros);
        sum.update(bytes);
        if (bytes.length < BLOCK) sum.update(zeros.subarray(bytes.length));
        seen++;
        if (at !== next || at - start >= 64) {
          if (start >= 0) pieces.push(`${start} ${next - start}`);
          start = at;
        }
        next = at + 1;
      }
      pieces.push(`${start} ${next - start}`);
      for (; seen < whole / BLOCK; seen++) sum.update(zeros);
      const wanted = sum.digest("hex");
      onStep(`${pieces.length} parts of the image hold something`);

      await client.machine.exec(writer, ["sh", "-c", "cat > /tmp/pieces"], { input: `${pieces.join("\n")}\n` });
      const write = await client.machine.spawn(writer, [
        "sh",
        "-c",
        `gunzip -c | while read at count <&3; do dd of=${device} bs=1M seek=$at count=$count iflag=fullblock conv=notrunc 2>/dev/null || exit 1; done 3< /tmp/pieces; sync`,
      ]);
      async function* bytes(): AsyncGenerator<Uint8Array> {
        for await (const part of parts(path)) yield part.bytes.length < BLOCK ? Buffer.concat([part.bytes, zeros.subarray(part.bytes.length)]) : part.bytes;
      }
      for await (const chunk of Readable.from(bytes()).pipe(createGzip({ level: 1 }))) await write.write(chunk as Buffer);
      await write.end();
      await write.exit;
      onStep("written");
      const read = await client.machine.exec(writer, ["sha256sum", device]);
      if (new TextDecoder().decode(read.output).slice(0, 64) !== wanted) throw new SashcordError("what is on the disk is not the image");
      onStep(`the same on both sides: ${wanted}`);
      written = true;
    } finally {
      await client.machine.stop(writer, { force: true });
      await client.machine.until(writer, "stopped");
      const { left } = await client.machine.remove(writer);
      // A disk that is not the whole image would stand in the way of the next try, under the same name.
      for (const each of left) if (each !== disk.id || !written) await client.disk.remove(each);
    }
    return client.disk.get(disk);
  }

  /** Starts Windows from a copy of an image's disk, on a network of its own unless one is given. */
  async create(image: Ref<Disk>, name: string, options: { cpus?: number; memory?: number; network?: Ref<Network> } = {}): Promise<EfiMachine> {
    const client = this.#client;
    const disk = await client.disk.copy(image, { name: `${name}-boot` });
    let own: Network | undefined;
    let made: EfiMachine | undefined;
    try {
      const network = options.network ?? (own = await client.network.create({ name, labels: { [OWN]: name } }));
      made = await client.machine.create({
        name,
        cpus: options.cpus ?? 2,
        memory: GiB(options.memory ?? 4),
        from: await client.image.efi(disk),
        devices: [client.machine.device.net({ name: "eth0", network })],
      });
      await client.machine.until(made, "running");
      await this.ready(made.id);
      return await this.#machine(made);
    } catch (error) {
      // Windows that runs and did not answer is left, to be looked at. What no machine has is not.
      if (made === undefined) {
        await client.disk.remove(disk).catch(() => {});
        if (own) await client.network.remove(own).catch(() => {});
      }
      throw error;
    }
  }

  /**
   * Starts a Windows machine from a template: already running, with a name, an address and a clock of its own. One that says nothing
   * is ended, and another is started from the same template.
   */
  async start(template: EfiPoint, name: string, options: Checked = {}): Promise<EfiMachine> {
    return (await this.#putBack(template, { name }, "copy", 1, options.patience ?? (Number(template.labels?.[PATIENCE]) || 30), options.onSilent)).machine;
  }

  /** Starts machines from `point` until Windows answers in one. Each that says nothing for its `patience`, in seconds, is removed. */
  async #putBack(point: EfiPoint, as: Described & { name: string }, what: "wake" | "copy", first: number, patience: number, onSilent?: Checked["onSilent"]): Promise<{ machine: EfiMachine; tries: number }> {
    for (let tries = first; ; tries++, patience *= 2) {
      const made = await this.#carryOn(point, as);
      const settled = await this.#settles(made.id, patience, what === "wake").catch(async (error: unknown) => {
        await this.remove(made.id).catch(() => {});
        throw error;
      });
      if (settled) {
        await this.#count(made.id, what, true, tries);
        return { machine: await this.#machine(made), tries };
      }
      await this.#count(made.id, what, false, tries);
      onSilent?.(made);
      await this.remove(made.id);
      if (tries >= TRIES) throw new SashcordError(`Windows said nothing in "${as.name}", ${tries} times. What was saved is still there: ${point.id}`);
    }
  }

  /** A machine that carries on from `point`, with disks of its own. */
  async #carryOn(point: EfiPoint, as: Described & { name: string }): Promise<EfiMachine> {
    const client = this.#client;
    const { device } = client.machine;
    const devices: Device[] = [];
    const copies: Disk[] = [];
    let boot: Disk | undefined;
    let made: EfiMachine | undefined;
    try {
      for (const each of point.shape.devices) {
        if (each.kind === "net") devices.push(device.net({ name: each.name, network: each.network, ...(each.egress ? { egress: each.egress } : {}) }));
        else {
          const disk = await client.disk.copy(point.disks[each.name]!, { name: `${as.name}-${each.name}` });
          copies.push(disk);
          if (each.name === "boot") boot = disk;
          else devices.push(device.block({ name: each.name, disk }));
        }
      }
      made = await client.machine.create({ ...as, from: await client.image.point(point, boot ? { disk: boot } : {}), devices });
      await client.machine.until(made, "running");
      return made;
    } catch (error) {
      if (made !== undefined) await this.remove(made).catch(() => {});
      else for (const disk of copies) await client.disk.remove(disk).catch(() => {});
      throw error;
    }
  }

  /**
   * Waits until Windows speaks under the machine's own name, and, for a `clock`, with the right time. Nothing if it falls silent for
   * `patience` seconds before that: one may say a word after it was put back, and no more. Nothing too if it crashed and started again
   * since: it answers, and its programs are gone. What it said before now does not count.
   */
  async #settles(machine: MachineId, patience: number, clock = false): Promise<Status | undefined> {
    const since = performance.now();
    const { name, id } = await this.#machine(machine);
    const wanted = (await import("../host/names.js")).computerName(name ?? "", id);
    // Counted from the first answer: the way to the host service may have had to be made first.
    for (let heard = Infinity; ; await sleep(100)) {
      let wrong: unknown;
      const status = await this.status(id).catch((error: unknown) => { wrong = error; return { here: false } as Status; });
      const now = performance.now();
      const spoke = now - (status.ago ?? Infinity);
      if (status.here && spoke > since) {
        heard = spoke;
        if (typeof status.up === "number" && Math.abs(status.up) < now - since + ROUND * 1000) return undefined;
        if (status.computer === wanted && (!clock || Math.abs(status.drift ?? Infinity) < 500)) return status;
      } else if (heard === Infinity) heard = now;
      // That Sashcord itself could not be asked says nothing of Windows.
      if (now - heard > patience * 1000) { if (wrong !== undefined) throw wrong; return undefined; }
      if (now - since > SETTLED * 1000) throw new SashcordError(`Windows answers, and still calls itself ${status.computer}, not ${wanted}, or has the wrong time`);
    }
  }

  /** Ends a Windows machine at once, and removes it with its disks, and with the network that was made for it when no other machine is on it. */
  async remove(machine: EfiMachine | MachineId): Promise<void> {
    const client = this.#client;
    const nets = (await this.#machine(machine)).devices.flatMap((device) => (device.kind === "net" ? [device.network] : []));
    await client.machine.stop(machine, { force: true });
    await client.machine.until(machine, "stopped");
    const { left } = await client.machine.remove(machine);
    for (const disk of left) await client.disk.remove(disk);
    for (const net of nets) {
      try {
        if ((await client.network.get(net)).labels?.[OWN] !== undefined && (await client.network.members(net)).length === 0) await client.network.remove(net);
      } catch { /* another machine came to it, or a template still names it */ }
    }
  }

  /** Runs one command in a Windows that is there for it alone: started from a template, and gone after it. */
  async run(template: EfiPoint, command: readonly string[], options: ExecOptions & { files?: Readonly<Record<string, string | Uint8Array | AsyncIterable<Uint8Array>>> } = {}): Promise<Said> {
    const { files, ...rest } = options;
    const machine = await this.start(template, `run-${Date.now().toString(36)}-${Math.floor(Math.random() * 1296).toString(36)}`);
    try {
      rest.signal?.throwIfAborted();
      for (const [path, bytes] of Object.entries(files ?? {})) await this.write(machine, path, bytes, rest.signal ? { signal: rest.signal } : {});
      return await this.exec(machine, command, rest);
    } finally {
      await this.remove(machine);
    }
  }

  /** Copies a running Windows machine. */
  async copy(machine: EfiMachine, name: string): Promise<EfiMachine> {
    const template = await this.template(machine, `${name}-from-${machine.name ?? machine.id}`);
    // It was kept for this copy alone. virtax keeps what the copy still reads of it.
    try { return await this.start(template, name); } finally { await this.#client.point.remove(template).catch(() => {}); }
  }

  /** Forgets a template. Machines started from it go on. */
  async forget(template: EfiPoint): Promise<void> {
    await this.#client.point.remove(template);
  }

  /**
   * Puts Windows' memory away, so that it uses no worker. One that has stopped answering is left as it is, with an error: what would be
   * saved of it would be silent too, each time it is woken.
   */
  async sleep(machine: EfiMachine): Promise<void> {
    await this.ready(machine, { timeout: 15 }).catch((error: unknown) => {
      throw new SashcordError(`"${machine.name ?? machine.id}" is not put to sleep, for it does not answer now and would not when it wakes: ${error instanceof Error ? error.message : String(error)}`);
    });
    await this.#client.machine.hibernate(machine, { wait: true });
  }

  /**
   * Wakes it where it was, with the right time. What was saved is kept until Windows answers. If it says nothing for `patience`
   * seconds, it is put back from the same save in another machine with its name, and the silent one is removed. That one gets `again`
   * seconds to say something, and a third twice as many.
   */
  async wake(machine: EfiMachine, options: Checked & { again?: number } = {}): Promise<Woken> {
    const client = this.#client;
    const name = machine.name ?? machine.id;
    const saved = await client.machine.capture(machine, { name: `${name}-asleep` }, { wait: true });
    let now = machine;
    let tries = 1;
    try { await client.machine.wake(machine, { wait: true }); } catch (error) { await client.point.remove(saved).catch(() => {}); throw error; }
    if (!(await this.#settles(machine.id, options.patience ?? 10, true))) {
      await this.#count(machine.id, "wake", false, 1);
      options.onSilent?.(machine);
      await client.machine.stop(machine, { force: true });
      await client.machine.until(machine, "stopped");
      await client.machine.update(machine, { name: `${name}-silent` });
      ({ machine: now, tries } = await this.#putBack(saved, { name, ...(machine.labels ? { labels: machine.labels } : {}), ...(machine.tags ? { tags: machine.tags } : {}) }, "wake", 2, options.again ?? 30, options.onSilent));
      await this.remove(machine);
    }
    for (;;) {
      const status = await this.ready(now);
      if (Math.abs(status.drift ?? Infinity) < 500) {
        await client.point.remove(saved);
        if (tries === 1) await this.#count(now.id, "wake", true, 1);
        return { ...status, machine: await this.#machine(now), tries };
      }
      await sleep(50);
    }
  }

  /** What Sashcord's host service on `worker` counts, as Prometheus reads it: Windows that answer, silent ones, and ones it put back. */
  async metrics(worker: NodeName): Promise<string> {
    let said = "";
    for await (const chunk of await this.#through(worker, "GET", "/metrics")) said += (chunk as Buffer).toString("utf8");
    return said;
  }

  /** Has the host service count a Windows that was put back. That it is not counted, as by an older host service, harms nothing. */
  async #count(machine: MachineId, what: "wake" | "copy", answered: boolean, tries: number): Promise<void> {
    try {
      const { on } = await this.#machine(machine);
      (await this.#through(on, "POST", "/put-back", { body: JSON.stringify({ what, answered, tries }) })).resume();
    } catch { /* it goes uncounted */ }
  }

  async #machine(machine: EfiMachine | MachineId): Promise<EfiMachine> {
    const found: Machine = await this.#client.machine.get(typeof machine === "string" ? machine : machine.id);
    if (found.kind !== "efi") throw new SashcordError(`${found.name} runs an image, not a system of its own: use virtax's own exec`);
    return found;
  }

  /** A small machine on `worker` that passes a tunnel on to the host service there. Whoever may use the API may use it, and nobody else. */
  async #door(worker: NodeName): Promise<OciMachine> {
    const known = this.#doors.get(worker);
    if (known !== undefined) return known;
    const making = this.#openDoor(worker);
    this.#doors.set(worker, making);
    making.catch(() => this.#doors.delete(worker));
    return making;
  }

  async #openDoor(worker: NodeName): Promise<OciMachine> {
    const client = this.#client;
    const found = (await client.machine.list({ on: worker, phase: "running", kind: "oci" })).find((each) => each.name === DOOR);
    if (found !== undefined) {
      try {
        await this.#listens(found as OciMachine);
        return found as OciMachine;
      } catch {
        // It runs and passes nothing on. Another takes its place.
        await client.machine.stop(found, { force: true }).catch(() => {});
        await client.machine.remove(found).catch(() => {});
      }
    }
    const { address } = await client.hostService.get(this.#service);
    const network = (await client.network.list()).find((each) => each.name === DOOR) ?? (await client.network.create({ name: DOOR }));
    const door = await client.machine.create({
      name: DOOR,
      on: worker,
      from: await client.image.oci(DOOR_IMAGE),
      args: ["nc", "-lk", "-p", String(DOOR_PORT), "-e", "nc", address, "80"],
      devices: [client.machine.device.net({ name: "eth0", network, egress: false })],
    });
    await client.machine.until(door, "running");
    await this.#listens(door);
    return door;
  }

  /** Waits until a door passes a request on: a machine runs a moment before the program in it listens. */
  async #listens(door: OciMachine): Promise<void> {
    const until = Date.now() + 30_000;
    for (;;) {
      try {
        const tunnel = streamOf(await this.#client.machine.tunnel(door, DOOR_PORT));
        await new Promise<void>((resolve, reject) => {
          const request = ask({ path: "/machines/none", headers: { host: "sashcord", connection: "close" }, createConnection: () => tunnel as never });
          request.on("response", (response) => (response.resume(), resolve())).on("error", reject).end();
        });
        return;
      } catch (error) {
        if (Date.now() > until) throw new SashcordError(`the door to Sashcord's host service does not open: ${error instanceof Error ? error.message : String(error)}`);
        await sleep(100);
      }
    }
  }

  async #ask(
    machine: EfiMachine | MachineId,
    method: string,
    path: string,
    options: { headers?: Record<string, string>; body?: string | Uint8Array | AsyncIterable<Uint8Array>; signal?: AbortSignal } = {},
  ): Promise<IncomingMessage> {
    const { id, on } = await this.#machine(machine);
    // Whoever is gone says nothing. So while this is under way it is looked whether the machine is still there. One that sleeps is, and
    // goes on when it wakes.
    const cut = new AbortController();
    // A question of a moment (no path) has a time of its own, and is what the look asks.
    const heard = { at: Date.now() };
    const look = path === "" ? undefined : setInterval(() => void this.#gone(id, heard).then((why) => why !== undefined && cut.abort(new SashcordError(why))), LOOK * 1000);
    const over = (): void => clearInterval(look);
    try {
      const response = await this.#through(on, method, `/machines/${id}${path === "" ? "" : `/${path}`}`, { ...options, signal: options.signal ? AbortSignal.any([options.signal, cut.signal]) : cut.signal });
      response.once("close", over).once("end", over).once("error", over);
      return response;
    } catch (error) {
      over();
      throw error;
    }
  }

  /** Asks the host service on `worker`. */
  async #through(
    worker: NodeName,
    method: string,
    path: string,
    options: { headers?: Record<string, string>; body?: string | Uint8Array | AsyncIterable<Uint8Array>; signal?: AbortSignal } = {},
  ): Promise<IncomingMessage> {
    let door = await this.#door(worker);
    // A door that was there may be gone since. Then there is another to be had.
    const tunnel = streamOf(await this.#client.machine.tunnel(door, DOOR_PORT).catch(async () => {
      // Another call may have found a new one meanwhile.
      if ((await this.#doors.get(worker)?.catch(() => undefined)) === door) this.#doors.delete(worker);
      door = await this.#door(worker);
      return this.#client.machine.tunnel(door, DOOR_PORT);
    }));
    const response = await new Promise<IncomingMessage>((resolve, reject) => {
      const request = ask({
        method,
        path,
        headers: { host: "sashcord", connection: "close", ...options.headers },
        createConnection: () => tunnel as never,
      });
      const { signal } = options;
      let answer: IncomingMessage | undefined;
      const stop = (): void => {
        reject(signal!.reason);
        answer?.destroy(signal!.reason);
        request.destroy(signal!.reason);
        tunnel.destroy();
      };
      if (signal?.aborted) stop();
      signal?.addEventListener("abort", stop, { once: true });
      request.on("response", (response) => {
        answer = response;
        response.once("close", () => signal?.removeEventListener("abort", stop));
        resolve(response);
      }).on("error", reject);
      const { body } = options;
      if (body === undefined || typeof body === "string" || body instanceof Uint8Array) request.end(body);
      else {
        request.flushHeaders(); // the first of it may be long in coming
        Readable.from(body).on("error", (error) => request.destroy(error)).pipe(request);
      }
    });
    if (response.statusCode === 200) return response;
    let said = "";
    for await (const chunk of response) said += (chunk as Buffer).toString("utf8");
    let why = said;
    try { why = (JSON.parse(said) as { error: string }).error; } catch { /* not of Sashcord's */ }
    throw new SashcordError(why || `Sashcord's host service answered ${response.statusCode}`);
  }
}

export type { DiskId, EfiMachine, EfiPoint, PointId };
