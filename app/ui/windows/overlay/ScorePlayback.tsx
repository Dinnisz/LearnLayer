import "../../metaphors/comparison.css";
import { useEffect, useMemo, useState } from "react";
import { MetaphorSelector } from "@core/metaphors/selection";
import { MetaphorCatalog } from "@core/metaphors/catalog";
import { validate } from "@core/metaphors/metaphorLesson";
import { moment, type Moment } from "@core/metaphors/metaphorScript";
import { illustration } from "@core/metaphors/illustration";
import { MascotLessons } from "@core/lesson/mascotLesson";
import { translatorFor } from "@core/i18n";
import MetaphorCanvas from "../../metaphors/MetaphorCanvas";
import { quiet } from "../../metaphors/quiet";

const scores = import.meta.glob("../../../core/metaphors/fixtures/scores/*.json", { eager: true, import: "default" });
/** Development playback of a reference lesson's five shots: ?demo=metaphors&score=<id>[&loud=1][&beat=2.8]. With
 * &shot=<0–4>&at=<0–1> one shot stands still at that moment, to photograph it. */
export function ScorePlayback({
  id,
  loud,
  seconds,
  still,
}: {
  id: string;
  loud: boolean;
  seconds: number;
  still?: { shot: number; at: number };
}) {
  if (loud) Object.assign(quiet, { labels: true, thread: true, board: true, badges: true, ghost: true, orbit: true });
  const moments = useMemo(() => {
    const raw = Object.entries(scores).find(([k]) => k.endsWith("/" + id + ".json"))?.[1] as
      { ctx: { questionText: string; work: string }; analogy: unknown } | undefined;
    if (!raw) return [];
    const ctx = {
      ...raw.ctx,
      language: "pt" as const,
      metaphors: MetaphorSelector.scored({ question: raw.ctx.questionText, work: raw.ctx.work }),
    };
    const lesson = validate(ctx, MascotLessons.decode(JSON.stringify({ ...raw, summary: null })));
    // &picture=<statement>: the same shots as the number-free picture of another exercise.
    const picture = new URLSearchParams(location.search).get("picture");
    const scene = MetaphorCatalog.byId(id);
    if (picture && scene && lesson.review) {
      const state = illustration(scene, lesson.review.state?.variant ?? scene.variants[0]!, {}, picture, "");
      if (!state) return [];
      Object.assign(lesson.review, { level: "R1", illustration: true, state });
    }
    const out: Moment[] = [];
    let prev: Moment | null = null;
    for (const b of lesson.beats) {
      const m = moment(lesson.review, b, prev);
      if (m) out.push({ ...m, say: b.say });
      prev = m ?? prev;
    }
    return out;
  }, [id]);
  const [i, setI] = useState(still?.shot ?? 0);
  const [p, setP] = useState(still?.at ?? 0);
  const frozen = !!still;
  useEffect(() => {
    if (frozen) return;
    const start = performance.now();
    let raf = 0;
    const tick = (now: number) => {
      const k = Math.min(1, (now - start) / (seconds * 1000));
      setP(k);
      if (k < 1) raf = requestAnimationFrame(tick);
      else if (i < moments.length - 1) setTimeout(() => setI(i + 1), 500);
      else document.body.dataset.done = "1";
    };
    raf = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(raf);
  }, [i, moments.length, seconds, frozen]);
  const m = moments[i];
  const spec = m && MetaphorCatalog.byId(m.id);
  if (!m || !spec) return <p>no score {id}</p>;
  const t = translatorFor("pt-PT", "windows");
  return (
    <main style={{ background: "#14161c", color: "white", height: "100vh", display: "grid", placeItems: "center" }}>
      <div style={{ width: "78vw", height: "78vh" }}>
        <MetaphorCanvas
          spec={spec}
          state={m.state}
          shot={m.scene.shot}
          mistake={m.mistake}
          from={m.scene.from}
          to={m.scene.to}
          action={m.scene.action}
          focus={m.scene.part}
          progress={p}
          startFrame={m.start}
          symbols={m.symbols}
          say={m.say}
          limit={!!m.limit}
          t={t}
        />
      </div>
    </main>
  );
}
