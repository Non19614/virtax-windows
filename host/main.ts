import { hostServiceRuntime } from "virtax";
import { service } from "./service.js";

// virtax's worker starts this with --listen, --config and --worker, and answers who has which address.
const runtime = await hostServiceRuntime();
service(async (address) => {
  const machine = await runtime.whoIs(address);
  return machine === undefined ? undefined : { id: machine.id, name: machine.name ?? "", kind: machine.kind };
}).listen(80, runtime.listen, () => console.log(`Sashcord listens on ${runtime.listen}`));
