#!/usr/bin/env node
import { createReadStream, createWriteStream } from "node:fs";
import { createServer } from "node:net";
import { basename } from "node:path";
import { pipeline } from "node:stream/promises";
import { parseArgs } from "node:util";
import { connect, type Client, type EfiMachine, type EfiPoint, type NetworkId } from "virtax";
import { execOptions, exitCode, split } from "./given.js";
import { Sashcord, SashcordError } from "./index.js";

const HELP = `sashcord: Windows machines on virtax

  sashcord load FILE NAME                        put a Windows image of this computer's on a disk of virtax's
  sashcord create IMAGE NAME [--memory GIB] [--cpus N] [--network ID]
                                                 start Windows from a copy of that disk
  sashcord list                                  the Windows machines, and what each says of itself
  sashcord exec MACHINE [--timeout S] -- COMMAND run a command in Windows (standard input goes with it when piped)
  sashcord put FILE MACHINE PATH                 copy a file into Windows
  sashcord get MACHINE PATH FILE                 copy a file out of it
  sashcord tunnel MACHINE [HERE:]PORT...         reach what listens in Windows at a port of this computer's own, until ended:
                                                 a website, a database, or its screen at 3389
  sashcord copy MACHINE NAME                     copy a running machine, memory and all
  sashcord template MACHINE NAME                 keep a running machine as it is, to start others from
  sashcord start TEMPLATE NAME...                start machines from a template
  sashcord forget TEMPLATE...                    remove a template; machines started from it go on
  sashcord run TEMPLATE [--put FILE PATH]... -- COMMAND
                                                 run a command in a Windows started for it, and removed after it
  sashcord metrics                               how many Windows answer, went silent and were put back, for Prometheus
  sashcord remove MACHINE...                     end machines and remove them with their disks
  sashcord sleep MACHINE                         put it to sleep
  sashcord wake MACHINE                          wake it where it was

VIRTAX_API and VIRTAX_API_KEY say which cluster, as for vx.`;

const [verb, ...given] = process.argv.slice(2);
const need = (count: number): string[] => {
  if (given.length < count) throw new SashcordError(`${verb} needs more: see sashcord help`);
  return given;
};

const checked = { onSilent: (machine: EfiMachine): void => console.error(`${machine.id} said nothing, or had started again: another is put back from the same save`) };
const written = { onOutput: (bytes: Uint8Array, stream: "output" | "errors"): void => void (stream === "output" ? process.stdout : process.stderr).write(bytes) };

async function template(client: Client, name: string): Promise<EfiPoint> {
  const found = (await client.point.list()).filter((point) => point.kind === "efi" && (point.id === name || point.name === name));
  if (found.length !== 1) throw new SashcordError(`${found.length} templates are called "${name}"`);
  return found[0] as EfiPoint;
}

