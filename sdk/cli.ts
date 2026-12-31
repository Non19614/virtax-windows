#!/usr/bin/env node
import { createReadStream, createWriteStream } from "node:fs";
import { basename } from "node:path";
import { pipeline } from "node:stream/promises";
import { connect, type EfiPoint } from "virtax";
import { Sashcord, SashcordError } from "./index.js";

const HELP = `sashcord: Windows machines on virtax

  sashcord list                                  the Windows machines, and what each says of itself
  sashcord exec MACHINE [--timeout S] -- COMMAND run a command in Windows (standard input goes with it when piped)
  sashcord put FILE MACHINE PATH                 copy a file into Windows
  sashcord get MACHINE PATH FILE                 copy a file out of it
  sashcord copy MACHINE NAME                     copy a running machine, memory and all
  sashcord template MACHINE NAME                 keep a running machine as it is, to start others from
  sashcord start TEMPLATE NAME...                start machines from a template
  sashcord sleep MACHINE                         put it to sleep
  sashcord wake MACHINE                          wake it where it was

VIRTAX_API and VIRTAX_API_KEY say which cluster, as for vx.`;

const [verb, ...given] = process.argv.slice(2);
const need = (count: number): string[] => {
  if (given.length < count) throw new SashcordError(`${verb} needs more: see sashcord help`);
  return given;
};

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
      case "exec": {
        const [name = "", ...rest] = need(2);
        const split = rest.indexOf("--");
        const command = split < 0 ? rest : rest.slice(split + 1);
        const options = split < 0 ? [] : rest.slice(0, split);
        const timeout = options[0] === "--timeout" ? Number(options[1]) : undefined;
        const { code } = await sashcord.exec(await sashcord.find(name), command, {
          ...(timeout ? { timeout } : {}),
          ...(process.stdin.isTTY ? {} : { input: process.stdin }),
          onOutput: (bytes, stream) => void (stream === "output" ? process.stdout : process.stderr).write(bytes),
        });
        return code & 0xff;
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
        const found = (await client.point.list()).filter((point) => point.kind === "efi" && (point.id === from || point.name === from));
        if (found.length !== 1) throw new SashcordError(`${found.length} templates are called "${from}"`);
        await Promise.all(names.map(async (name) => console.log(`${(await sashcord.start(found[0] as EfiPoint, name)).id}  ${name} answers under its own name after ${took()}`)));
        return 0;
      }
      case "sleep":
        await sashcord.sleep(await sashcord.find(need(1)[0]!));
        console.log(`asleep after ${took()}`);
        return 0;
      case "wake": {
        const status = await sashcord.wake(await sashcord.find(need(1)[0]!));
        console.log(`awake after ${took()}, its clock right to ${Math.abs(status.drift ?? 0)} ms (it was ${Math.abs(status.corrected ?? 0)} ms wrong)`);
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
