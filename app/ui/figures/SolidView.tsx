// The heavy WebGL renderer is requested only when an open explanation mounts this view.
import { lazy, Suspense, useMemo } from "react";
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
  // The point studied is the exercise's own: the student does not move it (Dinis, 2026-11-27).
  const at = solid.analysis;
  const built = useMemo(() => GenericSolidBuilder.build(solid), [solid]);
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
        </>
      )}
    </div>
  );
}
