// A real job: part of Python's own test suite, on Windows, in clean Windows machines. Windows and Python are prepared once. Then each
// part of the tests gets a Windows of its own, already running with Python in it.
//   npm run build && node dist/examples/python-tests.js IMAGE INSTALLER [--network ID] [--parts N]
// IMAGE is the disk `sashcord load` made, and INSTALLER is python-3.14.11-amd64.exe from https://www.python.org/downloads/release/python-31411/
import { createReadStream } from "node:fs";
import { parseArgs } from "node:util";
import { connect, type EfiMachine, type EfiPoint, type NetworkId } from "virtax";
import { Sashcord } from "../sdk/index.js";

// Files of Python's suite that touch what a Windows keeps: its registry, files, processes, sockets and devices. Chosen before any was run.
const TESTS = [
  "test_winreg", "test_winapi", "test_ntpath", "test_os", "test_subprocess", "test_shutil", "test_pathlib", "test_tempfile", "test_zipfile", "test_tarfile", "test_sqlite3", "test_ssl",
  "test_socket", "test_ctypes", "test_venv", "test_concurrent_futures", "test_asyncio", "test_logging", "test_mmap", "test_io", "test_threading", "test_email", "test_unittest", "test_json",
];
const PYTHON = "C:\\Python\\python.exe";

const { values, positionals } = parseArgs({ allowPositionals: true, options: { network: { type: "string" }, parts: { type: "string", default: "3" } } });
const [image = "", installer = ""] = positionals;
if (image === "" || installer === "") throw new Error("python-tests.js IMAGE INSTALLER [--network ID] [--parts N]");
const parts = Array.from({ length: Number(values.parts) }, (_, part) => TESTS.filter((_, at) => at % Number(values.parts) === part));

const client = await connect();
const sashcord = new Sashcord(client);
const disk = (await client.disk.list()).find((each) => each.id === image || each.name === image);
if (disk === undefined) throw new Error(`there is no disk "${image}"`);
const options = { memory: 3, ...(values.network ? { network: values.network as NetworkId } : {}) };

/** What a part's tests came to: how many ran, and which files failed. */
interface Result { readonly ran: number; readonly failed: readonly string[]; readonly seconds: number }
const clock = (): (() => number) => {
  const began = performance.now();
  return () => Math.round((performance.now() - began) / 100) / 10;
};

async function prepare(name: string): Promise<EfiMachine> {
  const machine = await sashcord.create(disk!, name, options);
  await sashcord.write(machine, "C:\\python.exe", createReadStream(installer));
  const { code, output, errors } = await sashcord.exec(machine, ["C:\\python.exe", "/quiet", "InstallAllUsers=1", "TargetDir=C:\\Python", "Include_test=1", "Include_doc=0", "Include_tcltk=0", "Include_launcher=0", "Shortcuts=0"]);
  if (code !== 0) throw new Error(`Python's installer ended with ${code}: ${output}${errors}`);
  return machine;
}

async function tests(machine: EfiMachine, files: readonly string[]): Promise<Result> {
  const took = clock();
  const { output, errors } = await sashcord.exec(machine, [PYTHON, "-m", "test", "--timeout", "900", ...files], { timeout: 3600 });
  const said = `${output}\n${errors}`.replaceAll("\r", "");
  const total = /Total tests: run=([\d,]+)/.exec(said)?.[1];
  if (total === undefined) throw new Error(`the tests did not reach their end:\n${said.slice(-1500)}`);
  const failed = /tests? failed:\n((?: {4}.*\n)+)/.exec(said)?.[1]?.trim().split(/\s+/) ?? [];
  return { ran: Number(total.replaceAll(",", "")), failed: failed.sort(), seconds: took() };
}

async function inOneOf(template: EfiPoint, name: string, files: readonly string[]): Promise<Result> {
  const machine = await sashcord.start(template, name);
  try {
    return await tests(machine, files);
  } finally {
    await sashcord.remove(machine);
  }
}

function tell(how: string, seconds: number, results: readonly Result[]): void {
  const ran = results.reduce((sum, result) => sum + result.ran, 0);
  console.log(`${how}: ${seconds} s, ${ran} tests, failed files: ${results.flatMap((result) => result.failed).join(" ") || "none"} (parts: ${results.map((result) => `${result.seconds} s`).join(", ")})`);
}

// As it is done without templates: a new Windows for each part, with Python installed in it every time.
let took = clock();
const fresh: Result[] = [];
for (const [at, files] of parts.entries()) {
  const machine = await prepare(`fresh-${at + 1}`);
  fresh.push(await tests(machine, files));
  await sashcord.remove(machine);
}
tell("each in a new Windows, Python installed every time", took(), fresh);

took = clock();
const first = await prepare("python");
const template = await sashcord.template(first, "python-ready");
await sashcord.remove(first);
console.log(`prepared once: ${took()} s`);

took = clock();
const after: Result[] = [];
for (const [at, files] of parts.entries()) after.push(await inOneOf(template, `after-${at + 1}`, files));
tell("from the template, one after another", took(), after);

took = clock();
const together = await Promise.all(parts.map((files, at) => inOneOf(template, `together-${at + 1}`, files)));
tell(`from the template, ${parts.length} at once`, took(), together);

const same = (one: readonly Result[], other: readonly Result[]): boolean => JSON.stringify(one.map(({ ran, failed }) => [ran, failed])) === JSON.stringify(other.map(({ ran, failed }) => [ran, failed]));
console.log(same(fresh, after) && same(fresh, together) ? "the same results each way" : "NOT the same results each way");
await client.close();
