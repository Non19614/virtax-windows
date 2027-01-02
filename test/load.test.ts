// The writing of an image onto a disk, with this computer's shell in place of the small machine that does it on virtax.
import { afterAll, expect, test } from "bun:test";
import { spawn } from "node:child_process";
import { randomBytes } from "node:crypto";
import { closeSync, mkdtempSync, openSync, readFileSync, rmSync, statSync, truncateSync, writeFileSync, writeSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { Client } from "virtax";
import { Sashcord } from "../sdk/index.js";

const folder = mkdtempSync(join(tmpdir(), "sashcord-load-"));
afterAll(() => rmSync(folder, { recursive: true }));
const MIB = 1 << 20;

function cluster(spoil = false): { client: Client; disk: string; removed: string[] } {
  const disk = join(folder, `disk-${Math.random()}`);
  const removed: string[] = [];
  const here = (command: readonly string[]) => command.map((word) => word.replaceAll("/dev/fake", disk).replaceAll("/tmp/pieces", `${disk}.pieces`));
  const run = (command: readonly string[], input?: string) =>
    new Promise<{ code: number; output: Uint8Array }>((resolve) => {
      const [program = "", ...rest] = here(command);
      const child = spawn(program, rest);
      const said: Buffer[] = [];
      child.stdout.on("data", (bytes: Buffer) => said.push(bytes));
      child.on("close", (code) => resolve({ code: code ?? 1, output: Buffer.concat(said) }));
      child.stdin.end(input ?? "");
    });
  const client = {
    disk: {
      // An empty file system leaves something at the disk's start: here, all of it.
      create: async ({ size }: { size: number }) => (writeFileSync(disk, randomBytes(size)), { id: "dsk_1" }),
      grow: async (_: unknown, { size }: { size: number }) => truncateSync(disk, size),
      remove: async (id: string) => void removed.push(id),
      get: async () => ({ id: "dsk_1" }),
    },
    image: { oci: async () => ({}) },
    machine: {
      device: { block: () => ({}) },
      create: async () => ({ id: "mch_1" }),
      until: async () => {},
      stop: async () => {},
      remove: async () => ({ left: ["dsk_2", "dsk_1"] }),
      exec: async (_: unknown, command: readonly string[], options?: { input?: string }) => {
        if (command.join(" ").includes("/proc/partitions")) return { code: 0, output: new TextEncoder().encode("fake\n") };
        if (command[0] === "umount") return { code: 1, output: new Uint8Array() };
        if (command[0] === "sha256sum" && spoil) writeFileSync(disk, "spoiled", { flag: "r+" });
        return run(command, options?.input);
      },
      spawn: async (_: unknown, command: readonly string[]) => {
        const [program = "", ...rest] = here(command);
        const child = spawn(program, rest);
        return {
          write: (bytes: Uint8Array) => new Promise<void>((done) => void child.stdin.write(bytes, () => done())),
          end: async () => void child.stdin.end(),
          exit: new Promise((resolve) => child.on("close", (code) => resolve({ code }))),
        };
      },
    },
  } as unknown as Client;
  return { client, disk, removed };
}

const image = join(folder, "image.raw");
writeFileSync(image, "");
truncateSync(image, 700 * MIB);
const file = openSync(image, "r+");
for (const [at, size] of [[0, 3], [255 * MIB, 2 * MIB], [300 * MIB + 5, 2_000_000], [400 * MIB, 70 * MIB], [699 * MIB + 77, 100]] as const) writeSync(file, randomBytes(size), 0, size, at);
closeSync(file);

test("an image is on the disk byte for byte, and what wrote it is gone", async () => {
  const { client, disk, removed } = cluster();
  const steps: string[] = [];
  await new Sashcord(client).load(image, "windows", (what) => steps.push(what));
  expect(statSync(disk).size).toBe(1024 * MIB);
  const [here, there] = [readFileSync(image), readFileSync(disk)];
  expect(there.subarray(0, here.length).equals(here)).toBe(true);
  expect(there.subarray(here.length).every((byte) => byte === 0)).toBe(true);
  expect(removed).toEqual(["dsk_2"]);
  expect(steps[0]).toMatch(/^9 parts/);
}, 60_000);

test("a disk that is not the image is an error", async () => {
  const { client } = cluster(true);
  await expect(new Sashcord(client).load(image, "windows")).rejects.toThrow("not the image");
}, 60_000);
