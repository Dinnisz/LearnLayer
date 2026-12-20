import { stagger, phase, ramp, spring } from "../../motion";
// Earle, Physical Geology 2e
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "car-greenhouse",
  version: 1,
  tier: "I",
  source: "Earle, Physical Geology 2e",
  titleKey: "metaphor.car-greenhouse.title",
  areas: ["biologyGeology", "geology"],
  concepts: ["car-greenhouse"],
  triggers: { pt: ["efeito de estufa", "aquecimento global"], en: ["greenhouse effect", "global warming"] },
  antiTriggers: { pt: ["balanço energético", "absorção molecular"], en: ["energy balance", "molecular absorption"] },
  holds: ["Greenhouse warming"],
  neverFor: ["energy balance,molecular absorption"],
  parts: [
    { id: "car", labelKey: "metaphor.car-greenhouse.car.thing", standsFor: "Surface" },
    { id: "sun", labelKey: "metaphor.car-greenhouse.sun.thing", standsFor: "Sunlight" },
    { id: "heat", labelKey: "metaphor.car-greenhouse.heat.thing", standsFor: "Infrared" },
  ],
  mapping: [
    { thingKey: "metaphor.car-greenhouse.car.thing", conceptKey: "metaphor.car-greenhouse.car.concept", param: null },
    { thingKey: "metaphor.car-greenhouse.sun.thing", conceptKey: "metaphor.car-greenhouse.sun.concept", param: null },
    { thingKey: "metaphor.car-greenhouse.heat.thing", conceptKey: "metaphor.car-greenhouse.heat.concept", param: null },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Cars inhibit airflow while air absorbs and reemits infrared.",
      cardKey: "metaphor.car-greenhouse.breaks.bound-1.card",
    },
    { id: "bound-2", text: "The natural effect is essential.", cardKey: "metaphor.car-greenhouse.breaks.bound-2.card" },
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
