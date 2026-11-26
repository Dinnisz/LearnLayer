import { lazy, Suspense, useMemo, useState } from "react";
import { buildMolecule, type MoleculeSpec } from "@core/illustrations/molecule";
const SolidCanvas = lazy(() => import("./SolidCanvas").then((m) => ({ default: m.SolidCanvas })));
export function MoleculeView({
  spec,
  height = 320,
  highlight = null,
  yaw = null,
}: {
  spec: MoleculeSpec;
  height?: number;
  /** An atom ("atom0") or the bond angle ("angle") a lesson's beat lights; the rest dims. */
  highlight?: string | null;
  /** A turn a lesson's beat asks for, in degrees about the vertical. */
  yaw?: number | null;
}) {
  const [length, setLength] = useState(1.5),
    [angle, setAngle] = useState(spec.angle);
  const built = useMemo(() => buildMolecule(spec, length, angle), [spec, length, angle]);
  const adjustable = spec.shape === "bent" || spec.shape === "pyramidal";
  return (
    <div>
      <Suspense fallback={<p role="status">A carregar a molécula…</p>}>
        <SolidCanvas
          built={built}
          height={height}
          caption={`${spec.formula} · ${spec.geometry}`}
          highlight={highlight}
          yaw={yaw}
        />
      </Suspense>
      <p>Ângulo de referência: {Number(spec.angle.toFixed(1))}°. Arrasta para rodar.</p>
      {adjustable && (
        <label className="figure-slider">
          <span>
            Explorar o ângulo: {angle.toFixed(1)}° {Math.abs(angle - spec.angle) > 0.1 ? "(geometria alterada)" : ""}
          </span>
          <input
            aria-label="Ângulo explorado"
            type="range"
            min={80}
            max={spec.shape === "pyramidal" ? 119 : 160}
            step={0.5}
            value={angle}
            onChange={(e) => setAngle(Number(e.target.value))}
          />
        </label>
      )}
      <label className="figure-slider">
        <span>Separação visual dos átomos</span>
        <input
          aria-label="Separação dos átomos"
          type="range"
          min={1}
          max={2.2}
          step={0.05}
          value={length}
          onChange={(e) => setLength(Number(e.target.value))}
        />
      </label>
      <button
        className="figure-play"
        onClick={() => {
          setAngle(spec.angle);
          setLength(1.5);
        }}
      >
        Repor geometria
      </button>
    </div>
  );
}
