import { parseArgs } from "node:util";
import { SashcordError } from "./errors.js";

/** Splits what is given before the command from the command. */
export function split(rest: readonly string[]): { options: string[]; command: string[] } {
  const at = rest.indexOf("--");
  return at < 0 ? { options: [], command: [...rest] } : { options: rest.slice(0, at), command: rest.slice(at + 1) };
}

/** What `exec` is given between the machine and the command. */
export function execOptions(options: string[]): { timeout?: number } {
  const { timeout } = parseArgs({ args: options, options: { timeout: { type: "string" } } }).values;
  if (timeout === undefined) return {};
  if (!(Number(timeout) > 0)) throw new SashcordError(`--timeout takes a number of seconds, not "${timeout}"`);
  return { timeout: Number(timeout) };
}

/** Windows' exit code as this computer's, which has only 0 to 255: one that is not 0 never becomes 0. */
export const exitCode = (code: number): number => (code === 0 ? 0 : (code & 0xff) || 1);
