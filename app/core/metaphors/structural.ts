import { classroom } from "./classroom";
import { binarySearchTrace, linkedListAfter } from "../illustrations/animated/algorithms";
import { assignments } from "./specs/computing/labeled-boxes-variables";
import { replay } from "./specs/computing/restaurant-queue";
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
  const items = named("items"),
    ops = named("ops");
  const resultText = plain(work).replace(/\s/g, "");
  const matches = (s: string) => resultText.includes(plain(s).replace(/\s/g, ""));
  if (items.length > 8 || ops.length > 12 || items.some((x) => x.length > 12) || ops.some((x) => x.length > 40))
    return false;
  const verified = classroom(s.id, state, items, question, work);
  if (verified !== null) return verified;
  if (s.id === "restaurant-queue") {
    const result = replay(items, ops, state.variant === "lifo");
    if (!result || !ops.length || !work || result.removed.some((id) => !matches(id))) return false;
    Object.assign(state, { items, ops });
    return true;
  }
  if (s.id === "labeled-boxes-variables") {
    const end = assignments(ops);
    if (!end.length || end.length > 2 || !end.every(matches)) return false;
    Object.assign(state, { ops, items: end });
    return true;
  }
  if (s.id === "balloons-vsepr") {
    if (!plain(question + " " + work).includes(state.variant)) return false;
    const angle = work.match(/(\d+(?:[.,]\d+)?)\s*°/);
    if (angle && Math.abs(Number(angle[1].replace(",", ".")) - state.values.angle) > 1) return false;
    state.readouts = { angle: (state.variant.startsWith("AX") ? "≈ " : "") + state.values.angle.toFixed(1) + "°" };
    return true;
  }
  const inputs = Object.entries(s.params).filter(([, p]) => p.role === "input");
  const values = { ...state.values };
  for (const [key, p] of inputs) {
    if (key === "items" || key === "ops") continue;
    const raw = named(key)[0];
    if (!raw || !/^[-+]?\d+(?:[.,]\d+)?$/.test(raw)) return false;
    const n = Number(raw.replace(",", "."));
    if (!within(p, n)) return false;
    values[key] = n;
  }
  if (s.id === "phone-book-binary") {
    const list = items.map(Number);
    if (!list.length || list.some((x, i) => !Number.isFinite(x) || (i > 0 && x < list[i - 1]))) return false;
    const { found } = binarySearchTrace(list, values.target);
    if (found === null || !matches(String(found))) return false;
    Object.assign(state, { items, values: { ...values, index: found } });
    return true;
  }
  if (s.id === "train-cars-linked-list") {
    const after = linkedListAfter(items, "insert", values.index, ops[0] ?? null);
    if (items.length > 4 || !after || !matches(after.join(","))) return false;
    Object.assign(state, { items, ops, values });
    return true;
  }
  const derived = s.derive(values, state.variant);
  if (!Object.values(derived).some((n) => n != null && matches(String(n)))) return false;
  if (s.id === "odometer-binary") state.items = [];
  for (const [k, n] of Object.entries(derived)) if (n !== undefined) values[k] = n;
  state.values = values;
  return true;
}
