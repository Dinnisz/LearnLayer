// A solid, surface or region the model described by its equations (premade `solid3d`), drawn in 3D with three.js
// from the pieces the app built (core/illustrations/solidBuilder.ts), as the Mac draws them with SceneKit
// (Figure3DGeneric.swift): the outside translucent white, the hole and the walls fainter, the region, the slice and the
// curves in the one blue, the axis a plain line. The student turns it by dragging, and a lesson's beat may turn it too;
// with reduced motion it stands still.

import { useFigureRaise } from "../lesson/RaisedFigure";
import { useEffect, useRef } from "react";
import * as THREE from "three";
import type { BuiltSolid, GenericPiece } from "@core/illustrations/solidBuilder";
import { GenericSolidBuilder } from "@core/illustrations/solidBuilder";
import { Figure3DFraming } from "@core/illustrations/figure3DFraming";
import { solidPartOpacity, sweepOpacity, sweepSeconds, type StepFigureHooks } from "@core/illustrations/figureSteps";
import { useT } from "../i18n";
import { beginTurn, continueTurn, refuse } from "./turnDrag";
import "./figures.css";
import { SYSTEM_BLUE_DARK } from "../styles/accent";

// The stage's one blue (ui/styles/accent.ts), as three.js takes a colour.
const accent = Number.parseInt(SYSTEM_BLUE_DARK.slice(1), 16);

function material(look: GenericPiece["look"], color?: number): THREE.Material {
  switch (look) {
    case "atom":
      return new THREE.MeshLambertMaterial({ color: color ?? 0xffffff });
    case "surface":
      return new THREE.MeshLambertMaterial({
        color: 0xffffff,
        transparent: true,
        opacity: 0.55,
        side: THREE.DoubleSide,
        depthWrite: false,
      });
    case "inner":
      return new THREE.MeshLambertMaterial({
        color: 0xffffff,
        transparent: true,
        opacity: 0.22,
        side: THREE.DoubleSide,
        depthWrite: false,
      });
    case "accentFace":
      return new THREE.MeshBasicMaterial({
        color: accent,
        transparent: true,
        opacity: 0.45,
        side: THREE.DoubleSide,
        depthWrite: false,
      });
    case "accentLine":
      return new THREE.LineBasicMaterial({ color: accent });
    case "line":
      return new THREE.LineBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0.7 });
  }
}

/** The three.js objects of the pieces, each named after its piece; the travelling slices start hidden (a step that
 * writes the volume's integral sends them along [a, b]). */
function objects(built: BuiltSolid): THREE.Object3D[] {
  const out: THREE.Object3D[] = [];
  const named = (object: THREE.Object3D, name: string) => {
    object.name = name;
    object.userData.opacity = ((object as THREE.Mesh).material as THREE.Material & { opacity: number }).opacity;
    if (name === GenericSolidBuilder.sweep) object.visible = false;
    return object;
  };
  for (const part of built.pieces) {
    if (part.mesh) {
      const geometry = new THREE.BufferGeometry();
      geometry.setAttribute(
        "position",
        new THREE.Float32BufferAttribute(
          part.mesh.positions.flatMap((p) => p.map((value) => (Number.isFinite(value) ? value : 0))),
          3,
        ),
      );
      geometry.setIndex(part.mesh.indices);
      geometry.computeVertexNormals();
      out.push(named(new THREE.Mesh(geometry, material(part.look, part.color)), part.name));
    }
    if (part.line.length > 1) {
      const geometry = new THREE.BufferGeometry().setFromPoints(part.line.map((p) => new THREE.Vector3(...p)));
      out.push(named(new THREE.Line(geometry, material(part.look, part.color)), part.name));
    }
  }
  for (const label of built.labels ?? []) {
    const canvas = document.createElement("canvas");
    canvas.width = 256;
    canvas.height = 64;
    const ctx = canvas.getContext("2d")!;
    ctx.font = "bold 36px system-ui";
    ctx.textAlign = "center";
    ctx.fillStyle = "#ffffff";
    ctx.fillText(label.text, 128, 44);
    const sprite = new THREE.Sprite(
      new THREE.SpriteMaterial({ map: new THREE.CanvasTexture(canvas), depthTest: false }),
    );
    sprite.position.set(...label.position);
    sprite.scale.set(0.8, 0.2, 1);
    out.push(sprite);
  }
  for (const axis of built.axes) {
    const geometry = new THREE.BufferGeometry().setFromPoints([
      new THREE.Vector3(...axis.start),
      new THREE.Vector3(...axis.end),
    ]);
    out.push(
      new THREE.Line(geometry, new THREE.LineBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0.35 })),
    );
  }
  return out;
}

