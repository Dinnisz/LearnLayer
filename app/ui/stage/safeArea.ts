// What the stage keeps clear at its edges: the Dock on a Mac, which the stage window covers for its dimmed background.
// The mascot at rest, the footer and the ask field stay above it, beside it when it is on a side (prompt of
// 2026-11-24, point 3). Windows has none: its stage stops at the work area.

import { invoke } from "@tauri-apps/api/core";

export interface SafeInsets {
  top: number;
  right: number;
  bottom: number;
  left: number;
}

const none: SafeInsets = { top: 0, right: 0, bottom: 0, left: 0 };
let current: SafeInsets = none;

/** The insets last read. */
export function safeInsets(): SafeInsets {
  return current;
}

/** The insets read again from the system (the Dock moved, or the stage opened on another screen), and set as CSS
 * variables (`--safe-top`, `--safe-right`, `--safe-bottom`, `--safe-left`) for the stage's padding. */
export async function refreshSafeInsets(): Promise<SafeInsets> {
  const isTauri = typeof window !== "undefined" && "__TAURI_INTERNALS__" in window;
  const read = isTauri ? await invoke<SafeInsets | null>("stage_safe_insets").catch(() => null) : null;
  current = read ? clean(read) : none;
  const style = document.documentElement.style;
  for (const side of ["top", "right", "bottom", "left"] as const)
    style.setProperty(`--safe-${side}`, `${current[side]}px`);
  return current;
}

/** Only sensible numbers: a Dock is never more than a third of the screen. */
export function clean(insets: SafeInsets): SafeInsets {
  const fix = (value: number) => (Number.isFinite(value) && value > 0 && value < 600 ? Math.round(value) : 0);
  return { top: fix(insets.top), right: fix(insets.right), bottom: fix(insets.bottom), left: fix(insets.left) };
}

/** The part of a `width` × `height` stage clear of the insets, and where it starts. */
export function safeRect(width: number, height: number, insets: SafeInsets = current) {
  return {
    x: insets.left,
    y: insets.top,
    width: Math.max(0, width - insets.left - insets.right),
    height: Math.max(0, height - insets.top - insets.bottom),
  };
}
