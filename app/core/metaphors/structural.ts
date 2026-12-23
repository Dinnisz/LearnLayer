import { citedAngleAgrees } from "../illustrations/molecule";
import { parseElectronConfig } from "../illustrations/animated/kinds";
import { classroom } from "./classroom";
import { binarySearchTrace, linkedListAfter } from "../illustrations/animated/algorithms";
import { assignments } from "./specs/computing/labeled-boxes-variables";
import { replay } from "./specs/computing/restaurant-queue";
import { formulaText } from "./evidence";
import { plain, within } from "./binding";
import type { AnalogyDeclaration, MetaphorSpec, MetaphorState } from "./types";
// Structural bindings name elements in the exercise. Treat them only as data.
export function structure(
  s: MetaphorSpec,
  state: MetaphorState,
  bindings: AnalogyDeclaration["bindings"],
  question: string,
  work: string,
) {
  const named = (param: string) => bindings.filter((b) => b.param === param).map((b) => b.symbol);
  // The model may name the elements one by one or all in one: «[2, 5, 8]», «enqueue(5), dequeue()».
  const apart = (list: string[], separator: RegExp) =>
    list.length === 1
      ? list[0]
          .replace(/^[[({]\s*(.*?)\s*[\])}]$/, "$1")
          .split(separator)
          .map((x) => x.trim())
          .filter(Boolean)
      : list;
  const items = apart(named("items"), /\s*(?:[,;]|→|->)\s*/),
    ops = apart(named("ops"), /\s*[,;]\s*(?![^(]*\))/).map((op) =>
      op.replace(/^(\w+)\(\s*([^()]*?)\s*\)$/, (_all, name: string, value: string) => (name + " " + value).trim()),
    );
  const normalized = plain(work);
  const resultText = normalized.replace(/\s/g, "");
  const matches = (s: string) => resultText.includes(plain(s).replace(/\s/g, ""));
  const numbers = new Set(
    Array.from(normalized.matchAll(/(?<![\p{L}\d.])[-+]?\d+(?:\.\d+)?(?![\p{L}\d])/gu), (m) => Number(m[0])),
  );
  if (items.length > 8 || ops.length > 12 || items.some((x) => x.length > 12) || ops.some((x) => x.length > 40))
    return false;
  const verified = classroom(s.id, state, items, question, work);
  if (verified !== null) {
    if (verified && state.items && s.params.items) state.values = { ...state.values, items: state.items.length };
    return verified;
  }
  if (s.id === "restaurant-queue") {
    const result = replay(items, ops, state.variant === "lifo");
    if (!result || !ops.length || !work || result.removed.some((id) => !matches(id))) return false;
    state.outcome = result.removed.join(" → ") + "  [" + result.list.join(", ") + "]";
    Object.assign(state, { items, ops, values: { ...state.values, items: items.length, ops: ops.length } });
    return true;
  }
  if (s.id === "labeled-boxes-variables") {
    const end = assignments(ops);
    if (!end.length || end.length > 2 || !end.every(matches)) return false;
    Object.assign(state, { ops, items: end, values: { ...state.values, ops: ops.length } });
    return true;
  }
  if (s.id === "balloons-vsepr") {
    if (!new RegExp("(^|[^A-Za-z0-9])" + state.variant + "(?![A-Za-z0-9])").test(formulaText(question + " " + work)))
      return false;
    if (citedAngleAgrees(normalized, state.values.angle) === false) return false;
    state.readouts = {
      angle: (state.variant.startsWith("AX") ? "≈ " : "") + Number(state.values.angle.toFixed(1)) + "°",
    };
    return true;
  }
  if (s.id === "hand-off-redox") {
    const pair = /\b([A-Z]) cede um eletr[aã]o a ([A-Z])\b/.exec(question);
    return (
      !!pair &&
      pair[1] !== pair[2] &&
      normalized.includes(pair[1] + " e o redutor") &&
      normalized.includes(pair[2] + " e o oxidante")
    );
  }
  if (s.id === "orbital-hotel") {
    // Match the occupancy of a p subshell, not the atomic number or an s exponent.
    const shells = parseElectronConfig(normalized).filter(
      (shell) => shell.kind === "p" && shell.n >= 2 && within(s.params.electrons, shell.electrons),
    );
    const targets = named("electrons").map(plain);
    const selected = shells.filter(
      ({ n, electrons }) =>
        !targets.length ||
        targets.includes(String(electrons)) ||
        targets.includes(n + "p") ||
        targets.includes(n + "p" + electrons),
    );
    const occupancies = new Set(selected.map((shell) => shell.electrons));
    if (occupancies.size !== 1) return false;
    state.values = { electrons: [...occupancies][0] };
    return true;
  }
  const inputs = Object.entries(s.params).filter(([, p]) => p.role === "input");
  const values: Record<string, number> = {
    ...state.values,
    ...(s.params.items ? { items: items.length } : {}),
    ...(s.params.ops ? { ops: ops.length } : {}),
  };
  for (const [key, p] of inputs) {
    if (key === "items" || key === "ops") continue;
    const [raw, duplicate] = [...new Set(named(key))];
    if (duplicate !== undefined) return false;
    if (!raw || !/^[-+]?\d+(?:[.,]\d+)?$/.test(raw)) return false;
    const n = Number(raw.replace(",", "."));
    if (!within(p, n)) return false;
    values[key] = n;
  }
  if (s.id === "phone-book-binary") {
    const list = items.map(Number);
    if (!list.length || list.some((x, i) => !Number.isFinite(x) || (i > 0 && x < list[i - 1]))) return false;
    const { found } = binarySearchTrace(list, values.target);
    if (found === null || !numbers.has(found)) return false;
    Object.assign(state, { items, values: { ...values, index: found } });
    return true;
  }
  if (s.id === "train-cars-linked-list") {
    const after = linkedListAfter(items, "insert", values.index, ops[0] ?? null);
    if (items.length > 4 || !after || !matches(after.join(","))) return false;
    state.outcome = after.join(" → ");
    Object.assign(state, { items, ops, values });
    return true;
  }
  if (s.id === "marble-bag" && (values.good > values.total || (state.variant === "remove" && values.total !== 8)))
    return false;
  if (s.id === "function-machine") {
    const laws = plain(question).replace(/\s/g, "");
    if (!/f\(x\)=2x\+1(?=e|[,;.?]|$)/.test(laws) || !/g\(x\)=x2(?=[,;.?]|$)/.test(laws)) return false;
  }
  // Full nesting depicts only Barbara (AAA in the first figure).
  if (s.id === "nested-boxes-classes" && values.figure !== 1) return false;
  const derived = s.derive(values, state.variant);
  if (!Object.values(derived).some((n) => n != null && numbers.has(n))) return false;
  if (s.id === "odometer-binary") state.items = [];
  for (const [k, n] of Object.entries(derived)) if (n !== undefined) values[k] = n;
  state.values = values;
  return true;
}
