import { translatorFor } from "../i18n";
import type { LessonBeat, MascotLesson } from "../lesson/mascotLesson";
import type { LessonRequest } from "../lesson/mascotLessonProvider";
import { evidence, formulaText } from "./evidence";
import { ground, within } from "./binding";
import { illustration } from "./illustration";
import { score } from "./score";
import { registry } from "./registry";
import {
  assumed,
  confirmedBySolution,
  contradicts,
  firstSpeed,
  example,
  exampleOps,
  renamed,
  tellsAnswer,
  invariantFailure,
  presetMatches,
} from "./invariants";
import { initial, type Values } from "./spec";
import type { Binding } from "./binding";
import type { BeatScene, AnalogyDeclaration, MetaphorState, MetaphorSpec } from "./types";

export type Context = Pick<LessonRequest, "questionText" | "work" | "language" | "metaphors" | "ideaOnly">;
export type Review = {
  /**
   * R0: the exercise's own numbers or structure, checked. R1: not confirmed; with `playable` the scene still shows the
   * idea, on its own example and with no number or symbol of the exercise. R2: no scene.
   */
  level: "R0" | "R1" | "R2";
  declaration: AnalogyDeclaration;
  state?: MetaphorState;
  reason?: string;
  playable?: boolean;
  /** R1 only: nothing on the page contradicts the scene, so it may show the idea without the exercise's numbers. */
  idea?: boolean;
  mistake?: string | null;
  inserted?: boolean;
  removed?: string[];
  /** How the app fitted the model's scenes to the scene's score (a missing step, a merged one, a moved limit…). */
  repairs?: string[];
};
const record = (o: unknown): Record<string, unknown> =>
  o && typeof o === "object" ? (o as Record<string, unknown>) : {};
