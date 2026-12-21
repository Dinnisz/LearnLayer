import { quiet, shownRows, shownBadge } from "./quiet";
import { transfer } from "./transfer";
import { LessonBoard } from "./LessonBoard";
import * as T from "three";
import { useLayoutEffect, useRef, useMemo, useState } from "react";
import type { Translator } from "@core/i18n";
import type { MetaphorSpec, MetaphorState } from "@core/metaphors/types";
import { draggedView } from "@core/illustrations/figureTurn";
import { beginTurn, continueTurn } from "../figures/turnDrag";
import { objects, lit } from "./sceneObjects";
import { cameraFor, project, labels, addOutline, extentOf, fitDistance, screenBox, type Extent } from "./anchors";
import { easeInOut, keyframes, speechClock, ramp, easeOut, entrance, afterEntrance } from "@core/metaphors/motion";
import { animator, framing } from "./animators";
import { MetaphorPoster } from "./MetaphorPoster";
import { sentenceAt, mentions, held, holdPoint, type Mention } from "@core/metaphors/narration";
import "./metaphors.css";
const built = new WeakMap<MetaphorState, ReturnType<MetaphorSpec["build"]>>();
function sceneFor(spec: MetaphorSpec, state: MetaphorState) {
  const cached = built.get(state) ?? spec.build(state);
  built.set(state, cached);
  return cached;
}
function createRenderer() {
  const renderer = new T.WebGLRenderer({ alpha: true, antialias: true });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
  return renderer;
}
let active = false;
let prepared: T.WebGLRenderer | undefined, expiry: number | undefined;
let releasePreview: (() => void) | undefined;
function discardPreview() {
  releasePreview?.();
  releasePreview = undefined;
  prepared?.dispose();
  prepared?.forceContextLoss();
  prepared = undefined;
}
export function warm(spec: MetaphorSpec, state: MetaphorState) {
  if (prepared || active) return;
  const scene = sceneFor(spec, state);
  try {
    prepared = createRenderer();
    const world = lit(prepared);
    const { group, dispose } = objects(scene);
    // Keep shader programs referenced until the full-size view has rendered.
    // Disposing the last material now would evict the warmed program from Three.
    releasePreview = dispose;
    world.add(group);
    prepared.setSize(96, 64, false);
    prepared.render(world, cameraFor(scene, 96, 64));
    expiry = window.setTimeout(discardPreview, 45000);
  } catch {
    discardPreview();
  }
}
export interface ViewProps {
  spec: MetaphorSpec;
  state: MetaphorState;
  action: string;
  focus?: string | null;
  t: Translator;
  progress?: number;
  shot?: number;
  mistake?: string | null;
  from?: number;
  to?: number;
  startFrame?: ReturnType<MetaphorSpec["simulate"]>;
  duration?: number;
  reduced?: boolean;
  contrast?: boolean;
  poster?: boolean;
  yaw?: number | null;
  /** The exercise's letters by parameter, written into the labels (x for the bag, R for the resistor). */
  symbols?: Record<string, string>;
  /** The line the mascot is saying with this scene: shown under the figure, the words that name a piece lit. */
  say?: string;
  /** The beat says where the analogy stops: its card is the caption. */
  limit?: boolean;
  onDraw?: (mode: string) => void;
  onSpot?: (p: { x: number; y: number }) => void;
}
export default function MetaphorCanvas({
  spec,
  state,
  action,
  focus,
  t,
  progress: narrationProgress,
  shot,
  mistake,
  from = 0,
  to = 1,
  startFrame,
  duration,
  reduced,
  contrast,
  poster,
  yaw,
  symbols,
  say,
  limit,
  onDraw,
  onSpot,
}: ViewProps) {
  const canvas = useRef<HTMLDivElement>(null);
  const host = useRef<HTMLDivElement>(null);
  const [aspect, setAspect] = useState(16 / 9);
  const [failed, fail] = useState(false);
  const fallback = failed || poster;
  // Voice ticks continue in a static view. Only pose or size changes should redraw it.
  const [silent, setSilent] = useState(0);
  useLayoutEffect(() => {
    if (shot == null || narrationProgress != null || fallback) return;
    const start = performance.now();
    let token = 0;
    function tick(now: number) {
      const u = Math.min(1, (now - start) / ((duration ?? 3) * 1000));
      setSilent(u);
      if (u < 1) token = requestAnimationFrame(tick);
    }
    token = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(token);
  }, [shot, narrationProgress, fallback, duration]);
  const progress = fallback ? 1 : (narrationProgress ?? (shot != null ? silent : undefined));
  const scene = useMemo(() => sceneFor(spec, state), [spec, state]);
  const map = useMemo(() => labels(spec, state, scene, t, focus, symbols), [spec, state, scene, t, focus, symbols]);
  const seconds = spec.actions.find((a) => a.id === action)?.seconds ?? 3;
  const last = useMemo(() => spec.simulate(state, action, to * seconds), [state, action, seconds, spec, to]);
  const rows = useMemo(
    () =>
      map
        .filter(({ part }) => {
          if (shot != null && (shot === 0 || part.id.split(".")[0] !== focus)) return false;
          const frame = last.parts;
          let id = part.id;
          while (!(id in frame) && id.includes(".")) id = id.slice(0, id.lastIndexOf("."));
          return frame[id]?.presence !== 0;
        })
        .slice(0, onSpot ? 3 : 4),
    [map, onSpot, last, shot, focus],
  );
  // The words that name a piece: the focused part by its label, and every bound piece by the exercise's letter.
  const names = useMemo(() => {
    const part = spec.parts.find((p) => p.id === focus);
    return part ? [{ key: part.id, label: t(part.labelKey) }] : [];
  }, [spec, focus, t]);
  const letters = useMemo(
    () =>
      spec.mapping.flatMap((m) => {
        const id = spec.parts.find((p) => p.labelKey === m.thingKey)?.id;
        const symbol = m.param ? symbols?.[m.param] : undefined;
        return id && symbol ? [{ key: id, symbol }] : [];
      }),
    [spec, symbols],
  );
  const spoken = say ? Math.floor((progress ?? 1) * say.length) : 0;
  // A limit beat has its own card under the figure; the sentence would only repeat it.
  const said = say && (shot != null || !limit) ? sentenceAt(say, progress ?? 1) : null;
  // Where the analogy stops working the ring turns dashed, round the piece last talked about if the sentence names none.
  const lastFocus = useRef<string | null>(null);
  if (focus) lastFocus.current = focus;
  const ringTarget = useRef<string | null | undefined>(focus);
  ringTarget.current = focus ?? (limit && quiet.limitSign ? lastFocus.current : focus);
  // A dashed ring may circle a whole piece (the pipe, the track): it marks where the comparison breaks.
  const ringWide = useRef(false);
  ringWide.current = !!limit && quiet.limitSign;
  const captioned = !!said;
  const marks: Mention[] = said ? mentions(said.text, names, letters) : [];
  const named = new Set(marks.filter((m) => said!.start + m.from <= spoken).map((m) => m.key));
  // Where in the line the focused part is first named: the action holds there for a moment while it is said.
  const keyWord = useMemo(() => {
    if (!say) return null;
    const m = mentions(say, names)[0];
    return m ? m.from / say.length : null;
  }, [say, names]);
  const tilt = useRef<number | null>(null);
  // When the figure first drew, and the action it opened with: the entrance plays once per figure, not per beat.
  const arrival = useRef<{ at: number; action: string } | null>(null);
  const view = useRef<number | null>(null);
  const pose = useRef({
    progress,
    yaw,
    focus,
    onSpot,
    rows,
    action,
    seconds,
    last,
    startFrame,
    duration,
    keyWord,
    captioned: false,
  });
  const refresh = useRef<() => void>(() => {});
  useLayoutEffect(() => {
    pose.current = {
      progress,
      yaw,
      focus,
      onSpot,
      rows,
      action,
      seconds,
      last,
      startFrame,
      duration,
      keyWord,
      captioned,
    };
    refresh.current();
  }, [progress, yaw, focus, onSpot, rows, action, seconds, last, startFrame, duration, keyWord, spoken, captioned]);
  const angle = yaw == null ? scene.camera.yaw : (yaw * Math.PI) / 180;
  useLayoutEffect(() => {
    const el = host.current!;
    const target = canvas.current;
    let surface: HTMLCanvasElement | undefined;
    let world: T.Scene;
    let renderer: T.WebGLRenderer | undefined;
    if (target && !fallback) {
      try {
        window.clearTimeout(expiry);
        renderer = prepared ?? createRenderer();
        prepared = undefined;
        active = true;
        surface = renderer.domElement;
        target.append(surface);
        world = lit(renderer);
        renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
      } catch {
        discardPreview();
        renderer?.dispose();
        active = false;
        surface?.remove();
        queueMicrotask(() => fail(true));
        return;
      }
    } else world = lit();
    // Choose a member already visible during the sentence, even when the last
    // slot in the model is empty (for example a partly filled subshell).
    const middle = spec.simulate(state, action, 0.5 * (from + to) * seconds).parts;
    const { group, dispose, sync } = objects(
      scene,
      contrast,
      focus,
      reduced,
      spec.id,
      (id) => (middle[id]?.presence ?? 1) > 0.05,
    );
    world.add(group);
    const update = animator(scene, group, sync, reduced);
    // Frame what each action draws (its start, middle and end), so nothing leaves the frame and the figure fills it;
    // between actions the camera eases from one framing to the next.
    const extents = new Map<string, Extent>();
    // Where the part being talked about ends each action: the camera leans a little towards a small one.
    const near = new Map<string, { center: T.Vector3; share: number }>();
    for (const a of spec.actions) {
      const outline: T.Vector3[] = [];
      for (const k of [0, 0.25, 0.5, 0.75, 1]) {
        update(spec.simulate(state, a.id, k * a.seconds));
        addOutline(group, outline);
      }
      const extent = extentOf(outline);
      if (extent) extents.set(a.id, extent);
      if (!focus || !extent) continue;
      const piece = new T.Box3().setFromPoints(addOutline(group, [], focus));
      if (piece.isEmpty()) continue;
      const whole = new T.Box3().setFromPoints(outline);
      const share = piece.getSize(new T.Vector3()).length() / Math.max(1e-6, whole.getSize(new T.Vector3()).length());
      near.set(a.id, { center: piece.getCenter(new T.Vector3()), share });
    }
    // The previous beat's pose, faint behind the new one: what changed reads as before and after.
    const ghost = import.meta.env.DEV && quiet.ghost ? objects(scene, contrast, null, reduced) : null;
    const ghostUpdate = ghost && animator(scene, ghost.group, ghost.sync, true);
    const faint = new T.MeshBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0, depthWrite: false });
    if (ghost) {
      ghost.group.renderOrder = -1;
      world.add(ghost.group);
    }
    let ghostOf: ViewProps["startFrame"] | null = null;
    const ring = el.querySelector<SVGEllipseElement>(".met-ring");
    const box = { x0: 0, y0: 0, x1: 0, y1: 0 };
    const halo = { x: 0, y: 0, rx: 0, ry: 0, on: false };
    const fit = { center: new T.Vector3(), distance: 0, key: "", target: 0, at: 0 };
    const aim = new T.Vector3();
    let lean: { center: T.Vector3; share: number } | undefined;
    let grown = false;
    const overlay = reduced && surface ? document.createElement("canvas") : null;
    if (overlay) target?.append(overlay);
    let lastKey = -1;
    let lastStart: ViewProps["startFrame"];
    let manual = false;
    let flight: (() => void) | undefined;

    let token = 0,
      start = performance.now(),
      previous = "",
      frames = 0;
    let w = 0,
      h = 0,
      camera: T.PerspectiveCamera;
    let hiddenAt: number | null = null;
    const draw = () => {
      cancelAnimationFrame(token);
      if (document.hidden) {
        hiddenAt ??= performance.now();
        return;
      }
      if (hiddenAt != null) {
        start += performance.now() - hiddenAt;
        hiddenAt = null;
      }
      if (!el.clientWidth || !el.clientHeight) return;
      const { action, seconds, progress, focus, rows, yaw, onSpot, last, startFrame, duration, keyWord, captioned } =
        pose.current;
      if (previous !== action || lastStart !== startFrame) {
        lastStart = startFrame;
        manual = false;
        lastKey = -1;
        previous = action;
        start = performance.now();
      }
      if (w !== el.clientWidth || h !== el.clientHeight) {
        w = el.clientWidth;
        h = el.clientHeight;
        if (fallback) setAspect(w / h);
        renderer?.setSize(w, h, false);
        camera = cameraFor(scene, w, h, tilt.current ?? scene.camera.pitch);
        fit.key = "";
        lastKey = -1;
      }
      const config = spec.actions.find((a) => a.id === action);
      const still = !!(reduced || fallback);
      if (!arrival.current) arrival.current = { at: performance.now(), action };
      const enter = still ? Infinity : (performance.now() - arrival.current.at) / 1000;
      const entering = enter < entrance.seconds;
      const clock =
        progress != null && startFrame
          ? speechClock(progress, duration ?? seconds)
          : {
              u: Math.min(1, progress ?? (performance.now() - start) / 1000 / seconds),
              duration: seconds,
              elapsed: (performance.now() - start) / 1000,
            };
      const sample = (u: number) =>
        u === 1
          ? last
          : u === 0 && startFrame
            ? startFrame
            : spec.simulate(state, action, (from + (to - from) * u) * seconds);
      const keys =
        reduced && !fallback ? keyframes(clock.u, clock.duration, config?.phases ?? [0, 0.33, 0.67, 1]) : null;
      const opening = !still && action === arrival.current.action && !startFrame;
      // Narrated: a short hold (about half a second) at the phase boundary nearest the word that names the part.
      const pause =
        keyWord != null && progress != null && startFrame && !still
          ? {
              at: holdPoint(speechClock(keyWord, duration ?? seconds).u, config?.phases),
              length: 0.55 / clock.duration,
            }
          : null;
      const u =
        shot === 2 && !still
          ? held(clock.u, pause?.at ?? 0.45, Math.min(0.2, 0.35 / clock.duration))
          : shot != null
            ? clock.u
            : opening
              ? afterEntrance(clock.u, clock.duration)
              : pause
                ? held(clock.u, pause.at, Math.min(0.25, pause.length))
                : clock.u;
      const at = keys ? (keys.mix === 0 ? keys.from : keys.to) : u;
      const frame = sample(at);
      const mix = startFrame && !keys ? ramp(clock.elapsed, 0, Math.min(0.25, clock.duration)) : 1;
      update(frame, startFrame, mix, entering ? enter : Infinity);
      if (import.meta.env.DEV && ghost && ghostUpdate) {
        if (ghostOf !== (startFrame ?? null)) {
          ghostOf = startFrame ?? null;
          if (startFrame) ghostUpdate(startFrame);
          // Each mesh has a single-pass material. Reserve the full scene (including
          // hidden pieces and instanced shadows) before allocating any trails.
          let remaining = 60;
          group.traverse((o) => {
            if (o instanceof T.Mesh) remaining--;
          });
          const maxGhosts = Math.min(12, remaining);
          let ghosts = 0;
          for (const o of ghost.group.children) {
            let id = o.name;
            while (!(id in last.parts) && !(startFrame && id in startFrame.parts) && id.includes("."))
              id = id.slice(0, id.lastIndexOf("."));
            const a = startFrame?.parts[id],
              b = last.parts[id];
            const moved =
              !!a && (a.presence ?? 1) > 0.5 && (!b || (b.presence ?? 1) < 0.5 || far(a.position, b.position));
            o.visible =
              moved &&
              ghosts < maxGhosts &&
              o instanceof T.Mesh &&
              !(o instanceof T.InstancedMesh) &&
              !o.name.includes(".cue");
            if (o.visible) ghosts++;
            if (o.visible) (o as T.Mesh).material = faint;
          }
        }
        // In while the pieces move away, out once they have settled.
        faint.opacity = startFrame && !contrast ? 0.18 * ramp(clock.u, 0.05, 0.3) * (1 - ramp(clock.u, 0.8, 1)) : 0;
        ghost.group.visible = faint.opacity > 0;
      }
      const extent = extents.get(action);
      if (extent) {
        const now = performance.now();
        if (fit.key !== action) {
          const first = !fit.key;
          grown = false;
          fit.key = action;
          fit.target = fitDistance(scene, w / h, tilt.current ?? scene.camera.pitch, extent);
          lean = near.get(action);
          // A small part in focus is brought closer (up to 14 %), never out of the frame's middle.
          if (lean && lean.share < 0.5) fit.target *= 1 - 0.14 * Math.min(1, (0.5 - lean.share) / 0.3);
          if (first || still) {
            fit.distance = fit.target;
            fit.center.copy(extent.center);
            if (lean && lean.share < 0.5) fit.center.lerp(lean.center, 0.3);
          }
          fit.at = now;
        }
        // A damped glide (about 0.5 s) to the next action's framing, never a cut.
        const k = still ? 1 : 1 - Math.exp(-Math.min(0.1, (now - fit.at) / 1000) * 9);
        fit.at = now;
        fit.distance += (fit.target - fit.distance) * k;
        aim.copy(extent.center);
        if (lean && lean.share < 0.5 && !manual) aim.lerp(lean.center, 0.3);
        fit.center.lerp(aim, k);
        camera.position.z = fit.distance;
      }
      framing(
        scene,
        group,
        camera,
        manual || reduced || fallback || yaw != null
          ? undefined
          : quiet.orbit
            ? (config?.camera ??
              (shot != null ? { dolly: shot === 2 ? 0.11 : 0.045, orbit: shot === 4 ? -4 : 4 } : undefined))
            : shot != null
              ? { dolly: shot === 2 ? 0.08 : 0, orbit: 0 }
              : config?.camera && { ...config.camera, orbit: 0 },
        clock.u,
        yaw != null ? T.MathUtils.degToRad(yaw) : (view.current ?? scene.camera.yaw),
        tilt.current ?? scene.camera.pitch,
      );
      if (entering && !manual) {
        // A gentle settle while it appears: 3° of orbit and a 4 % dolly that ease out to the exercise view.
        const rest = 1 - easeOut(enter / entrance.seconds);
        if (quiet.orbit) group.rotation.y += T.MathUtils.degToRad(3) * rest;
        camera.zoom *= 1 - 0.04 * rest;
        camera.updateProjectionMatrix();
      }
      // Turn about the figure's own middle, so it sits centred in the frame at every turn.
      if (extent) group.position.copy(fit.center).applyEuler(group.rotation).negate();
      ghost?.group.position.copy(group.position);
      ghost?.group.rotation.copy(group.rotation);
      const shown = entering ? ramp(enter, entrance.labels[0], entrance.labels[1]) : 1;
      if (keys && overlay && surface && renderer) {
        const fading = keys.mix > 0 && keys.mix < 1;
        overlay.style.opacity = String(fading ? 1 - keys.mix : 0);
        surface.style.opacity = String(fading ? keys.mix : 1);
        if (lastKey === at) {
          if (clock.u < 1 && progress == null) token = requestAnimationFrame(draw);
          return;
        }
        if (fading) {
          update(sample(keys.from));
          renderer.render(world, camera);
          overlay.width = surface.width;
          overlay.height = surface.height;
          overlay.getContext("2d")?.drawImage(surface, 0, 0);
          update(frame);
        }
        lastKey = at;
      }
      // With a sentence under it, the figure sits a little higher so the words never cover it.
      if (captioned) camera.setViewOffset(w, h, 0, h * 0.06, w, h);
      else if (camera.view?.enabled) camera.clearViewOffset();
      group.updateMatrixWorld();
      renderer?.render(world, camera);
      // A labelled piece smaller than about 28 px on screen (a bag, a drop, a bit) brings the camera closer, once per
      // action and by at most 12 %, so every named piece can be seen.
      if (extent && !grown && !still && !entering && !manual) {
        grown = true;
        let least = Infinity;
        for (const r of rows)
          if (screenBox(group, r.id, camera, w, h, box)) least = Math.min(least, box.x1 - box.x0, box.y1 - box.y0);
        if (least < 28) fit.target *= Math.max(0.88, least / 28);
      }
      // A thin blue ring drawn round the part being talked about, as the mascot would circle it on paper. A part that
      // already fills most of the frame (the whole balance) needs no ring.
      if (ring) {
        const highlighted =
          shot === 0
            ? (el.querySelector<HTMLElement>(".met-cast [data-lit]")?.dataset.lit ?? ringTarget.current)
            : ringTarget.current;
        const seen = !!highlighted && !entering && screenBox(group, highlighted, camera, w, h, box);
        const rx = (box.x1 - box.x0) / 2 + Math.max(10, w * 0.014),
          ry = (box.y1 - box.y0) / 2 + Math.max(10, w * 0.014);
        const wide = ringWide.current;
        const on = seen && rx < w * (wide ? 0.4 : 0.2) && ry < h * (wide ? 0.42 : 0.3);
        const k = halo.on && on ? 0.25 : 1;
        if (on) {
          halo.x += ((box.x0 + box.x1) / 2 - halo.x) * k;
          halo.y += ((box.y0 + box.y1) / 2 - halo.y) * k;
          halo.rx += (rx - halo.rx) * k;
          halo.ry += (ry - halo.ry) * k;
          ring.setAttribute("cx", halo.x.toFixed(1));
          ring.setAttribute("cy", halo.y.toFixed(1));
          ring.setAttribute("rx", halo.rx.toFixed(1));
          ring.setAttribute("ry", halo.ry.toFixed(1));
        }
        ring.classList.toggle("on", on);
        halo.on = on;
        // A thin line from the word being said to the ring round its piece.

        const thread = import.meta.env.DEV && el.querySelector<SVGPathElement>(".met-thread");
        if (thread) {
          const word = el.querySelector<HTMLElement>(".met-say .lit[data-focus]");
          if (word && on) {
            const a = word.getBoundingClientRect(),
              r = el.getBoundingClientRect();
            const x0 = a.left - r.left + a.width / 2,
              y0 = a.top - r.top;
            const angle = Math.atan2(y0 - halo.y, x0 - halo.x);
            const x1 = halo.x + halo.rx * Math.cos(angle),
              y1 = halo.y + halo.ry * Math.sin(angle);
            thread.setAttribute(
              "d",
              "M" + x0.toFixed(1) + " " + y0.toFixed(1) + " L" + x1.toFixed(1) + " " + y1.toFixed(1),
            );
          }
          thread.classList.toggle("on", !!word && on);
        }
      }
      if (renderer && releasePreview) discardPreview();
      el.dataset.frames = String(++frames);
      if (import.meta.env.DEV && !el.dataset.ready) {
        el.dataset.first = performance.now().toFixed(2);
        el.dataset.calls = String(renderer?.info.render.calls ?? 0);
        el.dataset.triangles = String(renderer?.info.render.triangles ?? 0);
      }
      el.dataset.ready = "1";
      if (shot != null && onSpot) {
        const rect = el.getBoundingClientRect();
        onSpot({ x: Math.max(46, rect.left - 62), y: rect.top + rect.height * 0.44 });
      }
      if (import.meta.env.DEV && quiet.labels) {
        const points = rows
          .map(({ part, id }, i) => {
            const mesh = group.getObjectByName(part.id);
            const point = mesh
              ? new T.Vector3(...part.anchor)
                  .sub(new T.Vector3(...part.position))
                  .multiply(mesh.scale)
                  .add(mesh.position)
                  .toArray()
              : part.anchor;
            const p = project(point, group, camera, w, h);
            if (shot == null && (id === focus || (!focus && i === 0)) && onSpot) {
              // Reserve the gutter outside the frame. Use its settled size even during the spring.
              const rect = el.getBoundingClientRect();
              const side = p.x < w / 2 ? -1 : 1;
              const x = innerWidth / 2 + side * (w / 2 + Math.max(62, w * 0.088));
              onSpot({
                x: T.MathUtils.clamp(x, 46, innerWidth - 46),
                y: T.MathUtils.clamp(rect.top + (rect.height * p.y) / h, 60, innerHeight - 90),
              });
            }
            return { ...p, i };
          })
          .sort((a, b) => a.x - b.x || Number(rows[a.i].id === focus) - Number(rows[b.i].id === focus));
        for (const [j, p] of points.entries()) {
          const right = j >= Math.ceil(points.length / 2);
          const pair = points.filter((_, k) => k >= Math.ceil(points.length / 2) === right).sort((a, b) => a.y - b.y);
          const y = onSpot
            ? T.MathUtils.clamp(
                p.y,
                pair.length === 1 || pair.indexOf(p) === 0 ? h * 0.12 : h * 0.64,
                pair.length === 1 || pair.indexOf(p) > 0 ? h * 0.88 : h * 0.36,
              )
            : pair.length === 1
              ? 0.44 * h
              : pair.indexOf(p) === 0
                ? 0.14 * h
                : 0.84 * h;
          const label = el.querySelector<HTMLElement>('[data-row="' + p.i + '"]')!;
          if (!label) continue;
          const row = rows[p.i],
            mesh = group.getObjectByName(row.part.id);
          const opacity = String((mesh?.userData.presence ?? 1) * shown);
          label.style.opacity = opacity;
          const leader = el.querySelector<SVGGElement>('[data-path="' + p.i + '"]')?.parentElement;
          if (leader) leader.style.opacity = opacity;
          const reading = frame.parts[row.id]?.label;
          const text =
            shot != null &&
            shot < 4 &&
            ((row.id === "mass" && action === "heavier") ||
              (row.id !== "lens" &&
                !["road", "tap", "drain", "pump", "narrow1", "narrow2", "mass", "left"].includes(row.id)))
              ? row.text.split(" · ")[0].split(" = ")[0]
              : row.id === "angleArc" && reading
                ? row.text.split(" · ")[0] + " · " + reading
                : row.text;
          if (label.textContent !== text) label.textContent = text;
          if (
            !flight &&
            shot != null &&
            shot > 0 &&
            shot < 4 &&
            !still &&
            clock.u > 0.18 &&
            clock.u < 0.8 &&
            p.i === 0
          ) {
            const param = spec.mapping.find(
              (m) => m.thingKey === spec.parts.find((part) => part.id === row.id)?.labelKey,
            )?.param;
            const value = param && state.readouts[param],
              caption = el.querySelector(".met-say");
            if (value && caption && text.includes(value)) {
              const rect = el.getBoundingClientRect();
              flight = transfer(value, caption.getBoundingClientRect(), rect.left + p.x, rect.top + p.y);
            }
          }
          label.style.top = y + "px";
          const inset = shot != null ? 8 : onSpot ? -Math.max(0, Math.min(w * 0.046, (innerWidth - w) / 2 - 96)) : 12;
          label.style.left = (right ? w - label.offsetWidth - inset : inset) + "px";
          const x = right ? w - label.offsetWidth / 2 - inset : inset + label.offsetWidth / 2;
          el.querySelector('[data-path="' + p.i + '"]')?.setAttribute("d", "M" + p.x + " " + p.y + " L" + x + " " + y);
          el.querySelector('[data-dot="' + p.i + '"]')?.setAttribute("transform", "translate(" + p.x + " " + p.y + ")");
        }
      }
      const items = el.querySelectorAll<HTMLElement>("[data-item]");
      let index = 0;
      const badges: DOMRect[] = [];
      for (const [id, pose] of Object.entries(frame.parts)) {
        const f =
          id === "length" && spec.id === "speedometer-odometer" && !pose.label
            ? { ...pose, label: state.readouts.distance }
            : pose;
        if (shot != null && shot < 2 && id === "stall.sign") continue;
        if (f.presence === 0 || !f.label || (id === "angleArc" && rows.some((r) => r.id === id))) continue;
        if (!shownBadge(id, spec.id)) continue;
        const node = items[index++],
          obj = group.children.find((c) => c.name === id);
        if (!node || !obj) continue;
        const p = project(obj.position.toArray(), group, camera, w, h);
        node.textContent = f.label;
        node.style.opacity = String((f.presence ?? 1) * shown);
        const radius = node.offsetWidth * 0.5 + 4;
        const x = T.MathUtils.clamp(p.x, radius, w - radius);
        const counter = id === "length" && spec.id === "speedometer-odometer",
          tag = !quiet.badges && quiet.tags.includes(spec.id);
        node.classList.toggle("met-counter", counter);
        node.classList.toggle("met-tag", tag);
        let y = counter || tag ? p.y : p.y - h * 0.184;
        for (let n = 0; n < 8; n++) {
          const rect = new DOMRect(x - radius, y - node.offsetHeight / 2 - 3, 2 * radius, node.offsetHeight + 6);
          if (
            !badges.some(
              (r) => r.left < rect.right && r.right > rect.left && r.top < rect.bottom && r.bottom > rect.top,
            )
          ) {
            badges.push(rect);
            break;
          }
          y -= rect.height;
        }
        node.style.left = x + "px";
        node.style.top = Math.max(node.offsetHeight * 0.5, y) + "px";
      }
      for (; index < items.length; index++) items[index].textContent = "";
      const gliding = Math.abs(fit.target - fit.distance) > 0.005;
      if (((clock.u < 1 && progress == null) || entering || gliding) && !fallback) token = requestAnimationFrame(draw);
    };
    let drag: { x: number; a: number; y: number; pitch: number } | undefined;
    function down(e: PointerEvent) {
      if (e.button || pose.current.yaw != null || fallback) return;
      beginTurn(e, el);
      manual = true;
      view.current = group.rotation.y;
      drag = {
        y: e.clientY,
        pitch: tilt.current ?? scene.camera.pitch,
        x: e.clientX,
        a: ((view.current ?? scene.camera.yaw) * 180) / Math.PI,
      };
    }
    function move(e: PointerEvent) {
      if (!drag || pose.current.yaw != null) return;
      continueTurn(e);
      view.current = constrainedYaw((draggedView(drag.a, e.clientX - drag.x) * Math.PI) / 180, scene.camera.yaw);
      tilt.current = T.MathUtils.clamp(drag.pitch + (e.clientY - drag.y) * 0.006, Math.PI / 12, Math.PI / 3);
      camera = cameraFor(scene, w, h, tilt.current);
      fit.key = "";
      lastKey = -1;
      draw();
    }
    function up() {
      drag = undefined;
    }
    function lost() {
      fail(true);
    }
    surface?.addEventListener("webglcontextlost", lost);
    el.addEventListener("pointerdown", down);
    el.addEventListener("pointermove", move);
    el.addEventListener("lostpointercapture", up);
    refresh.current = draw;
    const resize = new ResizeObserver(draw);
    resize.observe(el);
    document.addEventListener("visibilitychange", draw);
    draw();
    return () => {
      cancelAnimationFrame(token);
      flight?.();
      resize.disconnect();
      document.removeEventListener("visibilitychange", draw);
      refresh.current = () => {};
      el.removeEventListener("pointerdown", down);
      el.removeEventListener("pointermove", move);
      el.removeEventListener("lostpointercapture", up);
      surface?.removeEventListener("webglcontextlost", lost);
      overlay?.remove();
      dispose();
      ghost?.dispose();
      faint.dispose();
      if (renderer) discardPreview();
      renderer?.dispose();
      renderer?.forceContextLoss();
      active = false;
      surface?.remove();
    };
  }, [spec, scene, state, reduced, contrast, fallback, focus, from, to, shot, action, seconds]);
  useLayoutEffect(() => {
    if (fallback || host.current?.dataset.ready) onDraw?.(fallback ? "poster" : reduced ? "reduced" : "webgl");
  }, [onDraw, fallback, reduced]);
  const landing = shot === 4 && !reduced && !fallback && (progress ?? 0) >= 0.8;
  useLayoutEffect(() => {
    if (!import.meta.env.DEV || !quiet.board || !landing) return;
    const result = host.current?.querySelector(".met-result");
    const target = document.querySelector(".stage-answer:not(.waiting) .stage-answer-value")?.getBoundingClientRect();
    if (result?.textContent && target?.width)
      return transfer(
        result.textContent,
        result.getBoundingClientRect(),
        target.left + target.width / 2,
        target.top + target.height / 2,
      );
  }, [landing]);
  const pageClock = speechClock(progress ?? 1, duration ?? seconds);
  const pageProgress =
    reduced || fallback
      ? 1
      : shot === 2
        ? held(
            pageClock.u,
            keyWord == null
              ? 0.45
              : holdPoint(
                  speechClock(keyWord, duration ?? seconds).u,
                  spec.actions.find((a) => a.id === action)?.phases,
                ),
            Math.min(0.2, 0.35 / pageClock.duration),
          )
        : pageClock.u;
  return (
    <div
      ref={host}
      role="img"
      aria-label={[
        t("metaphor.description") + " · " + t(spec.titleKey),
        ...map.map((r) => r.text.replace("↔", t("metaphor.represents"))),
      ].join(". ")}
      className={
        "met-view figure-turn" +
        (contrast ? " contrast" : "") +
        (focus && rows.some((r) => r.id === focus) ? " focused" : "")
      }
    >
      {shot != null && quiet.board && (
        <LessonBoard
          t={t}
          linear={from + (to - from) * pageProgress}
          spec={spec}
          state={state}
          shot={shot}
          mistake={mistake}
          progress={pageProgress}
          u={easeInOut(from + (to - from) * pageProgress)}
          cast={map.slice(0, 3).map((row) => ({ id: row.id, text: row.text.split(" · ")[0].split(" = ")[0] }))}
        />
      )}
      {fallback ? (
        <MetaphorPoster
          aspect={aspect}
          contrast={contrast}
          focus={focus}
          scene={scene}
          frame={last}
          yaw={constrainedYaw(angle, scene.camera.yaw)}
        />
      ) : (
        <div ref={canvas} />
      )}
      <svg className="met-leaders">
        {quiet.ring && (
          <ellipse
            key={focus ?? ""}
            className={"met-ring" + (limit && quiet.limitSign ? " limit" : "")}
            pathLength={1}
          />
        )}
        {import.meta.env.DEV && quiet.thread && <path className="met-thread" />}
        {shownRows(rows).map((r, i) => (
          <g key={r.id} className={r.id === focus ? "focus" : ""}>
            <path data-path={i} />
            <circle data-dot={i} r={r.id === focus ? 5 : 3} />
          </g>
        ))}
      </svg>
      {shownRows(rows).map((r, i) => (
        <span
          key={r.id}
          className={(r.id === focus ? "focus" : "") + (named.has(r.id) && r.id !== focus ? " lit" : "")}
          data-row={i}
        >
          {r.text}
        </span>
      ))}
      {Array.from({ length: 16 }, (_, i) => (
        <b key={i} data-item={i} />
      ))}
      {said && !fallback ? (
        <p className="met-say" aria-hidden="true">
          {pieces(said.text, marks).map((piece, i) =>
            piece.key ? (
              <em
                key={i}
                className={
                  (quiet.labels ? named.has(piece.key) : piece.key === focus) && said.start + piece.from <= spoken
                    ? "lit"
                    : ""
                }
                data-focus={piece.key === focus ? "" : undefined}
              >
                {piece.text}
              </em>
            ) : (
              piece.text
            ),
          )}
          {shot === 4 && !quiet.board && (
            <LessonBoard
              t={t}
              linear={to}
              spec={spec}
              state={state}
              shot={shot}
              mistake={mistake}
              progress={pageProgress}
              u={1}
              cast={[]}
              answer
            />
          )}
        </p>
      ) : null}
    </div>
  );
}

function pieces(text: string, marks: Mention[]) {
  const out: { text: string; key?: string; from: number }[] = [];
  let at = 0;
  for (const m of marks) {
    if (m.from > at) out.push({ text: text.slice(at, m.from), from: at });
    out.push({ text: text.slice(m.from, m.to), key: m.key, from: m.from });
    at = m.to;
  }
  if (at < text.length) out.push({ text: text.slice(at), from: at });
  return out;
}
function far(a?: readonly number[], b?: readonly number[]) {
  return !!a && !!b && Math.hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2]) > 0.25;
}
function constrainedYaw(a: number, origin: number) {
  return T.MathUtils.clamp(a, origin - (70 * Math.PI) / 180, origin + (70 * Math.PI) / 180);
}
