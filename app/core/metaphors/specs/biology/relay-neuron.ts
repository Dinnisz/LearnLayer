import { pulse, stepTime } from "../../motion";
// OpenStax Biology 2e
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "relay-neuron",
  version: 1,
  tier: "I",
  source: "OpenStax Biology 2e",
  titleKey: "metaphor.relay-neuron.title",
  areas: ["biologyGeology", "biology"],
  concepts: ["relay-neuron"],
  triggers: {
    pt: ["sinapse", "neurónio", "impulso nervoso", "neurotransmissores"],
    en: ["synapse", "neuron", "nerve impulse", "neurotransmitter"],
  },
  antiTriggers: { pt: ["milivolts", "mv"], en: ["millivolts", "mv"] },
  holds: ["Neural transmission"],
  neverFor: ["millivolts,mv"],
  parts: [
    { id: "baton", labelKey: "metaphor.relay-neuron.baton.thing", standsFor: "Signal" },
    { id: "runners", labelKey: "metaphor.relay-neuron.runners.thing", standsFor: "Neurons" },
    { id: "gap", labelKey: "metaphor.relay-neuron.gap.thing", standsFor: "Synapse" },
  ],
  mapping: [
    { thingKey: "metaphor.relay-neuron.baton.thing", conceptKey: "metaphor.relay-neuron.baton.concept", param: null },
    {
      thingKey: "metaphor.relay-neuron.runners.thing",
      conceptKey: "metaphor.relay-neuron.runners.concept",
      param: null,
    },
    { thingKey: "metaphor.relay-neuron.gap.thing", conceptKey: "metaphor.relay-neuron.gap.concept", param: null },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Chemical synapses use neurotransmitters.",
      cardKey: "metaphor.relay-neuron.breaks.bound-1.card",
    },
    { id: "bound-2", text: "Neurons have a refractory period.", cardKey: "metaphor.relay-neuron.breaks.bound-2.card" },
  ],
  variants: ["standard"],
  actions: [{ id: "relay", camera: { focus: "baton", dolly: 0.085, orbit: 5 }, shows: "relay", sets: [], seconds: 3 }],
  params: {},
  calculate: (_v, _mode) => ({}),
  ...compose((_state, _a, u) => {
    return [
      ...seq(3, (i) => p("runners." + i, "person", i * 1.74 - 1.74, 0, 0, 1.35, 0, true, { pose: "walk" })),
      p("baton", "card", 3.42 * stepTime(u, 2) - 1.71, 0.56 + 0.39 * pulse((2 * u) % 1), 0.58, 0.47),
      p("gap", "river", 0.83, -1, 0, [0.41, 0.84, 1.71], [0, pi / 2, 0]),
    ];
  }),
});
