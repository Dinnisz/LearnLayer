import { phase, ramp, spring } from "../../motion";
// OpenStax UP2 §2
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "particle-box-gas",
  version: 1,
  tier: "Q",

  areas: ["physicsChemistry", "physics"],
  concepts: ["particle-box-gas"],
  triggers: {
    pt: [
      "gases ideais",
      "gás ideal",
      "lei de boyle",
      "lei de charles",
      "pv nrt",
      "pressão do gás",
      "equação de estado",
      "lei dos gases",
      "volume do gás",
      "êmbolo",
      "volume ocupa",
      "gás ocupa",
      "temperatura do gás",
      "compressão do gás",
    ],
    en: ["ideal gas", "boyle", "charles law", "gas pressure", "gas law", "gas occupies"],
  },
  antiTriggers: { pt: ["mudança de fase"], en: ["phase change"] },
  holds: ["Ideal gas law"],
  neverFor: ["phase change"],
  parts: [
    { id: "piston", standsFor: "Pressure" },
    { id: "box", standsFor: "Volume" },
    { id: "gas", standsFor: "Temperature" },
  ],
  mapping: [
    {
      part: "piston",
      param: "P",
    },
    {
      part: "box",
      param: "V",
    },
    {
      part: "gas",
      param: "T",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Fails at high pressure and low temperature.",
    },
    {
      id: "bound-2",
      text: "Only a few particles are drawn.",
    },
  ],
  variants: ["standard"],
  actions: [
    { id: "compress", shows: "compress", sets: ["V", "n", "T"], seconds: 3 },
    // The step that teaches: warmer gas moves faster and pushes the piston back up.
    { id: "heat", shows: "heat the gas", sets: [], seconds: 3 },
    {
      id: "toGraph",
      phases: [0, 0.25, 0.55, 1],
      shows: "the real thing: the p–V graph, where squeezing at the same temperature slides along pV = constant",
      sets: [],
      seconds: 3.5,
      bridge: true,
    },
  ],
  params: {
    V: param("volume", "m³", "V", 0.024, 1e-12, 1e30, false),
    n: param("dimensionless", "mol", "n", 1, 1e-12, 1e30, false),
    T: param("dimensionless", "K", "T", 290, 1e-12, 1e30, false),
    P: param("dimensionless", "Pa", "P", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ P: (v.n * 8.314462618 * v.T) / v.V }),
  ...compose(
    (state, action, raw, linear) => {
      // toGraph: the box fades into a p–V plot. The isotherm p = P V / V' is drawn in dots and a point slides along it
      // from the uncompressed volume (top at 1.18) to the exercise's (top at 0.18), as compress does.
      const graph = action === "toGraph",
        u = graph ? 1 : raw,
        t = graph ? 1 : linear,
        morph = graph ? ramp(raw, 0, 0.25) : 0,
        slide = graph ? ramp(raw, 0.35, 0.9) : 0,
        full = (1.18 + 1.175) / (0.18 + 1.175),
        plot = (s: number) => [-1.5 + (2.9 * (s - 0.5)) / 1.4, -1 + (2 * (1 / s - 1 / 1.9)) / (2 - 1 / 1.9)] as const,
        at = plot(full + (1 - full) * slide);
      const warming = action === "heat";
      const rise = warming ? spring(phase(u, 0.2, 1)) : 0;
      const top = warming ? 0.18 + 0.55 * rise : 1.18 - u,
        // Heated, the particles cover more ground in the same time: they move faster.
        bounce = warming ? t * (0.8 + 1.6 * t) : t * (0.46 + 0.54 * t),
        pressure = spring(phase(u, 0.09, 1));
      const graphParts = [
        p("box.cueAxisV", "arrow", 0, -1.1, 0, [2, 0.45, 0.45], 0, morph),
        p("box.cueAxisP", "arrow", -1.6, 0, 0, [1.4, 0.45, 0.45], Math.PI / 2, morph),
        p("box.cueV", "sphere", 1.75, -1.22, 0, 0.02, 0, morph, { label: "V" }),
        p("box.cueP", "sphere", -1.6, 1.25, 0, 0.02, 0, morph, { label: "p" }),
        ...seq(12, (i) => {
          const [x, y] = plot(0.5 + (i * 1.4) / 11);
          return p(
            "box.cueCurve" + i,
            "sphere",
            x,
            y,
            0,
            0.07,
            0,
            morph * ramp(raw, 0.1 + i * 0.012, 0.25 + i * 0.012),
          );
        }),
        p("piston.cuePoint", "sphere", at[0], at[1], 0.05, 0.2, 0, morph, {
          label: raw < 1 ? Math.round(state.values.P / (full + (1 - full) * slide)) + " Pa" : undefined,
        }),
      ];
      const fade = 1 - morph;
      return [
        ...graphParts,
        // heat: the hob under the box, in the scene's one blue while it warms the gas.
        p("box.cueHeat", "block", 0, -1.33, 0, [2.2, 0.08, 1.4], 0, warming ? ramp(u, 0, 0.15) : 0, { look: "accent" }),
        p("box", "block", 0, 0, 0, [2.7, 2.35, 1.9], 0, fade, { look: "faint" }),
        p("piston.cueGauge", "gauge", 2.21, 0.38, 0, 0.62, 0, warming ? 0 : ramp(u, 0, 0.1) * (1 - ramp(u, 0.9, 1)), {
          label: u < 1 ? Math.round(pressure * state.values.P) + " Pa" : undefined,
        }),
        p(
          "piston.cuePointer",
          "block",
          2.21,
          0.38,
          0.13,
          [0.46, 0.04, 0.04],
          1.6 - 2.6 * pressure,
          warming ? 0 : ramp(u, 0, 0.1) * (1 - ramp(u, 0.9, 1)),
          { focused: true },
        ),
        p("piston", "block", 0, top, 0, [2.68, 0.14, 1.84], 0, fade),
        p("piston.handle", "block", 0, top + 0.61, 0, [0.21, 1, 0.21], 0, fade),
        ...seq(24, (i) =>
          p(
            "gas." + i,
            "sphere",
            1.58 * Math.sin(i * 9 + bounce * 8),
            -1 + (top + 0.76) * Math.abs(Math.cos(i * 13 + bounce * 8)),
            Math.cos(i * 7 + bounce * 9) * 0.86,
            0.18,
            0,
            fade,
          ),
        ),
      ];
    },
    () => ({ yaw: -0.25, pitch: 0.27 }),
  ),
});
