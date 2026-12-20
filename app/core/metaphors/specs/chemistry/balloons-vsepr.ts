// OpenStax Chemistry 2e §7.6
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";
import { clamp } from "../../spec";
import type { Point } from "../../types";
import { bondAngleArc, moleculeOf, moleculePositions } from "../../../illustrations/molecule";
const reference = (formula: string) => moleculeOf({ premade: { type: "molecule3d", params: { formula } } });
export default spec({
  id: "balloons-vsepr",
  version: 2,
  tier: "E",
  source: "OpenStax Chemistry 2e §7.6",
  titleKey: "metaphor.balloons-vsepr.title",
  areas: ["physicsChemistry", "chemistry"],
  concepts: ["vsepr", "bond-angle", "lone-pair", "molecular-geometry"],
  triggers: {
    pt: ["vsepr", "ângulo de ligação", "geometria molecular", "pares não ligantes"],
    en: ["vsepr", "bond angle", "molecular geometry", "lone pairs"],
  },
  antiTriggers: {
    pt: ["hibridização", "polaridade", "orbitais moleculares"],
    en: ["hybridization", "polarity", "molecular orbitals"],
  },
  holds: ["VSEPR and bond angles"],
  neverFor: ["hybridization,polarity,molecular orbitals"],
  parts: [
    { id: "angleArc", labelKey: "metaphor.balloons-vsepr.angleArc.thing", standsFor: "Angle" },
    { id: "knot", labelKey: "metaphor.balloons-vsepr.knot.thing", standsFor: "Centre" },
    { id: "balloon1", labelKey: "metaphor.balloons-vsepr.balloon1.thing", standsFor: "Bond" },
    { id: "loneBalloon1", labelKey: "metaphor.balloons-vsepr.loneBalloon1.thing", standsFor: "Lone pair" },
    { id: "molecule", labelKey: "metaphor.balloons-vsepr.molecule.thing", standsFor: "Molecule" },
    { id: "balloon2", labelKey: "metaphor.balloons-vsepr.balloon2.thing", standsFor: "Bond" },
    { id: "balloon3", labelKey: "metaphor.balloons-vsepr.balloon3.thing", standsFor: "Bond" },
    { id: "balloon4", labelKey: "metaphor.balloons-vsepr.balloon4.thing", standsFor: "Bond" },
    { id: "balloon5", labelKey: "metaphor.balloons-vsepr.balloon5.thing", standsFor: "Bond" },
    { id: "balloon6", labelKey: "metaphor.balloons-vsepr.balloon6.thing", standsFor: "Bond" },
    { id: "loneBalloon2", labelKey: "metaphor.balloons-vsepr.loneBalloon2.thing", standsFor: "Lone pair" },
    { id: "loneBalloon3", labelKey: "metaphor.balloons-vsepr.loneBalloon3.thing", standsFor: "Lone pair" },
  ],
  mapping: [
    {
      thingKey: "metaphor.balloons-vsepr.angleArc.thing",
      conceptKey: "metaphor.balloons-vsepr.angleArc.concept",
      param: "angle",
    },
    { thingKey: "metaphor.balloons-vsepr.knot.thing", conceptKey: "metaphor.balloons-vsepr.knot.concept", param: null },
    {
      thingKey: "metaphor.balloons-vsepr.balloon1.thing",
      conceptKey: "metaphor.balloons-vsepr.balloon1.concept",
      param: null,
    },
    {
      thingKey: "metaphor.balloons-vsepr.loneBalloon1.thing",
      conceptKey: "metaphor.balloons-vsepr.loneBalloon1.concept",
      param: null,
    },
    {
      thingKey: "metaphor.balloons-vsepr.molecule.thing",
      conceptKey: "metaphor.balloons-vsepr.molecule.concept",
      param: null,
    },
  ],
  breaks: [
    {
      id: "contact-vs-charge",
      text: "Electron pairs repel at a distance",
      cardKey: "metaphor.balloons-vsepr.breaks.contact-vs-charge.card",
    },
    {
      id: "clouds-not-bags",
      text: "Electrons are probability clouds",
      cardKey: "metaphor.balloons-vsepr.breaks.clouds-not-bags.card",
    },
    {
      id: "shape-not-length",
      text: "Shape does not predict bond energy",
      cardKey: "metaphor.balloons-vsepr.breaks.shape-not-length.card",
    },
  ],
  variants: ["H2O", "NH3", "CH4", "CO2", "BF3", "AX5", "AX6"],
  actions: [
    { id: "inflate", shows: "inflate", sets: ["bonding", "lone"], seconds: 3 },
    { id: "addLonePair", shows: "add lone pair", sets: ["bonding", "lone"], seconds: 3 },
    { id: "showAngle", shows: "show angle", sets: ["bonding", "lone"], seconds: 3 },
    { id: "morphToMolecule", shows: "morph to molecule", sets: ["bonding", "lone"], seconds: 3 },
  ],
  params: {
    bonding: param("count", "", "bonding", 2, 2, 6, false),
    lone: param("count", "", "lone", 2, 0, 3, false),
    angle: param("angle", "°", "θ", 0, 0, 180, true),
  },
  calculate: (_v, mode) => {
    const molecule = reference(mode);
    return {
      bonding: molecule ? moleculePositions(molecule).length - 1 : Number(mode[2]),
      lone: mode === "H2O" ? 2 : mode === "NH3" ? 1 : 0,
      angle: molecule?.angle ?? 90,
    };
  },
  ...compose(
    (state, a, u) => {
      const mode = state.variant;
      const molecule = reference(mode),
        { bonding: n, lone } = state.values,
        real = a === "morphToMolecule" && u > 0.55,
        s = a === "inflate" ? 0.22 + 0.78 * u : 1;
      const dirs = molecule
        ? moleculePositions(molecule).slice(1)
        : seq(n, (i) => {
            const t = (2 * pi * i) / (n - 2);
            return (i >= n - 2 ? [0, 0, i === n - 1 ? -1 : 1] : [Math.cos(t), Math.sin(t), 0]) as Point;
          });
      const ammonia = mode === "NH3";
      return [
        p("knot", "sphere", 0, 0, 0, 0.34),
        p("angleArc", "angle", 0, 0, 0, 1, 0, a === "showAngle" || mode === "H2O", {
          // In AX5 and AX6 the 90° reference joins an equatorial and an axial direction.
          path: bondAngleArc(dirs[0], molecule ? dirs[1] : dirs[n - 1]),
          focused: true,
        }),
        ...dirs.map(([x, y, z], i) => p("molecule." + (i + 1), "sphere", x, y, z, 0.42, 0, real)),
        ...dirs.map(([x, y, z], i) =>
          p(
            "balloon" + (i + 1),
            "balloon",
            x * s,
            y * s,
            z * s,
            real ? 0.42 : s,
            [Math.atan2(z, y), 0, -Math.asin(clamp(x, -1, 1))],
            !real,
          ),
        ),
        ...seq(lone, (i) =>
          p(
            "loneBalloon" + (i + 1),
            "balloon",
            ammonia ? 0 : i === 0 ? -0.69 : 0.69,
            ammonia ? 1.16 * s : 0.78,
            ammonia ? 0 : -0.32,
            1.16 * s,
            ammonia ? 0 : i === 0 ? 0.81 : -0.81,
            !real && (a !== "addLonePair" || u > 0.35),
            { look: "accentFaint" },
          ),
        ),
      ];
    },
    (variant) => (variant === "NH3" ? { yaw: -1.48, pitch: 0.67 } : undefined),
  ),
});
