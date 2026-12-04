// A Windows addition (not in the Mac app), 2026-11-27: the app's own figure read straight from the statement, with no
// model call, for the vector-calculus questions it can draw exactly. A Stokes question on a disk, a flux through a
// sphere, Green on a circle, a field of space with its div or curl, a change of variables: the model used to answer
// some of these with a flat sketch (a circle seen from above, Dinis's capture of 5.2, 2026-11-27) though the app has
// the 3D figure. Here the field and the surface are read from the words; only what matches a figure exactly is used,
// and the figure still has to agree with the answer (`figureAnswerAgrees`) before it is shown.

import { SafeFormula } from "./solid";
import type { PremadeFigure, PremadeValue } from "./premadeFigure";

/** The statement's maths in plain ASCII: minus signs, powers, dots and ≤ as the parser reads them. */
export function plainMath(text: string): string {
  return text
    .normalize("NFC")
    .replace(/[−–—]/g, "-")
    .replace(/²/g, "^2")
    .replace(/³/g, "^3")
    .replace(/[·×]/g, "*")
    .replace(/≤|⩽/g, "<=")
    .replace(/≥|⩾/g, ">=")
    .replace(/\u00a0/g, " ");
}

/** Letters written side by side as a product ("yz", "3xy") with the "*" the parser needs. */
export function products(text: string): string {
  return text.replace(/(?<![a-z])[xyzuv]{2,}(?![a-z])/g, (run) => run.split("").join("*"));
}

const fold = (text: string) =>
  text
    .normalize("NFD")
    .replace(/\p{Mn}/gu, "")
    .normalize("NFC")
    .toLowerCase();

/** The pieces of a parenthesised list from `start` (just after the opening bracket): split at top-level commas or
 * semicolons; null when it does not close. */
function bracketList(text: string, start: number): string[] | null {
  let depth = 0;
  let piece = "";
  const pieces: string[] = [];
  const separator = text.slice(start, text.indexOf(")", start) + 1).includes(";") ? ";" : ",";
  for (let i = start; i < text.length; i++) {
    const c = text[i]!;
    if (c === "(") depth += 1;
    if (c === ")") {
      if (depth === 0) {
        pieces.push(piece.trim());
        return pieces;
      }
      depth -= 1;
    }
    if (c === separator && depth === 0) {
      pieces.push(piece.trim());
      piece = "";
    } else piece += c;
  }
  return null;
}

