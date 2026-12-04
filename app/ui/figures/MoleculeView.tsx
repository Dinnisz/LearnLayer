import { lazy, Suspense, useMemo } from "react";
import { buildMolecule, type MoleculeSpec } from "@core/illustrations/molecule";
import { useT } from "../i18n";
const SolidCanvas = lazy(() => import("./SolidCanvas").then((m) => ({ default: m.SolidCanvas })));
/** The molecule at its own geometry. The student does not change it (Dinis, 2026-11-27) but may turn it by dragging;
 * the lesson's beat lights a part of it or turns it, and it turns back to the student's view when the beat is over. */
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
  const built = useMemo(() => buildMolecule(spec, 1.5, spec.angle), [spec]);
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
      <p>{t("Reference angle: %@°.", Number(spec.angle.toFixed(1)).toLocaleString())}</p>
    </div>
  );
}
