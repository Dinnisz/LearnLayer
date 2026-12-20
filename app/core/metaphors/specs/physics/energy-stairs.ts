import { ramp, mix } from "../../motion";
// OpenStax UP3 §6.2
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "energy-stairs",
  version: 1,
  tier: "Q",
  source: "OpenStax UP3 §6.2",
  titleKey: "metaphor.energy-stairs.title",
  areas: ["physicsChemistry", "physics"],
  concepts: ["quantized-levels", "emission", "absorption", "photon-energy", "ionization", "hydrogen-series"],
  triggers: {
    pt: ["balmer", "lyman", "níveis de energia", "espetro de emissão", "transição eletrónica"],
    en: ["balmer", "lyman", "energy levels", "hydrogen spectrum"],
  },
  antiTriggers: { pt: ["orbital", "ligações químicas"], en: ["orbital", "chemical bonds"] },
  holds: ["Hydrogen spectrum"],
  neverFor: ["orbital,chemical bonds"],
  parts: [
    { id: "electron", labelKey: "metaphor.energy-stairs.electron.thing", standsFor: "Electron" },
    { id: "photon", labelKey: "metaphor.energy-stairs.photon.thing", standsFor: "Wavelength" },
    { id: "shelf1", labelKey: "metaphor.energy-stairs.shelf1.thing", standsFor: "Level" },
    { id: "top", labelKey: "metaphor.energy-stairs.top.thing", standsFor: "Ionisation" },
    { id: "energyAxis", labelKey: "metaphor.energy-stairs.energyAxis.thing", standsFor: "Gap" },
    { id: "shelf2", labelKey: "metaphor.energy-stairs.shelf2.thing", standsFor: "Level" },
    { id: "shelf3", labelKey: "metaphor.energy-stairs.shelf3.thing", standsFor: "Level" },
    { id: "shelf4", labelKey: "metaphor.energy-stairs.shelf4.thing", standsFor: "Level" },
    { id: "shelf5", labelKey: "metaphor.energy-stairs.shelf5.thing", standsFor: "Level" },
    { id: "shelf6", labelKey: "metaphor.energy-stairs.shelf6.thing", standsFor: "Level" },
  ],
  mapping: [
    {
      thingKey: "metaphor.energy-stairs.electron.thing",
      conceptKey: "metaphor.energy-stairs.electron.concept",
      param: null,
    },
    {
      thingKey: "metaphor.energy-stairs.photon.thing",
      conceptKey: "metaphor.energy-stairs.photon.concept",
      param: "wavelength",
    },
    {
      thingKey: "metaphor.energy-stairs.shelf1.thing",
      conceptKey: "metaphor.energy-stairs.shelf1.concept",
      param: null,
    },
    { thingKey: "metaphor.energy-stairs.top.thing", conceptKey: "metaphor.energy-stairs.top.concept", param: null },
    {
      thingKey: "metaphor.energy-stairs.energyAxis.thing",
      conceptKey: "metaphor.energy-stairs.energyAxis.concept",
      param: "delta",
    },
  ],
  breaks: [
    { id: "not-a-place", text: "Energy is not a location", cardKey: "metaphor.energy-stairs.breaks.not-a-place.card" },
    {
      id: "no-climbing",
      text: "No intermediate bound states",
      cardKey: "metaphor.energy-stairs.breaks.no-climbing.card",
    },
    {
      id: "hydrogen-only",
      text: "The formula applies to hydrogen",
      cardKey: "metaphor.energy-stairs.breaks.hydrogen-only.card",
    },
  ],
  variants: ["hydrogen"],
  actions: [
    {
      id: "emit",
      phases: [0, 0.2, 0.48, 0.73, 1],
      camera: { focus: "electron", dolly: 0.085, orbit: 5 },
      shows: "emit",
      sets: ["from", "to"],
      seconds: 3,
    },
    {
      id: "absorb",
      phases: [0, 0.32, 0.48, 0.75, 1],
      camera: { focus: "electron", dolly: 0.085, orbit: 5 },
      shows: "absorb",
      sets: ["from", "to"],
      seconds: 3,
    },
    {
      id: "ionize",
      camera: { focus: "electron", dolly: 0.085, orbit: 5 },
      shows: "ionize",
      sets: ["from", "to"],
      seconds: 3,
    },
    {
      id: "compareJumps",
      phases: [0, 0.25, 0.48, 0.65, 0.82, 1],
      camera: { focus: "electron", dolly: 0.085, orbit: 5 },
      shows: "compare jumps",
      sets: ["from", "to"],
      seconds: 3,
    },
  ],
  params: {
    from: param("count", "", "ni", 3, 1, 6, false),
    to: param("count", "", "nf", 2, 1, 6, false),
    delta: param("energy", "eV", "ΔE", 0, 0, 1e30, true),
    wavelength: param("wavelength", "nm", "λ", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => {
    const delta = 13.6 * Math.abs(1 / v.from ** 2 - 1 / v.to ** 2);
    return { delta, wavelength: 1239.841984 / delta };
  },
  ...compose((state, a, u) => {
    const v = state.values;
    const level = (n: number) => 1.4 - 3 / n ** 2,
      start = a === "absorb" ? Math.min(v.from, v.to) : v.from,
      end = a === "absorb" ? Math.max(v.from, v.to) : v.to,
      incoming = a === "absorb",
      jump = incoming ? ramp(u, 0.43, 0.8) : ramp(u, 0.13, 0.48),
      y = mix(level(start), a === "ionize" ? 2 : level(end), jump);
    return [
      p("electron", "sphere", -0.45, y + 0.12, 0.53, 0.21),
      p(
        "photon",
        "photon",
        0.32 + 1.85 * (incoming ? 1 - ramp(u, 0, 0.48) : ramp(u, 0.43, 0.92)),
        y - 0.24,
        0.42,
        0.71,
        0,
        incoming ? 1 - ramp(u, 0.4, 0.55) : ramp(u, 0.38, 0.54),
        { focused: true, label: u < 1 && v.wavelength ? Math.round(v.wavelength) + " nm" : undefined },
      ),
      ...seq(6, (i) => p("shelf" + (i + 1), "block", -0.55, level(i + 1), 0, [1.52, 0.022, 0.65])),
      p("top", "block", -0.55, 1.4, 0, [1.65, 0.025, 0.78]),
      p("energyAxis", "arrow", -1.92, -0.1, 0, 2, pi / 2),
      p(
        "electron.cueSecond",
        "sphere",
        0.76,
        mix(level(start), level(1), ramp(u, 0.24, 0.53)),
        0.44,
        0.2,
        0,
        a === "compareJumps" ? ramp(u, 0, 0.14) * (1 - ramp(u, 0.83, 1)) : 0,
      ),
      p(
        "photon.second",
        "photon",
        1.65 * (a ? ramp(u, 0.51, 0.92) : 1),
        -1,
        0,
        0.44,
        0,
        a === "compareJumps" ? ramp(u, 0.47, 0.63) : 0,
      ),
    ];
  }),
});
