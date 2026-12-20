import type { Review } from "@core/metaphors/metaphorLesson";
import { lazy, Suspense, useEffect } from "react";
import { MetaphorCatalog } from "@core/metaphors/catalog";
import type { Moment } from "@core/metaphors/metaphorScript";
import { useT } from "../i18n";
import { MathView } from "../components/Math";
import { GuideSpots } from "../lesson/guideSpot";
import { useFigureRaise } from "../lesson/RaisedFigure";
const load = () => import("./MetaphorCanvas");
export const Canvas = lazy(load);
export function prepareMetaphor(review?: Review) {
  const id = review?.declaration.id,
    spec = id && MetaphorCatalog.byId(id);
  return load().then((module) => {
    if (spec && review?.state) module.warm(spec, review.state);
  });
}
function point({ x, y }: { x: number; y: number }) {
  GuideSpots.setLesson({ x: Math.min(innerWidth - 42, Math.max(42, x + 64)), y: Math.max(55, y - 64) }, true);
}
export function MetaphorStage({ moment: m }: { moment: Moment }) {
  const { raised } = useFigureRaise();
  const t = useT();
  const spec = MetaphorCatalog.byId(m.id);
  useEffect(() => () => GuideSpots.setLesson(null, true), []);
  if (!spec || !raised) return null;
  const rows = spec.mapping.filter(
    (row) => row.param && m.state.readouts[row.param] && spec.parts.some((p) => p.labelKey === row.thingKey),
  );
  return (
    <div className="met-stage" data-action={m.scene.action} data-limit={!!m.limit}>
      <div style={{ minHeight: 0 }}>
        <Suspense fallback={null}>
          <Canvas
            spec={spec}
            state={m.state}
            action={m.scene.action}
            focus={m.scene.part}
            progress={m.progress}
            yaw={m.yaw}
            t={t}
            reduced={matchMedia("(prefers-reduced-motion: reduce)").matches}
            contrast={
              matchMedia("(prefers-contrast: more), (forced-colors: active), (prefers-reduced-transparency: reduce)")
                .matches
            }
            onSpot={point}
          />
        </Suspense>
      </div>
      <div className="met-strip">
        {(rows.length ? rows : spec.mapping).slice(0, 4).map((row) => {
          const symbol = row.param && m.symbols[row.param];
          return (
            <span key={row.thingKey}>
              {t(row.thingKey)} ↔ {t(row.conceptKey)}{" "}
              {symbol && <MathView latex={symbol.normalize("NFKC").replace(/(\d+)$/, "_{$1}")} />}
              {row.param && m.state.readouts[row.param] ? " · " + m.state.readouts[row.param] : ""}
            </span>
          );
        })}
      </div>
      <div aria-live="polite">
        {m.limit && (
          <div className="met-limit">
            <strong>{t("metaphor.limit")}</strong> {t(m.limit)}
          </div>
        )}
      </div>
    </div>
  );
}
