// Port of LearnLayer/Notch/NotchPillView.swift and the hover logic of NotchPillController.swift
// @ ref 2026-11-04. On Windows there is no notch: the pill is the whole shape. On a Mac with a notch the pill wraps
// it: black ears either side of the notch, flush with the screen's top edge (`NotchPillController.earWidth`), that only
// grow out when the tutor speaks or listens or the pill opens. At rest it is just the notch, like the camera.
// Where the native side gives the pill a placement (Windows), it rests against a screen edge (top centre by
// default), opens with a click, a tap or the mouse resting on it, can be dragged along the edge, can be hidden for an
// hour, and is a quiet shape until there is something to show. A Mac keeps the notch's behaviour.

import { useEffect, useMemo, useRef, useState, type PointerEvent as ReactPointerEvent } from "react";
import { notchCatalog, type NotchAction } from "@core/notch/notchAction";
import { NotchLayout, WaveformLevels } from "@core/notch/notchLayout";
import { announcementKey, resolveNotchMode } from "@core/notch/notchMode";
import { isPillDrag, PillOpener, pillResting, pillStandsOut } from "@core/notch/pillGesture";
import { Icon } from "../../components/Icon";
import { useT } from "../../i18n";
import { emptyIsland, onIsland, sendIslandCommand, type IslandSnapshot } from "../../island";
import {
  anywhereEnabled,
  captureArea,
  explainSelectionInFront,
  hidePillFor,
  onAnywhereHookRemoved,
  onPillEdge,
  openReader,
  pillDrag,
  pillNotch,
  pillPlacement,
  resizePill,
  type PillEdge,
  type PillNotch,
  setAnywhereEnabled,
  setTalkKey,
  showMain,
  talkKeyChoice,
} from "../../native";

/** Settings › General › Voice off: the pill shows the speaker struck through. */
function voiceMuted(): boolean {
  try {
    return localStorage.getItem("voiceEnabled") === "0";
  } catch {
    return false;
  }
}

/** At rest (CLAUDE.md §7). The window is this size plus a small gap above, so it reads as a pill. */
export const pillMetrics = { width: 180, height: 32, topGap: 4, openWidth: 264 };

/** Each ear beside a Mac's notch (`NotchPillController.earWidth`). */
export const notchEarWidth = 110;

/**
 * The pill's size: Windows' (and a Mac screen without a notch), or wrapped around a real notch. `restWidth` is its
 * width at rest: on a real notch just the notch, so it looks like the screen's camera; the ears only grow out when
 * the tutor speaks or listens, or the pill opens.
 */
export function pillShape(notch: PillNotch | null): typeof pillMetrics & { restWidth: number; inNotch: boolean } {
  if (!notch?.real) return { ...pillMetrics, restWidth: pillMetrics.width, inNotch: false };
  const width = Math.round(notch.width + 2 * notchEarWidth);
  return {
    width,
    restWidth: Math.round(notch.width),
    height: Math.round(notch.height),
    topGap: 0,
    openWidth: Math.max(width, pillMetrics.openWidth),
    inNotch: true,
  };
}

const reducedMotion = () => window.matchMedia("(prefers-reduced-motion: reduce)").matches;

/** «Hide for 1 hour». */
const hideMinutes = 60;

