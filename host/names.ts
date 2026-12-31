/** The name Windows gets from its machine's name on virtax. Windows takes 15 letters, digits and hyphens, and not digits alone. */
export function computerName(name: string, id: string): string {
  const cut = name.toUpperCase().replace(/[^A-Z0-9]+/g, "-").replace(/^-+/, "").slice(0, 15).replace(/-+$/, "");
  return cut === "" || /^\d+$/.test(cut) ? `VX-${id.replace(/^.*_/, "").toUpperCase().slice(-12)}` : cut;
}
