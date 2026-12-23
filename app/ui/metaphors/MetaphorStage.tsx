import { drawn } from "@core/metaphors/diagnostics";
import type { Review } from "@core/metaphors/metaphorLesson";
import { lazy, Suspense, useEffect } from "react";
import { registry } from "@core/metaphors/registry";
import type { Moment } from "@core/metaphors/metaphorScript";
import { useT } from "../i18n";

import { GuideSpots } from "../lesson/guideSpot";
import { useFigureRaise } from "../lesson/RaisedFigure";
const load = () => import("./MetaphorCanvas");
export const Canvas = lazy(load);
export function prepareMetaphor(review?: Review) {
  const id = review?.declaration.id,
    spec = id && registry.byId(id);
  return load().then((module) => {
    if (spec && review?.state) module.warm(spec, review.state);
  });
}
function point(p: { x: number; y: number }) {
  GuideSpots.setLesson(p, true);
}
export function MetaphorLimit({ card }: { card: string }) {
  const t = useT();
  return (
    <div className="figure-raise-caption met-limit" aria-live="polite">
      <span>
        <strong>{t("metaphor.limit")}:</strong> {t(card)}
      </span>
    </div>
  );
}
export function MetaphorStage({ moment: m }: { moment: Moment }) {
  const { raised } = useFigureRaise();
  const t = useT();
  const spec = registry.byId(m.id);
  useEffect(() => () => GuideSpots.setLesson(null, true), []);
  if (!spec || !raised) return null;
  return (
    <div className="met-stage" data-action={m.scene.action} data-limit={!!m.limit}>
      <Suspense fallback={null}>
        <Canvas
          spec={spec}
          state={m.state}
          shot={m.scene.shot}
          mistake={m.mistake}
          from={m.scene.from}
          to={m.scene.to}
          action={m.scene.action}
          focus={m.scene.part}
          progress={m.progress}
          startFrame={m.start}
          duration={m.duration}
          yaw={m.yaw}
          symbols={m.symbols}
          say={m.say}
          limit={!!m.limit}
          t={t}
          reduced={matchMedia("(prefers-reduced-motion: reduce)").matches}
          contrast={
            matchMedia("(prefers-contrast: more), (forced-colors: active), (prefers-reduced-transparency: reduce)")
              .matches
          }
          onSpot={point}
          onDraw={(mode) => drawn(m.scene, mode)}
        />
      </Suspense>
    </div>
  );
}
