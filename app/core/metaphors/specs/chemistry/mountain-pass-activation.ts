import { ramp, pulse, phase } from "../../motion";
// OpenStax Chemistry 2e §12
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";
import { clamp } from "../../spec";

export default spec({
  id: "mountain-pass-activation",
  version: 1,
  tier: "Q",

  areas: ["physicsChemistry", "chemistry"],
  concepts: ["mountain-pass-activation"],
  triggers: {
    pt: [
      "energia de ativação",
      "catalisador",
      "perfil energético",
      "entalpia de reação",
      "catalisadores",
      "catálise",
      "barreira de energia",
      "complexo ativado",
    ],
    en: ["activation energy", "catalyst", "reaction enthalpy", "energy barrier"],
  },
  antiTriggers: { pt: ["gibbs"], en: ["gibbs"] },
  holds: ["Activation energy and catalysts"],
  neverFor: ["gibbs"],
  parts: [
    { id: "runner", standsFor: "Reaction" },
    { id: "ridge", standsFor: "Barrier" },
    { id: "tunnel", standsFor: "Alternative route" },
    { id: "end", standsFor: "Enthalpy change" },
  ],
  mapping: [
    {
      part: "runner",
      param: null,
    },
    {
      part: "ridge",
      param: "Ea",
    },
    {
      part: "tunnel",
      param: null,
    },
    {
      part: "end",
      param: "delta",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "A catalyst changes neither enthalpy nor equilibrium.",
    },
    {
      id: "bound-2",
      text: "Collisions also require the right orientation.",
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
    {
      id: "warm",
      camera: { focus: "runner", dolly: 0.085, orbit: 5 },
      shows: "warm it instead: the pass stays as high, but more runners have the energy to cross it",
      sets: [],
      seconds: 3.5,
    },
  ],
  params: {
    Ea: param("dimensionless", "kJ/mol", "Ea", 60, 1e-9, 1e30, false),
    delta: param("dimensionless", "kJ/mol", "ΔH", -15, -1e8, 1e30, false),
    reverse: param("dimensionless", "kJ/mol", "Ear", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ reverse: v.Ea - v.delta }),
  ...compose(
    (state, action, raw) => {
      const v = state.values;
      const h = (t: number) => Math.sin(pi * t) * 1.6 - 0.42 + t * clamp(v.delta / v.Ea, -0.7, 0.7);
      // warm: the ridge keeps its height (same Ea). Four runners leave one after another with more energy than in the
      // cold; three clear the top, one rolls back. The catalyst lowers the pass, heat raises the runners.
      const warm = action === "warm",
        u = warm ? 0 : raw,
        energies = [1.25, 0.72, 1.15, 1.35];
      const runners = energies.map((e, i) => {
        const w = phase(raw, 0.08 + i * 0.16, 0.5 + i * 0.16),
          t = e >= 1 ? w : 0.5 * e * Math.sin(pi * w);
        return p(
          "runner.cue" + i,
          "sphere",
          4 * t - 2,
          h(t) + 0.18,
          0.79 - 0.32 * (i + 1),
          0.22,
          0,
          warm ? ramp(raw, 0.04 + i * 0.16, 0.1 + i * 0.16) : 0,
        );
      });
      const lower = ramp(u, 0.32, 0.6),
        x = 0.36 * pulse(u, 0, 0.41) + ramp(u, 0.51, 0.97);
      return [
        ...runners,
        p("runner", "sphere", 4 * x - 2, h(x) - Math.sin(pi * x) * lower + 0.18, 0.79, 0.27),
        p("ridge", "landscape", 0, 0, -0.1, [2, 1 + 0.6 * (1 - lower), 1.08], 0, true, {
          heights: seq(17, () => seq(33, (j) => h(j / 32))),
          look: "structure",
        }),
        // The other way through: two hoops across the lower path, and the reaction runs through both.
        ...[0.34, 0.66].map((t, i) =>
          p(
            i ? "tunnel.1" : "tunnel",
            "rim",
            4 * t - 2,
            h(t) - Math.sin(pi * t) + 0.18,
            0.79,
            0.44,
            [0, pi / 2, 0],
            lower,
          ),
        ),
        p("end", "anchor", 2, h(1), 0.79, 0.4, [pi / 2, 0, 0]),
      ];
    },
    () => ({ yaw: -0.25, pitch: 0.27 }),
  ),
});
