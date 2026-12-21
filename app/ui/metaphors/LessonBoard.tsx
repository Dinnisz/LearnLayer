import type { MetaphorState, MetaphorSpec } from "@core/metaphors/types";
import { ramp } from "@core/metaphors/motion";

interface BoardProps {
  spec: MetaphorSpec;
  state: MetaphorState;
  shot: number;
  progress: number;
  u: number;
  mistake?: string | null;
  cast: string[];
}
export function LessonBoard({ spec, state, shot, progress: p, u, mistake, cast }: BoardProps) {
  const { values: v, readouts: r } = state;
  const fmt = (n: number) => n.toLocaleString("pt-PT", { maximumSignificantDigits: 5 });
  const limit = shot === 3,
    final = shot === 4;
  let rows: string[] = [],
    result = "",
    warning = "";
  let f: ((x: number) => number) | undefined, g: typeof f;
  let lo = 0,
    hi = 1,
    area = false;
  switch (spec.id) {
    case "zoom-lens-tangent": {
      const square = state.variant === "square";
      f = square ? (x) => x * x : Math.sin;
      const c = f(v.x) - v.slope * v.x;
      g = (x) => v.slope * x + c;
      const span = limit ? 0.35 + p * 2 : 2 - 1.65 * u;
      lo = v.x - span;
      hi = v.x + span;
      rows = [
        square ? "f(x) = x²" : "f(x) = sin(x)",
        "x = " + r.x,
        "f′(" + r.x + ") " + (square ? "= " : "≈ ") + r.slope,
      ];
      result =
        "y " + (square ? "= " : "≈ ") + fmt(v.slope) + "x" + (c ? (c < 0 ? " − " : " + ") + fmt(Math.abs(c)) : "");
      warning = "x ≠ " + r.x + "   ⋯";
      break;
    }
    case "speedometer-odometer": {
      lo = v.a;
      hi = v.b;
      area = true;
      f = (x) => 2 * x;
      rows = ["v(t) = 2t", r.a + " → " + r.b, "Δx = ∫ v(t) dt"];
      result = "Δx = " + r.distance;
      warning = "↶   d ↑    Δx ↓";
      break;
    }
    case "car-prediction-taylor": {
      const exp = state.variant === "exp";
      f = exp ? Math.exp : Math.sin;
      g = (x) => spec.derive({ ...v, x }, state.variant).value!;
      lo = Math.min(-0.3, v.x);
      hi = Math.max(v.x, limit ? 1 + 2 * p : 1.2);
      rows = [
        exp ? "g(x) = eˣ" : "g(x) = sin(x)",
        "x = " + r.x,
        exp && v.n === 2 ? "P₂ = 1 + x + x²/2" : "P(" + r.x + ")",
      ];
      result = "g(" + r.x + ") ≈ " + r.value;
      warning = "|P(x) − g(x)|";
      break;
    }
  }
  if (!result) return null;
  const entries = Array.from({ length: 41 }, (_, i) => lo + (i * (hi - lo)) / 40);
  const values = [...entries.map(f!), ...(g ? entries.map(g) : [0])];
  const min = Math.min(...values),
    max = Math.max(...values);
  const y = (n: number) => 90 - (80 * (n - min)) / (max - min || 1);
  const path = (fn: NonNullable<typeof f>) => "M" + entries.map((x, i) => 5 + 5 * i + "," + y(fn(x))).join(" ");
  const x = lo + (hi - lo) * u;
  const bar = 5 + 200 * u;
  const show = shot === 0 || (final && p < 0.42);
  return (
    <aside className="met-board">
      {show && (
        <div className="met-cast">
          {cast.map((item, i) => (
            <div key={item} style={{ color: i === Math.floor(p * cast.length) ? "var(--accent-dark)" : undefined }}>
              {item}
            </div>
          ))}
        </div>
      )}
      {!show && (
        <>
          <svg viewBox="0 0 210 105" fill="none" stroke="currentColor" strokeWidth="2">
            {area && <path d="M5 6V90H205" opacity=".3" />}
            {g && <circle cx={5 + (200 * (v.x - lo)) / (hi - lo)} cy={y(f!(v.x))} r="3" fill="currentColor" />}
            {area && (
              <path
                d={"M5 90V" + y(f!(lo)) + "L" + bar + " " + y(f!(x)) + "V90Z"}
                fill="var(--accent-dark)"
                opacity=".32"
              />
            )}
            <path
              d={path(f!)}
              strokeDasharray={shot === 1 ? "1" : "none"}
              pathLength="1"
              strokeDashoffset={shot === 1 ? 1 - p : 0}
            />
            {g && shot > 1 && (
              <path
                d={path(g)}
                stroke="var(--accent-dark)"
                pathLength="1"
                strokeDasharray="1"
                strokeDashoffset={shot === 2 ? 1 - p : 0}
              />
            )}
            {area && <circle cx={bar} cy={y(f!(x))} r="4" fill="var(--accent-dark)" />}
            {limit && area && <path d={"M190 48h-" + 125 * p + "l8 -6m-8 6l8 6"} stroke="var(--accent-dark)" />}
          </svg>
          {rows.slice(0, shot + 1).map((text) => (
            <div key={text}>{text}</div>
          ))}
          {limit && (
            <div className="met-bound">
              {mistake && <del>{mistake}</del>}
              {warning}
            </div>
          )}
          {final && (
            <div className="met-result" style={{ transform: "translateX(" + (ramp(p, 0.42, 0.9) - 1) * 100 + "%)" }}>
              {result}
            </div>
          )}
        </>
      )}
    </aside>
  );
}
