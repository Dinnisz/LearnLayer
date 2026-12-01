// How the pill opens where it can be dragged along a screen edge (Windows): a click or a tap on it, or the mouse
// resting on it for a moment. Passing over it on the way somewhere else doesn't open it. A Mac keeps the notch's
// hover (NotchPillController.swift), which this doesn't change.

export const pillGestureTiming = {
  /** The mouse rests this long on the closed pill before it opens. */
  dwellMs: 600,
  /** The open pill closes this long after the mouse leaves, so moving into the options doesn't close it. */
  collapseMs: 350,
  /** A click that comes this soon after the rest opened the pill doesn't close it again. */
  tapGraceMs: 500,
  /** A press that moves this far (logical pixels) drags the pill instead of being a tap. */
  dragThreshold: 6,
};

/** Pointer events say "mouse", "pen" or "touch". Touch has no hover: its enter and leave come with the tap itself. */
export type PointerKind = string;

export interface PillTimers {
  set(run: () => void, ms: number): number;
  clear(id: number | undefined): void;
  now(): number;
}

const systemTimers: PillTimers = {
  set: (run, ms) => setTimeout(run, ms) as unknown as number,
  clear: (id) => clearTimeout(id),
  now: () => Date.now(),
};

/** Whether a press that moved by (dx, dy) is a drag. */
export function isPillDrag(dx: number, dy: number): boolean {
  return Math.hypot(dx, dy) >= pillGestureTiming.dragThreshold;
}

/** Decides when the pill is open from the pointer's enters, leaves and taps; tells `onChange` each change. */
export class PillOpener {
  private open = false;
  private openedAt = 0;
  private dwell: number | undefined;
  private collapse: number | undefined;

  constructor(
    private readonly onChange: (open: boolean) => void,
    private readonly timers: PillTimers = systemTimers,
  ) {}

  get isOpen(): boolean {
    return this.open;
  }

  pointerEnter(kind: PointerKind): void {
    if (kind === "touch") return;
    this.timers.clear(this.collapse);
    this.collapse = undefined;
    if (this.open || this.dwell !== undefined) return;
    this.dwell = this.timers.set(() => {
      this.dwell = undefined;
      this.set(true);
    }, pillGestureTiming.dwellMs);
  }

  pointerLeave(kind: PointerKind): void {
    if (kind === "touch") return;
    this.timers.clear(this.dwell);
    this.dwell = undefined;
    if (!this.open) return;
    this.timers.clear(this.collapse);
    this.collapse = this.timers.set(() => {
      this.collapse = undefined;
      this.set(false);
    }, pillGestureTiming.collapseMs);
  }

  /** A click or a tap on the pill's bar: opens it, or closes it when it was open (not just opened by resting). */
  tap(): void {
    this.cancel();
    if (this.open && this.timers.now() - this.openedAt < pillGestureTiming.tapGraceMs) return;
    this.set(!this.open);
  }

  /** An option was chosen, Esc, or a drag began. */
  close(): void {
    this.cancel();
    this.set(false);
  }

  dispose(): void {
    this.cancel();
  }

  private cancel(): void {
    this.timers.clear(this.dwell);
    this.timers.clear(this.collapse);
    this.dwell = undefined;
    this.collapse = undefined;
  }

  private set(open: boolean): void {
    if (open === this.open) return;
    this.open = open;
    if (open) this.openedAt = this.timers.now();
    this.onChange(open);
  }
}

/**
 * Whether the closed pill stands out: only with something to say (an exercise open, the tutor speaking or
 * listening, a prompt or a short message). At rest it is a quiet shape that doesn't pull the eye.
 */
export function pillStandsOut(mode: string, open: boolean): boolean {
  return open || mode !== "idle";
}

/**
 * Whether the closed pill is at rest: nothing is being said or heard and it isn't open. At rest it is only the
 * shape, with nothing written beside it, and on a Mac with a notch it is the notch's own size, so it reads as the
 * screen's camera. An open exercise alone doesn't count as activity: its options show on hover.
 */
export function pillResting(mode: string, open: boolean): boolean {
  return !open && mode !== "listening" && mode !== "speaking" && mode !== "toast" && mode !== "prompt";
}
