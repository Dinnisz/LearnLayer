import { plain, within, type Binding } from "./binding";
import type { MetaphorSpec } from "./types";
import type { Values } from "./spec";

// pdf.js may put a superscript or a subscript on its own baseline.
// Preserve the boundary at the end of a formula: x²+x is not x².
export function formulaText(page: string) {
  return plain(page.replace(/(\bNH|\bR|\bQ)\s+(?=[123ds]\b)/g, "$1").replace(/([xe])\s*\n\s*(?=[2x\d])/g, "$1"))
    .replace(/\bh\s*[·*]\s*c\b/g, "hc")
    .replace(/(\d)\s*[·*]\s*([tx])/g, "$1$2");
}
export function law(page: string) {
  const text = formulaText(page.replace(/(\b[xe])\s*\n\s*(?=[2x\d])/g, "$1").replace(/\n/g, ";"));
  const m = /(?:^|[^\w])([fgvs])\s*\(\s*([xt])\s*\)\s*=\s*(.+?)(?=[;,]|\.(?!\d)|$)/i.exec(text);
  if (!m) return null;
  const rhs = m[3].replace(/\s/g, "");
  if (m[2] === "x")
    return rhs === "x2"
      ? "square"
      : rhs === "ex" || rhs === "exp(x)"
        ? "exp"
        : /^(sin|sen)\(x\)$/.test(rhs)
          ? "sin"
          : null;
  if (m[1] === "v" && rhs === "2t") return "linearSpeed";
  if (m[1] === "s" && rhs === "5t2") return "quadraticPosition";
  return null;
}

