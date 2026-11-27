// Port of LearnLayer/Illustrations/SpaceFigureView.swift @ ref 2026-11-04: the figure in orthographic 3D as textbooks
// draw Oxyz (x towards the reader, y right, z up). The student does not turn it (Dinis, 2026-11-27): a lesson's beat
// may, within limits, and it turns back to its own view after; the line and plane come with the step that brings them in.

import { useEffect, useMemo, useRef, useState } from "react";
import {
  spaceDrawing,
  stillPitch,
  stillYaw,
  viewFrame,
  type NameRole,
  type SpaceFigure,
} from "@core/illustrations/spaceFigure";
import { CircuitMerges } from "@core/illustrations/circuit";
import { measureText } from "./IllustrationView";
import "./figures.css";

const yawRange: [number, number] = [0.05, 0.95];
const clamp = (value: number, [low, high]: [number, number]) => Math.min(high, Math.max(low, value));

const fontFor = (role: NameRole, size: number) =>
  role === "axis"
    ? { size, weight: 400, colour: "rgba(255,255,255,0.4)" }
    : role === "vertex"
      ? { size, weight: 500, colour: "#fff" }
      : role === "origin"
        ? { size: size * 0.86, weight: 400, colour: "rgba(255,255,255,0.4)" }
        : { size: size * 0.93, weight: 600, colour: "var(--accent-dark)" };

export function SpaceFigureView({
  figure,
  step = Number.MAX_SAFE_INTEGER,
  highlight = null,
  yaw = null,
}: {
  figure: SpaceFigure;
  /** A turn a lesson's beat asks for, in degrees about the vertical from the figure's own view; null is that view. */
  yaw?: number | null;
  step?: number;
  /** The parts the step in focus names (spaceParts): points, edges, "line", "plane", "normal", "intersection". They
   * stand out and the rest dims; the normal and the meeting point show only then. */
  highlight?: string | null;
}) {
  const lit = new Set(CircuitMerges.ids(highlight));
  const look = (part: string | undefined) => (lit.size === 0 ? "" : part && lit.has(part) ? " is-lit" : " is-dim");
  const holder = useRef<HTMLDivElement | null>(null);
  const [width, setWidth] = useState(0);
  const [turn, setTurn] = useState({ yaw: stillYaw, pitch: stillPitch });
  // The turn glides to the beat's (0.6 s; at once with reduced motion) and back to the still view after it.
  const wantedYaw = yaw != null && Number.isFinite(yaw) ? clamp(stillYaw + (yaw * Math.PI) / 180, yawRange) : stillYaw;
  useEffect(() => {
    const from = turn.yaw;
    if (Math.abs(from - wantedYaw) < 1e-6) return;
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) {
      setTurn({ yaw: wantedYaw, pitch: stillPitch });
      return;
    }
    const began = performance.now();
    let frame = requestAnimationFrame(function tick(now) {
      const share = Math.min(1, (now - began) / 600);
      const eased = 1 - (1 - share) ** 3;
      setTurn({ yaw: from + (wantedYaw - from) * eased, pitch: stillPitch });
      if (share < 1) frame = requestAnimationFrame(tick);
    });
    return () => cancelAnimationFrame(frame);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [wantedYaw]);

  useEffect(() => {
    const element = holder.current;
    if (!element) return;
    const observer = new ResizeObserver(([entry]) => setWidth(Math.min(520, Math.floor(entry!.contentRect.width))));
    observer.observe(element);
    return () => observer.disconnect();
  }, []);

  const height = width / 1.15;
  const drawing = useMemo(() => {
    if (width === 0) return null;
    const frame = viewFrame(width, height);
    return spaceDrawing(
      figure,
      turn.yaw,
      turn.pitch,
      frame,
      (text, role) => {
        const font = fontFor(role, frame.textSize);
        const measured = measureText(text, font.size, font.weight, 400);
        return { width: measured.width, height: measured.height };
      },
      step,
    );
  }, [figure, turn, width, height, step]);
  const textSize = viewFrame(width, height).textSize;

  return (
    <div className="space-figure" ref={holder}>
      {drawing && (
        <svg
          width={width}
          height={height}
          className="space-figure-svg"
          role="img"
          aria-label={drawing.dots.map((dot) => dot.name).join(", ")}
        >
          {drawing.section.length >= 3 && (
            <polygon
              points={drawing.section.map((p) => `${p.x},${p.y}`).join(" ")}
              className={`space-section${look("plane")}`}
            />
          )}
          {drawing.strokes.map((stroke, index) => (
            <line
              key={index}
              x1={stroke.from.x}
              y1={stroke.from.y}
              x2={stroke.to.x}
              y2={stroke.to.y}
              className={`space-${stroke.role}${stroke.role === "axis" ? "" : look(stroke.part)}`}
              strokeDasharray={stroke.dashed ? "4 3" : undefined}
            />
          ))}
          {drawing.strokes
            .filter((stroke) => stroke.role === "axis")
            .map((stroke, index) => {
              const angle = Math.atan2(stroke.to.y - stroke.from.y, stroke.to.x - stroke.from.x);
              const head = (side: number) =>
                `${stroke.to.x - 8 * Math.cos(angle + side * 0.4)},${stroke.to.y - 8 * Math.sin(angle + side * 0.4)}`;
              return (
                <polyline
                  key={`h${index}`}
                  points={`${head(-1)} ${stroke.to.x},${stroke.to.y} ${head(1)}`}
                  className="space-axis"
                />
              );
            })}
          {drawing.dots.map((dot) => (
            <circle
              key={dot.name}
              cx={dot.at.x}
              cy={dot.at.y}
              r={lit.has(dot.name) ? 4.5 : 3}
              className={`space-dot${look(dot.name)}`}
            />
          ))}
          {lit.has("normal") && drawing.normal
            ? (() => {
                const { from, to } = drawing.normal;
                const angle = Math.atan2(to.y - from.y, to.x - from.x);
                const head = (side: number) =>
                  `${to.x - 9 * Math.cos(angle + side * 0.4)},${to.y - 9 * Math.sin(angle + side * 0.4)}`;
                return (
                  <g className="space-normal">
                    <line x1={from.x} y1={from.y} x2={to.x} y2={to.y} />
                    <polyline points={`${head(-1)} ${to.x},${to.y} ${head(1)}`} />
                  </g>
                );
              })()
            : null}
          {lit.has("intersection") && drawing.meeting ? (
            <circle cx={drawing.meeting.x} cy={drawing.meeting.y} r={5} className="space-meeting" />
          ) : null}
          {drawing.names.map((name, index) => {
            const font = fontFor(name.role, textSize);
            return (
              <text
                key={index}
                x={name.box.midX}
                y={name.box.midY}
                textAnchor="middle"
                dominantBaseline="central"
                style={{ fontSize: font.size, fontWeight: font.weight, fill: font.colour }}
              >
                {name.text}
              </text>
            );
          })}
        </svg>
      )}
    </div>
  );
}
