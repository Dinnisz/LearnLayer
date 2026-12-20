import { ramp, mix } from "../../motion";
// OpenStax UP2 §6
import { Params } from "../../../illustrations/animated/figureCanvas";
import { surfaceIntegral, surfaceOf } from "../../../illustrations/animated/surfaceFlux";
export function uniformBoxFlux(strength: number) {
  const surface = surfaceOf(new Params({ type: "surfaceFlux", params: { surface: "box", closed: 1 } }))!;
  return surfaceIntegral(surface, () => [0, -strength, 0], 8);
}
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "rain-net",
  version: 1,
  tier: "Q",
  source: "OpenStax UP2 §6",
  titleKey: "metaphor.rain-net.title",
  areas: ["math", "physicsChemistry", "calculus"],
  concepts: ["flux", "flux-angle", "gauss-law", "closed-surface"],
  triggers: {
    pt: ["fluxo elétrico", "fluxo de um campo", "lei de gauss", "superfície fechada", "fluxo magnético"],
    en: ["electric flux", "gauss law", "closed surface", "magnetic flux"],
  },
  antiTriggers: { pt: ["rotacional", "circuito"], en: ["curl", "circuit"] },
  holds: ["Flux through a surface"],
  neverFor: ["curl,circuit"],
  parts: [
    { id: "ring", labelKey: "metaphor.rain-net.ring.thing", standsFor: "Area" },
    { id: "rain", labelKey: "metaphor.rain-net.rain.thing", standsFor: "Field" },
    { id: "normal", labelKey: "metaphor.rain-net.normal.thing", standsFor: "Angle" },
    { id: "box", labelKey: "metaphor.rain-net.box.thing", standsFor: "Flux" },
    { id: "source", labelKey: "metaphor.rain-net.source.thing", standsFor: "Charge" },
  ],
  mapping: [
    { thingKey: "metaphor.rain-net.ring.thing", conceptKey: "metaphor.rain-net.ring.concept", param: "area" },
    { thingKey: "metaphor.rain-net.rain.thing", conceptKey: "metaphor.rain-net.rain.concept", param: "field" },
    { thingKey: "metaphor.rain-net.normal.thing", conceptKey: "metaphor.rain-net.normal.concept", param: "angle" },
    { thingKey: "metaphor.rain-net.box.thing", conceptKey: "metaphor.rain-net.box.concept", param: "flux" },
    { thingKey: "metaphor.rain-net.source.thing", conceptKey: "metaphor.rain-net.source.concept", param: "charge" },
  ],
  breaks: [
    {
      id: "nothing-moves",
      text: "No matter crosses an electric surface",
      cardKey: "metaphor.rain-net.breaks.nothing-moves.card",
    },
    {
      id: "sign-by-normal",
      text: "Orientation determines the sign",
      cardKey: "metaphor.rain-net.breaks.sign-by-normal.card",
    },
    {
      id: "uniform-only",
      text: "Nonuniform fields need integration",
      cardKey: "metaphor.rain-net.breaks.uniform-only.card",
    },
  ],
  variants: ["plane", "flip", "closed"],
  actions: [
    { id: "tilt", shows: "tilt", sets: ["field", "area", "angle", "closed", "charge"], seconds: 3 },
    { id: "flip", shows: "flip", sets: ["field", "area", "angle", "closed", "charge"], seconds: 3 },
    { id: "close", shows: "close", sets: ["field", "area", "angle", "closed", "charge"], seconds: 3 },
    { id: "addSource", shows: "add source", sets: ["field", "area", "angle", "closed", "charge"], seconds: 3 },
  ],
  params: {
    field: param("dimensionless", "N/C", "E", 5, 0, 1e30, false),
    area: param("dimensionless", "m²", "A", 2, 0, 1e30, false),
    angle: param("angle", "°", "θ", 40, 0, 180, false),
    closed: param("count", "", "closed", 0, 0, 1, false),
    charge: param("charge", "C", "q", 0, -1, 1e30, false),
    flux: param("dimensionless", "N·m²/C", "Φ", -1e20, -1e20, 1e30, true),
  },
  calculate: (v, mode) => ({
    flux:
      mode === "closed" || v.closed
        ? v.charge === 0
          ? uniformBoxFlux(v.field)
          : v.charge / 8.8541878128e-12
        : v.field * v.area * Math.cos((v.angle * pi) / 180) * (mode === "flip" ? -1 : 1),
  }),
  ...compose((state, a, u) => {
    const v = state.values;
    const mode = state.variant;
    const closed = mode === "closed" || !!v.closed || a === "close" || a === "addSource",
      theta = ((v.angle * pi) / 180) * (a === "tilt" ? u : 1),
      flip = a === "flip" ? ramp(u, 0.12, 0.76) : Number(mode === "flip"),
      cover = closed ? (a === "close" ? ramp(u, 0.11, 0.73) : 1) : 0,
      source = closed && (v.charge !== 0 || a === "addSource") ? ramp(u, 0.12, 0.55) : 0,
      flow = (i: number) => (u * 0.9 + i * 0.39) % 1;
    return [
      p("ring", "rim", 0, 0, 0, 1.49, [pi / 2, theta, 0], 1 - cover),
      p("normal", "arrow", 0, 0, 0, 1.2, theta - pi / 2 + flip * pi, 1 - cover, {
        label: u < 1 ? (v.field * v.area * Math.cos(theta + pi * flip)).toFixed(1) : undefined,
      }),
      p("box", "block", 0, 0, 0, 1.8, 0, cover, { look: "faint" }),
      p("source", "sphere", 0, 0, 0, 0.4, 0, source),
      ...seq(12, (i) =>
        p(
          "rain." + i,
          "drops",
          ((i % 4) - 1.5) * 0.8,
          1.75 - 3.5 * flow(i),
          Math.floor(i / 4) - 1,
          0.35,
          0,
          u === 1
            ? 1
            : mix(
                ramp(flow(i), 0, 0.09) * (1 - ramp(flow(i), 0.89, 1)) * (a === "addSource" ? 0.22 + 0.78 * source : 1),
                1,
                ramp(u, 0.91, 1),
              ),
          { focused: true },
        ),
      ),
    ];
  }),
});
