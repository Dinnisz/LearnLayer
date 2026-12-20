// The figure beside the steps rising to the middle of the screen while a lesson's beat explains it, and going back
// when the beat ends: the Mac's Figure3DStage (LearnLayer/Explanation/Figure3D.swift @ ref 2026-11-21), which the
// Windows port had left out, so the mascot talked about a 3D figure that stayed small in its corner (Dinis,
// 2026-11-27: «os gráficos 3D não são ampliados nem mexidos enquanto a mascote fala sobre eles»).
//
// Raised, the figure is drawn again, larger, in a layer over the stage: about half the screen's width, the rest
// dimmed, a spring from its place in the panel to the middle and back (only a fade with Reduce Motion). Its views
// read `useFigureRaise` for the room they have, and turn slowly by themselves while it lasts (the mascot's move: the
// student's own turn comes back with the figure, `core/illustrations/figureTurn.ts`).

import { createContext, useContext, useEffect, useLayoutEffect, useRef, useState, type ReactNode } from "react";
import { createPortal } from "react-dom";
import { GuideSpots } from "./guideSpot";

export interface FigureRaiseState {
  /** The figure is drawn in the middle of the screen now. */
  raised: boolean;
  /** Its room there, in CSS pixels. */
  width: number;
  height: number;
  /** It turns slowly by itself (no beat asks for a turn of its own, and motion is on). */
  spins: boolean;
}

const resting: FigureRaiseState = { raised: false, width: 0, height: 0, spins: false };

export const FigureRaise = createContext<FigureRaiseState>(resting);

/** The room a figure has while it is raised; `raised` false in its panel. */
export const useFigureRaise = () => useContext(FigureRaise);

/** How long the figure takes to rise or to go back. */
export const raiseSeconds = 0.6;
/** A beat on the figure that follows another one this soon keeps it up, instead of lowering and raising it again. */
const lowerGrace = 450;

/**
 * The raised frame: about 70 % of the screen's width and up to 82 % of its height, centred. The Mac's Figure3DStage
 * took half the width; Dinis found that too small (2026-11-28: «amplia pouco a figura»).
 */
export function raisedFrame(viewport: { width: number; height: number }) {
  const width = Math.min(Math.max(viewport.width * 0.7, Math.min(560, viewport.width - 32)), 1500);
  // Room under it for the step it explains (`caption`).
  const height = Math.min(viewport.height * 0.76, width / 1.2);
  return {
    left: (viewport.width - width) / 2,
    top: Math.max(16, (viewport.height - height) / 2 - 36),
    width,
    height,
  };
}

const reducedMotion = () => {
  try {
    return window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  } catch {
    return false;
  }
};

/**
 * `children` in their place, or raised in the middle of the screen while `raise` holds. `spins`: no beat asks for a
 * turn of its own, so it turns slowly by itself while it is up.
 */