const string = (v: unknown) => (typeof v === "string" ? v : null);
/** The catalogue prints «source(m/s)»; some replies copy the unit with the name. */
const named = (param: string) => param.replace(/\s*\([^)]*\)\s*$/, "").trim();
export function declaration(raw: unknown): AnalogyDeclaration {
  const o = record(raw);
  return {
    // «spring-mass quantitative»: the model sometimes copies the entry's level with its id.
    id: string(o.id)?.trim().split(/\s/)[0] || null,
    why: string(o.why) ?? "",
    variant: string(o.variant),
    breaks: string(o.breaks),
    bindings: Array.isArray(o.bindings)
      ? o.bindings.slice(0, 32).flatMap((item) => {
          const b = record(item);
          return typeof b.param === "string" &&
            typeof b.symbol === "string" &&
            (b.value === null || typeof b.value === "number")
            ? [{ param: named(b.param), symbol: b.symbol, value: b.value, unit: string(b.unit) }]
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
    return typeof a.param === "string" && typeof a.value === "number"
      ? [{ param: named(a.param), value: a.value }]
      : [];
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
/** The scene's own name for what the model bound: «T(s)», «T (s)» and the symbol «T» are all the parameter T. */
function parameter(s: MetaphorSpec, name: string): string {
  if (Object.hasOwn(s.params, name)) return name;
  const bare = name.replace(/\s*\(.*$/, "").trim();
  if (Object.hasOwn(s.params, bare)) return bare;
  return Object.keys(s.params).find((key) => s.params[key].symbols.includes(bare)) ?? name;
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
  const removed: string[] = [];
  const shown: Record<string, [number, string]> = {};
  const symbolic = s.tier === "E" && variant !== "rates";
  a.bindings = a.bindings.flatMap((offered): Binding[] => {
    const b = { ...offered, param: parameter(s, offered.param) };
    const p = Object.hasOwn(s.params, b.param) && s.tier !== "I" ? s.params[b.param] : null;
    if (p && symbolic) {
      const symbol = b.value === null || /\d/.test(b.symbol) ? b.symbol : String(b.value);
      if (symbol && page.includes(symbol)) return [{ ...b, symbol, value: null }];
    } else if (p) {
      const found = ground(b, p, page);
      if (found) {
        if (found.shown) shown[b.param] = found.shown;
        return [{ ...b, value: found.value, unit: p.unit }];
      }
    }
    removed.push(offered.param + ": unknown parameter, unit, domain or page mismatch");
    return [];
  });
  const v: Values = Object.fromEntries(a.bindings.filter((b) => b.value !== null).map((b) => [b.param, b.value!]));
  const found = evidence(s, variant, ctx.questionText, ctx.work ?? "");
  if (found.ops.length) a.bindings = found.ops;
  found.units = { ...shown, ...found.units };
  for (const [param, value] of Object.entries(found.v)) {
    if (v[param] !== undefined && v[param] !== value) removed.push(param + ": replaced by statement value");
    v[param] = value;
    if (!s.params[param]) continue;
    a.bindings = a.bindings.filter((b) => b.param !== param);
    a.bindings.push({ param, value, symbol: s.params[param].symbols[0], unit: s.params[param].unit });
  }
  for (const [param, value] of Object.entries(assumed(s.id, page))) v[param] ??= value;
  const first = firstSpeed(s, variant, v, ctx.work ?? "");
  if (first !== null) {
    v.v = first;
    delete v.v2;
    a.bindings = a.bindings.map((b) => (b.param === "v" ? { ...b, value: first } : b)).filter((b) => b.param !== "v2");
  }
  // A result the model bound to the wrong name (the energy at the top as the energy at the foot) is left to the scene.
  const results = s.tier === "Q" ? s.derive(v, variant) : {};
  for (const [key, own] of Object.entries(results))
    if (own !== undefined && v[key] !== undefined && s.params[key]?.role === "derived") {
      // The size alone («2,0 m/s, em sentido oposto») is the same result as its signed value.
      const off = Math.min(Math.abs(v[key] - own), Math.abs(v[key] + own));
      if (off <= 0.02 * Math.abs(own) || renamed({ ...v, [key]: undefined as never, ...results }, v[key]))
        delete v[key];
    }
  // A structure scene (queue, graph, recursion) reads its structure later, from the statement; its invariants and
  // formula still run, on its own defaults wherever the statement gave no number.
  const structure = s.tier === "E" && variant !== "rates";
  const checked: Values = structure ? { ...initial(s, variant).values, ...v } : v;
  let reason = invariantFailure(s, checked, variant, ctx.work ?? "");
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
  const derived = s.derive(checked, variant);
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
  // The figure ends on its own result: with none of its results in the solution, it is worked out another way there
  // (another formula, another question), and the scene keeps to the idea.
  const written = first !== null || confirmedBySolution(derived, ctx.work ?? "", Object.values(v));
  if (s.tier === "Q" && (ctx.work ?? "").trim() && !written) reason ??= "Other result";
  // The student has not seen the solution: the scene's results would give the answer away.
  if (ctx.ideaOnly) reason ??= "Idea only";
  if (reason || (s.tier === "Q" && !Object.keys(v).length)) {
    reason ??= "Missing values";
    const drawn = illustration(s, variant, v, ctx.questionText, ctx.work ?? "");
    const plain = drawn ?? initial(s, variant, example(s, v) as Values);
    a.variant = plain.variant;
    plain.locale = state.locale;
    plain.idea = true;
    Object.assign(plain, exampleOps(s, plain.variant));
    const idea = drawn !== null && !contradicts(s, reason, page) && !(ctx.ideaOnly && tellsAnswer.has(s.id));
    return { level: "R1", reason, idea, declaration: a, removed, state: plain };
  }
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
  const shows = info.level === "R0" || (info.level === "R1" && info.idea === true);
  info.playable = shows && intervals.size >= 3;
  const values = info.state?.values;
  const plan = score(info.declaration.id ?? "", info.declaration.variant, values && values.from < values.to);
  if (plan && shows) {
    const repairs = stage(plan, beats, registry.byId(info.declaration.id!)!);
    info.repairs = repairs.done;
    info.playable = repairs.ok;
    if (!info.playable) info.reason = "Incomplete or mismatched score";
    // The scene's own example would name symbols and numbers that are not the exercise's.
    if (info.level === "R1") info.declaration.bindings = [];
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
    if (shows) info.reason ??= "Fewer than three narrated intervals";
    for (const b of beats)
      if (b.scene) {
        info.removed?.push(b.scene.action + ": " + info.reason);
        b.scene = null;
      }
  }
  return { ...lesson, beats, analogy: info.declaration, review: info };
}

/**
 * Fits the model's staged sentences to the scene's five-shot score. The model's own order and sentences stay; the
 * app supplies the score's intervals. A missing step goes on the next spoken sentence, adjacent steps of one action
 * merge when there are fewer sentences, extra sentences hold the last pose, and a limit picture plays only on the
 * limit sentence. It refuses only when fewer than two sentences stage the analogy with the scene's own actions.
 */
function stage(plan: NonNullable<ReturnType<typeof score>>, beats: LessonBeat[], s: MetaphorSpec) {
  const done: string[] = [];
  const actions = new Set(plan.shots.map((x) => x.action));
  const visuals = new Set(s.breaks.map((b) => b.visual).filter(Boolean));
  for (const [i, b] of beats.entries())
    if (b.scene && !actions.has(b.scene.action)) {
      done.push("dropped " + b.scene.action + " on sentence " + i);
      beats[i] = { ...b, scene: null };
    }
  let hosts = beats.flatMap((b, i) => (b.scene ? [i] : []));
  // The model must stage at least three different moments itself (the prompt's own rule); the app only fills in around them.
  const own = new Set(hosts.map((i) => beats[i]!.scene!).map((x) => x.action + "/" + x.from + "/" + x.to));
  if (own.size < 3) return { ok: false, done };
  // Sentences after the last staged one can carry the steps the model left out.
  for (let i = hosts.at(-1)! + 1; hosts.length < plan.shots.length && i < beats.length; i++)
    if (beats[i]!.say.trim() && ["explain", "analogy", "limit"].includes(beats[i]!.kind)) {
      hosts.push(i);
      done.push("added a step on sentence " + i);
    }
  // Fewer sentences than steps: merge adjacent steps of one action into one interval.
  let shots = plan.shots.map((x, n) => ({ ...x, shot: n }));
  while (shots.length > hosts.length) {
    const k = shots.findIndex((x, n) => n > 0 && shots[n - 1]!.action === x.action && shots[n - 1]!.to === x.from);
    if (k < 0) break;
    shots = [...shots.slice(0, k - 1), { ...shots[k - 1]!, to: shots[k]!.to }, ...shots.slice(k + 1)];
    done.push("merged two steps");
  }
  while (shots.length > hosts.length) {
    // Still too many: drop a middle step, never the closing one.
    shots.splice(Math.max(0, shots.length - 2), 1);
    done.push("dropped a step");
  }
  if (hosts.length > shots.length) {
    for (const i of hosts.slice(shots.length)) beats[i] = { ...beats[i]!, scene: null };
    done.push("held the pose on " + (hosts.length - shots.length) + " extra sentences");
    hosts = hosts.slice(0, shots.length);
  }
  for (const [n, i] of hosts.entries()) {
    const b = beats[i]!,
      shot = shots[n]!;
    if (visuals.has(shot.action) && b.kind !== "limit") {
      done.push("dropped the limit picture " + shot.action + " off the limit sentence");
      beats[i] = { ...b, scene: null };
      continue;
    }
    const own = b.scene;
    if (!own || own.action !== shot.action || own.from !== shot.from || own.to !== shot.to || own.part !== shot.part)
      done.push("fitted sentence " + i + " to step " + shot.shot);
    beats[i] = {
      ...b,
      scene: {
        ...shot,
        part: own?.action === shot.action ? (own.part ?? shot.part) : shot.part,
        set: own?.action === shot.action ? own.set : [],
        shot: shot.shot,
      },
    };
  }
  return { ok: beats.filter((b) => b.scene).length >= 3, done };
}
