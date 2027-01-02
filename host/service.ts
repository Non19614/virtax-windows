import { createServer, type IncomingMessage, type Server, type ServerResponse } from "node:http";
import { computerName } from "./names.js";

/** What Sashcord needs to know of a machine. virtax's worker says it by the address a call comes from, so no machine can pass for another. */
export interface Caller {
  readonly id: string;
  readonly name: string;
  readonly kind: "oci" | "efi";
}

/** The name of the machines the SDK comes in by. Only who holds an API key can make or name a machine, so what runs inside another machine cannot take it. */
export const DOOR = "sashcord-door";

/** How long a Windows machine may be silent before it is taken for away. It speaks every second. */
const SILENT = 4_000;
/** How long an agent waits for its next call before it asks again. */
const POLL = 20_000;

type Task = { kind: "exec"; command: string[]; cwd?: string; env?: Record<string, string>; timeout?: number } | { kind: "read"; path: string } | { kind: "write"; path: string } | { kind: "connect"; port: number };

interface Call {
  readonly id: string;
  readonly machine: string;
  readonly task: Task;
  /** What the caller sends: a command's input or a file. */
  readonly from: IncomingMessage;
  readonly to: ServerResponse;
  taken: boolean;
  over: boolean;
}

interface Agent {
  seen: number;
  /** The name Windows says it has now. */
  computer: string;
  /** By how many milliseconds Windows' clock was ahead of the worker's when it last spoke. */
  drift: number;
  /** By how many it was wrong when Sashcord last put it right. */
  corrected?: number;
  booted: string;
  /** Which run of the program in Windows this is: another each time it starts. */
  run: string;
  /** "Client" for Windows 10 and 11, and "Server" or "Server Core". */
  edition: string;
  readonly calls: Call[];
  /** Calls whose caller left, until the agent has been told. */
  readonly gone: Set<string>;
  wake?: () => void;
}

const json = (response: ServerResponse, status: number, body: unknown): void => {
  response.writeHead(status, { "content-type": "application/json" }).end(JSON.stringify(body));
};

/** Until `response` takes more, or nobody reads it. */
const room = (response: ServerResponse): Promise<void> =>
  new Promise((resolve) => {
    const done = (): void => {
      response.off("drain", done).off("close", done);
      resolve();
    };
    response.on("drain", done).on("close", done);
  });

async function text(request: IncomingMessage): Promise<string> {
  const parts: Buffer[] = [];
  for await (const part of request) parts.push(part as Buffer);
  return Buffer.concat(parts).toString("utf8");
}

