// The heavy WebGL renderer is requested only when an open explanation mounts this view.
import { lazy, Suspense, useMemo, useState } from "react";
import type { GenericSolid } from "@core/illustrations/solid";
import { GenericSolidBuilder } from "@core/illustrations/solidBuilder";
import { surfaceDifferential } from "@core/illustrations/surfaceAnalysis";
import { useLanguage, useT } from "../i18n";
import "./figures.css";
const SolidCanvas = lazy(() => import("./SolidCanvas").then((m) => ({ default: m.SolidCanvas })));
export function SolidView({
  solid,
  caption,
  height = 300,
  ...hooks
}: {
  solid: GenericSolid;
  caption?: string;
  height?: number;
  highlight?: string | null;
  assembleStep?: number | null;
  yaw?: number | null;
}) {
  const t = useT();
  const language = useLanguage();
  const [point, setPoint] = useState<{ source: GenericSolid; x: number; y: number } | null>(null);
  const at = point?.source === solid ? point : solid.analysis;
  const active = useMemo(() => (at ? { ...solid, analysis: { x: at.x, y: at.y } } : solid), [solid, at]);
  const built = useMemo(() => GenericSolidBuilder.build(active), [active]);
  const kind = solid.kind;
  const data = kind.kind === "surface" && at ? surfaceDifferential(kind.z, at.x, at.y) : null;
  const names = {
    regular: t("Regular point"),
    saddle: t("Saddle point"),
    minimum: t("Local minimum"),
    maximum: t("Local maximum"),
    inconclusive: t("Hessian test inconclusive"),
  };
  const n = (v: number) => Number(v.toPrecision(4)).toLocaleString(language);
  return (
    <div>
      {built && (
        <Suspense fallback={<p role="status">{t("Loading the 3D figure…")}</p>}>
          <SolidCanvas built={built} caption={caption} height={height} {...hooks} />
        </Suspense>
      )}
      {data && kind.kind === "surface" && (
        <>
          <p className="figure-title">
            {names[data.classification]} · det H = {n(data.determinant)}
          </p>
          <p>
            z = {n(data.z)} + {n(data.fx)}(x − {n(data.x)}) + {n(data.fy)}(y − {n(data.y)})
          </p>
          <p>{t("Blue slice: ∂f/∂x = %@ · White slice: ∂f/∂y = %@", n(data.fx), n(data.fy))}</p>
          {(["x", "y"] as const).map((axis) => (
            <label className="figure-slider" key={axis}>
              <span>
                {axis}₀ = {n(data[axis])}
              </span>
              <input
                type="range"
                aria-label={`${axis}₀`}
                min={kind[axis][0]}
                max={kind[axis][1]}
                step={(kind[axis][1] - kind[axis][0]) / 100}
                value={data[axis]}
                onChange={(e) => setPoint({ source: solid, x: data.x, y: data.y, [axis]: Number(e.target.value) })}
              />
            </label>
          ))}
        </>
      )}
    </div>
  );
}
