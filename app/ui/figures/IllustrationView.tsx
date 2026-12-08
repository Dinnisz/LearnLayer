// The Mac's IllustrationView @ ref 2026-11-04: a scene drawn in white on the dimmed page, its motion played, a slider
// for each parameter. The layout and the labels are the renderer's (core); this draws its display list as SVG. With
// "Show animations" off it stays still until the student presses Play.

import { useFigureRaise } from "../lesson/RaisedFigure";
import {
  useEffect,
  useId,
  useLayoutEffect,
  useMemo,
  useRef,
  useState,
  useSyncExternalStore,
  type PointerEvent as ReactPointerEvent,
  type ReactNode,
} from "react";
import { useT } from "../i18n";
import { MascotStart } from "@core/illustrations/mascotStart";
import { MascotBody } from "../lesson/mascotBody";
import { CompiledIllustration, type Illustration } from "@core/illustrations/illustration";
import { applyingPremadeFigure, decodePremade, PremadeFigures } from "@core/illustrations/premadeFigure";
import { IllustrationRenderer, type DrawOp, type Paint, type TextMeasurer } from "@core/illustrations/renderer";
import { setMascotPreference } from "@core/illustrations/animated/mascot";
import { FigureFocusGeometry, FigureFocusRegion } from "@core/voice/mascotFigureFocus";
import { GuideSpots } from "../lesson/guideSpot";
import { stageMascotSize } from "../components/Mascot";
import type { LessonFigure2D } from "@core/lesson/lessonFigure2D";
import { draggedView, figureValues, turnable } from "@core/illustrations/figureTurn";
import { beginTurn, continueTurn, refuse } from "./turnDrag";
import { PlayButton } from "./PlayButton";
import "./figures.css";

// The physics scenes bring the mascot in only when the student keeps it on (Settings › General, "mascotEnabled").
const mascotShown = () => {
  try {
    return localStorage.getItem("mascotEnabled") !== "0";
  } catch {
    return true;
  }
};
setMascotPreference(mascotShown);

const reducedMotion = () => window.matchMedia("(prefers-reduced-motion: reduce)").matches;

/** Text measured as the stage draws it: Segoe UI Variable, at the weight asked. */
let measuringContext: CanvasRenderingContext2D | null = null;
export const measureText: TextMeasurer = (text, fontSize, weight, maxWidth) => {
  measuringContext ??= document.createElement("canvas").getContext("2d");
  const context = measuringContext!;
  context.font = `${weight} ${fontSize}px "Segoe UI Variable Text", "Segoe UI", system-ui, sans-serif`;
  const width = (line: string) => context.measureText(line).width;
  const lines: string[] = [];
  for (const raw of text.split("\n")) {
    let line = "";
    for (const word of raw.split(" ")) {
      const next = line === "" ? word : `${line} ${word}`;
      if (line !== "" && width(next) > maxWidth) {
        lines.push(line);
        line = word;
      } else line = next;
    }
    lines.push(line);
  }
  return {
    width: Math.min(maxWidth, Math.max(...lines.map(width))) + 1,
    height: lines.length * fontSize * 1.25,
    lines,
  };
};

const colours: Record<string, string> = {
  white: "#ffffff",
  accent: "var(--accent-dark)",
  // The second colour is white at 60 %, its strokes dashed: one blue accent only (decided by Dinis, 2026-11-21).
  second: "rgba(255, 255, 255, 0.6)",
  red: "rgb(255, 69, 69)",
  orange: "rgb(255, 148, 51)",
  yellow: "rgb(255, 230, 64)",
  green: "rgb(77, 217, 102)",
  // The model's "blue" is the one accent too, the system blue (CLAUDE.md: one blue only).
  blue: "var(--accent-dark)",
  violet: "rgb(166, 102, 255)",
  shadow: "#000000",
};
const colourOf = (paint: Paint) => colours[paint.color] ?? "#ffffff";

