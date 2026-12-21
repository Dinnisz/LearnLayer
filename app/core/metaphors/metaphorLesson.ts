import { translatorFor } from "../i18n";
import type { LessonBeat, MascotLesson } from "../lesson/mascotLesson";
import type { LessonRequest } from "../lesson/mascotLessonProvider";
import { evidence, formulaText } from "./evidence";
import { grounded, within } from "./binding";
import { score } from "./score";
import { registry } from "./registry";
import { invariantFailure, presetMatches } from "./invariants";
import { initial, type Values } from "./spec";
import type { BeatScene, AnalogyDeclaration, MetaphorState } from "./types";

export type Context = Pick<LessonRequest, "questionText" | "work" | "language" | "metaphors">;
export type Review = {
  level: "R0" | "R1" | "R2";
  declaration: AnalogyDeclaration;
  state?: MetaphorState;
  reason?: string;
  playable?: boolean;
  mistake?: string | null;
  inserted?: boolean;
  removed?: string[];
};
const record = (o: unknown): Record<string, unknown> =>
  o && typeof o === "object" ? (o as Record<string, unknown>) : {};
const string = (v: unknown) => (typeof v === "string" ? v : null);
export function declaration(raw: unknown): AnalogyDeclaration {
  const o = record(raw);
  return {
    id: string(o.id),
    why: string(o.why) ?? "",
    variant: string(o.variant),
    breaks: string(o.breaks),
    bindings: Array.isArray(o.bindings)
      ? o.bindings.slice(0, 32).flatMap((item) => {
          const b = record(item);
          return typeof b.param === "string" &&
            typeof b.symbol === "string" &&
            (b.value === null || typeof b.value === "number")
            ? [{ param: b.param, symbol: b.symbol, value: b.value, unit: string(b.unit) }]
            : [];
        })
      : [],
  };
}
export function decodeScene(value: unknown): BeatScene | null {
  const o = record(value);
  if (typeof o.action !== "string" || !Array.isArray(o.set) || (o.part !== null && typeof o.part !== "string"))
    return null;
  const set = o.set.flatMap((raw) => {
    const a = record(raw);
    return typeof a.param === "string" && typeof a.value === "number" ? [{ param: a.param, value: a.value }] : [];
  });
  const { from, to } = o;
  if (
    (from != null || to != null) &&
    !(typeof from === "number" && typeof to === "number" && 0 <= from && from < to && to <= 1)
  )
    return null;
  return set.length === o.set.length
    ? {
        action: o.action,
        part: o.part,
        set,
        ...(typeof from === "number" && typeof to === "number" ? { from, to } : {}),
      }
    : null;
}
export function review(ctx: Context, raw: unknown): Review {
  const a = declaration(raw),
    s = a.id && registry.byId(a.id);
  if (!s || !ctx.metaphors?.some((c) => c.id === a.id && c.version === registry.version))
    return { level: "R2", declaration: declaration({ why: a.why }), reason: "No candidate" };
  const page = ctx.questionText + "\n" + (ctx.work ?? "");
  const inferred =
    s.id === "water-circuit" && /paral|série|series/i.test(page)
      ? (/paral/i.test(page) ? "parallel" : "series") + (/R3/.test(formulaText(page)) ? 3 : 2)
      : s.id === "bucket-rate" && /condensador|RC\b|capacitor/i.test(page)
        ? "exponential"
        : s.id === "restaurant-queue" && /lifo|push|pop/i.test(page)
          ? "lifo"
          : s.variants[0];
  // A solution may compare the target with other molecules in the catalogue.
  const formulaIn = (text: string) => {
    const normalized = formulaText(text);
    const matches = s.variants.filter((x) => new RegExp("(^|[^A-Za-z0-9])" + x + "(?![A-Za-z0-9])").test(normalized));
    return matches.find((x) => x === a.variant) ?? (matches.length === 1 ? matches[0] : undefined);
  };
  const detected =
    s.id === "balloons-vsepr"
      ? (formulaIn(ctx.questionText) ?? formulaIn(page))
      : s.id === "bucket-rate" && /dívida|défice|nascimentos|debt|births/i.test(page)
        ? "stockFlow"
        : undefined;
  const variant = detected ?? (a.variant && s.variants.includes(a.variant) ? a.variant : inferred);
  a.variant = variant;
  a.breaks = s.breaks.find((b) => b.id === a.breaks)?.id ?? s.breaks[0].id;
  const offered = a.bindings;
  a.bindings = a.bindings.filter(
    (b) =>
      Object.hasOwn(s.params, b.param) &&
      s.tier !== "I" &&
      (s.tier === "E" && variant !== "rates"
        ? b.value === null && !!b.symbol && page.includes(b.symbol)
        : grounded(b, s.params[b.param], page)),
  );
  const removed = offered
    .filter((b) => !a.bindings.includes(b))
    .map((b) => b.param + ": unknown parameter, unit, domain or page mismatch");
  const v: Values = Object.fromEntries(a.bindings.filter((b) => b.value !== null).map((b) => [b.param, b.value!]));
  const found = evidence(s, variant, ctx.questionText, ctx.work ?? "");
  if (found.ops.length) a.bindings = found.ops;
  for (const [param, value] of Object.entries(found.v)) {
    if (v[param] !== undefined && v[param] !== value) removed.push(param + ": replaced by statement value");
    v[param] = value;
    if (!s.params[param]) continue;
    a.bindings = a.bindings.filter((b) => b.param !== param);
    a.bindings.push({ param, value, symbol: s.params[param].symbols[0], unit: s.params[param].unit });
  }
  let reason = invariantFailure(s, v, variant, ctx.work ?? "");
  if (!presetMatches(s.id, variant, page)) reason = "Unconfirmed model";
  if (s.id === "bucket-rate") {
    const inputs =
      variant === "exponential"
        ? ["sourceLevel", "narrowness", "area", "level0", "tEnd"]
        : ["inflow", "outflow", "level0", "tEnd"];
    if (!inputs.every((k) => v[k] != null)) reason = "Incomplete rate model";
  }
  if (s.id === "speedometer-odometer" && !(v.b > v.a)) reason = "Invalid interval";
  if (s.id === "water-circuit" && inferred !== "single" && variant !== inferred) reason = "Topology mismatch";
  if (s.id === "bucket-rate" && variant === "accumulate" && (v.level0 < 0 || (s.derive(v, variant).level ?? 0) < 0))
    reason = "Negative volume";
  if (s.id === "water-circuit" && v.head == null) reason = "Missing voltage";
  const derived = s.derive(v, variant);
  const readouts: Record<string, string> = {};
  for (const [k, n] of Object.entries({ ...v, ...derived })) {
    const p = s.params[k];
    if (s.tier === "E" && variant !== "rates") continue;
    if (s.id === "bucket-rate" && variant === "exponential" && ["inflow", "outflow", "rate"].includes(k)) continue;
    if (n == null || !p || !within(p, n)) continue;
    const unit =
      variant === "stockFlow"
        ? ""
        : s.id === "bucket-rate" && variant === "exponential" && p.unit === "m³"
          ? "V"
          : p.unit;
    const [scale, shownUnit] = found.units[k] ?? [1, unit];
    readouts[k] =
      (n * scale).toLocaleString(ctx.language === "en" ? "en" : "pt-PT", { maximumSignificantDigits: 5 }) +
      (shownUnit ? " " + shownUnit : "");
  }
  const state = initial(s, variant, v, readouts);
  state.locale = ctx.language === "en" ? "en" : "pt-PT";
  if (s.id === "balloons-vsepr") state.ideal = /109[.,]5/.test(page);
  if (
    s.tier === "E" &&
    variant !== "rates" &&
    !registry.checkStructure?.(s, state, a.bindings, ctx.questionText, ctx.work ?? "")
  )
    reason = "Unconfirmed structure";
  if (reason || (s.tier === "Q" && !Object.keys(v).length))
    return { level: "R1", reason: reason ?? "Missing values", declaration: a, removed, state: initial(s, variant) };
  return { level: "R0", declaration: a, removed, state };
}
export function validBeat(info: Review, beat: LessonBeat, index: number): LessonBeat {
  const a = info.declaration,
    s = a.id && registry.byId(a.id),
    scene = beat.scene;
  if (!scene) return beat;
  const action = s && s.actions.find((item) => item.id === scene.action);
  if (scene.from != null || scene.to != null) {
    if (!(scene.from != null && scene.to != null && scene.from >= 0 && scene.from < scene.to && scene.to <= 1)) {
      info.removed?.push(scene.action + ": invalid interval");
      return { ...beat, scene: null };
    }
  }
  const limit = s && s.breaks.find((b) => b.visual === scene.action);
  const ok =
    s &&
    action &&
    ["analogy", "play", "limit"].includes(beat.kind) &&
    (beat.kind !== "analogy" || index <= 5) &&
    (beat.kind === "limit" ? !limit || limit.id === a.breaks : !limit);
  if (!ok) {
    info.removed?.push(scene.action + ": unknown action or invalid beat");
    return { ...beat, scene: null };
  }
  const confirmed = ({ param, value }: { param: string; value: number }) =>
    action.sets.includes(param) &&
    within(s.params[param], value) &&
    (s.tier === "E" && a.variant !== "rates"
      ? info.level === "R0" && info.state?.values[param] === value && s.id !== "restaurant-queue"
      : a.bindings.some((b) => b.param === param && b.value === value));
  // A structure the app cannot confirm is not drawn. A number it cannot confirm is left out and the scene keeps
  // the values it checked; a part it does not know is dropped and the scene still plays.
  if (s.tier === "E" && a.variant !== "rates" && !scene.set.every(confirmed)) {
    for (const entry of scene.set)
      if (!confirmed(entry)) info.removed?.push(entry.param + ": unconfirmed structure in " + scene.action);
    return { ...beat, scene: null };
  }
  const part = scene.part !== null && s.parts.some((p) => p.id === scene.part) ? scene.part : null;
  if (part !== scene.part) info.removed?.push(scene.part + ": unknown part");
  for (const entry of scene.set)
    if (!confirmed(entry)) info.removed?.push(entry.param + ": unconfirmed change in " + scene.action);
  return { ...beat, scene: { ...scene, part, set: scene.set.filter(confirmed) } };
}
export function validate(ctx: Context, lesson: MascotLesson): MascotLesson {
  const info = review(ctx, lesson.analogy);
  let count = 0;
  const beats = lesson.beats.map((beat) => {
    const checked = validBeat(info, beat, beat.kind === "analogy" ? ++count : count);
    if (checked.scene && (!checked.say.trim() || checked.scene.from == null || checked.scene.to == null)) {
      info.removed?.push(checked.scene.action + ": missing narration or interval");
      return { ...checked, scene: null };
    }
    return checked;
  });
  if (count && !beats.some((b) => b.kind === "limit")) {
    const a = info.declaration,
      t = translatorFor(ctx.language === "en" ? "en" : "pt-PT", "windows");
    const say = t(a.id ? "metaphor." + a.id + ".breaks." + a.breaks + ".spoken" : "metaphor.limit.generic");
    beats.push({ kind: "limit", say, show: [], scene: null });
    info.inserted = true;
  }
  const intervals = new Set(
    beats.flatMap(({ scene, say }) =>
      scene && say.trim() && scene.from != null && scene.to != null
        ? [scene.action + "/" + scene.from + "/" + scene.to]
        : [],
    ),
  );
  info.playable = info.level === "R0" && intervals.size >= 3;
  const values = info.state?.values;
  const plan = score(info.declaration.id ?? "", info.declaration.variant, values && values.from < values.to);
  if (plan && info.playable) {
    const start = beats.findIndex((b) => b.scene);
    // The model often stops at the limit beat: when the first four shots are exactly the score's, the closing
    // shot (the result) goes on the sentence that follows it, so the analogy still ends where it should.
    const last = start + plan.shots.length - 1;
    if (
      beats.filter((b) => b.scene).length === plan.shots.length - 1 &&
      beats[last] &&
      !beats[last].scene &&
      beats[last].kind !== "limit" &&
      beats[last].say.trim()
    )
      beats[last] = { ...beats[last], scene: { ...plan.shots[plan.shots.length - 1], set: [] } };
    const complete =
      plan.boundary === info.declaration.breaks &&
      plan.shots.every((shot, i) => {
        const b = beats[start + i],
          scene = b?.scene;
        if (
          !scene ||
          scene.action !== shot.action ||
          scene.from !== shot.from ||
          scene.to !== shot.to ||
          scene.part !== shot.part ||
          (b.kind === "limit" && i < 3)
        )
          return false;
        scene.shot = i;
        return true;
      });
    // The limit sentence holds the fourth shot or, as models often order it, the last one: exactly one of them.
    const limits = plan.shots.filter((_, i) => beats[start + i]?.kind === "limit").length;
    info.playable = complete && limits === 1 && beats.filter((b) => b.scene).length === 5;
    if (!info.playable) info.reason = "Incomplete or mismatched score";
    info.mistake = lesson.mistake;
    if (info.playable)
      for (const b of beats) {
        const part = b.scene?.part,
          s = registry.byId(info.declaration.id!);
        const key = s?.parts.find((p) => p.id === part)?.labelKey;
        const param = s?.mapping.find((m) => m.thingKey === key)?.param;
        const symbol = info.declaration.bindings.find((v) => v.param === param)?.symbol;
        if (!symbol || !/^[a-zA-Z0-9Ω]+$/.test(symbol) || b.show.some((mark) => mark.quote)) continue;
        const quote = new RegExp("\\b" + symbol + "\\b").exec(ctx.questionText)?.[0];
        if (quote) b.show = [...b.show, { op: "highlight", quote, on: "statement" }];
      }
  }
  if (!info.playable) {
    if (info.level === "R0") info.reason ??= "Fewer than three narrated intervals";
    for (const b of beats)
      if (b.scene) {
        info.removed?.push(b.scene.action + ": " + info.reason);
        b.scene = null;
      }
  }
  return { ...lesson, beats, analogy: info.declaration, review: info };
}
