import { greenResult, theorem3DData } from "./animated/vectorTheorems";
import { surfaceFluxData } from "./animated/surfaceFlux";
import { Params } from "./animated/figureCanvas";
import { differentialData } from "./animated/differential";
import type { PremadeFigure } from "./premadeFigure";
import { SafeFormula } from "./solid";

/** Only a labelled scalar result is compared: unrelated numbers in prose are never treated as answers. */
export function labelledScalar(answer: string, label: RegExp): number | null {
  const match = label.exec(answer);
  if (!match?.[1]) return null;
  return (
    SafeFormula.make(
      match[1]
        .trim()
        .replace(/[.,]+$/, "")
        .replace(/(?<=\d),(?=\d)/g, ".")
        .replace(/π/g, "pi"),
      [],
    )?.value({}) ?? null
  );
}
export function figureAnswerAgrees(figure: PremadeFigure | null, answer: string): boolean | null {
  if (!figure) return null;
  let measured: number | null = null;
  let given: number | null = null;
  if (figure.type === "gradientDirectional") {
    measured = differentialData(new Params(figure))?.derivative ?? null;
    given = labelledScalar(
      answer,
      /(?:Dᵤf|D_u\s*f|derivada direcional|directional derivative)\s*=\s*([-+\d.,π*/^() e]+)/iu,
    );
  }
  if (["greenTheorem", "stokesTheorem", "gaussTheorem"].includes(figure.type)) {
    const params = new Params(figure);
    if (figure.type === "greenTheorem") {
      measured = greenResult(params)?.boundary ?? null;
    } else {
      const d = theorem3DData(params);
      measured = (figure.type === "gaussTheorem" ? d?.flux : d?.circulation) ?? null;
    }
    given = labelledScalar(
      answer,
      figure.type === "gaussTheorem"
        ? /(?:fluxo|flux)\s*=\s*([-+\d.,π*/^() e]+)/iu
        : /(?:circulação|circulation)\s*=\s*([-+\d.,π*/^() e]+)/iu,
    );
  }
  if (figure.type === "surfaceFlux") {
    const d = surfaceFluxData(new Params(figure));
    measured = d?.value ?? null;
    given = labelledScalar(
      answer,
      d?.mode === "stokes"
        ? /(?:circulação|circulation)\s*=\s*([-+\d.,π*/^() e]+)/iu
        : /(?:fluxo|flux)\s*=\s*([-+\d.,π*/^() e]+)/iu,
    );
  }
  if (given === null || measured === null || !Number.isFinite(given)) return null;
  return Math.abs(given - measured) <= 0.005 * Math.max(1, Math.abs(measured));
}
