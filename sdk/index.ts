import { request as ask, type IncomingMessage } from "node:http";
import { Duplex as NodeDuplex, Readable } from "node:stream";
import type { Client, Device, Disk, Duplex, EfiMachine, EfiPoint, Machine, MachineId, NodeName, OciMachine, PointId } from "virtax";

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
  /** Milliseconds since it last spoke. It speaks every second. */
  readonly ago?: number;
  /** By how many milliseconds its clock was ahead of its worker's then. */
  readonly drift?: number;
  /** By how many its clock was wrong when Sashcord last put it right. */
  readonly corrected?: number;
}

export class SashcordError extends Error {
  override readonly name = "SashcordError";
}

const DOOR = "sashcord-door";
const DOOR_PORT = 7411;
const DOOR_IMAGE = "docker.io/library/busybox:1.37";

const sleep = (ms: number): Promise<void> => new Promise((resolve) => setTimeout(resolve, ms));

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
  readonly #service: string;
  readonly #doors = new Map<NodeName, Promise<OciMachine>>();

  constructor(client: Client, options: { service?: string } = {}) {
    this.#client = client;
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
    const response = await this.#ask(machine, "POST", "exec", {
      headers: { "x-sashcord": Buffer.from(JSON.stringify({ command, ...rest })).toString("base64") },
      body: input ?? "",
      ...(signal ? { signal } : {}),
    });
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

  async status(machine: EfiMachine | MachineId): Promise<Status> {
    const response = await this.#ask(machine, "GET", "");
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
      const status = await this.status(id);
      if (status.here && status.computer === wanted) return status;
      if (Date.now() > until) throw new SashcordError(status.here ? `Windows still calls itself ${status.computer}, not ${wanted}` : "Windows did not answer in time");
      await sleep(100);
    }
  }

  /** Keeps a running Windows machine as it is now, memory and all, to start others from. It goes on running. */
  async template(machine: EfiMachine, name = `${machine.name ?? machine.id}-template`): Promise<EfiPoint> {
    return this.#client.machine.capture(machine, { name }, { wait: true });
  }

  /** Starts a Windows machine from a template: already running, with a name, an address and a clock of its own. */
  async start(template: EfiPoint, name: string): Promise<EfiMachine> {
    const { device } = this.#client.machine;
    const devices: Device[] = [];
    let boot: Disk | undefined;
    for (const each of template.shape.devices) {
      if (each.kind === "net") devices.push(device.net({ name: each.name, network: each.network, ...(each.egress ? { egress: each.egress } : {}) }));
      else {
        const disk = await this.#client.disk.copy(template.disks[each.name]!, { name: `${name}-${each.name}` });
        if (each.name === "boot") boot = disk;
        else devices.push(device.block({ name: each.name, disk }));
      }
    }
    const made = await this.#client.machine.create({ name, from: await this.#client.image.point(template, boot ? { disk: boot } : {}), devices });
    await this.#client.machine.until(made, "running");
    await this.ready(made.id);
    return this.#machine(made);
  }

  /** Copies a running Windows machine. */
  async copy(machine: EfiMachine, name: string): Promise<EfiMachine> {
    const template = await this.template(machine, `${name}-from-${machine.name ?? machine.id}`);
    return this.start(template, name);
  }

  /** Puts Windows' memory away, so that it uses no worker. */
  async sleep(machine: EfiMachine): Promise<void> {
    await this.#client.machine.hibernate(machine, { wait: true });
  }

  /** Wakes it where it was, with the right time. */
  async wake(machine: EfiMachine): Promise<Status> {
    await this.#client.machine.wake(machine, { wait: true });
    const awake = performance.now();
    for (;;) {
      const status = await this.ready(machine);
      // What it said before it slept may still be fresh: only what it has said since counts.
      if ((status.ago ?? Infinity) < performance.now() - awake && Math.abs(status.drift ?? Infinity) < 500) return status;
      await sleep(50);
    }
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
    if (found !== undefined) return found as OciMachine;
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
    return door;
  }

  async #ask(
    machine: EfiMachine | MachineId,
    method: string,
    path: string,
    options: { headers?: Record<string, string>; body?: string | Uint8Array | AsyncIterable<Uint8Array>; signal?: AbortSignal } = {},
  ): Promise<IncomingMessage> {
    const { id, on } = await this.#machine(machine);
    const door = await this.#door(on);
    const tunnel = streamOf(await this.#tunnel(door));
    const response = await new Promise<IncomingMessage>((resolve, reject) => {
      const request = ask({
        method,
        path: `/machines/${id}${path === "" ? "" : `/${path}`}`,
        headers: { host: "sashcord", connection: "close", ...options.headers },
        createConnection: () => tunnel as never,
        ...(options.signal ? { signal: options.signal } : {}),
      });
      request.on("response", resolve).on("error", reject);
      const { body } = options;
      if (body === undefined || typeof body === "string" || body instanceof Uint8Array) request.end(body);
      else Readable.from(body).on("error", (error) => request.destroy(error)).pipe(request);
    });
    if (response.statusCode === 200) return response;
    let said = "";
    for await (const chunk of response) said += (chunk as Buffer).toString("utf8");
    let why = said;
    try { why = (JSON.parse(said) as { error: string }).error; } catch { /* not of Sashcord's */ }
    throw new SashcordError(why);
  }

  /** A door that has just started may not listen yet. */
  async #tunnel(door: OciMachine): Promise<Duplex> {
    for (let tries = 0; ; tries++) {
      try { return await this.#client.machine.tunnel(door, DOOR_PORT); } catch (error) {
        if (tries >= 50) throw error;
        await sleep(100);
      }
    }
  }
}

export type { EfiMachine, EfiPoint, PointId };