/** F = (P, Q) or F = (P, Q, R), as written after "F(x, y, z) =" or "F =", or as P i + Q j + R k. */
export function statedField(text: string): string[] | null {
  const plain = plainMath(text);
  const head = /\b[FGv]\s*(?:\(\s*x\s*,\s*y(?:\s*,\s*z)?\s*\))?\s*=\s*\(/.exec(plain);
  const pieces = head ? bracketList(plain, head.index + head[0].length) : unitVectorField(plain);
  if (!pieces || pieces.length < 2 || pieces.length > 3) return null;
  for (let i = 0; i < pieces.length; i++) pieces[i] = products(pieces[i]!);
  const names = pieces.length === 3 ? ["x", "y", "z"] : ["x", "y"];
  for (const piece of pieces) if (!SafeFormula.make(piece, names)) return null;
  return pieces;
}

/** The components of F = P i + Q j + R k (the unit vectors with or without hats or arrows); a missing one is 0. */
function unitVectorField(plain: string): string[] | null {
  const head = /\b[FGv]\s*(?:\(\s*x\s*,\s*y(?:\s*,\s*z)?\s*\))?\s*=\s*/.exec(plain);
  if (!head) return null;
  const rest = plain
    .slice(head.index + head[0].length)
    .replace(/\\(?:hat|vec|mathbf|boldsymbol)\s*\{\s*([ijk])\s*\}/g, " $1 ")
    .replace(/\\(?:hat|vec)\s+([ijk])/g, " $1 ")
    .normalize("NFD")
    .replace(/([ijk])[\u0302\u20d7]/g, "$1")
    .replace(/[\u{1d422}\u{1d423}\u{1d424}]/gu, (c) => "ijk"[c.codePointAt(0)! - 0x1d422]!)
    .normalize("NFC");
  const end =
    /[;]|[.](?:\s|$)|,\s*(?=[a-zà-ú]{2})|\s(?:e|and|sobre|atraves|através|through|across|onde|where|no|na|em|on|over|ao|along|ate|até)\s|$/iu.exec(
      rest,
    );
  const expression = rest.slice(0, end?.index ?? rest.length).replace(/[\s,.:]+$/, "");
  const marks = [...expression.matchAll(/(?<![a-wA-Z])([ijk])(?![a-z(])/g)];
  if (marks.length < 2) return null;
  const components: Record<string, string> = {};
  let from = 0;
  for (const mark of marks) {
    const unit = mark[1]!;
    if (components[unit] !== undefined) return null;
    let coefficient = expression.slice(from, mark.index).trim().replace(/\*$/, "").trim();
    if (/^[+-]?$/.test(coefficient)) coefficient += "1";
    components[unit] = coefficient.replace(/^\+\s*/, "").replace(/^-\s+/, "-");
    from = mark.index! + 1;
  }
  if (expression.slice(from).trim()) return null;
  const three = components.k !== undefined || head[0].includes("z") || /z/.test(Object.values(components).join(" "));
  const order = three ? ["i", "j", "k"] : ["i", "j"];
  return order.map((unit) => components[unit] ?? "0");
}

/** ∮ P dx + Q dy written out, for Green. */
function lineIntegral(text: string): string[] | null {
  const plain = plainMath(text);
  const match = /∮\s*(?:_?\s*\w+)?\s*\(?(.+?)\)?\s*dx\s*\+\s*\(?(.+?)\)?\s*dy/.exec(plain);
  if (!match) return null;
  const pieces = [match[1]!.trim(), match[2]!.trim()];
  return pieces.every((piece) => SafeFormula.make(piece, ["x", "y"])) ? pieces : null;
}

/** The radius of the disk or circle x² + y² ≤ r² (not a sphere). */
export function diskRadius(text: string): number | null {
  const match = /x\s*\^?\s*2\s*\+\s*y\s*\^?\s*2\s*(?:<=|<|=)\s*(\d+(?:[.,]\d+)?)(?!\s*[+\-*/^]\s*[a-z(])/.exec(
    plainMath(text),
  );
  if (!match) return null;
  const value = Number(match[1]!.replace(",", "."));
  return value > 0 ? Math.sqrt(value) : null;
}

/** The radius of the sphere x² + y² + z² = r². */
export function sphereRadius(text: string): number | null {
  const match = /x\s*\^?\s*2\s*\+\s*y\s*\^?\s*2\s*\+\s*z\s*\^?\s*2\s*(?:<=|<|=)\s*(\d+(?:[.,]\d+)?)/.exec(
    plainMath(text),
  );
  if (!match) return null;
  const value = Number(match[1]!.replace(",", "."));
  return value > 0 ? Math.sqrt(value) : null;
}

/** k for the plane z = k·x the disk lies on (0 for z = 0 or the xy plane); null when the statement names no such
 * plane. */
export function planeTilt(text: string): number | null {
  const plain = plainMath(text);
  if (/plano\s+(?:xy|xoy)\b|\bxy[- ]plane\b|plane\s+z\s*=\s*0\b/i.test(plain)) return 0;
  const match = /\bz\s*=\s*([-+0-9.,x*/ ]+?)(?=\s*(?:[,;)]|\s(?:e|and|com|with|no|in|,)\b|\.\s|\.?$))/.exec(plain);
  if (!match) return null;
  const formula = SafeFormula.make(match[1]!.replace(/(\d),(\d)/g, "$1.$2"), ["x"]);
  if (!formula) return null;
  const f = (x: number) => formula.value({ x });
  const k = f(1) - f(0);
  if (Math.abs(f(0)) > 1e-12 || Math.abs(f(2) - 2 * f(1)) > 1e-12 || !(Math.abs(k) <= 1)) return null;
  return k;
}

/** a and b when F = (−a y + b x, a x + b y, b z), the field the Stokes and Gauss figures draw. */
export function rotationExpansion(components: string[]): { a: number; b: number } | null {
  if (components.length !== 3) return null;
  const formulas = components.map((c) => SafeFormula.make(c, ["x", "y", "z"]));
  if (formulas.some((f) => !f)) return null;
  const F = (x: number, y: number, z: number) => formulas.map((f) => f!.value({ x, y, z }));
  const [b, a] = F(1, 0, 0);
  if (b === undefined || a === undefined || !Number.isFinite(a) || !Number.isFinite(b)) return null;
  for (const [x, y, z] of [
    [0.3, -0.7, 0.4],
    [1.2, 0.5, -0.9],
    [-0.4, 0.8, 1.1],
    [0, 0, 2],
  ] as const) {
    const expected = [-a * y + b * x, a * x + b * y, b * z];
    const got = F(x, y, z);
    if (got.some((v, i) => !(Math.abs(v - expected[i]!) <= 1e-9 * Math.max(1, Math.abs(expected[i]!))))) return null;
  }
  return Math.abs(a) <= 3 && Math.abs(b) <= 3 ? { a: a + 0, b: b + 0 } : null;
}

/** A point named in the statement: "no ponto (1, 1, 1)", "P(1, 2, 0)". */
function statedPoint(text: string): number[] | null {
  const match =
    /(?:ponto|point|\bP)\s*(?:P\s*)?=?\s*\(\s*(-?\d+(?:\.\d+)?)\s*[,;]\s*(-?\d+(?:\.\d+)?)\s*[,;]\s*(-?\d+(?:\.\d+)?)\s*\)/i.exec(
      plainMath(text),
    );
  return match ? [Number(match[1]), Number(match[2]), Number(match[3])] : null;
}

/** x = x(u, v) and y = y(u, v) of a change of variables. */
function statedChange(text: string): { x: string; y: string } | null {
  const plain = plainMath(text);
  const match =
    /\bx\s*=\s*([^,;=]+?)\s*(?:,|;|\be\b|\band\b)\s*y\s*=\s*([^,;=]+?)(?=\s*(?:[,;)]|\.\s|\.?$|\s(?:e|and|com|with)\b))/.exec(
      plain,
    );
  if (!match) return null;
  const x = match[1]!.trim(),
    y = match[2]!.trim();
  const fx = SafeFormula.make(x, ["u", "v"]),
    fy = SafeFormula.make(y, ["u", "v"]);
  if (!fx || !fy) return null;
  // Both old variables must appear: a map in u only is not a change of variables of the plane.
  const uses = (name: string) => new RegExp(`\\b${name}\\b|\\d${name}\\b`).test(x + " " + y);
  return uses("u") && uses("v") ? { x, y } : null;
}

const containsAny = (text: string, words: string[]) => words.some((word) => text.includes(word));

const NUMBER = String.raw`-?\d+(?:[.,]\d+)?`;
const toNumber = (text: string) => Number(text.replace(",", "."));

/** a ≤ name ≤ b, or [a, b] for name in a product of intervals. */
function statedRange(plain: string, name: string): [number, number] | null {
  const match = new RegExp(String.raw`(${NUMBER})\s*<=?\s*${name}\s*<=?\s*(${NUMBER})`).exec(plain);
  if (match) return [toNumber(match[1]!), toNumber(match[2]!)];
  return null;
}

/** [a, b] × [c, d] (× [e, f]) as written; plainMath turns × into "*". */
function statedBox(plain: string): number[][] | null {
  const interval = String.raw`\[\s*(${NUMBER})\s*[,;]\s*(${NUMBER})\s*\]`;
  const three = new RegExp(`${interval}\\s*\\*\\s*${interval}\\s*\\*\\s*${interval}`).exec(plain);
  if (three) return [0, 2, 4].map((i) => [toNumber(three[i + 1]!), toNumber(three[i + 2]!)]);
  const cube = new RegExp(`${interval}\\s*\\^\\s*3`).exec(plain);
  if (cube) return [0, 1, 2].map(() => [toNumber(cube[1]!), toNumber(cube[2]!)]);
  const two = new RegExp(`${interval}\\s*\\*\\s*${interval}`).exec(plain);
  if (two) return [0, 2].map((i) => [toNumber(two[i + 1]!), toNumber(two[i + 2]!)]);
  return null;
}

/** z = f(x, y) written in the statement, as a formula, when f is c + k(x² + y²) or k√(x² + y²). */
function statedGraph(plain: string): { kind: "paraboloid"; c: number; k: number } | { kind: "cone"; k: number } | null {
  for (const match of plain.matchAll(
    /\bz\s*=\s*([^,;=<>]+?)(?=\s*(?:[,;]|<|>|\.\s|\.?$|\s(?:e|and|com|with|no|na|para|for|entre|between|acima|abaixo|above|below|limitad|bounded|cortad|cut|sobre|over)\b))/g,
  )) {
    const formula = SafeFormula.make(products(match[1]!.replace(/√\s*\(/g, "sqrt(").replace(/(\d),(\d)/g, "$1.$2")), [
      "x",
      "y",
    ]);
    if (!formula) continue;
    const f = (x: number, y: number) => formula.value({ x, y });
    const c = f(0, 0);
    const k = f(1, 0) - c;
    if (![c, k].every(Number.isFinite) || Math.abs(k) < 1e-9) continue;
    const near = (a: number, b: number) => Math.abs(a - b) <= 1e-9 * Math.max(1, Math.abs(b));
    if (
      [
        [0, 1, 1],
        [2, 0, 4],
        [1, 1, 2],
        [-1.5, 0.5, 2.5],
      ].every(([x, y, m]) => near(f(x!, y!), c + k * m!))
    )
      return { kind: "paraboloid", c: c + 0, k };
    if (
      near(c, 0) &&
      [
        [0, 1, 1],
        [3, 4, 5],
        [1, 1, Math.SQRT2],
      ].every(([x, y, m]) => near(f(x!, y!), k * m!)) &&
      k > 0
    )
      return { kind: "cone", k };
  }
  return null;
}

/** The plane z = h, z ≥ h or z ≤ h that cuts a graph, other than the graph itself. */
function statedHeight(plain: string, folded: string): number | null {
  const bound = new RegExp(String.raw`\bz\s*(?:<=|>=|<|>)\s*(${NUMBER})(?![\d.]|\s*[-+*/^]\s*[a-z(])`).exec(plain);
  if (bound) return toNumber(bound[1]!);
  const range = statedRange(plain, "z");
  if (range) return Math.abs(range[0]) > Math.abs(range[1]) ? range[0] : range[1];
  const plane = new RegExp(String.raw`(?:plano|plane)\s+z\s*=\s*(${NUMBER})(?![\d.]|\s*[-+*/^]\s*[a-z(])`).exec(plain);
  if (plane) return toNumber(plane[1]!);
  return /plano\s+(?:xy|xoy)\b|\bxy[- ]plane\b/.test(folded) ? 0 : null;
}

/** The plane x/a + y/b + z/c = 1 (or p x + q y + r z = d with p, q, r, d > 0) of a first-octant triangle. */
function statedPlane(plain: string): { a: number; b: number; c: number } | null {
  let formula: SafeFormula | null = null;
  let d = NaN;
  for (const match of products(plain).matchAll(/((?:[-+*/.\d ^]|(?<![a-z])[xyz](?![a-z]))+)=\s*(\d+(?:[.,]\d+)?)/g)) {
    const left = match[1]!.trim().replace(/(\d)\s*([xyz])/g, "$1*$2");
    if (!["x", "y", "z"].every((name) => left.includes(name))) continue;
    formula = SafeFormula.make(left, ["x", "y", "z"]);
    d = toNumber(match[2]!);
    if (formula) break;
  }
  if (!formula || !(d > 0)) return null;
  const g = (x: number, y: number, z: number) => formula.value({ x, y, z });
  const [p, q, r] = [g(1, 0, 0), g(0, 1, 0), g(0, 0, 1)].map((v) => v - g(0, 0, 0));
  if (Math.abs(g(0, 0, 0)) > 1e-12 || Math.abs(g(1, 2, 3) - (p! + 2 * q! + 3 * r!)) > 1e-9) return null;
  if (!(p! > 0 && q! > 0 && r! > 0)) return null;
  const round = (v: number) => Math.round(v * 1e6) / 1e6;
  return { a: round(d / p!), b: round(d / q!), c: round(d / r!) };
}

/** A surface of space named in the statement, as the params of the surface figure; null when none is read. */
export function statedSurface(text: string): Record<string, PremadeValue> | null {
  const plain = plainMath(text);
  const folded = fold(text);
  const closedWords = containsAny(folded, [
    "fechad",
    "closed",
    "solido",
    "solid",
    "limitad",
    "bounded",
    "tampa",
    "inclui as bases",
    "including the base",
    "gauss",
    "divergencia",
    "divergence",
  ]);
  const sphere = sphereRadius(text);
  if (sphere !== null) {
    const half =
      containsAny(folded, ["hemisferio", "hemisphere", "semiesfera", "superior", "upper"]) ||
      /z\s*>=\s*0\b/.test(plain);
    if (!half) return { surface: "sphere", r: sphere };
    return { surface: "hemisphere", r: sphere, closed: closedWords ? 1 : 0 };
  }
  if (containsAny(folded, ["cilindro", "cylinder"])) {
    const r = diskRadius(text);
    const z = statedRange(plain, "z");
    if (r !== null && z && z[1] > z[0])
      return { surface: "cylinder", r, z0: z[0], h: z[1] - z[0], closed: closedWords ? 1 : 0 };
  }
  if (containsAny(folded, ["cubo", "cube", "caixa", "box", "paralelepipedo", "parallelepiped"])) {
    const intervals = statedBox(plain);
    const x = intervals?.[0] ?? statedRange(plain, "x");
    const y = intervals?.[1] ?? statedRange(plain, "y");
    const z = intervals?.[2] ?? statedRange(plain, "z");
    if (x && y && z) return { surface: "box", x0: x[0], x1: x[1], y0: y[0], y1: y[1], z0: z[0], z1: z[1] };
    const side = new RegExp(
      String.raw`(?:lado|aresta|side|edge)\s*(?:de\s*|of\s*)?(?:comprimento\s*|length\s*)?(${NUMBER})`,
    ).exec(folded);
    const unit = containsAny(folded, ["cubo unitario", "unit cube"]);
    if (side || unit) {
      const a = side ? toNumber(side[1]!) : 1;
      return { surface: "box", x0: 0, x1: a, y0: 0, y1: a, z0: 0, z1: a };
    }
  }
  const graph = statedGraph(plain);
  if (graph?.kind === "paraboloid") {
    const bound = statedHeight(plain, folded) ?? (graph.k < 0 && graph.c > 0 ? 0 : null);
    if (bound !== null) return { surface: "paraboloid", c: graph.c, k: graph.k, bound, closed: closedWords ? 1 : 0 };
  }
  if (graph?.kind === "cone") {
    const h = statedHeight(plain, folded);
    if (h !== null && h > 0) return { surface: "cone", k: graph.k, h, closed: closedWords ? 1 : 0 };
  }
  if (containsAny(folded, ["primeiro octante", "first octant", "triangul", "tetraedro", "tetrahedron"])) {
    const plane = statedPlane(plain);
    if (plane)
      return {
        surface: "triangle",
        ...plane,
        closed: containsAny(folded, ["tetraedro", "tetrahedron"]) || closedWords ? 1 : 0,
      };
  }
  return null;
}

/** The region of a Green question that is not a circle: a rectangle or a triangle. */
function statedRegion(text: string): Record<string, PremadeValue> | null {
  const plain = plainMath(text);
  const folded = fold(text);
  const point = String.raw`\(\s*(${NUMBER})\s*[,;]\s*(${NUMBER})\s*\)`;
  if (containsAny(folded, ["triangulo", "triangle"])) {
    const points = [...plain.matchAll(new RegExp(point, "g"))].slice(0, 3);
    if (points.length === 3)
      return { region: "triangle", vertices: points.flatMap((m) => [toNumber(m[1]!), toNumber(m[2]!)]) };
  }
  const intervals = statedBox(plain);
  const x = intervals?.length === 2 ? intervals[0] : statedRange(plain, "x");
  const y = intervals?.length === 2 ? intervals[1] : statedRange(plain, "y");
  if (x && y && containsAny(folded, ["retangul", "rectang", "quadrado", "square", "regiao", "region", "[", "<="]))
    return { region: "rectangle", x0: x[0], x1: x[1], y0: y[0], y1: y[1] };
  return null;
}

/** The app's figure for this statement, or null when nothing in it matches a figure exactly. */
export function statementFigure(text: string): PremadeFigure | null {
  const folded = fold(text);
  const make = (type: string, params: Record<string, PremadeValue>): PremadeFigure => ({ type, params });
  const field = statedField(text);
  const stokesWords = containsAny(folded, ["stokes", "rotacional", "curl", "circulacao", "circulation"]);
  const fluxWords = containsAny(folded, ["fluxo", "flux", "gauss", "divergencia", "divergence"]);

  if (field?.length === 3) {
    const fit = rotationExpansion(field);
    const sphere = sphereRadius(text);
    const disk = diskRadius(text);
    if (fit && sphere !== null && fluxWords && !stokesWords && sphere >= 0.25 && sphere <= 3)
      return make("gaussTheorem", { rotation: fit.a, expansion: fit.b, radius: sphere });
    if (fit && disk !== null && disk >= 0.25 && disk <= 3 && (stokesWords || fluxWords)) {
      const tilt = planeTilt(text);
      if (tilt !== null) {
        const down = /\(\s*0\s*[,;]\s*0\s*[,;]\s*-\s*1\s*\)|para baixo|downward/.test(plainMath(folded));
        return make("stokesTheorem", {
          rotation: fit.a,
          expansion: fit.b,
          radius: disk,
          tilt,
          orientation: down ? -1 : 1,
        });
      }
    }
    // Any other surface the figure knows, with the theorem the words name.
    const surface = stokesWords || fluxWords ? statedSurface(text) : null;
    if (surface) {
      const gauss = containsAny(folded, ["gauss", "divergencia", "divergence"]);
      const mode = stokesWords && !gauss ? "stokes" : gauss || surface.closed === 1 ? "gauss" : "flux";
      const [P, Q, R] = field;
      // Stokes is about the open surface and its edge, even when the words also name the plane that closes it.
      return make("surfaceFlux", {
        P: P!,
        Q: Q!,
        R: R!,
        mode,
        ...surface,
        ...(mode === "stokes" ? { closed: 0 } : {}),
      });
    }
    // Any other field of space, when the question is about the field: its arrows, a field line, div and rot.
    if (
      stokesWords ||
      fluxWords ||
      containsAny(folded, ["campo vetorial", "campo vectorial", "vector field", "linha de campo", "field line"])
    ) {
      const point = statedPoint(text) ?? [1, 0.5, 0.5];
      const bound = Math.max(2, Math.ceil(Math.max(...point.map(Math.abs))));
      if (bound <= 5)
        return make("vectorField3D", {
          P: field[0]!,
          Q: field[1]!,
          R: field[2]!,
          x: point[0]!,
          y: point[1]!,
          z: point[2]!,
          bound,
        });
    }
  }

  // Green on a circle centred at the origin, a rectangle or a triangle.
  const plane = field?.length === 2 ? field : lineIntegral(text);
  if (plane && (folded.includes("green") || text.includes("∮"))) {
    const clockwise = containsAny(folded, ["sentido horario", "clockwise", "sentido negativo"]);
    const orientation = clockwise ? -1 : 1;
    const circle = diskRadius(text);
    if (circle !== null && circle >= 0.25 && circle <= 4)
      return make("greenTheorem", { P: plane[0]!, Q: plane[1]!, radius: circle, orientation });
    const region = statedRegion(text);
    if (region) return make("greenTheorem", { P: plane[0]!, Q: plane[1]!, ...region, orientation });
  }

  // A change of variables in a double integral.
  const doubleIntegral = containsAny(folded, [
    "integral duplo",
    "integral dupla",
    "integrais duplos",
    "double integral",
    "∬",
  ]);
  if (containsAny(folded, ["jacobiano", "jacobian", "mudanca de variave", "change of variables"]) || doubleIntegral) {
    const change = statedChange(text);
    if (change) return make("jacobianMap", { x: change.x, y: change.y, u0: 0.5, v0: 0.5, du: 0.5, dv: 0.5 });
    if (doubleIntegral && containsAny(folded, ["coordenadas polares", "polar coordinates"]))
      return make("jacobianMap", { map: "polar", u0: 1.5, v0: 0.6, du: 0.5, dv: 0.4 });
  }
  return null;
}
