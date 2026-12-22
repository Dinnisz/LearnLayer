// OpenStax Chemistry 2e §7.6
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";
import { easeOut, ramp, stagger } from "../../motion";
import { clamp } from "../../spec";
import type { Point } from "../../types";
import { bondAngleArc, moleculeOf, moleculePositions } from "../../../illustrations/molecule";
const reference = (formula: string) => moleculeOf({ premade: { type: "molecule3d", params: { formula } } });
export default spec({
  id: "balloons-vsepr",
  version: 2,
  tier: "E",

  areas: ["physicsChemistry", "chemistry"],
  concepts: ["vsepr", "bond-angle", "lone-pair", "molecular-geometry"],
  triggers: {
    pt: [
      "vsepr",
      "ângulo de ligação",
      "geometria molecular",
      "pares não ligantes",
      "geometria da molécula",
      "repulsão dos pares",
      "pares eletrónicos de valência",
      "geometria tetraédrica",
    ],
    en: ["vsepr", "bond angle", "molecular geometry", "lone pairs", "electron pair repulsion"],
  },
  antiTriggers: {
    pt: ["hibridização", "polaridade", "orbitais moleculares"],
    en: ["hybridization", "polarity", "molecular orbitals"],
  },
  holds: ["VSEPR and bond angles"],
  neverFor: ["hybridization,polarity,molecular orbitals"],
  parts: [
    { id: "angleArc", standsFor: "Angle" },
    { id: "knot", standsFor: "Centre" },
    { id: "balloon1", standsFor: "Bond" },
    { id: "loneBalloon1", standsFor: "Lone pair" },
    { id: "molecule", standsFor: "Molecule" },
    { id: "balloon2", standsFor: "Bond" },
    { id: "balloon3", standsFor: "Bond" },
    { id: "balloon4", standsFor: "Bond" },
    { id: "balloon5", standsFor: "Bond" },
    { id: "balloon6", standsFor: "Bond" },
    { id: "loneBalloon2", standsFor: "Lone pair" },
    { id: "loneBalloon3", standsFor: "Lone pair" },
  ],
  mapping: [
    {
      part: "angleArc",
      param: "angle",
    },
    { part: "knot", param: null },
    {
      part: "balloon1",
      param: null,
    },
    {
      part: "loneBalloon1",
      param: null,
    },
    {
      part: "molecule",
      param: null,
    },
  ],
  breaks: [
    {
      id: "contact-vs-charge",
      text: "Electron pairs repel at a distance",
    },
    {
      id: "clouds-not-bags",
      text: "Electrons are probability clouds",
    },
    {
      id: "shape-not-length",
      text: "Shape does not predict bond energy",
    },
  ],
  variants: ["H2O", "NH3", "CH4", "CO2", "BF3", "AX5", "AX6"],
  actions: [
    { id: "inflate", phases: [0, 0.23, 0.42, 0.64, 0.85, 1], shows: "inflate", sets: ["bonding", "lone"], seconds: 3 },
    {
      id: "addLonePair",
      camera: { focus: "knot", dolly: 0.14 },
      phases: [0, 0.35, 0.72, 1],
      shows: "add lone pair",
      sets: ["bonding", "lone"],
      seconds: 3,
    },
    {
      id: "showAngle",
      camera: { focus: "angleArc", orbit: 12, dolly: 0.09 },
      phases: [0, 0.28, 0.7, 1],
      shows: "show angle",
      sets: ["bonding", "lone"],
      seconds: 3,
    },
    {
      id: "morphToMolecule",
      phases: [0, 0.2, 0.46, 0.74, 0.87, 1],
      shows: "morph to molecule",
      sets: ["bonding", "lone"],
      seconds: 3,
      bridge: true,
    },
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
    (state, a, u, t) => {
      const mode = state.variant;
      const molecule = reference(mode),
        { bonding: n, lone } = state.values,
        morph = a === "morphToMolecule" ? ramp(t, 0.19, 0.77) : 0,
        adding = a === "addLonePair",
        showing = a === "showAngle",
        ideal = reference("CH4")!.angle,
        push = adding ? ramp(t, 0.17, 0.81) : 1,
        angle = state.values.angle + (lone ? (ideal - state.values.angle) * (1 - push) : 0),
        arc = showing ? ramp(t, state.ideal ? 0.26 : 0.07, 0.89) : Number(mode === "H2O"),
        inflate = (i: number) => {
          if (a !== "inflate") return 1;
          if (state.previousAction && state.previousAction !== "morphToMolecule")
            return 1 + 0.012 * Math.sin(2 * pi * t) * t * (1 - t);
          const x = stagger(i, n + lone, t, 0.51);
          return (
            0.22 +
            0.78 * ramp(x, 0, 0.82) +
            0.03 * ramp(x, 0.55, 0.82) * (1 - ramp(x, 0.82, 1)) +
            0.008 * Math.sin(2 * pi * t) * x * (1 - t)
          );
        };
      const pair =
        a === ""
          ? 0
          : adding
            ? state.previousAction && state.previousAction !== "morphToMolecule"
              ? 1
              : ramp(t, 0.02, 0.43)
            : 1;
      const ghost = state.ideal && molecule && lone ? moleculePositions(molecule, ideal) : null;
      const dirs = molecule
        ? moleculePositions(molecule, angle).slice(1)
        : seq(n, (i) => {
            const t = (2 * pi * i) / (n - 2);
            return (i >= n - 2 ? [0, 0, i === n - 1 ? -1 : 1] : [Math.cos(t), Math.sin(t), 0]) as Point;
          });
      const ammonia = mode === "NH3";
      return [
        p("knot", "sphere", 0, 0, 0, 0.34),
        p("angleArc", "angle", 0, 0, 0, 1, 0, arc, {
          draw: arc,
          label:
            showing && u < 1
              ? Number((ghost ? ideal + (angle - ideal) * arc : angle * arc).toFixed(1)) + "°"
              : undefined,
          // In AX5 and AX6 the 90° reference joins an equatorial and an axial direction.
          path: bondAngleArc(dirs[0], molecule ? dirs[1] : dirs[n - 1]),
          focused: true,
        }),
        ...(ghost
          ? [
              p(
                "angleArc.cueIdeal",
                "angle",
                0,
                0,
                0,
                1.18,
                0,
                showing ? ramp(t, 0, 0.14) * (1 - ramp(t, 0.48, 0.88)) : 0,
                { path: bondAngleArc(ghost[1], ghost[2]), look: "faint" },
              ),
            ]
          : []),
        ...dirs.map(([x, y, z], i) =>
          p("molecule." + (i + 1), "sphere", x, y, z, a === "morphToMolecule" ? 0.42 * morph : 0.42, 0, morph),
        ),
        ...dirs.map(([x, y, z], i) => {
          const s = inflate(i);
          return p(
            "balloon" + (i + 1),
            "balloon",
            x * s,
            y * s,
            z * s,
            morph === 1 ? 0.42 : s * (1 - 0.58 * morph),
            [Math.atan2(z, y), 0, -Math.asin(clamp(x, -1, 1))],
            1 - morph,
          );
        }),
        ...seq(lone, (i) => {
          const s = inflate(n + i) * (1 + 0.05 * (1 - push) * pair);
          // Born at the knot: a lone pair grows out along its own direction, never as a dot away from the node.
          const born = clamp((inflate(n + i) - 0.22) / 0.78, 0, 1) * (adding ? easeOut(pair) : 1);
          return p(
            "loneBalloon" + (i + 1),
            "balloon",
            (ammonia ? 0 : i === 0 ? -0.69 : 0.69) * born,
            (ammonia ? 1.16 * s : 0.78) * born,
            (ammonia ? 0 : -0.32) * born,
            Math.max(0.02, 1.16 * s * born),
            ammonia ? 0 : i === 0 ? 0.81 : -0.81,
            pair * (1 - 0.87 * morph - 0.13 * (a === "morphToMolecule" ? ramp(t, 0.77, 0.94) : 0)),
            { look: "accentFaint" },
          );
        }),
      ];
    },
    (variant) => (variant === "NH3" ? { yaw: -1.48, pitch: 0.67 } : undefined),
  ),
});
