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

/** F = (P, Q) or F = (P, Q, R), as written after "F(x, y, z) =" or "F =". */
export function statedField(text: string): string[] | null {
  const plain = plainMath(text);
  const head = /\b[FGv]\s*(?:\(\s*x\s*,\s*y(?:\s*,\s*z)?\s*\))?\s*=\s*\(/.exec(plain);
  if (!head) return null;
  const pieces = bracketList(plain, head.index + head[0].length);
  if (!pieces || pieces.length < 2 || pieces.length > 3) return null;
  for (let i = 0; i < pieces.length; i++) pieces[i] = products(pieces[i]!);
  const names = pieces.length === 3 ? ["x", "y", "z"] : ["x", "y"];
  for (const piece of pieces) if (!SafeFormula.make(piece, names)) return null;
  return pieces;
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

  // Green on a circle centred at the origin.
  const plane = field?.length === 2 ? field : lineIntegral(text);
  const circle = diskRadius(text);
  if (plane && circle !== null && circle >= 0.25 && circle <= 4 && (folded.includes("green") || text.includes("∮"))) {
    const clockwise = containsAny(folded, ["sentido horario", "clockwise", "sentido negativo"]);
    return make("greenTheorem", { P: plane[0]!, Q: plane[1]!, radius: circle, orientation: clockwise ? -1 : 1 });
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