export function Pill() {
  const t = useT();
  const [island, setIsland] = useState<IslandSnapshot>(() => ({
    ...emptyIsland,
    offersAnywhere: !anywhereEnabled(),
    muted: voiceMuted(),
  }));
  const [isExpanded, setExpanded] = useState(false);
  const [notch, setNotch] = useState<PillNotch | null>(null);
  const collapse = useRef<number | undefined>(undefined);
  const shape = pillShape(notch);
  // Null until the native side says the pill can be dragged along an edge (Windows); then it also says which edge.
  const [edge, setEdge] = useState<PillEdge | null>(null);
  const movable = edge !== null;
  const opener = useMemo(() => new PillOpener(setExpanded), []);
  useEffect(() => () => opener.dispose(), [opener]);

  useEffect(() => {
    let cancelled = false;
    let stop = () => {};
    void pillPlacement().then((placement) => {
      if (cancelled || !placement) return;
      setEdge(placement.edge);
      void onPillEdge(setEdge).then((unlisten) => (cancelled ? unlisten() : (stop = unlisten)));
    });
    return () => {
      cancelled = true;
      stop();
    };
  }, []);

  useEffect(() => {
    document.body.classList.toggle("edge-bottom", edge === "bottom");
  }, [edge]);

  useEffect(() => {
    let cancelled = false;
    void pillNotch().then((found) => {
      if (cancelled) return;
      setNotch(found);
      document.body.classList.toggle("in-notch", Boolean(found?.real));
    });
    return () => {
      cancelled = true;
    };
  }, []);

  useEffect(() => {
    let stop = () => {};
    let cancelled = false;
    void onIsland((change) => setIsland((current) => ({ ...current, ...change }))).then((unlisten) =>
      cancelled ? unlisten() : (stop = unlisten),
    );
    return () => {
      cancelled = true;
      stop();
    };
  }, []);

  // Alt-click as Settings left it; if Windows takes the hook away, the pill offers to turn it on again.
  useEffect(() => {
    void setAnywhereEnabled(anywhereEnabled());
    void setTalkKey(talkKeyChoice());
    let stop = () => {};
    let cancelled = false;
    void onAnywhereHookRemoved(() => setIsland((current) => ({ ...current, offersAnywhere: true }))).then((unlisten) =>
      cancelled ? unlisten() : (stop = unlisten),
    );
    return () => {
      cancelled = true;
      stop();
    };
  }, []);

  const mode = resolveNotchMode({
    listening: island.listening,
    speaking: island.speaking,
    exerciseOpen: island.exerciseOpen,
    hovering: isExpanded,
  });
  const depth = isExpanded ? NotchLayout.expandedDepth(mode, island.followUps.length) : 0;
  // At rest nothing is written beside the notch and the pill is the notch's own size (or the quiet shape on Windows).
  const resting = pillResting(mode, depth > 0);
  const width = depth > 0 ? shape.openWidth : resting ? shape.restWidth : shape.width;

  // Grow the window first so the content has room; shrink it after the spring has settled.
  const windowSize = useRef({ width: 0, height: 0 });
  useEffect(() => {
    const size = { width, height: shape.topGap + shape.height + depth };
    const previous = windowSize.current;
    const grows = size.width > previous.width || size.height > previous.height;
    const apply = () => {
      windowSize.current = size;
      void resizePill(size.width, size.height);
    };
    if (grows || reducedMotion()) {
      apply();
      return;
    }
    const timer = window.setTimeout(apply, 380);
    return () => window.clearTimeout(timer);
  }, [width, depth, shape.topGap, shape.height]);

  /** Opens on hover; closes a moment after the pointer leaves, so moving down into the options doesn't close it. */
  const hover = (inside: boolean) => {
    window.clearTimeout(collapse.current);
    if (inside) setExpanded(true);
    else collapse.current = window.setTimeout(() => setExpanded(false), 350);
  };

  // On a Mac the web view sees no pointer while another app is in front; the window tells the page (NotchPill.swift).
  useEffect(() => {
    const onNativeHover = (event: Event) => {
      window.clearTimeout(collapse.current);
      if ((event as CustomEvent<boolean>).detail) setExpanded(true);
      else collapse.current = window.setTimeout(() => setExpanded(false), 350);
    };
    window.addEventListener("ll-pill-hover", onNativeHover);
    return () => window.removeEventListener("ll-pill-hover", onNativeHover);
  }, []);

  const close = () => {
    window.clearTimeout(collapse.current);
    if (movable) opener.close();
    else setExpanded(false);
  };

  // Dragging the bar slides the pill along the edge; a press that doesn't move is a click or a tap. The pointer is
  // captured, so the moves keep coming while the window moves under it. The native side reads where the pointer is.
  const press = useRef<{ id: number; x: number; y: number; dragging: boolean; frame?: number } | null>(null);
  const draggedLately = useRef(false);
  const onBarDown = (event: ReactPointerEvent<HTMLDivElement>) => {
    if (!movable || event.button !== 0) return;
    event.currentTarget.setPointerCapture(event.pointerId);
    press.current = { id: event.pointerId, x: event.screenX, y: event.screenY, dragging: false };
  };
  const onBarMove = (event: ReactPointerEvent<HTMLDivElement>) => {
    const current = press.current;
    if (!current || current.id !== event.pointerId) return;
    if (!current.dragging) {
      if (!isPillDrag(event.screenX - current.x, event.screenY - current.y)) return;
      current.dragging = true;
      opener.close();
      void pillDrag("start");
    }
    if (current.frame !== undefined) return;
    current.frame = window.requestAnimationFrame(() => {
      current.frame = undefined;
      void pillDrag("move").then((placement) => placement && setEdge(placement.edge));
    });
  };
  const onBarUp = (event: ReactPointerEvent<HTMLDivElement>) => {
    const current = press.current;
    if (!current || current.id !== event.pointerId) return;
    press.current = null;
    if (current.frame !== undefined) window.cancelAnimationFrame(current.frame);
    if (!current.dragging) return;
    draggedLately.current = true;
    void pillDrag("move").then(() => pillDrag("end"));
  };
  const onBarClick = () => {
    if (!movable) return;
    // The click that ends a drag isn't a tap.
    if (draggedLately.current) {
      draggedLately.current = false;
      return;
    }
    opener.tap();
  };

  const actions = useMemo(
    () =>
      notchCatalog(
        {
          offersAnywhere: island.offersAnywhere,
          hasReaderSelection: island.hasReaderSelection,
          exerciseOpen: island.exerciseOpen,
        },
        {
          captureScreen: () => {
            // With Alt-click on, «Capture the screen» freezes the screen to drag the question's area on.
            if (!island.offersAnywhere) return void captureArea();
            // «Turn on Alt-click in any app»: the student asked for it, so a switch left off goes back on.
            void setAnywhereEnabled(true);
            setIsland((current) => ({ ...current, offersAnywhere: false }));
          },
          captureArea: () => void captureArea(),
          // The reader's own selection when it has one (it answers the command), else the app in front's.
          explainSelection: () =>
            void (island.hasReaderSelection
              ? sendIslandCommand({ kind: "explainSelection" })
              : explainSelectionInFront()),
          openWindow: () => void showMain(null),
          openPDF: () => void openReader(),
          askAboutExercise: () => void sendIslandCommand({ kind: "askAboutExercise" }),
        },
      ),
    [island.offersAnywhere, island.hasReaderSelection, island.exerciseOpen],
  );

  const announcement = announcementKey(mode);
  const quiet = movable && !pillStandsOut(mode, depth > 0);

  const hideGlyph: NotchAction = {
    id: "openWindow",
    symbol: "eye.slash",
    labelKey: "Hide for 1 hour",
    isEnabled: true,
    isPrimary: false,
    perform: () => void hidePillFor(hideMinutes),
  };

  return (
    <div
      className={[
        "pill",
        depth > 0 ? "open" : "",
        shape.inNotch ? "notch" : "",
        movable ? "movable" : "",
        edge === "bottom" ? "edge-bottom" : "",
        quiet ? "quiet" : "",
        resting ? "resting" : "",
      ]
        .filter(Boolean)
        .join(" ")}
      style={{ width, height: shape.height + depth }}
      onMouseEnter={movable ? undefined : () => hover(true)}
      onMouseLeave={movable ? undefined : () => hover(false)}
      onPointerEnter={movable ? (event) => opener.pointerEnter(event.pointerType) : undefined}
      onPointerLeave={movable ? (event) => opener.pointerLeave(event.pointerType) : undefined}
    >
      <div
        className="pill-ears"
        style={{ height: shape.height }}
        {...(movable
          ? {
              role: "button",
              "aria-expanded": depth > 0,
              "aria-label": t("LearnLayer actions"),
              onPointerDown: onBarDown,
              onPointerMove: onBarMove,
              onPointerUp: onBarUp,
              onPointerCancel: onBarUp,
              onClick: onBarClick,
            }
          : {})}
      >
        <div className="pill-ear left">
          {resting ? null : mode === "listening" ? (
            <>
              <Icon symbol="mic.fill" size={12} className="pill-accent" />
              <span className="pill-quiet">{t("Listening…")}</span>
            </>
          ) : mode === "speaking" ? (
            <span className="pill-quiet">{t("Speaking…")}</span>
          ) : (
            <>
              {island.exerciseOpen ? <span className="pill-dot" /> : null}
              {island.subject ? <span title={t("Subject: %@", island.subject)}>{island.subject}</span> : null}
            </>
          )}
        </div>
        <div className="pill-ear right">
          {!resting && (mode === "listening" || mode === "speaking") ? <WaveformBars levels={island.levels} /> : null}
        </div>
      </div>

      {depth > 0 && (mode === "hover" || mode === "exercise") ? (
        <div className="pill-options">
          <div className="pill-glyphs" role="toolbar" aria-label={t("LearnLayer actions")}>
            {actions.map((action) => (
              <GlyphButton key={action.id} action={action} onDone={close} />
            ))}
            {movable ? <GlyphButton action={hideGlyph} onDone={close} /> : null}
          </div>
          {island.followUps.slice(0, 3).map((followUp) => (
            <button
              key={followUp}
              type="button"
              className="pill-follow-up"
              onClick={() => {
                void sendIslandCommand({ kind: "ask", question: followUp });
                close();
              }}
            >
              <Icon symbol="arrow.turn.down.right" size={12} />
              <span>{followUp}</span>
            </button>
          ))}
        </div>
      ) : null}

      {depth > 0 && mode === "speaking" ? (
        <div className="pill-options">
          <div className="pill-glyphs">
            <GlyphButton
              action={{
                id: "openWindow",
                symbol: island.muted ? "speaker.slash" : "speaker.wave.2",
                labelKey: island.muted ? "Unmute" : "Mute",
                isEnabled: true,
                isPrimary: false,
                perform: () => void sendIslandCommand({ kind: "toggleMute" }),
              }}
            />
            <GlyphButton
              action={{
                id: "openWindow",
                symbol: "stop.fill",
                labelKey: "Stop",
                isEnabled: true,
                isPrimary: false,
                perform: () => void sendIslandCommand({ kind: "stopSpeaking" }),
              }}
            />
          </div>
        </div>
      ) : null}

      {/* Narrator hears the state the waveform only shows. */}
      <span className="visually-hidden" role="status" aria-live="polite">
        {announcement ? t(announcement) : ""}
      </span>
    </div>
  );
}

