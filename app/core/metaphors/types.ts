export type Point = [number, number, number];
export type MetaphorId = string;

export type MetaphorTier = "Q" | "E" | "I";

export type Quantity =
  | "voltage"
  | "current"
  | "resistance"
  | "power"
  | "charge"
  | "capacitance"
  | "time"
  | "rate"
  | "count"
  | "volume"
  | "length"
  | "angle"
  | "energy"
  | "height"
  | "speed"
  | "fieldStrength"
  | "flux"
  | "curl"
  | "wavelength"
  | "dimensionless";

export interface ParamSpec {
  quantity: Quantity;
  unit: string;
  symbols: readonly string[];
  domain: readonly [number, number];
  visual: { min: number; max: number; scale: "linear" | "log" };
  default: number;
  role: "input" | "derived";
}

export interface PartSpec {
  id: string;
  labelKey: string;
  standsFor: string;
}

export interface ActionSpec {
  id: string;
  shows: string;
  sets: readonly string[];
  seconds: number;
  camera?: { focus?: string; dolly?: number; orbit?: number };
  phases?: readonly number[];
  /** Turns the analogy into the real thing it stands for (balloons into the molecule): played by itself on the beat
   * that says where the analogy stops, when that beat asks for no scene of its own. */
  bridge?: boolean;
}

export interface BreakSpec {
  id: string;
  text: string;
  cardKey: string;
  visual?: string;
}

export interface MappingRow {
  thingKey: string;
  conceptKey: string;
  param: string | null;
}

export interface MetaphorSpec<P extends string = string> {
  variants: readonly string[];
  /** The textbook the scene follows: a comment at the top of its file. */
  source?: string;
  id: MetaphorId;
  version: number;
  tier: MetaphorTier;
  titleKey: string;
  areas: readonly string[];
  concepts: readonly string[];
  triggers: { readonly pt: readonly string[]; readonly en: readonly string[] };
  antiTriggers: { readonly pt: readonly string[]; readonly en: readonly string[] };
  params: Readonly<Record<P, ParamSpec>>;
  mapping: readonly MappingRow[];
  parts: readonly PartSpec[];
  actions: readonly ActionSpec[];
  holds: readonly string[];
  breaks: readonly BreakSpec[];
  neverFor: readonly string[];
  check(values: Partial<Record<P, number>>, variant?: string): InvariantResult | null;
  derive(values: Partial<Record<P, number>>, variant?: string): Partial<Record<P, number>>;
  build(state: MetaphorState<P>): MetaphorScene;
  simulate(state: MetaphorState<P>, action: string, t: number): MetaphorFrame;
}

export interface MetaphorState<P extends string = string> {
  /** A picture of the idea, its values not confirmed: no number may be written from it (illustration.ts). */
  pictured?: boolean;
  locale?: "pt-PT" | "en";
  ideal?: boolean;
  damped?: boolean;
  outcome?: string;
  previousAction?: string;
  items?: string[];
  ops?: string[];
  expressions?: Record<string, string>;
  values: Readonly<Record<P, number>>;
  variant: string;
  readouts: Readonly<Partial<Record<P, string>>>;
}

export interface InvariantResult {
  ok: boolean;
  detail: string;
}

export type Pose = "stand" | "walk" | "point";
export type Look =
  "detail" | "floor" | "solid" | "shade" | "structure" | "faint" | "accent" | "accentFaint" | "line" | "accentLine";

export type ScenePrimitive =
  | { kind: "person"; pose: Pose; height: number; width: number }
  | { kind: "profile"; points: [number, number][]; folds?: number }
  | { kind: "box"; size: [number, number, number] }
  | { kind: "cylinder"; radiusTop: number; radiusBottom: number; height: number; open?: boolean }
  | { kind: "sphere"; radius: number }
  | { kind: "torus"; radius: number; tube: number }
  | { kind: "tube"; path: [number, number, number][]; radius: number }
  | { kind: "liquid"; container: string; level: number }
  | { kind: "particles"; path: string; count: number }
  | { kind: "arrow"; from: [number, number, number]; to: [number, number, number] }
  | { kind: "surface"; heights: number[][]; extent: [number, number, number, number] }
  | { kind: "gauge"; valueParam: string }
  | { kind: "label"; textKey: string; param?: string };

export interface ScenePart {
  pivot?: Point;
  triangles: number;
  id: string;
  primitive: ScenePrimitive;
  position: [number, number, number];
  rotation?: [number, number, number];
  look: Look;
  anchor: [number, number, number];
}

export interface MetaphorScene {
  parts: ScenePart[];
  camera: { yaw: number; pitch: number; fit: "all" | string[] };
  bounds: { min: [number, number, number]; max: [number, number, number] };
}

export interface MetaphorFrame {
  parts: Record<
    string,
    {
      level?: number;
      angle?: number;
      rotation?: Point;
      scale?: Point;
      label?: string;
      flow?: number;
      offset?: number;
      presence?: number;
      stride?: number;
      draw?: number;
      position?: [number, number, number];
    }
  >;
  settled: boolean;
}

export interface AnalogyDeclaration {
  id: MetaphorId | null;
  why: string;
  bindings: { param: string; symbol: string; value: number | null; unit: string | null }[];
  breaks: string | null;
  variant: string | null;
}

export interface BeatScene {
  shot?: number;
  from?: number;
  to?: number;
  action: string;
  part: string | null;
  set: { param: string; value: number }[];
}