type Scale = [factor: number, unit: string];
export function evidence(s: MetaphorSpec, variant: string, question: string, work: string) {
  const text = formulaText(question),
    solution = formulaText(work);
  const v: Values = {},
    units: Record<string, Scale> = {},
    ops: Binding[] = [];
  const bind = (key: string, n: number, display?: Scale) => {
    if (s.params[key] && within(s.params[key], n)) {
      v[key] = n;
      if (display) units[key] = display;
    }
  };
  const number = (re: RegExp) => Number((re.exec(text) ?? re.exec(solution))?.[1]);
  const hc = number(/\bhc\s*=\s*([\d.]+)\s*eV[·* ]*nm/);
  switch (s.id) {
    case "zoom-lens-tangent":
      bind("x", number(/\bx\s*=\s*(-?\d+(?:\.\d+)?)(?![\d.]*\d|[+\-*/\w])/));
      break;
    case "car-prediction-taylor":
      bind("n", number(/(?:grau|degree|ordem|order|n\s*=)\s*(\d+)\b/i));
      bind(
        "x",
        number(variant === "exp" ? /(?:\be|exp\()(-?\d+\.\d+)(?!\d)/ : /\b(?:sin|sen)\(\s*(-?\d+(?:\.\d+)?)\s*\)/),
      );
      break;
    case "speedometer-odometer": {
      // Parse brackets before decimal normalisation ([1,3] also denotes a pair).
      const range =
        /\[\s*(\d+(?:\.\d+)?)\s*[,;]\s*(\d+(?:\.\d+)?)\s*\]/.exec(question + " " + work) ??
        /(?:entre|from)\s*(?:t\s*=\s*)?(\d+(?:\.\d+)?)\s*(?:s\s*)?(?:e|and|to)\s*(?:t\s*=\s*)?(\d+(?:\.\d+)?)(?:\s*(?:s\b|segundos\b)|[.,]|$)/i.exec(
          (text + " " + solution).trimEnd(),
        );
      if (range && +range[2] > +range[1] && !/\bmin(?:utos?)?\b/i.test(text)) {
        bind("a", +range[1]);
        bind("b", +range[2]);
      }
      break;
    }
    case "water-circuit":
      bind("head", number(/(?:pilha|bateria|battery|[UV]\s*=)(?:\s+de)?\s*([\d.]+)\s*V\b/i));
      for (const m of text.matchAll(/\bR([123])\s*=\s*([\d.]+)\s*(k?)Ω/g)) bind("r" + m[1], +m[2] * (m[3] ? 1000 : 1));
      break;
    case "bucket-rate":
      if (variant === "exponential") {
        bind("sourceLevel", number(/(?:pilha de|[UV]\s*=)\s*([\d.]+)\s*V\b/));
        bind("narrowness", number(/(?:resistencia de|R\s*=)\s*([\d.]+)\s*kΩ/) * 1000);
        bind("area", number(/(?:condensador de|C\s*=)\s*([\d.]+)\s*µF/) * 1e-6);
        if (/\binicialmente descarregado\b/.test(text)) bind("level0", 0, [1, "V"]);
        if (/ao fim de uma constante de tempo/.test(text)) bind("tEnd", v.narrowness * v.area);
      } else if (variant === "accumulate" && /L\s*\/\s*min\b/.test(text)) {
        const rate: Scale = [60000, "L/min"],
          litres: Scale = [1000, "L"];
        bind("level0", number(/inicialmente\s+([\d.]+)\s*L\b/) / 1000, litres);
        bind("inflow", number(/entra[^.]*?([\d.]+)\s*L\s*\/\s*min/i) / 60000, rate);
        bind("outflow", number(/sai[^.]*?([\d.]+)\s*L\s*\/\s*min/i) / 60000, rate);
        bind("tEnd", number(/ao fim de\s*([\d.]+)\s*min(?:utos)?\b/) * 60, [1 / 60, "min"]);
        units.rate = rate;
        units.level = litres;
      }
      break;
    case "energy-stairs": {
      const jump = /n\s*=\s*(\d+)\s*para (?:o nivel )?n\s*=\s*(\d+)/.exec(text);
      if (jump) {
        bind("from", +jump[1]);
        bind("to", +jump[2]);
      }
      if (Number.isFinite(hc)) v.hc = hc;
      break;
    }
    case "vending-machine-photoelectric": {
      const wavelength = number(/(?:comprimento de onda|λ\s*=)\s*([\d.]+)\s*nm/);
      bind("W", number(/(?:energia de remocao e|W\s*=)\s*([\d.]+)\s*eV/));
      if (wavelength > 0 && hc > 0) bind("f", hc / wavelength / 4.135667696e-15);
      break;
    }
    case "coin-flip-decay":
      if (/semidesintegracao/.test(text)) {
        const year = 365.25 * 86400;
        bind("N0", number(/contem\s*([\d.]+)\s*g\b/), [1, "g"]);
        bind("T", number(/semidesintegracao e\s*([\d.]+)\s*anos/) * year, [1 / year, "anos"]);
        bind("t", number(/ao fim de\s*([\d.]+)\s*anos/) * year, [1 / year, "anos"]);
        units.N = [1, "g"];
      }
      break;
    case "ice-skaters-push": {
      const pair = /massas ([\d.]+) kg e ([\d.]+) kg/.exec(text);
      const first = /patinador de ([\d.]+) kg [^.]*?([\d.]+) m\/s/.exec(text);
      if (pair && first && pair.slice(1).includes(first[1]) && /estao parados/.test(text)) {
        bind("m1", +first[1]);
        bind("m2", +(pair[1] === first[1] ? pair[2] : pair[1]));
        bind("v", +first[2]);
      }
      break;
    }
    case "balance-scale": {
      const m = /\b(\d*)x\s*([+-])\s*(\d+)\s*=\s*(\d*)x\s*([+-])\s*(\d+)(?![\d.]*\d|[+\-*/\w])/.exec(text);
      if (m) {
        bind("a", +(m[1] || 1));
        bind("b", +(m[2] + m[3]));
        bind("c", +(m[4] || 1));
        bind("d", +(m[5] + m[6]));
      }
      break;
    }
    case "market-stalls": {
      // The same supply with its terms the other way round: «5P + 10», «2P − 10».
      const turned = /\bQs\s*=\s*([\d.]*)P\s*([+-])\s*([\d.]+)(?![\d.]*P)/.exec(text);
      if (turned) {
        bind("d", +(turned[1] || 1));
        bind("c", +(turned[2] + turned[3]));
      }
      for (const [re, a, b] of [
        [/\bQd\s*=\s*([\d.]+)\s*-\s*([\d.]+)P\b/, "a", "b"],
        [/\bQs\s*=\s*([\d.]+)\s*\+\s*([\d.]+)P\b/, "c", "d"],
      ] as const) {
        const m = re.exec(text);
        if (m) {
          bind(a, +m[1]);
          bind(b, +m[2]);
        }
      }
      if (!/€|euros/.test(text)) units.price = [1, ""];
      break;
    }
    case "restaurant-queue":
      if (/inicialmente vazia/.test(text)) {
        const list = /((?:enqueue|push)\(.*?\))\./.exec(text)?.[1];
        if (list)
          for (const op of list.split(/,\s*/)) {
            const m = /^(enqueue|dequeue|push|pop)\((\w*)\)$/.exec(op);
            if (!m) {
              ops.length = 0;
              break;
            }
            ops.push({ param: "ops", symbol: (m[1] + " " + m[2]).trim(), value: null, unit: null });
          }
      }
      break;
  }
  return { v, units, ops };
}