/** Draws a display list. Strokes marked `drawn` are traced in by hand the first time they appear. */
export function DisplayList({
  ops,
  width,
  height,
  label,
}: {
  ops: DrawOp[];
  width: number;
  height: number;
  label?: string;
}) {
  const holes = ops.filter((op): op is Extract<DrawOp, { op: "hole" }> => op.op === "hole");
  const lastHole = ops.reduce((last, op, index) => (op.op === "hole" ? index : last), -1);
  const maskID = `holes${useId().replace(/:/g, "")}`;
  const render = (op: DrawOp, index: number): ReactNode => {
    switch (op.op) {
      case "path": {
        const dash = op.dash ?? (op.stroke?.color === "second" ? [5, 4] : null);
        const drawn = op.drawn && dash === null;
        return (
          <path
            key={index}
            d={op.d}
            className={drawn ? "figure-drawn" : undefined}
            pathLength={drawn ? 1 : undefined}
            style={{
              fill: op.fill ? colourOf(op.fill) : "none",
              fillOpacity: op.fill?.opacity,
              stroke: op.stroke ? colourOf(op.stroke) : "none",
              strokeOpacity: op.stroke?.opacity,
              strokeWidth: op.width,
              strokeLinecap: "round",
              strokeLinejoin: "round",
              // A dashed stroke keeps its dashes (it is not traced in).
              strokeDasharray: dash ? dash.join(" ") : undefined,
            }}
          />
        );
      }
      case "text":
        return (
          <text
            key={index}
            className="figure-label"
            x={op.box.minX}
            y={op.box.minY}
            style={{
              fill: colourOf(op.paint),
              fillOpacity: op.paint.opacity,
              fontSize: op.size,
              fontWeight: op.weight,
            }}
          >
            {op.lines.map((line, row) => (
              <tspan key={row} x={op.box.minX} dy={row === 0 ? op.size : op.size * 1.25}>
                {line}
              </tspan>
            ))}
          </text>
        );
      case "glyph":
        return (
          <text
            key={index}
            x={op.x}
            y={op.y}
            textAnchor="middle"
            dominantBaseline="central"
            style={{ fill: colourOf(op.paint), fontSize: op.size, fontWeight: op.weight }}
          >
            {op.text}
          </text>
        );
      case "sphere":
        return (
          <g key={index}>
            <defs>
              <radialGradient id={`${maskID}-lit-${index}`} cx="0.32" cy="0.3" r="0.75">
                <stop offset="0" stopColor="#fff" stopOpacity={0.6 * op.amount} />
                <stop offset="1" stopColor="#fff" stopOpacity={0} />
              </radialGradient>
              <radialGradient id={`${maskID}-rim-${index}`} cx="0.32" cy="0.3" r="0.9">
                <stop offset="0.3" stopColor="#000" stopOpacity={0} />
                <stop offset="1" stopColor="#000" stopOpacity={0.45 * op.amount} />
              </radialGradient>
            </defs>
            <circle cx={op.cx} cy={op.cy} r={op.r} fill={`url(#${maskID}-lit-${index})`} />
            <circle cx={op.cx} cy={op.cy} r={op.r} fill={`url(#${maskID}-rim-${index})`} />
          </g>
        );
      case "hole":
        return null;
    }
  };
  return (
    <svg
      className="figure-svg"
      viewBox={`0 0 ${width} ${height}`}
      width={width}
      height={height}
      role="img"
      aria-label={label}
    >
      {holes.length > 0 && (
        <mask id={maskID} maskUnits="userSpaceOnUse" x={0} y={0} width={width} height={height}>
          <rect width={width} height={height} fill="#fff" />
          {holes.map((hole, index) => (
            <circle key={index} cx={hole.cx} cy={hole.cy} r={hole.r} fill="#000" />
          ))}
        </mask>
      )}
      {/* An open end is hollow over whatever it lies on (the curve that ends in it too). */}
      <g mask={holes.length > 0 ? `url(#${maskID})` : undefined}>{ops.slice(0, lastHole + 1).map(render)}</g>
      {ops.slice(lastHole + 1).map((op, index) => render(op, lastHole + 1 + index))}
    </svg>
  );
}

/** The size of an element, followed as it changes. */
function useWidth(): [React.RefObject<HTMLDivElement | null>, number] {
  const ref = useRef<HTMLDivElement | null>(null);
  const [width, setWidth] = useState(0);
  useEffect(() => {
    const element = ref.current;
    if (!element) return;
    const observer = new ResizeObserver(([entry]) => setWidth(Math.floor(entry!.contentRect.width)));
    observer.observe(element);
    return () => observer.disconnect();
  }, []);
  return [ref, width];
}

