import { stagger, phase, ramp, spring } from "../../motion";
// Earle, Physical Geology 2e
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "car-greenhouse",
  version: 1,
  tier: "I",

  areas: ["biologyGeology", "geology"],
  concepts: ["car-greenhouse"],
  triggers: {
    pt: [
      "efeito de estufa",
      "aquecimento global",
      "gases com efeito de estufa",
      "alterações climáticas",
      "dióxido de carbono na atmosfera",
    ],
    en: ["greenhouse effect", "global warming", "greenhouse", "climate change"],
  },
  antiTriggers: { pt: ["balanço energético", "absorção molecular"], en: ["energy balance", "molecular absorption"] },
  holds: ["Greenhouse warming"],
  neverFor: ["energy balance,molecular absorption"],
  parts: [
    { id: "car", standsFor: "Surface" },
    { id: "sun", standsFor: "Sunlight" },
    { id: "heat", standsFor: "Infrared" },
  ],
  mapping: [
    { part: "car", param: null },
    { part: "sun", param: null },
    { part: "heat", param: null },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Cars inhibit airflow while air absorbs and reemits infrared.",
    },
    { id: "bound-2", text: "The natural effect is essential." },
  ],
  variants: ["standard"],
  actions: [{ id: "warm", shows: "warm", sets: [], seconds: 3 }],
  params: {},
  calculate: (_v, _mode) => ({}),
  ...compose((_state, _a, u) => {
    const lift = spring(phase(u, 0.42, 0.86));
    return [
      p("car", "cart", 0, -0.65, 0, 1.89),
      p("car.roof", "block", -0.18, 0.35, 0, [1.52, 1.03, 1.38], 0, true, { look: "structure" }),
      ...seq(3, (i) =>
        p(
          "sun." + i,
          "arrow",
          -1.98 + i * 0.54,
          1.62 - stagger(i, 3, ramp(u, 0, 0.57), 0.32) * 0.64,
          0.22,
          0.92,
          -0.94,
        ),
      ),
      p("heat.cueTube", "block", 2, 0, 0.17, [0.19, 1.97, 0.2], 0, 1 - ramp(u, 0.88, 1), { look: "faint" }),
      p("heat.cueGauge", "block", 2, lift - 1, 0.17, [0.12, 1.74 * lift, 0.14], 0, 1 - ramp(u, 0.88, 1), {
        focused: true,
      }),
      p("heat", "wave", 0.31, 0.31, 0.71, 0.73, 0, ramp(u, 0.32, 0.72), { focused: true }),
    ];
  }),
});
