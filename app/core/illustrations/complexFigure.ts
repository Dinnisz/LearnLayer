// Port of LearnLayer/Illustrations/FigureTopic.swift (`ComplexFigure` and `TemplateBuilder.complexPower`) @ ref 2026-11-04

import { evaluate, tryParseExpression } from "../math/expression";
import type { Card } from "../problems/problemSolution";
import type { Illustration } from "./illustration";
import { TemplateBuilder, TemplateWords } from "./illustrationTemplate";

/** z and the power asked, drawn by the app from the solver's modulus and argument. */
export interface ComplexFigure {
  /** Its name in the exam ("z", "w"). */
  name: string | null;
  /** Its point's name in the figure ("P"), if the exam names one. */
  pointName: string | null;
  modulus: number;
  /** Radians. For a symbolic θ in a range, a value inside it. */
  argument: number;
  /** How the exam writes them ("1", "θ"), for the labels. */
  modulusText: string | null;
  argumentText: string | null;
  /** The power drawn (2 for z²). */
  power: number | null;
  /** The solver's own modulus and argument of zⁿ, checked against the app's. */
  resultModulus: number | null;
  resultArgument: number | null;
}

const isObject = (value: unknown): value is Record<string, unknown> =>
  typeof value === "object" && value !== null && !Array.isArray(value);
const num = (value: unknown) => (typeof value === "number" && Number.isFinite(value) ? value : null);
const str = (value: unknown) => (typeof value === "string" ? value : null);

export function decodeComplexFigure(value: unknown): ComplexFigure | null {
  if (!isObject(value)) return null;
  const modulus = num(value.modulus);
  const argument = num(value.argument);
  if (modulus === null || argument === null) return null;
  const power = num(value.power);
  return {
    name: str(value.name),
    pointName: str(value.pointName),
    modulus,
    argument,
    modulusText: str(value.modulusText),
    argumentText: str(value.argumentText),
    power: power !== null && Number.isInteger(power) ? power : null,
    resultModulus: num(value.resultModulus),
    resultArgument: num(value.resultArgument),
  };
}

const close = (a: number, b: number) => Math.abs(a - b) <= 0.01 * Math.max(Math.abs(b), 1e-9);
const sameAngle = (a: number, b: number) => {
  const difference = (a - b) % (2 * Math.PI);
  return Math.min(Math.abs(difference), 2 * Math.PI - Math.abs(difference)) < 0.01;
};

export interface CheckedPower {
  x: number;
  y: number;
  modulus: number;
  argument: number;
}