export function service(whoIs: (address: string) => Promise<Caller | undefined>, now: () => number = Date.now): Server {
  const agents = new Map<string, Agent>();
  const calls = new Map<string, Call>();
  let made = 0;
  let corrections = 0;
  /** How often each thing happened since this started, by its name and labels as Prometheus writes them. */
  const counted = new Map<string, number>();
  const count = (what: string): void => void counted.set(what, (counted.get(what) ?? 0) + 1);

  /** What a monitor reads, in the text format Prometheus and OpenTelemetry's collector take. */
  function metrics(): string {
    const heard = [...agents.entries()].filter(([, agent]) => here(agent));
    const label = (text: string): string => JSON.stringify(text);
    const several = (name: string): string[] => [...counted].filter(([what]) => what.startsWith(`${name}{`)).map(([what, times]) => `${what} ${times}`).sort();
    return [
      "# HELP sashcord_windows Windows machines on this worker that answer now.",
      "# TYPE sashcord_windows gauge",
      `sashcord_windows ${heard.length}`,
      "# HELP sashcord_clock_off_seconds How far each Windows' clock was from its worker's when it last spoke.",
      "# TYPE sashcord_clock_off_seconds gauge",
      ...heard.map(([id, agent]) => `sashcord_clock_off_seconds{machine=${label(id)},computer=${label(agent.computer)}} ${agent.drift / 1000}`),
      "# HELP sashcord_clock_corrections_total Times a Windows' clock was put right, as after a sleep or a copy.",
      "# TYPE sashcord_clock_corrections_total counter",
      `sashcord_clock_corrections_total ${corrections}`,
      "# HELP sashcord_put_back_total Windows put back from a saved state, by whether it answered.",
      "# TYPE sashcord_put_back_total counter",
      ...several("sashcord_put_back_total"),
      "# HELP sashcord_recovered_total Windows that said nothing and answered once put back again.",
      "# TYPE sashcord_recovered_total counter",
      ...several("sashcord_recovered_total"),
      "# HELP sashcord_calls_total Commands run, files moved and connections made.",
      "# TYPE sashcord_calls_total counter",
      ...several("sashcord_calls_total"),
      "# HELP sashcord_calls_now Commands, files and connections under way.",
      "# TYPE sashcord_calls_now gauge",
      `sashcord_calls_now ${calls.size}`,
      "",
    ].join("\n");
  }

  const agentOf = (machine: string): Agent => {
    let agent = agents.get(machine);
    if (agent === undefined) {
      // Machines come and go. One that has said nothing for a week is forgotten, and known again at its first word.
      for (const [id, each] of agents) if (each.calls.length === 0 && now() - each.seen > 604_800_000) agents.delete(id);
      agents.set(machine, (agent = { seen: 0, computer: "", drift: 0, booted: "", run: "", edition: "", calls: [], gone: new Set() }));
    }
    return agent;
  };
  const here = (agent: Agent | undefined): agent is Agent => agent !== undefined && now() - agent.seen < SILENT;

  const end = (call: Call): void => {
    call.over = true;
    calls.delete(call.id);
  };

  /** The program that was busy with this call is gone: whoever waits for it is told. */
  const cutShort = (call: Call, error: string): void => {
    end(call);
    if (call.task.kind === "exec") call.to.end(`${JSON.stringify({ error })}\n`);
    else if (call.to.headersSent) call.to.destroy();
    else json(call.to, 422, { error });
  };

  /** What Windows asks. */
  async function agentAsks(caller: Caller, url: URL, request: IncomingMessage, response: ServerResponse): Promise<void> {
    const agent = agentOf(caller.id);
    if (url.pathname === "/me") {
      agent.seen = now();
      agent.computer = url.searchParams.get("computer") ?? "";
      const booted = url.searchParams.get("booted") ?? "";
      const run = url.searchParams.get("run") ?? "";
      const again = agent.booted !== "" && booted !== agent.booted ? "Windows" : run !== agent.run && agent.run !== "" ? "Sashcord in Windows" : undefined;
      if (again !== undefined) for (const call of calls.values()) if (call.machine === caller.id && call.taken) cutShort(call, `${again} started again before this ended`);
      agent.booted = booted;
      agent.run = run;
      agent.edition = url.searchParams.get("edition") ?? "";
      agent.drift = Number(url.searchParams.get("clock") ?? now()) - now();
      const corrected = url.searchParams.get("corrected");
      if (corrected !== null) {
        agent.corrected = Number(corrected);
        corrections++;
      }
      const gone = [...agent.gone];
      agent.gone.clear();
      return json(response, 200, { machine: caller.id, name: caller.name, computer: computerName(caller.name, caller.id), now: now(), gone });
    }
    if (url.pathname === "/next") {
      let call = agent.calls.shift();
      if (call === undefined) {
        agent.wake?.(); // an earlier wait of this machine's, which it has given up
        let left = false;
        response.on("close", () => { left = true; agent.wake?.(); });
        await new Promise<void>((resolve) => {
          const timer = setTimeout(resolve, POLL);
          const wake = (): void => { clearTimeout(timer); if (agent.wake === wake) delete agent.wake; resolve(); };
          agent.wake = wake;
        });
        if (left) return;
        call = agent.calls.shift();
      }
      if (call === undefined) return void response.writeHead(204).end();
      call.taken = true;
      return json(response, 200, { id: call.id, ...call.task });
    }
    const [, , id, part] = url.pathname.split("/");
    const call = id === undefined ? undefined : calls.get(id);
    if (call === undefined || call.machine !== caller.id || call.over) return json(response, 410, { error: "nobody waits for this" });
    if (part === "in") {
      response.writeHead(200, { "content-type": "application/octet-stream" });
      call.from.on("error", () => response.destroy());
      call.from.pipe(response);
      return;
    }
    if (part === "out") {
      const stream = url.searchParams.get("to") === "err" ? "err" : "out";
      // That Windows begins to answer says that something there took the connection: whoever asked may hear nothing for long.
      if (call.task.kind === "connect" && !call.to.headersSent) {
        call.to.writeHead(200, { "content-type": "application/octet-stream" });
        call.to.flushHeaders();
      }
      for await (const bytes of request) {
        if (call.over) return json(response, 410, { error: "nobody waits for this" });
        const more = call.task.kind === "exec" ? call.to.write(`${JSON.stringify({ [stream]: (bytes as Buffer).toString("base64") })}\n`) : call.to.write(bytes);
        if (!more) await room(call.to);
      }
      return json(response, 200, {});
    }
    if (part === "end") {
      const { code, error } = JSON.parse(await text(request)) as { code?: number; error?: string };
      end(call);
      if (call.task.kind === "exec") call.to.end(`${JSON.stringify(error === undefined ? { code } : { error })}\n`);
      else if (error === undefined) call.to.end();
      else if (call.to.headersSent) call.to.destroy();
      else json(call.to, 422, { error });
      return json(response, 200, {});
    }
    json(response, 404, { error: "no such thing" });
  }

  /** What the SDK asks, through a door. */
  async function doorAsks(url: URL, request: IncomingMessage, response: ServerResponse): Promise<void> {
    if (url.pathname === "/put-back" && request.method === "POST") {
      const { what, answered, tries } = JSON.parse(await text(request)) as { what?: string; answered?: boolean; tries?: number };
      if (what !== "wake" && what !== "copy") return json(response, 400, { error: "a wake or a copy" });
      count(`sashcord_put_back_total{what="${what}",result="${answered === true ? "answered" : "silent"}"}`);
      if (answered === true && (tries ?? 1) > 1) count(`sashcord_recovered_total{what="${what}"}`);
      return json(response, 200, {});
    }
    const [, machines, machine, what] = url.pathname.split("/");
    if (machines !== "machines" || machine === undefined) return json(response, 404, { error: "no such thing" });
    const agent = agents.get(machine);
    if (what === undefined) {
      return json(response, 200, here(agent) ? { here: true, ago: now() - agent.seen, computer: agent.computer, booted: agent.booted, up: now() - Date.parse(agent.booted), drift: agent.drift, ...(agent.edition === "" ? {} : { edition: agent.edition }), ...(agent.corrected === undefined ? {} : { corrected: agent.corrected }) } : { here: false });
    }
    if (!here(agent)) return json(response, 409, { error: "Windows in this machine is not answering: it is starting, asleep, or has no Sashcord" });
    let task: Task;
    if (what === "exec") task = { kind: "exec", ...(JSON.parse(Buffer.from(String(request.headers["x-sashcord"] ?? ""), "base64").toString("utf8")) as Omit<Task & { kind: "exec" }, "kind">) };
    else if (what === "file") task = { kind: request.method === "PUT" ? "write" : "read", path: url.searchParams.get("path") ?? "" };
    else if (what === "connect") {
      const port = Number(url.searchParams.get("port"));
      if (!Number.isInteger(port) || port < 1 || port > 65_535) return json(response, 400, { error: `"${url.searchParams.get("port")}" is no port` });
      task = { kind: "connect", port };
    } else return json(response, 404, { error: "no such thing" });

    const call: Call = { id: `${process.pid}-${++made}`, machine, task, from: request, to: response, taken: false, over: false };
    calls.set(call.id, call);
    count(`sashcord_calls_total{kind="${task.kind}"}`);
    response.on("close", () => {
      if (call.over) return;
      end(call);
      if (call.taken) agent.gone.add(call.id);
      else agent.calls.splice(agent.calls.indexOf(call), 1);
    });
    if (task.kind === "exec") {
      response.writeHead(200, { "content-type": "application/x-ndjson" });
      response.flushHeaders();
    }
    agent.calls.push(call);
    agent.wake?.();
  }

  const server = createServer({ maxHeaderSize: 1 << 20 }, (request, response) => { // a command comes in a header, and may be a whole script
    void (async () => {
      try {
        const address = (request.socket.remoteAddress ?? "").replace(/^::ffff:/, "");
        const caller = await whoIs(address);
        const url = new URL(request.url ?? "/", "http://sashcord");
        // A door may read it, and the worker itself, whose own address is no machine's. Another machine may not: it names machines.
        if (url.pathname === "/metrics" && (caller === undefined || (caller.kind === "oci" && caller.name === DOOR))) response.writeHead(200, { "content-type": "text/plain; version=0.0.4" }).end(metrics());
        else if (caller === undefined) json(response, 403, { error: "no machine of this worker has this address" });
        else if (caller.kind === "efi") await agentAsks(caller, url, request, response);
        else if (caller.name === DOOR) await doorAsks(url, request, response);
        else json(response, 403, { error: "this machine is no door of Sashcord's" });
      } catch (error) {
        if (!response.headersSent) json(response, 500, { error: error instanceof Error ? error.message : String(error) });
        else response.destroy();
      }
    })();
  });
  server.requestTimeout = 0; // a command may take its input for as long as it runs
  server.keepAliveTimeout = 30_000;
  return server;
}