export function RaisableFigure({
  raise,
  floating = false,
  suppress = false,
  spins = true,
  caption = null,
  children,
}: {
  raise: boolean;
  floating?: boolean;
  suppress?: boolean;
  spins?: boolean;
  /** Drawn under the raised figure: the step of the solution the beat explains with it. */
  caption?: ReactNode;
  children: ReactNode;
}) {
  const slot = useRef<HTMLDivElement>(null);
  const layer = useRef<HTMLDivElement>(null);
  // "down": in the panel; "up": raised; "lowering": on its way back (still drawn in the layer).
  const [phase, setPhase] = useState<"down" | "up" | "lowering">(floating && raise ? "up" : "down");
  const [held, setHeld] = useState<{ width: number; height: number } | null>(null);
  const from = useRef<DOMRect | null>(null);

  if (floating && raise && phase !== "up") setPhase("up");

  // Up at once; down after a short grace, so two beats on the figure in a row keep it up.
  useEffect(() => {
    if (raise) {
      if (floating) return;
      if (phase === "down") {
        const rect = slot.current?.getBoundingClientRect() ?? null;
        if (rect && rect.width > 1) {
          from.current = rect;
          setHeld({ width: rect.width, height: rect.height });
          setPhase("up");
        }
      } else if (phase === "lowering") setPhase("up");
      return;
    }
    if (phase !== "up") return;
    const timer = window.setTimeout(() => setPhase("lowering"), lowerGrace);
    return () => window.clearTimeout(timer);
  }, [raise, phase, floating]);

  // The way back ends in the panel, where it is drawn again.
  useEffect(() => {
    if (phase !== "lowering") return;
    const timer = window.setTimeout(
      () => {
        setPhase("down");
        setHeld(null);
      },
      reducedMotion() ? 200 : raiseSeconds * 1000,
    );
    return () => window.clearTimeout(timer);
  }, [phase]);

  const viewport = { width: window.innerWidth, height: window.innerHeight };
  const frame = raisedFrame(viewport);

  // From its place in the panel to the middle (and back): the frame starts drawn over the slot and springs to the
  // middle; going back, it springs to the slot again.
  useLayoutEffect(() => {
    const element = layer.current;
    const measured = slot.current?.getBoundingClientRect() ?? null;
    const source = measured && measured.width > 1 && measured.height > 1 ? measured : from.current;
    if (!element || phase === "down") return;
    if (floating) {
      const still = reducedMotion();
      const up = phase === "up";
      // Up: a spring from 96 %. Down: it fades where it is, a little faster (0.25 s), never flying anywhere.
      const rest = { opacity: 0, transform: still ? "none" : up ? "scale(0.96)" : "scale(0.98)" };
      const shown = { opacity: 1, transform: "scale(1)" };
      const animation = element.animate(up ? [rest, shown] : [shown, rest], {
        duration: still ? 200 : up ? raiseSeconds * 1000 : 250,
        easing: still ? "ease" : up ? "cubic-bezier(0.22, 1.18, 0.36, 1)" : "cubic-bezier(0.4, 0, 1, 1)",
        fill: "both",
      });
      return () => animation.cancel();
    }
    if (!source) return;
    const still = reducedMotion();
    const placed = `translate(${source.left - frame.left}px, ${source.top - frame.top}px) scale(${source.width / frame.width}, ${source.height / frame.height})`;
    if (still) {
      element.style.transition = "opacity 0.2s ease-in-out";
      element.style.transform = "none";
      element.style.opacity = phase === "up" ? "0" : "1";
      requestAnimationFrame(() => (element.style.opacity = phase === "up" ? "1" : "0"));
      return;
    }
    if (phase === "up") {
      element.style.transition = "none";
      element.style.transform = placed;
      // Read once, so the start is drawn before the spring sets off.
      void element.offsetWidth;
      element.style.transition = `transform ${raiseSeconds}s var(--spring-raise, cubic-bezier(0.22, 1.18, 0.36, 1))`;
      element.style.transform = "none";
    } else {
      element.style.transition = `transform ${raiseSeconds}s cubic-bezier(0.4, 0, 0.2, 1), opacity ${raiseSeconds}s ease-in`;
      element.style.transform = placed;
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [phase]);

  // The mascot waits at the raised figure's right edge, level with its middle.
  useEffect(() => {
    if (phase !== "up" || floating) return;
    GuideSpots.setLesson({
      x: Math.min(frame.left + frame.width + 46, viewport.width - 40),
      y: frame.top + frame.height * 0.5,
    });
    return () => GuideSpots.setLesson(null);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [phase]);

  const up = phase !== "down" && !suppress;
  const room: FigureRaiseState = {
    raised: true,
    width: frame.width - 24,
    height: frame.height - 24,
    spins: spins && phase === "up" && !reducedMotion(),
  };
  return (
    <>
      {!floating && (
        <div
          ref={slot}
          className={`figure-raise-slot${up && held ? " holding" : ""}`}
          style={up && held ? { width: held.width, height: held.height } : undefined}
        >
          {up ? null : children}
        </div>
      )}
      {up
        ? createPortal(
            <>
              <div className={`figure-raise-backdrop${phase === "up" ? " shown" : ""}`} aria-hidden="true" />
              <div
                ref={layer}
                className="figure-raise"
                style={{
                  left: frame.left,
                  top: frame.top,
                  width: frame.width,
                  height: frame.height,
                  transformOrigin: floating ? "center" : undefined,
                }}
              >
                <FigureRaise.Provider value={room}>{children}</FigureRaise.Provider>
              </div>
              {caption ? (
                <div
                  className={`figure-raise-caption-row${phase === "up" ? " shown" : ""}`}
                  style={{ left: frame.left, top: frame.top + frame.height + 8, width: frame.width }}
                >
                  {caption}
                </div>
              ) : null}
            </>,
            document.querySelector(".stage") ?? document.body,
          )
        : null}
    </>
  );
}
