// The scenes a lesson may offer the model. A scene is integrated once it has a five-shot score (score.ts), a reference
// lesson (fixtures/scores/<id>.json) and its closing result; until then the student never sees it.
export const integrated: ReadonlySet<string> = new Set([
  "zoom-lens-tangent",
  "speedometer-odometer",
  "car-prediction-taylor",
  "bucket-rate",
  "water-circuit",
  "balloons-vsepr",
  "balance-scale",
  "spring-mass",
  "market-stalls",
  "ice-skaters-push",
  "energy-stairs",
  "recycling-rock-cycle",
  "recipe-photocopy-protein",
  "two-pumps-circulation",
  "ball-landscape",
  "dance-couples-equilibrium",
  "marching-band-refraction",
  "half-cake-series",
  "turntable-zoom-complex",
]);
