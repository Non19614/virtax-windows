import { expect, test } from "bun:test";
import { execOptions, exitCode, split } from "../sdk/given.js";

test("a failed command never looks like one that went well", () => {
  expect([0, 1, 7, 255, 256, 512, -1, -1073741819].map(exitCode)).toEqual([0, 1, 7, 255, 1, 1, 255, 5]);
});

test("what comes before the command is understood or refused", () => {
  expect(execOptions(["--timeout", "2.5"])).toEqual({ timeout: 2.5 });
  expect(execOptions([])).toEqual({});
  for (const wrong of [["--timeout", "abc"], ["--timeout", "0"], ["--timeout"], ["--tiemout", "3"], ["3"]]) expect(() => execOptions(wrong)).toThrow();
  expect(split(["--timeout", "3", "--", "cmd", "--", "x"])).toEqual({ options: ["--timeout", "3"], command: ["cmd", "--", "x"] });
  expect(split(["cmd", "/c"])).toEqual({ options: [], command: ["cmd", "/c"] });
});