export const ComplexFigures = {
  n(figure: ComplexFigure): number {
    return figure.power ?? 2;
  },

  /** zⁿ multiplied out, so |zⁿ| = |z|ⁿ and arg zⁿ = n·arg z are checked; null when anything is off. */
  checkedPower(figure: ComplexFigure): CheckedPower | null {
    const n = ComplexFigures.n(figure);
    const { modulus, argument } = figure;
    if (!(modulus > 0) || !Number.isFinite(modulus) || !Number.isFinite(argument) || n < 2 || n > 8) return null;
    const zx = modulus * Math.cos(argument);
    const zy = modulus * Math.sin(argument);
    let wx = zx;
    let wy = zy;
    for (let index = 1; index < n; index++) [wx, wy] = [wx * zx - wy * zy, wx * zy + wy * zx];
    const expectedModulus = modulus ** n;
    const expectedArgument = n * argument;
    if (!close(Math.sqrt(wx * wx + wy * wy), expectedModulus) || !sameAngle(Math.atan2(wy, wx), expectedArgument))
      return null;
    if (figure.resultModulus !== null && !close(figure.resultModulus, expectedModulus)) return null;
    if (figure.resultArgument !== null && !sameAngle(figure.resultArgument, expectedArgument)) return null;
    return { x: wx, y: wy, modulus: expectedModulus, argument: expectedArgument };
  },

  /**
   * The roots the item asks for, when it asks to solve zⁿ = w for the number drawn (MatA 2026 item 11: «z² = w»). The
   * power of w was drawn instead: w² is not in the question (live test 2026-11-24). Null when it doesn't ask that.
   */
  rootsAsked(figure: ComplexFigure, asks: string): number | null {
    const name = figure.name?.trim();
    if (!name || name === "z" || figure.power !== null) return null;
    const exponent = String.raw`(?:\^\s*\{?\s*(\d)\s*\}?|([²³⁴⁵⁶⁷⁸]))`;
    const escaped = name.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
    const match = new RegExp(String.raw`(?<![\p{L}\d])z\s*${exponent}\s*=\s*${escaped}(?![\p{L}\d])`, "u").exec(asks);
    if (!match) return null;
    const n = match[1] ? Number(match[1]) : "  ²³⁴⁵⁶⁷⁸".indexOf(match[2]!);
    return n >= 2 && n <= 8 ? n : null;
  },

  /** The n roots of w, |w|^(1/n) at (arg w + 2kπ)/n. */
  roots(figure: ComplexFigure, n: number): CheckedPower[] {
    const modulus = figure.modulus ** (1 / n);
    return Array.from({ length: n }, (_, k) => {
      const argument = (figure.argument + 2 * k * Math.PI) / n;
      return { x: modulus * Math.cos(argument), y: modulus * Math.sin(argument), modulus, argument };
    });
  },

  /**
   * The drawing of w and the roots of zⁿ = w, only when the answer's values are those roots (never a figure that
   * disagrees with the answer). Null when the answer can't be read as n numbers a + bi.
   */
  rootsIllustration(
    figure: ComplexFigure,
    n: number,
    answer: string,
    title: string,
    language: string,
  ): Illustration | null {
    if (!(figure.modulus > 0) || !Number.isFinite(figure.argument)) return null;
    const roots = ComplexFigures.roots(figure, n);
    const values = answerComplexValues(answer);
    if (values === null || values.length !== n) return null;
    const scale = Math.max(1, figure.modulus);
    const near = (a: { x: number; y: number }, b: { x: number; y: number }) =>
      Math.hypot(a.x - b.x, a.y - b.y) <= 0.01 * scale;
    if (!roots.every((root) => values.some((value) => near(root, value)))) return null;
    const builder = new TemplateBuilder(new TemplateWords(language));
    complexRoots(builder, figure, roots);
    return { title, width: 10, height: 6, duration: null, parameters: [], elements: builder.elements };
  },

  /** The drawing, its power shown from the step that first writes it; null when the numbers don't check out. */
  illustration(figure: ComplexFigure, cards: readonly Card[], title: string, language: string): Illustration | null {
    const power = ComplexFigures.checkedPower(figure);
    if (!power) return null;
    const builder = new TemplateBuilder(new TemplateWords(language));
    const n = ComplexFigures.n(figure);
    const name = figure.name ?? "z";
    const written = name + superscript(n);
    const forms = [`${name}^${n}`, `${name}^{${n}}`, written];
    const step = cards.findIndex((card) =>
      forms.some((form) => (card.latex + " " + (card.note ?? "")).replace(/ /g, "").includes(form)),
    );
    const visible = step >= 0 ? `step - ${step + 1} + 0.5` : "revealed";
    complexPower(builder, figure, power, written, visible);
    return { title, width: 10, height: 6, duration: null, parameters: [], elements: builder.elements };
  },
};

/**
 * The complex numbers an answer gives, «z = −√3/2 + (1/2)i ou z = √3/2 − (1/2)i», each as a point; null when one of
 * them can't be read. Each is linear in i, so its real part is its value at i = 0 and its imaginary part the change
 * from i = 0 to i = 1.
 */
