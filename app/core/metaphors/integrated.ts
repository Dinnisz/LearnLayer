import { scored } from "./score";
/**
 * The scenes a lesson may offer the model: the first set (docs/METAFORAS-3D-PROGRESSO.md, 2026-12-21). Every other
 * scored scene stays in the catalogue, tested and playable in the demo, and joins this list once it explains as well
 * as these do. The tests in integrated.test.ts hold each one to a score, a reference lesson and a blue piece that is
 * the one its sentence names.
 */
export const launched: readonly string[] = [
  "bucket-rate",
  "water-circuit",
  "two-balls-drop",
  "duck-doppler",
  "spring-mass",
  "gears-transformer",
  "speedometer-odometer",
  "doubling-jar",
  "stairs-slope",
  "dominoes-induction",
  "russian-dolls-recursion",
  "nested-boxes-classes",
  "particle-box-gas",
  "mountain-pass-activation",
  "lock-key-enzyme",
  "trophic-relay-energy",
  "bike-wheel-valve",
  "house-argumentative-text",
  "river-causes-history",
  "newspaper-pile-strata",
  "balance-scale",
  "bridge-argument",
  "full-bus-saturation",
  "galton-board",
  "marble-bag",
];
export const integrated: ReadonlySet<string> = new Set(launched.filter((id) => scored.includes(id)));
