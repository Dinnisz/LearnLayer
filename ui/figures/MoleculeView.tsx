import { lazy, Suspense, useMemo, useState } from "react";
import { buildMolecule, type MoleculeSpec } from "@core/illustrations/molecule";
import { useT } from "../i18n";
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
  const t = useT();
  const [length, setLength] = useState(1.5),
    [angle, setAngle] = useState(spec.angle);
  const built = useMemo(() => buildMolecule(spec, length, angle), [spec, length, angle]);
  const adjustable = spec.shape === "bent" || spec.shape === "pyramidal";
  return (
    <div>
      <Suspense fallback={<p role="status">{t("Loading the molecule…")}</p>}>
        <SolidCanvas
          built={built}
          height={height}
          caption={`${spec.formula} · ${t(spec.geometry)}`}
          highlight={highlight}
          yaw={yaw}
        />
      </Suspense>
      <p>{t("Reference angle: %@°. Drag to turn it.", Number(spec.angle.toFixed(1)).toLocaleString())}</p>
      {adjustable && (
        <label className="figure-slider">
          <span>
            {Math.abs(angle - spec.angle) > 0.1
              ? t("Exploring the angle: %@° (geometry changed)", angle.toFixed(1))
              : t("Exploring the angle: %@°", angle.toFixed(1))}
          </span>
          <input
            aria-label={t("Explored angle")}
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
        <span>{t("Spacing between the atoms")}</span>
        <input
          aria-label={t("Spacing between the atoms")}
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
        {t("Reset the geometry")}
      </button>
    </div>
  );
}
