import { ramp } from "../../motion";
// OpenStax Writing Guide / IAVE Português e História
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

/** The point a fraction `s` of the way from the joined tributaries, down the river and along one delta arm. */
function along(s: number, side: number): [number, number] {
  const path: [number, number][] = [
    [-1, 0],
    [0.9, 0],
    [1.25, 0.15 * side],
    [2.2, 0.77 * side],
  ];
  const lengths = path.slice(1).map(([x, y], i) => Math.hypot(x - path[i][0], y - path[i][1]));
  let left = s * lengths.reduce((a, b) => a + b, 0);
  for (let i = 0; i < lengths.length; i++) {
    if (left <= lengths[i] || i === lengths.length - 1) {
      const k = Math.min(1, left / lengths[i]);
      return [path[i][0] + (path[i + 1][0] - path[i][0]) * k, path[i][1] + (path[i + 1][1] - path[i][1]) * k];
    }
    left -= lengths[i];
  }
  return path[path.length - 1];
}

export default spec({
  id: "river-causes-history",
  version: 1,
  tier: "I",
  source: "OpenStax Writing Guide / IAVE Português e História",
  titleKey: "metaphor.river-causes-history.title",
  areas: ["reading", "text"],
  concepts: ["river-causes-history"],
  triggers: {
    pt: ["causas e consequências", "multicausalidade", "causas da", "causas do"],
    en: ["causes and consequences", "multiple causes", "causes of"],
  },
  antiTriggers: { pt: ["cronologia"], en: ["chronology"] },
  holds: ["Multiple historical causes"],
  neverFor: ["chronology"],
  parts: [
    { id: "tributary", labelKey: "metaphor.river-causes-history.tributary.thing", standsFor: "Causes" },
    { id: "river", labelKey: "metaphor.river-causes-history.river.thing", standsFor: "Event" },
    { id: "delta", labelKey: "metaphor.river-causes-history.delta.thing", standsFor: "Consequences" },
  ],
  mapping: [
    {
      thingKey: "metaphor.river-causes-history.tributary.thing",
      conceptKey: "metaphor.river-causes-history.tributary.concept",
      param: null,
    },
    {
      thingKey: "metaphor.river-causes-history.river.thing",
      conceptKey: "metaphor.river-causes-history.river.concept",
      param: null,
    },
    {
      thingKey: "metaphor.river-causes-history.delta.thing",
      conceptKey: "metaphor.river-causes-history.delta.concept",
      param: null,
    },
  ],
  breaks: [
    { id: "bound-1", text: "People make choices.", cardKey: "metaphor.river-causes-history.breaks.bound-1.card" },
    {
      id: "bound-2",
      text: "Effects can feed back into causes.",
      cardKey: "metaphor.river-causes-history.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "merge", shows: "merge", sets: [], seconds: 3 }],
  params: {},
  calculate: (_v, _mode) => ({}),
  ...compose((_state, _a, u) => {
    const join = ramp(u, 0, 0.4);
    return [
      p("river", "block", 0, 0, 0, [1.67, 0.42, 0.3]),
      ...seq(4, (i) =>
        p(
          (i < 2 ? "tributary." : "delta.") + i,
          "block",
          i < 2 ? -1.85 : 1.85,
          i % 2 ? 0.54 : -0.54,
          0,
          [1.44, 0.17, 0.22],
          (i < 2 ? 1 : -1) * (i % 2 ? -0.58 : 0.58),
        ),
      ),
      ...seq(2, (i) =>
        p(
          "river.cue" + i,
          "sphere",
          -2.54 + 1.54 * join,
          (i ? 1 : -1) * 0.95 * (1 - join),
          0.19,
          0.18,
          0,
          1 - ramp(u, 0.32, 0.42),
          { focused: true },
        ),
      ),
      // The joined water runs down the river and splits into both arms of the delta: one event, several consequences.
      ...seq(2, (i) => {
        const [x, y] = along(_a ? ramp(u, 0.35, 1) : 0, i ? -1 : 1);
        return p(
          i ? "river.flow.split" : "river.flow",
          "sphere",
          x,
          y,
          0.19,
          i ? 0.16 : 0.19,
          0,
          i ? ramp(u, 0.62, 0.7) : ramp(u, 0.32, 0.42),
          {
            focused: true,
          },
        );
      }),
    ];
  }),
});