export function answerComplexValues(answer: string): { x: number; y: number }[] | null {
  const pieces = answer
    .split(/\s+(?:ou|or|e|and)\s+|;|\n/u)
    .map((piece) => piece.replace(/^.*=/u, "").trim())
    .filter((piece) => piece !== "");
  if (pieces.length === 0) return null;
  const values: { x: number; y: number }[] = [];
  for (const piece of pieces) {
    const ascii = piece
      .replace(/[−–]/gu, "-")
      .replace(/·|×/gu, "*")
      .replace(/,(?=\d)/gu, ".")
      .replace(/√\s*\(/gu, "sqrt(")
      .replace(/√\s*(\d+(?:\.\d+)?)/gu, "sqrt($1)")
      .replace(/\.$/u, "");
    if (!/^[\d\s+\-*/().sqrti]+$/u.test(ascii) || !ascii.includes("i")) return null;
    // i as a name of its own, «(1/2)i» → «(1/2)(I)», with the i of «sqrt» kept.
    const named = ascii.replace(/sqrt/gu, "§").replace(/i/gu, "(I)").replace(/§/gu, "sqrt");
    const expression = tryParseExpression(named);
    if (!expression) return null;
    try {
      const real = evaluate(expression, { I: 0 });
      const imaginary = evaluate(expression, { I: 1 }) - real;
      if (!Number.isFinite(real) || !Number.isFinite(imaginary)) return null;
      values.push({ x: real, y: imaginary });
    } catch {
      return null;
    }
  }
  return values;
}

/** w and the n roots of zⁿ = w: the axes, the circle of the roots' modulus, w and each root with its argument. */
function complexRoots(builder: TemplateBuilder, figure: ComplexFigure, roots: CheckedPower[]) {
  const n = TemplateBuilder.n;
  const w = { x: figure.modulus * Math.cos(figure.argument), y: figure.modulus * Math.sin(figure.argument) };
  const radius = Math.max(figure.modulus, roots[0]!.modulus);
  const k = Math.min(8.4 / (2.5 * radius), 5.0 / (2.5 * radius));
  const ox = 5.2;
  const oy = 3.1;
  const wx = (x: number) => ox + x * k;
  const wy = (y: number) => oy + y * k;
  builder.axis(wx(-1.25 * radius), oy, wx(1.25 * radius) + 0.3, oy, "Re");
  builder.axis(ox, wy(-1.25 * radius), ox, wy(1.25 * radius) + 0.3, "Im");
  builder.label(n(ox - 0.3), n(oy - 0.3), "O", { color: "muted", counted: false });
  const circle = (r: number) =>
    builder.elements.push({
      kind: "curve",
      color: "muted",
      dashed: true,
      curveX: `${n(ox)} + ${n(r * k)}*cos(s)`,
      curveY: `${n(oy)} + ${n(r * k)}*sin(s)`,
      from: n(0),
      to: n(2 * Math.PI),
      visible: null,
    });
  circle(roots[0]!.modulus);
  if (Math.abs(figure.modulus - roots[0]!.modulus) > 0.02 * radius) circle(figure.modulus);
  const name = figure.name ?? "w";
  builder.lineN(ox, oy, wx(w.x), wy(w.y), "white");
  builder.point(n(wx(w.x)), n(wy(w.y)), { text: name, color: "white" });
  roots.forEach((root, index) => {
    builder.line(n(ox), n(oy), n(wx(root.x)), n(wy(root.y)), "accent", false, null);
    builder.point(n(wx(root.x)), n(wy(root.y)), { text: `z${subscript(index)}`, color: "accent" });
  });
}

function subscript(n: number): string {
  const digits = "₀₁₂₃₄₅₆₇₈₉";
  return [...String(n)].map((digit) => digits[Number(digit)] ?? "").join("");
}

const gcd = (a: number, b: number): number => (b === 0 ? a : gcd(b, a % b));

/**
 * n times an argument as the exam writes it: «2θ», «10π/3» (reduced). Written next to a number it read «25π/3» for 2 ×
 * 5π/3 (MatA 2026 item 11, live test 2026-11-24): wrong maths on the figure. Anything else is bracketed: «2(θ + π)».
 */
export function timesArgument(n: number, text: string): string {
  const trimmed = text.trim().replace(/\s+/g, "");
  const fraction = /^(-|−)?(\d*)π(?:\/(\d+))?$/u.exec(trimmed);
  if (fraction) {
    const sign = fraction[1] ? "−" : "";
    let top = n * (fraction[2] ? Number(fraction[2]) : 1);
    let bottom = fraction[3] ? Number(fraction[3]) : 1;
    const common = gcd(top, bottom);
    top /= common;
    bottom /= common;
    return `${sign}${top === 1 ? "" : top}π${bottom === 1 ? "" : `/${bottom}`}`;
  }
  // A plain name or a Greek letter: «2θ», «2α».
  if (/^\p{L}[\p{L}\d]*$/u.test(trimmed) && !/^\d/.test(trimmed)) return `${n}${trimmed}`;
  return `${n}(${text.trim()})`;
}

export function superscript(n: number): string {
  const digits = "⁰¹²³⁴⁵⁶⁷⁸⁹";
  return [...String(n)].map((digit) => digits[Number(digit)] ?? "").join("");
}

/** z and zⁿ on the complex plane: the axes, the circles of their moduli near them, the argument arcs and both points. */
function complexPower(
  builder: TemplateBuilder,
  figure: ComplexFigure,
  power: CheckedPower,
  written: string,
  visible: string,
) {
  const n = TemplateBuilder.n;
  const words = builder.words;
  const r = figure.modulus;
  const theta = figure.argument;
  const z = { x: r * Math.cos(theta), y: r * Math.sin(theta) };
  const low = Math.min(0, theta, power.argument) - 0.25;
  const high = Math.max(theta, power.argument) + 0.25;
  const xs = [0, z.x, power.x];
  const ys = [0, z.y, power.y];
  for (const radius of [r, power.modulus]) {
    for (let index = 0; index <= 24; index++) {
      const angle = low + ((high - low) * index) / 24;
      xs.push(radius * Math.cos(angle));
      ys.push(radius * Math.sin(angle));
    }
  }
  const spanX = Math.max(Math.max(...xs) - Math.min(...xs), 1e-6);
  const spanY = Math.max(Math.max(...ys) - Math.min(...ys), 1e-6);
  const minX = Math.min(...xs) - spanX * 0.12;
  const maxX = Math.max(...xs) + spanX * 0.12;
  const minY = Math.min(...ys) - spanY * 0.12;
  const maxY = Math.max(...ys) + spanY * 0.12;
  const k = Math.min((9.4 - 1.0) / (maxX - minX), (5.6 - 0.6) / (maxY - minY));
  const ox = 5.2 - ((minX + maxX) / 2) * k;
  const oy = 3.1 - ((minY + maxY) / 2) * k;
  const wx = (x: number) => ox + x * k;
  const wy = (y: number) => oy + y * k;
  builder.axis(wx(minX) - 0.1, oy, wx(maxX) + 0.3, oy, "Re");
  builder.axis(ox, wy(minY) - 0.1, ox, wy(maxY) + 0.3, "Im");
  builder.label(n(ox - 0.3), n(oy - 0.3), "O", { color: "muted", counted: false });
  const arc = (radius: number, color: string, dashed: boolean, from: number, to: number, shown: string | null = null) =>
    builder.elements.push({
      kind: "curve",
      color,
      dashed: dashed ? true : null,
      curveX: `${n(ox)} + ${n(radius * k)}*cos(s)`,
      curveY: `${n(oy)} + ${n(radius * k)}*sin(s)`,
      from: n(from),
      to: n(to),
      visible: shown,
    });
  arc(r, "muted", true, low, high);
  if (!(Math.abs(power.modulus - r) <= 0.02 * r)) arc(power.modulus, "muted", true, low, high, visible);
  const name = figure.name ?? "z";
  const pointText = figure.pointName !== null ? `${figure.pointName} (${name})` : name;
  builder.lineN(ox, oy, wx(z.x), wy(z.y), "white");
  builder.point(n(wx(z.x)), n(wy(z.y)), { text: pointText, color: "white" });
  const small = 0.55;
  const large = 0.95;
  arc(small / k, "white", false, 0, theta);
  const thetaText = figure.argumentText ?? words.number((theta * 180) / Math.PI) + "°";
  builder.label(n(ox + (small + 0.12) * Math.cos(theta / 2)), n(oy + (small + 0.12) * Math.sin(theta / 2)), thetaText);
  builder.line(n(ox), n(oy), n(wx(power.x)), n(wy(power.y)), "accent", false, visible);
  builder.point(n(wx(power.x)), n(wy(power.y)), { text: written, color: "accent", visible });
  arc(large / k, "accent", false, 0, power.argument, visible);
  const count = ComplexFigures.n(figure);
  const multiple =
    figure.argumentText !== null
      ? timesArgument(count, figure.argumentText)
      : words.number((power.argument * 180) / Math.PI) + "°";
  builder.label(
    n(ox + (large + 0.12) * Math.cos(power.argument / 2)),
    n(oy + (large + 0.12) * Math.sin(power.argument / 2)),
    multiple,
    { color: "accent", visible },
  );
  const modulusText = figure.modulusText ?? words.number(r);
  const raisedValue = TemplateBuilder.value(modulusText);
  const raised = raisedValue !== null ? words.number(raisedValue ** count) : `${modulusText}${superscript(count)}`;
  builder.label(n(wx(z.x) + 0.2), n(wy(z.y) - 0.35), `|${name}| = ${modulusText}`, { color: "muted" });
  builder.label(n(wx(power.x) + 0.2), n(wy(power.y) + 0.35), `|${written}| = ${raised}`, { color: "accent", visible });
}
