import { ramp, pulse } from "../../motion";
// OpenStax Chemistry 2e §12
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";
import { clamp } from "../../spec";

export default spec({
  id: "mountain-pass-activation",
  version: 1,
  tier: "Q",
  source: "OpenStax Chemistry 2e §12",
  titleKey: "metaphor.mountain-pass-activation.title",
  areas: ["physicsChemistry", "chemistry"],
  concepts: ["mountain-pass-activation"],
  triggers: {
    pt: ["energia de ativação", "catalisador", "perfil energético", "entalpia de reação"],
    en: ["activation energy", "catalyst", "reaction enthalpy"],
  },
  antiTriggers: { pt: ["gibbs"], en: ["gibbs"] },
  holds: ["Activation energy and catalysts"],
  neverFor: ["gibbs"],
  parts: [
    { id: "runner", labelKey: "metaphor.mountain-pass-activation.runner.thing", standsFor: "Reaction" },
    { id: "ridge", labelKey: "metaphor.mountain-pass-activation.ridge.thing", standsFor: "Barrier" },
    { id: "tunnel", labelKey: "metaphor.mountain-pass-activation.tunnel.thing", standsFor: "Alternative route" },
    { id: "end", labelKey: "metaphor.mountain-pass-activation.end.thing", standsFor: "Enthalpy change" },
  ],
  mapping: [
    {
      thingKey: "metaphor.mountain-pass-activation.runner.thing",
      conceptKey: "metaphor.mountain-pass-activation.runner.concept",
      param: null,
    },
    {
      thingKey: "metaphor.mountain-pass-activation.ridge.thing",
      conceptKey: "metaphor.mountain-pass-activation.ridge.concept",
      param: "Ea",
    },
    {
      thingKey: "metaphor.mountain-pass-activation.tunnel.thing",
      conceptKey: "metaphor.mountain-pass-activation.tunnel.concept",
      param: null,
    },
    {
      thingKey: "metaphor.mountain-pass-activation.end.thing",
      conceptKey: "metaphor.mountain-pass-activation.end.concept",
      param: "delta",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "A catalyst changes neither enthalpy nor equilibrium.",
      cardKey: "metaphor.mountain-pass-activation.breaks.bound-1.card",
    },
    {
      id: "bound-2",
      text: "Collisions also require the right orientation.",
      cardKey: "metaphor.mountain-pass-activation.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [
    {
      id: "catalyse",
      phases: [0, 0.29, 0.44, 0.58, 0.7, 1],
      camera: { focus: "runner", dolly: 0.085, orbit: 5 },
      shows: "catalyse",
      sets: ["Ea", "delta"],
      seconds: 3,
    },
  ],
  params: {
    Ea: param("dimensionless", "kJ/mol", "Ea", 60, 1e-9, 1e30, false),
    delta: param("dimensionless", "kJ/mol", "ΔH", -15, -1e8, 1e30, false),
    reverse: param("dimensionless", "kJ/mol", "Ear", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ reverse: v.Ea - v.delta }),
  ...compose((state, _a, u) => {
    const v = state.values;
    const h = (t: number) => Math.sin(pi * t) * 1.6 - 0.42 + t * clamp(v.delta / v.Ea, -0.7, 0.7);
    const lower = ramp(u, 0.32, 0.6),
      x = 0.36 * pulse(u, 0, 0.41) + ramp(u, 0.51, 0.97);
    return [
      p("runner", "sphere", 4 * x - 2, h(x) - Math.sin(pi * x) * lower + 0.18, 0.79, 0.27),
      p("ridge", "landscape", 0, 0, -0.1, [2, 1 + 0.6 * (1 - lower), 1.08], 0, true, {
        heights: seq(17, () => seq(33, (j) => h(j / 32))),
        look: "structure",
      }),
      p("tunnel", "rim", 0, 0.1, 0.79, 0.52, 0, lower),
      p("end", "anchor", 2, h(1), 0.79, 0.4, [pi / 2, 0, 0]),
    ];
  }),
});