/** One glyph of the open pill: a small blue icon with a tooltip and a plate that answers the pointer. */
function GlyphButton({ action, onDone }: { action: NotchAction; onDone?: () => void }) {
  const t = useT();
  const label = t(action.labelKey);
  return (
    <>
      {action.id === "openPDF" ? <span className="pill-separator" aria-hidden="true" /> : null}
      <button
        type="button"
        className={action.isPrimary ? "pill-glyph primary" : "pill-glyph"}
        disabled={!action.isEnabled}
        title={label}
        aria-label={label}
        onClick={() => {
          action.perform();
          onDone?.();
        }}
      >
        <Icon symbol={action.symbol} size={16} />
      </button>
    </>
  );
}

/** Five rounded bars that follow the audio level. Reduced motion: fixed bars whose opacity pulses. */
export function WaveformBars({ levels }: { levels: readonly number[] }) {
  const still = reducedMotion();
  const heights = still ? WaveformLevels.frozenHeights : WaveformLevels.heights(levels);
  const padded = WaveformLevels.padded(levels, heights.length);
  return (
    <span
      className="waveform"
      style={{ height: WaveformLevels.maxHeight, gap: WaveformLevels.barSpacing }}
      aria-hidden="true"
    >
      {heights.map((height, index) => (
        <span
          key={index}
          style={{
            width: WaveformLevels.barWidth,
            height,
            opacity: still ? WaveformLevels.opacity(padded[index] ?? 0) : 1,
          }}
        />
      ))}
    </span>
  );
}