export function IllustrationView({
  scene,
  revealed = true,
  step = Number.MAX_SAFE_INTEGER,
  language = "Portuguese (Portugal)",
  maxHeight: panelMaxHeight = 320,
  focus = null,
  bodySize = stageMascotSize,
  lesson = null,
}: {
  scene: Illustration;
  revealed?: boolean;
  step?: number;
  language?: string;
  maxHeight?: number;
  /** The step the mascot is explaining (MascotFigureFocus): the body waits above what it adds, magnified in place. */
  focus?: { step: number; text: string | null; wholeFigure: boolean } | null;
  bodySize?: number;
  /** What the lesson's beat being said asks of the figure: sliders set, a label looked at (`lessonFigure2D`). */
  lesson?: LessonFigure2D | null;
}) {
  const t = useT();
  // Raised to the middle of the screen while a beat explains it (`RaisableFigure`), it fills its frame there.
  const raise = useFigureRaise();
  const maxHeight = raise.raised ? Math.max(panelMaxHeight, raise.height) : panelMaxHeight;
  const [ref, available] = useWidth();
  // The student does not change the figure (Dinis, 2026-11-27): it is drawn with the exercise's values, and only the
  // lesson's beat sets them, recompiling the figure for the lesson; then the exercise's figure is back. The one thing
  // the student may do is turn a figure of space (its `view` parameter) by dragging it (Dinis, 2026-11-27, later):
  // the turn is the student's until the mascot turns it, and comes back when the lesson ends.
  const studentScene = scene;
  const [studentView, setStudentView] = useState<{ scene: Illustration; view: number } | null>(null);
  const viewParameter = (scene.parameters ?? []).find((parameter) => parameter.name === "view") ?? null;
  const ownView = studentView?.scene === scene ? studentView.view : null;
  const lessonKey = lesson && Object.keys(lesson.values).length > 0 ? JSON.stringify(lesson.values) : null;
  const lessonValues = useMemo(
    () => (lessonKey ? (JSON.parse(lessonKey) as Record<string, number>) : null),
    [lessonKey],
  );
  // Raised, a figure of space with no turn of the beat's own swings slowly either side of its view, to show its depth
  // (the mascot's move, a few times a second: each turn compiles the figure again).
  const [swing, setSwing] = useState<number | null>(null);
  const swings = raise.spins && viewParameter !== null && lessonValues?.view === undefined;
  useEffect(() => {
    if (!swings || !viewParameter) {
      setSwing(null);
      return;
    }
    const base = ownView ?? viewParameter.value;
    const began = performance.now();
    const timer = window.setInterval(() => {
      const t = (performance.now() - began) / 1000;
      setSwing(Math.round(Math.max(-180, Math.min(180, base + 24 * Math.sin(t * 0.55)))));
    }, 110);
    return () => window.clearInterval(timer);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [swings]);
  const values = useMemo(() => figureValues(swing ?? ownView, lessonValues), [swing, ownView, lessonValues]);
  const lessonScene = useMemo(() => {
    if (!values) return null;
    const premade = decodePremade(studentScene.premade ?? scene.premade);
    if (!premade || !new PremadeFigures(premade).needsParameterRecompile) return null;
    const merged = new PremadeFigures(premade).mergingParameters(values);
    const built = new PremadeFigures(merged).compile(scene.title, language);
    if (!built || !new CompiledIllustration(built).isDrawable) return null;
    return applyingPremadeFigure({ ...built, premade: merged }, language);
  }, [values, studentScene, scene, language]);
  // A drag across the picture turns it (`draggedView`).
  const drag = useRef<{ x: number; view: number } | null>(null);
  const canTurn = viewParameter !== null && turnable(scene.parameters, lessonValues);
  const turnHandlers = canTurn
    ? {
        onPointerDown: (event: ReactPointerEvent<HTMLDivElement>) => {
          if (event.button !== 0) return;
          beginTurn(event, event.currentTarget);
          drag.current = { x: event.clientX, view: ownView ?? viewParameter.value };
        },
        onPointerMove: (event: ReactPointerEvent<HTMLDivElement>) => {
          const start = drag.current;
          if (!start) return;
          continueTurn(event);
          setStudentView({ scene, view: draggedView(start.view, event.clientX - start.x) });
        },
        onPointerUp: () => (drag.current = null),
        onPointerCancel: () => (drag.current = null),
        onMouseDown: refuse,
        onDragStart: refuse,
      }
    : {};
  const working = lessonScene ?? studentScene;
  const compiled = useMemo(() => new CompiledIllustration(working), [working]);
  const duration = working.duration ?? 0;
  const animated = duration > 0;
  // The motion plays once and rests on its finished picture; a button plays it again (Dinis, 2026-12-08: no more
  // looping). With reduced motion it starts on the finished picture and plays only when the button is pressed.
  const [playing, setPlaying] = useState(() => !reducedMotion());
  const restTime = Math.max(0, duration - 0.001);
  const [time, setTime] = useState(() => (reducedMotion() ? restTime : 0));
  const [run, setRun] = useState(0);
  const started = useRef(0);

  useEffect(() => {
    if (!animated || !playing) return;
    started.current = performance.now();
    let frame = requestAnimationFrame(function tick(now) {
      const elapsed = (now - started.current) / 1000;
      if (elapsed >= restTime) {
        setTime(restTime);
        setPlaying(false);
        return;
      }
      setTime(Math.max(0, elapsed));
      frame = requestAnimationFrame(tick);
    });
    return () => cancelAnimationFrame(frame);
  }, [animated, playing, restTime, run]);

  const ended = !playing && time >= restTime - 0.01;
  const replay = () => {
    setTime(0);
    setPlaying(true);
    setRun((value) => value + 1);
  };
  // A new exercise's figure, or new values the lesson's beat sets (other than the turn of a figure of space), play
  // the motion once more.
  const replayKey = useMemo(() => {
    if (!lessonValues) return null;
    const rest = Object.entries(lessonValues).filter(([name]) => name !== "view");
    return rest.length > 0 ? JSON.stringify(rest) : null;
  }, [lessonValues]);
  const sceneKey = `${scene.title}|${scene.duration ?? 0}|${JSON.stringify(scene.premade ?? null)}`;
  const firstPlay = useRef(true);
  useEffect(() => {
    if (firstPlay.current) {
      firstPlay.current = false;
      return;
    }
    if (!animated) return;
    if (reducedMotion()) {
      setPlaying(false);
      setTime(restTime);
      return;
    }
    replay();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [sceneKey, replayKey]);

  // Stepped playback (IllustrationStepPlayback): each boundary is the scene time when that step has finished.
  const boundaries = (working as { stepPlayback?: { boundaries: number[] } | null }).stepPlayback?.boundaries ?? null;
  // Standing still at the end, a stepped scene shows its last step: the whole picture.
  const stepped = ended && boundaries && boundaries.length > 0 ? boundaries.length - 1 : null;
  const shownTime = stepped !== null && boundaries ? (boundaries[stepped] ?? 0) : time;
  // A scene whose sphere is the stage's body on a trip: until this second it stands in the figure.
  const holdsUntil = (working as { mascotHoldsUntil?: number | null }).mascotHoldsUntil ?? null;
  const resting = useSyncExternalStore(MascotBody.subscribe, MascotBody.resting);
  const [start, setStart] = useState<{ x: number; y: number } | null>(null);
  const width = Math.max(120, available);
  const height = Math.min(maxHeight, (width * working.height) / Math.max(0.001, working.width));
  const drawnWidth = Math.min(width, (height * working.width) / Math.max(0.001, working.height));
  const ops = useMemo(() => {
    if (available === 0) return [];
    const scope: Record<string, number> = {
      t: animated ? shownTime : 0,
      revealed: revealed ? 1 : 0,
      step: step === Number.MAX_SAFE_INTEGER ? 1000 : step,
    };
    // A figure's sphere sets off from where the stage's body rests (MascotStart).
    if (start) {
      scope.mascotX = start.x;
      scope.mascotY = start.y;
    }
    for (const parameter of working.parameters ?? [])
      scope[parameter.name] = values?.[parameter.name] ?? parameter.value;
    return new IllustrationRenderer(compiled, scope, { width: drawnWidth, height }, scope.t!, measureText).draw();
  }, [available, animated, shownTime, revealed, step, working, values, compiled, drawnWidth, height, start]);

  // While the sphere is the tutor's body out on its trip, the stage keeps its own body hidden (holdMascot).
  const holding = holdsUntil !== null && animated && shownTime < holdsUntil && mascotShown();
  const holder = useId();
  useEffect(() => {
    MascotBody.hold(holder, holding);
  }, [holder, holding]);
  useEffect(() => () => MascotBody.hold(holder, false), [holder]);

  useLayoutEffect(() => {
    const element = picture.current;
    if (holdsUntil === null || !element) {
      setStart(null);
      return;
    }
    const box = element.getBoundingClientRect();
    const next = MascotStart.world(
      resting,
      { x: box.left, y: box.top, width: box.width, height: box.height },
      working.width,
      working.height,
    );
    setStart((last) => (last && next && last.x === next.x && last.y === next.y ? last : next));
  }, [holdsUntil, resting, working.width, working.height, drawnWidth, height]);

  // The part of the figure the step in focus adds, magnified in place a moment after the body sets off; nothing with
  // Reduce Motion, or when the step has nothing in the figure.
  const picture = useRef<HTMLDivElement | null>(null);
  const focusStep = focus?.step ?? null;
  const focusText = focus?.text ?? null;
  const wholeFigure = focus?.wholeFigure ?? false;
  const lessonFocus = lesson?.focus ?? null;
  const focused = useMemo(() => {
    if ((focusStep === null && lessonFocus === null) || reducedMotion() || available === 0) return null;
    // A label the lesson's beat names wins over the step's own part while the beat is said.
    const world =
      (lessonFocus !== null ? FigureFocusRegion.labelled(compiled, lessonFocus) : null) ??
      (focusStep !== null ? FigureFocusRegion.region(compiled, focusStep, focusText, wholeFigure) : null);
    const canvas = { width: drawnWidth, height };
    const region = world ? FigureFocusGeometry.canvasRect(world, canvas, working.width, working.height) : null;
    if (!region) return null;
    const zoom = FigureFocusGeometry.zoom(region, canvas);
    const tip = FigureFocusGeometry.pointerTip(FigureFocusGeometry.zoomed(region, zoom, canvas), canvas);
    return { zoom, tip, canvas };
  }, [focusStep, focusText, wholeFigure, lessonFocus, compiled, available, drawnWidth, height, working]);
  useLayoutEffect(() => {
    const element = picture.current;
    if (!focused || !element) return;
    const box = element.getBoundingClientRect();
    const frame = { x: box.left, y: box.top, width: box.width, height: box.height };
    const shown = FigureFocusGeometry.window(focused.tip, frame, focused.canvas);
    GuideSpots.setFigure(FigureFocusGeometry.hoverCenter(shown, bodySize));
    return () => GuideSpots.setFigure(null);
  }, [focused, bodySize]);
  const zoomStyle = focused
    ? {
        transform: `scale(${focused.zoom.scale})`,
        transformOrigin: `${focused.zoom.anchorX * 100}% ${focused.zoom.anchorY * 100}%`,
      }
    : undefined;

  return (
    <figure className="figure" ref={ref}>
      {working.title && <figcaption className="figure-title">{working.title}</figcaption>}
      <div
        className={`figure-canvas${canTurn ? " is-turnable figure-turn" : ""}`}
        style={{ height }}
        title={canTurn ? t("Drag to turn the figure") : undefined}
        {...turnHandlers}
      >
        <div className={`figure-focus${focused ? " on" : ""}`} ref={picture} style={{ width: drawnWidth, height }}>
          <div className="figure-focus-zoom" style={zoomStyle}>
            <DisplayList ops={ops} width={drawnWidth} height={height} label={working.title} />
          </div>
        </div>
        {animated && !playing && (
          <PlayButton
            again={ended}
            onPlay={replay}
            // At the drawing's own lower-left corner, not the panel's.
            style={{ left: Math.max(0, (available - drawnWidth) / 2) + 6 }}
          />
        )}
      </div>
    </figure>
  );
}
