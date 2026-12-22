import "../../metaphors/comparison.css";
import { useEffect, useMemo, useState } from "react";
import { MetaphorSelector } from "@core/metaphors/selection";
import { MetaphorCatalog } from "@core/metaphors/catalog";
import { validate } from "@core/metaphors/metaphorLesson";
import { moment, type Moment } from "@core/metaphors/metaphorScript";
import { MascotLessons } from "@core/lesson/mascotLesson";
import { translatorFor } from "@core/i18n";
import MetaphorCanvas from "../../metaphors/MetaphorCanvas";
import { quiet } from "../../metaphors/quiet";

const scores = import.meta.glob("../../../core/metaphors/fixtures/scores/*.json", { eager: true, import: "default" });
/** Development playback of a reference lesson's five shots: ?demo=metaphors&score=<id>[&loud=1][&beat=2.8]. */
export function ScorePlayback({ id, loud, seconds }: { id: string; loud: boolean; seconds: number }) {
  if (loud) Object.assign(quiet, { labels: true, thread: true, board: true, badges: true, ghost: true, orbit: true });
  const moments = useMemo(() => {
    const raw = Object.entries(scores).find(([k]) => k.endsWith("/" + id + ".json"))?.[1] as
      { ctx: { questionText: string; work: string }; analogy: unknown } | undefined;
    if (!raw) return [];
    const ctx = {
      ...raw.ctx,
      language: "pt" as const,
      // &idea: as told before the solution is on screen, with none of the exercise's numbers.
      ideaOnly: new URLSearchParams(location.search).has("idea"),
      metaphors: MetaphorSelector.scored({ question: raw.ctx.questionText, work: raw.ctx.work }),
    };
    const lesson = validate(ctx, MascotLessons.decode(JSON.stringify({ ...raw, summary: null })));
    const out: Moment[] = [];
    let prev: Moment | null = null;
    for (const b of lesson.beats) {
      const m = moment(lesson.review, b, prev);
      if (m) out.push({ ...m, say: b.say });
      prev = m ?? prev;
    }
    return out;
  }, [id]);
  const [i, setI] = useState(0);
  const [p, setP] = useState(0);
  useEffect(() => {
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
  }, [i, moments.length, seconds]);
  const t = translatorFor("pt-PT", "windows");
  // &stills: the five shots side by side, each as its sentence ends, to look a whole scene over at once.
  if (new URLSearchParams(location.search).has("stills"))
    return (
      <main style={{ background: "#14161c", color: "white", display: "grid", gridTemplateColumns: "repeat(5, 1fr)" }}>
        {moments.map((one, n) => (
          <figure key={n} style={{ margin: 0 }}>
            <div style={{ height: 270 }}>
              <MetaphorCanvas
                spec={MetaphorCatalog.byId(one.id)!}
                state={one.state}
                shot={one.scene.shot}
                from={one.scene.from}
                to={one.scene.to}
                action={one.scene.action}
                focus={one.scene.part}
                progress={0.98}
                startFrame={one.start}
                symbols={one.symbols}
                say={one.say}
                limit={!!one.limit}
                reduced
                t={t}
              />
            </div>
            <figcaption style={{ font: "13px sans-serif", padding: "2px 6px", height: 34 }}>
              {n + 1} [{one.scene.part}] {one.say}
            </figcaption>
          </figure>
        ))}
      </main>
    );
  const m = moments[i];
  const spec = m && MetaphorCatalog.byId(m.id);
  if (!m || !spec) return <p>no score {id}</p>;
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
