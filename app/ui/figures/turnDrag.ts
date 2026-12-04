// Turning a 3D figure by dragging it must not select anything (Dinis, 2026-11-27: dragging the Stokes figure in the
// Mac app put the system's selection over the panel and the figure went faint). The press keeps the pointer, cancels
// what a press would otherwise start (text selection, an image drag, the stage's drag-to-scroll) and clears a
// selection already made; the panels also refuse selection in figures.css (`.figure-turn`).

interface PressLike {
  pointerId?: number;
  preventDefault(): void;
  stopPropagation?(): void;
}

interface CaptureTarget {
  setPointerCapture?(pointerId: number): void;
}

/** The start of a turning drag: keep the pointer, start nothing else, clear any selection. */
export function beginTurn(event: PressLike, target: CaptureTarget | null, selection = currentSelection()): void {
  event.preventDefault();
  if (target?.setPointerCapture && event.pointerId !== undefined) {
    try {
      target.setPointerCapture(event.pointerId);
    } catch {
      // A pointer already released cannot be captured: the drag simply ends with it.
    }
  }
  selection?.removeAllRanges();
}

/** A move while turning: nothing is selected or dragged along the way. */
export function continueTurn(event: PressLike, selection = currentSelection()): void {
  event.preventDefault();
  if (selection && selection.rangeCount > 0) selection.removeAllRanges();
}

/** For `selectstart` and `dragstart` on a turnable panel: they never begin. */
export function refuse(event: { preventDefault(): void }): void {
  event.preventDefault();
}

function currentSelection(): { rangeCount: number; removeAllRanges(): void } | null {
  return typeof window === "undefined" ? null : window.getSelection();
}
