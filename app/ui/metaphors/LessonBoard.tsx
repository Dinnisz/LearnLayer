import { moleculeOf } from "@core/illustrations/molecule";
import type { Translator } from "@core/i18n";
import type { MetaphorState, MetaphorSpec } from "@core/metaphors/types";
import { oscillation, springTime, ramp } from "@core/metaphors/motion";

interface BoardProps {
  spec: MetaphorSpec;
  state: MetaphorState;
  shot: number;
  progress: number;
  u: number;
  mistake?: string | null;
  cast: { id: string; text: string }[];
  t: Translator;
  linear: number;
  /** Only the result, inline at the end of the spoken line. */
  answer?: boolean;
}
export function LessonBoard(props: BoardProps) {
  const { spec, state, t } = props;
  const { values: v, readouts: r } = state;
  const fmt = (n: number) => n.toLocaleString(state.locale ?? "pt-PT", { maximumSignificantDigits: 5 });
  if (state.idea) return null;
  let result = "";
  switch (spec.id) {
    case "rope-wave":
      result = r.speed ? "v = " + r.speed : "";
      break;
    case "particle-box-gas":
      result = r.P ? "p ≈ " + r.P : "";
      break;
    case "coin-flip-decay":
      result = r.N ? (r.N.endsWith(" g") ? "m = " : "N = ") + r.N : "";
      break;
    case "vending-machine-photoelectric":
      result = v.f < v.threshold ? "f < " + r.threshold : r.kinetic ? "Ec ≈ " + r.kinetic : "";
      break;
    case "two-balls-drop":
      result = r.time ? "t ≈ " + r.time : "";
      break;
    case "ball-on-string":
      result = r.acceleration ? "ac = " + r.acceleration : "";
      break;
    case "gears-transformer":
      result = r.Is ? "Is = " + r.Is : "";
      break;
    case "dodgem-collisions":
      result = t(`metaphor.${spec.id}.result`);
      break;
    case "egg-carton-mole":
      result = r.n ? "n = " + r.n : "";
      break;
    case "sandwich-limiting":
      result = r.product ? "n = " + r.product : "";
      break;
    case "sponge-buffer":
      result = t(`metaphor.${spec.id}.result`);
      break;
    case "mountain-pass-activation":
      result = r.delta ? "ΔH = " + r.delta : "";
      break;
    case "hand-off-redox":
      result = t(`metaphor.${spec.id}.result`);
      break;
    case "orbital-hotel":
      result = "p" + String(v.electrons).replace(/\d/g, (d) => "⁰¹²³⁴⁵⁶⁷⁸⁹"[Number(d)]);
      break;
    case "duck-doppler":
      result = r.heard ? "f′ ≈ " + r.heard : "";
      break;
    case "spinning-skater":
      result = r.omega2 ? "ω₂ = " + r.omega2 : "";
      break;
    case "bus-brake-inertia":
      result = t(`metaphor.${spec.id}.result`);
      break;
    case "piston-ac":
      result = r.rms ? "Uef ≈ " + r.rms : "";
      break;
    case "flywheel-inductor":
      result = r.energy ? "E = " + r.energy : "";
      break;
    case "dance-floor-heat":
      result = t(`metaphor.${spec.id}.result`);
      break;
    case "magnets-bonds":
      result = t(`metaphor.${spec.id}.result`);
      break;
    case "full-bus-saturation":
      result = r.excess ? "m = " + r.excess : "";
      break;
    case "doubling-jar":
      result = r.N ? "N = " + r.N : "";
      break;
    case "galton-board":
      result = r.probability ? "P(X=k) = " + r.probability : "";
      break;
    case "marble-bag":
      result = "P ≈ " + fmt(v.probability);
      break;
    case "function-machine":
      result = "f(g(x)) = " + fmt(v.output);
      break;
    case "door-walker-limit":
      result = r.limit ? "lim = " + r.limit : "";
      break;
    case "stairs-slope":
      result = r.slope ? "m = " + r.slope : "";
      break;
    case "bread-slices-volume":
      result = r.sum ? "V ≈ " + r.sum : "";
      break;
    case "graph-sheet-moves":
      result = "(" + r.X + "; " + r.Y + ")";
      break;
    case "river-boat-vectors":
      result = r.norm ? "v = " + r.norm : "";
      break;
    case "paper-fold-mirror":
      result = "f(−x) = f(x)";
      break;
    case "dominoes-induction":
      result = "aₙ = " + fmt(v.term);
      break;
    case "garden-paths-tree":
      result = "P = " + fmt(v.probability);
      break;
    case "sun-shadow-projection":
      result = r.dot ? "u·v ≈ " + r.dot : "";
      break;
    case "bike-wheel-valve":
      result = r.cosine ? "cos θ ≈ " + r.cosine : "";
      break;
    case "hiking-map":
      result = r.directional ? "Dᵤf ≈ " + r.directional : "";
      break;
    case "trail-on-hill":
      result = r.value ? (v.x > 0 ? "máx f = " : "mín f = ") + r.value : "";
      break;
    case "cart-in-wind":
      result = r.work ? "W ≈ " + r.work : "";
      break;
    case "rubber-grid":
      result = r.factor ? "∣det J∣ = " + r.factor : "";
      break;
    case "paddle-wheel":
      result = r.curl ? "rot F · e_z = " + r.curl : "";
      break;
    case "rain-net":
      result = r.flux ? "Φ ≈ " + r.flux : "";
      break;
    case "lock-key-enzyme":
      result = t(`metaphor.${spec.id}.${state.variant === "blocked" ? "blocked" : "result"}`);
      break;
    case "zipper-dna":
      result = state.ops?.join("") ?? "";
      break;
    case "card-decks-meiosis":
      result = state.ops?.join(" · ") ?? "";
      break;
    case "sieve-osmosis":
      result = t(`metaphor.${spec.id}.result`);
      break;
    case "relay-neuron":
      result = t(`metaphor.${spec.id}.result`);
      break;
    case "trophic-relay-energy":
      result = r.second ? "E = " + r.second : "";
      break;
    case "cell-factory":
      result = t(`metaphor.${spec.id}.result`);
      break;
    case "security-immune":
      result = t(`metaphor.${spec.id}.result`);
      break;
    case "car-greenhouse":
      result = t(`metaphor.${spec.id}.result`);
      break;
    case "newspaper-pile-strata":
      result = state.items?.join(" → ") ?? "";
      break;
    case "soup-convection-plates":
      result = t(`metaphor.${spec.id}.result`);
      break;
    case "labeled-boxes-variables":
      result = state.items?.join(" · ") ?? "";
      break;
    case "light-switches-logic":
      result = (state.variant === "not" ? "¬A" : state.variant === "or" ? "A ∨ B" : "A ∧ B") + " = " + fmt(v.output);
      break;
    case "lockers-hash":
      result = "h(k) = " + fmt(v.bucket);
      break;
    case "phone-book-binary":
      result = "i = " + fmt(v.index);
      break;
    case "recipe-algorithm":
      result = t(`metaphor.${spec.id}.result`);
      break;
    case "restaurant-queue":
      result = state.variant === "rates" && r.load ? "ρ = " + r.load : (state.outcome ?? "");
      break;
    case "road-map-graph":
      result = "d = " + fmt(v.distance);
      break;
    case "russian-dolls-recursion":
      result = fmt(v.n) + "! = " + fmt(v.result);
      break;
    case "train-cars-linked-list":
      result = state.outcome ?? "";
      break;
    case "circular-flow-pipes":
      result = t(`metaphor.${spec.id}.result`);
      break;
    case "one-oven-bakery":
      result = "C = " + r.cost;
      break;
    case "rubber-band-elasticity":
      result = r.elasticity ? "E = " + r.elasticity : "";
      break;
    case "bridge-argument":
      result = t(`metaphor.${spec.id}.result`);
      break;
    case "courtroom":
      result = t(`metaphor.${spec.id}.result`);
      break;
    case "nested-boxes-classes":
      result = t(`metaphor.${spec.id}.result`);
      break;
    case "drumbeat-meter":
      result = t(`metaphor.${spec.id}.result`).replace("{n}", fmt(v.beats));
      break;
    case "house-argumentative-text":
      result = t(`metaphor.${spec.id}.result`);
      break;
    case "river-causes-history":
      result = t(`metaphor.${spec.id}.result`);
      break;
    case "recycling-rock-cycle": {
      result = t("metaphor.rockRoutes");
      break;
    }
    case "two-pumps-circulation": {
      result = t("metaphor.doubleCircuit");
      break;
    }
    case "recipe-photocopy-protein": {
      result = state.items?.join("–") ?? "";
      break;
    }
    case "ball-landscape": {
      result = "Eₖ ≈ " + r.kinetic;
      break;
    }
    case "dance-couples-equilibrium": {
      result = "[AB] ≈ " + r.product;
      break;
    }
    case "marching-band-refraction": {
      result = "θ₂ ≈ " + r.refracted;
      break;
    }
    case "half-cake-series": {
      result = "S∞ ≈ " + r.sum;
      break;
    }
    case "turntable-zoom-complex": {
      result = "rⁿ ≈ " + r.radius + " · arg ≈ " + r.phase + " (mod 2π)";
      break;
    }
    case "bucket-rate": {
      result = (state.variant === "exponential" ? "U ≈ " : "V = ") + r.level;
      break;
    }
    case "water-circuit": {
      result = "I = " + r.flow;
      break;
    }
    case "balloons-vsepr": {
      const mol = moleculeOf({ premade: { type: "molecule3d", params: { formula: state.variant } } });
      result = mol ? t(mol.geometry) : "θ ≈ " + r.angle?.replace(/^≈ /, "");
      break;
    }
    case "balance-scale": {
      result = (Number.isInteger(v.x) ? "x = " : "x ≈ ") + r.x;
      break;
    }
    case "spring-mass": {
      result = "T ≈ " + r.period;
      break;
    }
    case "market-stalls": {
      result = "P = " + r.price + " · Q = " + r.quantity;
      break;
    }
    case "ice-skaters-push": {
      result = "|v₂| ≈ " + r.v2?.replace(/^-/, "");
      break;
    }
    case "energy-stairs": {
      result = "λ ≈ " + r.wavelength;
      break;
    }
    case "zoom-lens-tangent": {
      const square = state.variant === "square";
      const c = (square ? v.x * v.x : Math.sin(v.x)) - v.slope * v.x;
      result =
        "y " + (square ? "= " : "≈ ") + fmt(v.slope) + "x" + (c ? (c < 0 ? " − " : " + ") + fmt(Math.abs(c)) : "");
      break;
    }
    case "speedometer-odometer": {
      result = "Δx = " + r.distance;
      break;
    }
    case "car-prediction-taylor": {
      result = "g(" + r.x + ") ≈ " + r.value;
      break;
    }
  }
  if (!result) return null;
  // A typographic minus, as in the steps: «−15 kJ/mol», not «-15».
  if (props.answer) return <mark className="met-answer">{result.replace(/(^|[\s=(≈])-(?=\d)/g, "$1−")}</mark>;
  return import.meta.env.DEV ? <PreviewBoard {...props} result={result} /> : null;
}

// Only the local comparison page can enable the old side panel.
function PreviewBoard({
  spec,
  state,
  shot,
  progress: p,
  u,
  mistake,
  cast,
  t,
  linear,
  result,
}: BoardProps & { result: string }) {
  const { values: v, readouts: r } = state;
  const fmt = (n: number) => n.toLocaleString(state.locale ?? "pt-PT", { maximumSignificantDigits: 5 });
  const limit = shot === 3,
    final = shot === 4;
  let rows: string[] = [],
    warning = "",
    misconception = "";
  let f: ((x: number) => number) | undefined, g: typeof f;
  let lo = 0,
    hi = 1,
    area = false;
  let plot = false;
  const concept = (id: string) => {
    const key = spec.parts.find((part) => part.id === id)!.labelKey;
    return t(spec.mapping.find((m) => m.thingKey === key)!.conceptKey);
  };
  switch (spec.id) {
    case "recycling-rock-cycle":
      rows = ["● → ◇", "◇ → ▲", "▲ → ●"];
      warning = "● ⇄ ▲ ⇄ ◇";
      break;
    case "two-pumps-circulation": {
      rows = ["♥ → " + concept("lungs") + " → ♥", "♥ → " + concept("body") + " → ♥"];
      warning = "O₂ ⇄ CO₂";
      break;
    }
    case "recipe-photocopy-protein":
      rows = [
        "RNA → " + concept("cook"),
        (state.items ?? []).slice(0, Math.ceil(u * (state.items?.length ?? 0))).join(" · "),
      ];
      warning = "RNA → AA";
      break;
    case "ball-landscape":
      rows = ["Eₚ = mgh", "Eₚ ↓   Eₖ ↑", "Eₖ = ½mv²"];
      warning = "↻   + ½Iω²";
      f = (x) => v.mass * v.g * (v.h0 - x * (v.h0 - v.h));
      g = (x) => v.kinetic * x;
      plot = true;
      u = Math.sin((Math.PI * u) / 2) ** 2;
      break;
    case "dance-couples-equilibrium":
      rows = ["A + B ⇌ AB", "Kc = " + r.K, "v(→) = v(←)"];
      warning = "T ↕    K(T)";
      break;
    case "marching-band-refraction":
      rows = ["n₁ = " + r.n1 + " · n₂ = " + r.n2, "θ₁ = " + r.angle, "n₁ sin θ₁ = n₂ sin θ₂"];
      warning = "f₁ = f₂";
      break;
    case "half-cake-series":
      rows = ["a = " + r.a + " · r = " + r.r, "S(" + r.n + ") ≈ " + r.partial, "S∞ = a / (1 − r)"];
      hi = Math.min(6, v.n);
      f = (x) => v.sum * (1 - v.r ** Math.floor(x));
      warning = "n → ∞";
      plot = true;
      break;
    case "turntable-zoom-complex":
      rows = ["r = " + r.r, "θ = " + r.theta, "rⁿ · exp(i nθ)"];
      warning = "z + w  →";
      break;
    case "bucket-rate": {
      if (state.variant === "exponential") {
        rows = [r.sourceLevel!, "τ = RC = " + r.tau, "t = " + r.tEnd];
        warning = "Q⁺ + Q⁻ = 0";
      } else {
        const minutes = r.tEnd?.endsWith(" min");
        rows = [
          "V₀ = " + r.level0,
          r.inflow + " − " + r.outflow,
          "ΔV/Δt = " + r.rate,
          "t = " + fmt((v.tEnd * linear) / (minutes ? 60 : 1)) + (minutes ? " min" : " s"),
        ];
        warning = "V ≥ 0";
      }
      hi = v.tEnd;
      f = (x) => spec.derive({ ...v, tEnd: x }, state.variant).level!;
      plot = true;
      u = linear;
      break;
    }
    case "water-circuit": {
      const parallel = state.variant.startsWith("parallel");
      rows = [
        "U = " + r.head,
        "R = " + r.req,
        parallel ? [r.flow1, r.flow2, r.flow3].filter(Boolean).join(" + ") : "I = U / R",
      ];
      if (parallel && /série|series/i.test(mistake ?? ""))
        misconception =
          "R = " +
          [r.r1, r.r2, r.r3]
            .filter(Boolean)
            .map((_, i) => ["R₁", "R₂", "R₃"][i])
            .join(" + ");
      if (state.variant.startsWith("series"))
        rows.push(
          [r.drop1, r.drop2, r.drop3]
            .filter(Boolean)
            .map((drop, i) => ["U₁", "U₂", "U₃"][i] + " = " + drop)
            .join(" · "),
        );
      warning = "⎯○  ○⎯   I = 0";
      break;
    }
    case "balloons-vsepr": {
      rows = [
        state.variant,
        "AX" + v.bonding + (v.lone ? "E" + (v.lone === 1 ? "" : v.lone) : ""),
        "θ ≈ " + r.angle?.replace(/^≈ /, ""),
      ];
      warning = "← e⁻   e⁻ →";
      break;
    }
    case "balance-scale": {
      const left = fmt(v.a - v.c) + "x";
      rows = [
        fmt(v.a) + "x + (" + fmt(v.b) + ") = " + fmt(v.c) + "x + (" + fmt(v.d) + ")",
        left + " + (" + fmt(v.b) + ") = " + fmt(v.d),
        left + " = " + fmt(v.d - v.b),
      ];
      warning = "÷ 0   ✕";
      break;
    }
    case "spring-mass": {
      const factor = shot === 2 ? 2 : 1;
      const period = spec.derive({ ...v, m: v.m * factor }).period!;
      rows = [r.k!, "m = " + fmt(v.m * factor) + " kg", "T ≈ " + fmt(period) + " s"];
      warning = "E ↓";
      f = (x) => v.amplitude * oscillation(x, shot === 2, limit);
      u = springTime(linear, shot === 2);
      plot = true;
      break;
    }
    case "market-stalls": {
      const a = limit ? v.a * (1 + 0.25 * ramp(u, 0.3, 0.9)) : v.a;
      rows = ["Qᴅ = " + fmt(a) + " − " + v.b + "P", "Qₛ = " + v.c + " + " + v.d + "P", "Qᴅ = Qₛ"];
      f = (x) => a - v.b * x;
      g = (x) => v.c + v.d * x;
      hi = Math.max(1, 1.8 * v.price);
      warning = "P ↑";
      break;
    }
    case "ice-skaters-push": {
      rows = [r.m1 + " · " + r.m2, "v₁ = " + r.v, state.variant === "push" ? "Σp = 0" : "Σp = m₁v₁"];
      warning = "← F →";
      break;
    }
    case "energy-stairs": {
      rows = ["n = " + v.from + " → " + v.to, "|ΔE| ≈ " + r.delta, "λ = hc / |ΔE|"];
      warning = "n ∈ ℕ⁺";
      break;
    }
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
      warning = "x ≠ " + r.x + "   ⋯";
      break;
    }
    case "speedometer-odometer": {
      lo = v.a;
      hi = v.b;
      area = true;
      f = (x) => 2 * x;
      rows = ["v(t) = 2t", r.a + " → " + r.b, "Δx = ∫ v(t) dt"];
      if (/dist[aâ]ncia|distance|deslocamento|displacement/i.test(mistake ?? "")) misconception = "↶   d = Δx";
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
      warning = "|P(x) − g(x)|";
      break;
    }
  }
  const graph = !!f;
  f ??= () => 0;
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
            <div key={item.id} data-lit={i === Math.floor(Math.min(0.999, p) * cast.length) ? item.id : undefined}>
              {item.text}
            </div>
          ))}
        </div>
      )}
      {!show && (
        <>
          {graph && (
            <svg viewBox="0 0 210 105" fill="none" stroke="currentColor" strokeWidth="2">
              {area && <path d="M5 6V90H205" opacity=".3" />}
              {g && v.x != null && (
                <circle cx={5 + (200 * (v.x - lo)) / (hi - lo)} cy={y(f!(v.x))} r="3" fill="currentColor" />
              )}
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
              {(area || plot) && <circle cx={bar} cy={y(f!(x))} r="4" fill="var(--accent-dark)" />}
              {limit && area && <path d={"M190 48h-" + 125 * p + "l8 -6m-8 6l8 6"} stroke="var(--accent-dark)" />}
            </svg>
          )}
          {rows.slice(0, shot + 1).map((text) => (
            <div key={text}>{text}</div>
          ))}
          {limit && (
            <div className="met-bound">
              {mistake && misconception && <del>{misconception}</del>}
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