export function SolidCanvas({
  built,
  caption,
  height: panelHeight = 300,
  highlight = null,
  assembleStep = null,
  yaw: targetYaw = null,
}: {
  built: BuiltSolid;
  caption?: string;
  height?: number;
  /** The parts the step in focus works with (Figure3DSteps, or the card's figureHighlight): they stand out, the others
   * dim; "sweep" sends the slice along [a, b]. */
  highlight?: string | null;
  /** How many parts are shown, in assembly order (the card's assembleStep); null shows them all. */
  assembleStep?: number | null;
  /** A turn a lesson's beat asks for, in degrees about the vertical (`LessonFigure3D.yaw`): the solid turns to it and
   * holds there; null turns it back to the student's own view (dragged, else the three-quarter one). */
  yaw?: number | null;
}) {
  // Raised to the middle of the screen while a beat explains it (`RaisableFigure`): it fills its frame there, and
  // swings slowly either side of its view when the beat asks for no turn of its own (the mascot's move).
  const raise = useFigureRaise();
  const height = raise.raised ? Math.max(panelHeight, raise.height - (caption ? 28 : 0)) : panelHeight;
  const spin = useRef(false);
  const holder = useRef<HTMLDivElement>(null);
  const latestBuilt = useRef(built);
  const replaceBuilt = useRef<((value: BuiltSolid) => void) | null>(null);
  const wake = useRef<(() => void) | null>(null);
  useEffect(() => {
    latestBuilt.current = built;
    replaceBuilt.current?.(built);
  }, [built]);
  const t = useT();
  const turn = useRef<number | null>(null);
  useEffect(() => {
    spin.current = raise.spins;
    wake.current?.();
  }, [raise.spins]);
  useEffect(() => {
    turn.current = targetYaw != null && Number.isFinite(targetYaw) ? (targetYaw * Math.PI) / 180 : null;
    wake.current?.();
  }, [targetYaw]);
  /** The step's hooks and when they changed (the slice travels from then; set on mount by the effect below). */
  const hooks = useRef<{ value: StepFigureHooks; since: number }>({
    value: { highlight, assembleStep },
    since: 0,
  });
  useEffect(() => {
    hooks.current = { value: { highlight, assembleStep }, since: performance.now() };
    wake.current?.();
  }, [highlight, assembleStep]);

  useEffect(() => {
    const built = latestBuilt.current;
    const element = holder.current;
    if (!element || !built) return;
    let order = GenericSolidBuilder.order(built);
    let width = element.clientWidth || 420;
    const renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true });
    renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
    renderer.setSize(width, height);
    element.appendChild(renderer.domElement);
    const sceneRoot = new THREE.Scene();
    const figure = new THREE.Group();
    let parts = objects(built);
    for (const object of parts) figure.add(object);
    sceneRoot.add(figure);
    sceneRoot.add(new THREE.AmbientLight(0xffffff, 1.4));
    const light = new THREE.DirectionalLight(0xffffff, 1.6);
    light.position.set(3, 5, 6);
    sceneRoot.add(light);
    const camera = new THREE.PerspectiveCamera(35, width / height, 0.1, 100);
    // A three-quarter view, as the Mac opens it.
    // The student's own turn (dragging), which the lesson's beat overrides while it lasts.
    let studentYaw = -0.6;
    let yaw = studentYaw;
    let pitch = 0.35;
    // The camera looks down a little (1.6 up, 9 back) and backs off only as far as needed for all of the figure, its
    // axes included, to stay in frame at any turn (Figure3DFraming @ 5701363); it moves when the student tilts it.
    // The figure's own points (not the corners of a box around it, which stand well off a round solid).
    const pointsOf = (value: BuiltSolid) =>
      Figure3DFraming.sample([
        ...(value.labels ?? []).map((label) => label.position),
        ...value.pieces.flatMap((part) => [...(part.mesh?.positions ?? []), ...part.line]),
        ...value.axes.flatMap((axis) => [axis.start, axis.end]),
      ]);
    let corners = pointsOf(built);
    const look = Math.atan2(1.6, 9);
    const baseDistance = Math.hypot(1.6, 9);
    const framed = () => Figure3DFraming.distance(corners, pitch + look, width / height, 35, baseDistance);
    let distance = framed();
    let wantedDistance = distance;
    const placeCamera = () => {
      camera.position.set(0, distance * Math.sin(look), distance * Math.cos(look));
      camera.lookAt(0, 0, 0);
    };
    placeCamera();
    const preference = window.matchMedia("(prefers-reduced-motion: reduce)");
    let reduced = preference.matches;
    const preferenceChanged = () => {
      reduced = preference.matches;
      schedule();
    };
    preference.addEventListener("change", preferenceChanged);
    let dragging = false;
    let last = { x: 0, y: 0 };
    let frame = 0;
    let previous = performance.now();
    let named = parts.filter((object) => object.name !== "");
    let slices = named.filter((object) => object.name === GenericSolidBuilder.sweep);
    // Each part's share of its drawn opacity, eased toward the step's (0.35 s; at once with reduced motion).
    let shown = new Map<THREE.Object3D, number>(named.map((object) => [object, slices.includes(object) ? 0 : 1]));
    const paint = (object: THREE.Object3D, share: number) => {
      const material = (object as THREE.Mesh).material as THREE.Material & { opacity: number };
      material.opacity = ((object.userData.opacity as number | undefined) ?? 1) * share;
      material.transparent = material.opacity < 1;
      object.visible = share > 0.01;
    };
    const draw = (now: number) => {
      const { value, since } = hooks.current;
      const elapsed = (now - since) / 1000;
      const ease = reduced ? 1 : Math.min(1, (now - previous) / 350);
      previous = now;
      for (const object of named) {
        let target = solidPartOpacity(object.name, order, value);
        if (target === null) {
          if (object.name === GenericSolidBuilder.sweep) {
            // The slice's own timing; it is painted as computed, not eased.
            const share = sweepOpacity(slices.indexOf(object), slices.length, elapsed, reduced);
            shown.set(object, share);
            paint(object, share);
            continue;
          }
          // The solid fills in behind the travelling slice.
          target = reduced ? 1 : 0.15 + 0.85 * Math.min(1, elapsed / sweepSeconds);
          shown.set(object, target);
          paint(object, target);
          continue;
        }
        const current = shown.get(object) ?? 1;
        const next = current + (target - current) * ease;
        shown.set(object, next);
        paint(object, next);
      }
      figure.rotation.set(pitch, yaw, 0);
      if (Math.abs(wantedDistance - distance) > 1e-3) {
        distance = reduced ? wantedDistance : distance + (wantedDistance - distance) * 0.12;
        placeCamera();
      }
      renderer.render(sceneRoot, camera);
    };
    let onScreen = true;
    const schedule = () => {
      if (!frame && onScreen && !document.hidden) frame = requestAnimationFrame(tick);
    };
    wake.current = schedule;
    const tick = (now: number) => {
      frame = 0;
      if (!onScreen || document.hidden) return;
      const swinging = spin.current && turn.current === null && !reduced;
      const wanted = turn.current ?? (swinging ? studentYaw + 0.45 * Math.sin((now / 1000) * 0.55) : studentYaw);
      const turning = swinging || (!dragging && Math.abs(wanted - yaw) > 0.0001);
      if (turning) yaw = reduced ? wanted : yaw + (wanted - yaw) * 0.12;
      draw(now);
      // Once stationary, draw only after an interaction. Step sweeps retain their existing timing.
      if (
        dragging ||
        turning ||
        Math.abs(wantedDistance - distance) > 1e-3 ||
        (!reduced && now - hooks.current.since < (sweepSeconds + 1) * 1000)
      )
        schedule();
    };
    const disposeObjects = () => {
      for (const object of parts) {
        if (object instanceof THREE.Sprite) {
          object.material.map?.dispose();
          object.material.dispose();
        }
        if (object instanceof THREE.Mesh || object instanceof THREE.Line) {
          object.geometry.dispose();
          (object.material as THREE.Material).dispose();
        }
        figure.remove(object);
      }
    };
    replaceBuilt.current = (value) => {
      disposeObjects();
      parts = objects(value);
      for (const object of parts) figure.add(object);
      order = GenericSolidBuilder.order(value);
      corners = pointsOf(value);
      wantedDistance = framed();
      named = parts.filter((object) => object.name !== "");
      slices = named.filter((object) => object.name === GenericSolidBuilder.sweep);
      shown = new Map(named.map((object) => [object, slices.includes(object) ? 0 : 1]));
      schedule();
    };
    const visibility = new IntersectionObserver((entries) => {
      onScreen = entries[0]?.isIntersecting ?? true;
      if (onScreen) schedule();
      else {
        cancelAnimationFrame(frame);
        frame = 0;
      }
    });
    visibility.observe(element);
    document.addEventListener("visibilitychange", schedule);
    // Dragging turns the figure (Dinis, 2026-11-27): only the view, never what the figure shows. While a beat holds a
    // turn the drag is ignored; the student's turn is back when the beat lets go.
    const down = (event: PointerEvent) => {
      if (turn.current !== null || event.button !== 0) return;
      dragging = true;
      last = { x: event.clientX, y: event.clientY };
      beginTurn(event, renderer.domElement);
      schedule();
    };
    const move = (event: PointerEvent) => {
      if (!dragging) return;
      continueTurn(event);
      yaw += (event.clientX - last.x) * 0.01;
      studentYaw = yaw;
      pitch = Math.max(-1.2, Math.min(1.2, pitch + (event.clientY - last.y) * 0.01));
      wantedDistance = framed();
      last = { x: event.clientX, y: event.clientY };
      schedule();
    };
    const up = () => {
      dragging = false;
    };
    renderer.domElement.addEventListener("pointercancel", up);
    renderer.domElement.addEventListener("pointerdown", down);
    renderer.domElement.addEventListener("pointermove", move);
    renderer.domElement.addEventListener("pointerup", up);
    renderer.domElement.addEventListener("mousedown", refuse);
    renderer.domElement.addEventListener("dragstart", refuse);
    const resize = new ResizeObserver(() => {
      width = element.clientWidth || 420;
      renderer.setSize(width, height);
      camera.aspect = width / height;
      camera.updateProjectionMatrix();
      wantedDistance = framed();
      schedule();
    });
    resize.observe(element);
    schedule();
    return () => {
      cancelAnimationFrame(frame);
      resize.disconnect();
      preference.removeEventListener("change", preferenceChanged);
      renderer.domElement.removeEventListener("pointercancel", up);
      renderer.domElement.removeEventListener("pointerdown", down);
      renderer.domElement.removeEventListener("pointermove", move);
      renderer.domElement.removeEventListener("pointerup", up);
      renderer.domElement.removeEventListener("mousedown", refuse);
      renderer.domElement.removeEventListener("dragstart", refuse);
      visibility.disconnect();
      document.removeEventListener("visibilitychange", schedule);
      replaceBuilt.current = null;
      wake.current = null;
      disposeObjects();
      renderer.dispose();
      renderer.forceContextLoss();
      element.removeChild(renderer.domElement);
    };
  }, [height]);

  return (
    <figure className="solid-figure">
      <div
        ref={holder}
        className="solid-canvas figure-turn"
        style={{ height }}
        role="img"
        aria-label={caption ?? "3D"}
        title={t("Drag to turn the figure")}
      />
      {caption ? <figcaption>{caption}</figcaption> : null}
    </figure>
  );
}
