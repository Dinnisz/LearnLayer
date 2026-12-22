import { ScorePlayback } from "./ScorePlayback";
import { MetaphorFixture } from "./MetaphorFixture";
import * as T from "three";
import { useEffect, useRef } from "react";
import * as props from "@core/metaphors/props";
import { scene } from "@core/metaphors/sceneKit";
import { translatorFor } from "@core/i18n";
import { objects, lit } from "../../metaphors/sceneObjects";
const q = new URLSearchParams(location.search);
const t = translatorFor(q.get("lang") === "en" ? "en" : "pt-PT", "windows");
const entries = Object.entries(props);
function Gallery() {
  const canvas = useRef<HTMLCanvasElement>(null);
  useEffect(() => {
    const element = canvas.current!;
    const renderer = new T.WebGLRenderer({ canvas: element, alpha: true, antialias: true });
    const camera = new T.OrthographicCamera(0, 32, 24, 0, 0.1, 30);
    camera.position.z = 8;
    const root = lit(renderer);
    if (q.has("assembly")) {
      const model = objects(
        scene([
          ...props.pump({ at: [-2.28, 0, 0] }),
          ...props.pipe({
            path: [
              [-1.58, 0, 0],
              [-0.65, 0, 0],
              [0.65, 0, 0],
              [2.12, 0, 0],
            ],
            radius: 0.215,
          }),
          ...props.neck({ at: [0.03, 0, 0], focused: true }),
          ...props.manometer({ at: [2.13, 0.77, 0], scale: 0.88 }),
        ]),
      );
      const cam = new T.OrthographicCamera(-3.85, 3.85, 2.88, -2.88, 0.1, 30);
      cam.position.z = 10;
      model.group.rotation.set(0.34, -0.43, 0);
      model.group.position.y = -0.12;
      root.add(model.group);
      renderer.setSize(1600, 1200, false);
      renderer.render(root, cam);
      element.dataset.ready = "1";
      return () => {
        model.dispose();
        renderer.dispose();
      };
    }
    renderer.setSize(1600, 1200, false);
    const cleanup: (() => void)[] = [];
    entries.forEach(([key, create], i) => {
      const x = (i % 10) * 160,
        y = 1200 - (Math.floor(i / 10) + 1) * 200 + 49;
      const model = objects(
        scene(
          create({
            focused: q.has("focus"),
            scale: key === "person" ? 1.5 : key === "group" ? 1.22 : 1,
            reduced: q.has("reduced"),
          }),
        ),
        q.has("contrast"),
      );
      model.group.rotation.set(0.31, Math.max(-1.22, Math.min(0.67, Number(q.get("yaw") ?? -0.48))), 0);
      root.add(model.group);
      model.group.position.set((x + 80) / 50, (y + 66) / 50, 0);
      cleanup.push(model.dispose);
    });
    renderer.render(root, camera);
    cleanup.forEach((f) => f());
    element.dataset.ready = "1";
    return () => renderer.dispose();
  }, []);
  return (
    <div style={{ position: "relative", width: "100vw", height: "75vw", background: "#101114", color: "white" }}>
      <canvas ref={canvas} aria-label={t("metaphor.props")} style={{ width: "100%", height: "100%" }} />
      <div
        style={{
          position: "absolute",
          inset: 0,
          display: "grid",
          gridTemplateColumns: "repeat(10,1fr)",
          gridAutoRows: "12.5vw",
        }}
      >
        {q.has("assembly") ? (
          <div style={{ position: "absolute", bottom: "9%", width: "100%", textAlign: "center", fontSize: "2vw" }}>
            {["pump", "pipe", "neck", "manometer"].map((k) => t(`metaphor.props.${k}`)).join("   ·   ")}
          </div>
        ) : (
          entries.map(([key]) => (
            <div
              key={key}
              style={{
                textAlign: "center",
                fontSize: "1vw",
                paddingTop: "9.25vw",
                borderBottom: "1px solid #ffffff20",
              }}
            >
              {t(`metaphor.props.${key}`)}
            </div>
          ))
        )}
      </div>
    </div>
  );
}
import { useState } from "react";
import { MetaphorCatalog } from "@core/metaphors/catalog";
import { initial } from "@core/metaphors/spec";
import MetaphorCanvas, { warm } from "../../metaphors/MetaphorCanvas";
export function MetaphorDemo() {
  if (q.has("fixture")) return <MetaphorFixture level={q.get("level") ?? "R0"} />;
  if (q.has("score"))
    return (
      <ScorePlayback
        id={q.get("score")!}
        loud={q.has("loud")}
        seconds={Number(q.get("beat") ?? 2.8)}
        still={q.has("shot") ? { shot: Number(q.get("shot")), at: Number(q.get("at") ?? 1) } : undefined}
      />
    );
  return q.has("props") ? <Gallery /> : q.has("profile") ? <Profile /> : <Preview />;
}
function galleryArea(s: ReturnType<typeof MetaphorCatalog.all>[number]) {
  return s.id === "hiking-map" || s.id === "bucket-rate" ? "calculus" : s.areas.at(-1);
}
function Preview() {
  const [params, set] = useState(q);
  const spec = MetaphorCatalog.byId(params.get("id") ?? "water-circuit") ?? MetaphorCatalog.all()[0];
  const variant = params.get("variant") ?? spec.variants[0];
  const action = params.get("action") ?? spec.actions[0].id;
  const br = spec.breaks.find((b) => b.id === params.get("limit") || b.visual === action);
  const time = params.get("t");
  const focus =
    params.get("part") ??
    (
      {
        open: "narrow1",
        narrow: "narrow1",
        addParallel: "junction",
        measureFlow: "flowMeter",
        measurePressure: "pressureGauge",
        cutPipe: "pipe",
        fill: spec.id === "bucket-rate" ? "bucket" : "guests",
        pause: "rateGauge",
        arrive: "door",
        serve: "counter",
        popPlate: "plateStack",
        pushPlate: "plateStack",
      } as Record<string, string>
    )[action] ??
    spec.parts[0].id;
  const state = (() => {
    const s = initial(spec, variant);
    if (params.get("level") === "R1") return s;
    const readouts: Record<string, string> = {};
    for (const [id, p] of Object.entries(spec.params)) {
      if (variant === "exponential" && ["inflow", "outflow", "rate"].includes(id)) continue;
      if ((spec.tier === "Q" || (spec.id === "balloons-vsepr" && id === "angle")) && Number.isFinite(s.values[id]))
        readouts[id] =
          (variant.startsWith("AX") ? "≈ " : "") +
          s.values[id].toLocaleString("pt-PT", {
            maximumSignificantDigits: 4,
            notation: Math.abs(s.values[id]) >= 1e7 ? "scientific" : "standard",
          }) +
          " " +
          (variant === "stockFlow"
            ? ""
            : spec.id === "bucket-rate" && variant === "exponential" && p.unit === "m³"
              ? "V"
              : p.unit);
    }
    return {
      ...s,
      readouts,
      ...(spec.id === "phone-book-binary"
        ? { items: ["1", "3", "5", "7", "9", "12", "16"] }
        : spec.id === "train-cars-linked-list"
          ? { items: ["A", "B", "C"] }
          : spec.id === "odometer-binary" || spec.id === "labeled-boxes-variables"
            ? { items: [] }
            : {}),
      ...(spec.id === "restaurant-queue"
        ? {
            items: ["A", "B", "C"],
            ops: variant === "lifo" ? ["push D", "pop", "push E"] : ["enqueue D", "dequeue", "enqueue E"],
          }
        : {}),
    };
  })();
  useEffect(() => {
    function change() {
      set(new URLSearchParams(location.search));
    }
    window.addEventListener("popstate", change);
    return () => window.removeEventListener("popstate", change);
  }, []);
  function pick(k: string, v: string) {
    const next = new URLSearchParams(params);
    if (k === "id") {
      next.delete("variant");
      next.delete("action");
      next.delete("limit");
    }
    if (k === "action") next.delete("limit");
    next.set(k, v);
    next.delete("t");
    history.replaceState(null, "", "?" + next);
    set(next);
  }
  return (
    <main
      style={{
        background: "#101114",
        color: "white",
        height: "100vh",
        display: "grid",
        gridTemplateRows: "auto 1fr auto",
        padding: "3vh 5vw",
        gap: "1vh",
      }}
    >
      <header style={{ display: "flex", alignItems: "center", gap: "2vw", fontSize: "1.3vw" }}>
        <strong style={{ fontSize: "2.15vw", marginRight: "auto" }}>{t(spec.titleKey)}</strong>
        {time ? (
          <span>
            {variant} / {action} · {time === "end" ? "100" : Number(time) * 100}%
          </span>
        ) : (
          <>
            <select value={spec.id} onChange={(e) => pick("id", e.target.value)}>
              {Array.from(new Set(MetaphorCatalog.all().map(galleryArea))).map((area) => (
                <optgroup key={area} label={t(`metaphor.area.${area}`)}>
                  {MetaphorCatalog.all()
                    .filter((s) => galleryArea(s) === area)
                    .map((s) => (
                      <option key={s.id} value={s.id}>
                        {t(s.titleKey)}
                      </option>
                    ))}
                </optgroup>
              ))}
            </select>
            {Object.entries({
              variant: spec.variants,
              action: spec.actions.map((a) => a.id),
              limit: ["—", ...spec.breaks.map((b) => b.id)],
            }).map(([k, opts]) => (
              <select key={k} value={params.get(k) ?? opts[0]} onChange={(e) => pick(k, e.target.value)}>
                {opts.map((o) => (
                  <option key={o}>{o}</option>
                ))}
              </select>
            ))}
            <button onClick={() => set(new URLSearchParams(params))}>↻</button>
          </>
        )}
      </header>
      <div style={{ minHeight: 0 }}>
        <MetaphorCanvas
          spec={spec}
          state={state}
          action={action}
          t={t}
          focus={focus}
          progress={time === "end" ? 1 : time ? Number(time) : undefined}
          reduced={params.has("reduced")}
          contrast={params.has("contrast")}
          poster={params.has("nowebgl")}
        />
      </div>
      <footer style={{ fontSize: "1.35vw", padding: "1em", borderTop: "1px solid #fff3" }}>
        {br
          ? t(br.cardKey)
          : spec.parts
              .filter((p) => spec.build(state).parts.some((b) => b.id.split(".")[0] === p.id))
              .map((p) => t(p.labelKey))
              .filter((v, i, a) => a.indexOf(v) === i)
              .join(" · ")}
      </footer>
    </main>
  );
}

// The same preparation as a streamed lesson, with the start of the beat marked independently.
function Profile() {
  const spec = MetaphorCatalog.byId(q.get("id") ?? "water-circuit")!;
  const [state] = useState(() => initial(spec, q.get("variant") ?? spec.variants[0]));
  const [start, begin] = useState(0);
  useEffect(() => {
    warm(spec, state);
    const timer = setTimeout(() => begin(performance.now()), 350);
    return () => clearTimeout(timer);
  }, [spec, state]);
  return (
    <div style={{ background: "#101114", width: "100vw", height: "100vh", display: "grid", placeItems: "center" }}>
      <div data-start={start} style={{ width: "70vw", height: "76vh" }}>
        {start > 0 && (
          <MetaphorCanvas spec={spec} state={state} t={t} action={spec.actions[0].id} focus={spec.parts[0].id} />
        )}
      </div>
    </div>
  );
}