async function main(): Promise<number> {
  if (verb === undefined || verb === "help" || verb === "--help") {
    console.log(HELP);
    return 0;
  }
  const client = await connect();
  const sashcord = new Sashcord(client);
  const began = performance.now();
  const took = (): string => `${Math.round(performance.now() - began)} ms`;
  try {
    switch (verb) {
      case "list": {
        for (const machine of await client.machine.list({ kind: "efi" })) {
          const status = machine.phase === "running" ? await sashcord.status(machine.id) : { here: false };
          const address = machine.devices.flatMap((device) => (device.kind === "net" ? [device.ip] : [])).join(" ");
          console.log([machine.id, machine.name ?? "", machine.phase, address, status.here ? status.computer : "-"].join("  "));
        }
        return 0;
      }
      case "metrics": {
        const workers = new Set((await client.machine.list({ phase: "running" })).map((machine) => machine.on));
        for (const worker of workers) process.stdout.write(`# worker ${worker}\n${await sashcord.metrics(worker)}`);
        return 0;
      }
      case "exec": {
        const [name = "", ...rest] = need(2);
        const { options, command } = split(rest);
        const { code } = await sashcord.exec(await sashcord.find(name), command, {
          ...execOptions(options),
          ...(process.stdin.isTTY ? {} : { input: process.stdin }),
          ...written,
        });
        return exitCode(code);
      }
      case "put": {
        const [file = "", name = "", path = ""] = need(3);
        await sashcord.write(await sashcord.find(name), /[\\/]$/.test(path) ? path + basename(file) : path, createReadStream(file));
        return 0;
      }
      case "get": {
        const [name = "", path = "", file = ""] = need(3);
        await pipeline(await sashcord.read(await sashcord.find(name), path), createWriteStream(file));
        return 0;
      }
      case "tunnel": {
        const [name = "", ...ports] = need(2);
        await sashcord.find(name);
        await Promise.all(ports.map(async (each) => {
          const [, here, there = ""] = /^(?:(\d+):)?(\d+)$/.exec(each) ?? [];
          if (Number(there) < 1 || Number(there) > 65_535 || Number(here ?? there) > 65_535) throw new SashcordError(`"${each}" is no port: give PORT, or HERE:PORT`);
          const server = createServer({ allowHalfOpen: true }, (socket) => {
            socket.setNoDelay(true).on("error", () => {});
            // Found anew each time: a Windows that was put back is another machine by the same name.
            sashcord.find(name).then((machine) => sashcord.connect(machine, Number(there))).then(
              (link) => {
                link.on("error", () => socket.destroy());
                if (socket.destroyed) return void link.destroy();
                socket.on("close", () => link.destroy());
                socket.pipe(link).pipe(socket);
              },
              (error: Error) => { console.error(`sashcord: ${error.message}`); socket.destroy(); },
            );
          });
          await new Promise<void>((resolve, reject) => server.once("error", reject).listen(Number(here ?? there), "127.0.0.1", resolve));
          const { port } = server.address() as { port: number };
          console.log(`127.0.0.1:${port} is port ${there} in ${name}`);
        }));
        await new Promise<void>((resolve) => process.once("SIGINT", resolve).once("SIGTERM", resolve));
        // What is under way ends with it.
        process.exit(0);
      }
      case "copy": {
        const [name = "", to = ""] = need(2);
        const made = await sashcord.copy(await sashcord.find(name), to);
        console.log(`${made.id}  ${to} answers under its own name after ${took()}`);
        return 0;
      }
      case "template": {
        const [name = "", to = ""] = need(2);
        console.log(`${(await sashcord.template(await sashcord.find(name), to)).id}  ${to} is kept after ${took()}`);
        return 0;
      }
      case "start": {
        const [from = "", ...names] = need(2);
        const point = await template(client, from);
        await Promise.all(names.map(async (name) => console.log(`${(await sashcord.start(point, name, checked)).id}  ${name} answers under its own name after ${took()}`)));
        return 0;
      }
      case "load": {
        const [file = "", name = ""] = need(2);
        const disk = await sashcord.load(file, name, (what) => console.error(`${what} (${took()})`));
        console.log(`${disk.id}  ${name}`);
        return 0;
      }
      case "create": {
        const [image = "", name = "", ...options] = need(2);
        const { values } = parseArgs({ args: options, options: { memory: { type: "string" }, cpus: { type: "string" }, network: { type: "string" } } });
        const found = (await client.disk.list()).filter((disk) => disk.id === image || disk.name === image);
        if (found.length !== 1) throw new SashcordError(`${found.length} disks are called "${image}"`);
        const made = await sashcord.create(found[0]!, name, {
          ...(values.memory ? { memory: Number(values.memory) } : {}),
          ...(values.cpus ? { cpus: Number(values.cpus) } : {}),
          ...(values.network ? { network: values.network as NetworkId } : {}),
        });
        console.log(`${made.id}  ${name} answers after ${took()}`);
        return 0;
      }
      case "run": {
        const [from = "", ...rest] = need(2);
        const { options, command } = split(rest);
        const files: Record<string, AsyncIterable<Uint8Array>> = {};
        for (let at = 0; at < options.length; at += 3) {
          if (options[at] !== "--put" || options[at + 2] === undefined) throw new SashcordError("run takes --put FILE PATH, and the command after --");
          files[options[at + 2]!] = createReadStream(options[at + 1]!);
        }
        // Ended from outside, as by Ctrl-C or a cancelled job: the command is cut short, and its Windows is still removed.
        const ended = new AbortController();
        for (const signal of ["SIGINT", "SIGTERM"] as const) process.on(signal, () => ended.abort(new SashcordError(`ended by ${signal}, and its Windows is removed`)));
        const { code } = await sashcord.run(await template(client, from), command, { files, signal: ended.signal, ...written });
        console.error(`(a Windows of its own ran this and is gone, ${took()} in all)`);
        return exitCode(code);
      }
      case "forget":
        for (const name of need(1)) await sashcord.forget(await template(client, name));
        return 0;
      case "remove":
        for (const name of need(1)) await sashcord.remove(await sashcord.find(name));
        return 0;
      case "sleep":
        await sashcord.sleep(await sashcord.find(need(1)[0]!));
        console.log(`asleep after ${took()}`);
        return 0;
      case "wake": {
        const status = await sashcord.wake(await sashcord.find(need(1)[0]!), checked);
        console.log(`awake after ${took()}, ${status.tries > 1 ? `in ${status.machine.id}, at try ${status.tries}, ` : ""}its clock right to ${Math.abs(status.drift ?? 0)} ms (it was ${Math.abs(status.corrected ?? 0)} ms wrong)`);
        return 0;
      }
      default:
        throw new SashcordError(`sashcord does not know "${verb}": see sashcord help`);
    }
  } finally {
    await client.close();
  }
}

main().then(
  (code) => { process.exitCode = code; process.stdin.destroy(); },
  (error: unknown) => { console.error(`sashcord: ${error instanceof Error ? error.message : String(error)}`); process.exitCode = 1; process.stdin.destroy(); },
);
