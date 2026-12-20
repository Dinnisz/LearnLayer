// The looks of the LearnLayer window (Settings › General › Appearance). "classic" is the window as it shipped; the
// others restyle the same panes with their own colours and type (ui/windows/main/themes.css). The stage, the pill and
// the reader keep their own look: a theme dresses the window only.

import { useSyncExternalStore } from "react";
import { getCurrentWindow } from "@tauri-apps/api/window";
import { isTauri } from "../native";

export const appThemes = ["classic", "hermes", "sky", "midnight", "paper"] as const;
export type AppTheme = (typeof appThemes)[number];

export const appThemeKey = "appTheme";

/** Shown in the picker (English keys of the translation files). */
export const appThemeTitle: Record<AppTheme, string> = {
  classic: "Classic",
  hermes: "Hermes",
  sky: "Sky",
  midnight: "Midnight",
  paper: "Notebook",
};

export const appThemeDetail: Record<AppTheme, string> = {
  classic: "The system's light or dark look.",
  hermes: "Electric blue and white, set in tall thin type.",
  sky: "Bright like the website: sky blue and soft white.",
  midnight: "Deep and calm, with a glow of blue.",
  paper: "Paper, ink and a blue pen.",
};

const listeners = new Set<() => void>();

/** The look a new install opens with, until the student picks another. */
export const defaultAppTheme: AppTheme = "sky";

function stored(): AppTheme {
  try {
    const value = localStorage.getItem(appThemeKey);
    return (appThemes as readonly string[]).includes(value ?? "") ? (value as AppTheme) : defaultAppTheme;
  } catch {
    return defaultAppTheme;
  }
}

let current: AppTheme = stored();

/** The light or dark look of each theme (its `color-scheme` in themes.css); null follows the system. */
export const appThemeScheme: Record<AppTheme, "light" | "dark" | null> = {
  classic: null,
  hermes: "dark",
  sky: "light",
  midnight: "dark",
  paper: "light",
};

/** Puts the theme on the document, where themes.css reads it, and dresses the window's own title bar (macOS and
 *  Windows) in the same light or dark, so a light theme never sits under a dark bar. */
export function applyAppTheme(theme: AppTheme = current): void {
  document.documentElement.dataset.theme = theme;
  if (!isTauri) return;
  void getCurrentWindow()
    .setTheme(appThemeScheme[theme])
    .catch(() => {
      // The page keeps its theme; the bar stays as the system draws it.
    });
}

export function setAppTheme(theme: AppTheme): void {
  current = theme;
  try {
    localStorage.setItem(appThemeKey, theme);
  } catch {
    // Kept for this launch only.
  }
  applyAppTheme(theme);
  for (const listener of listeners) listener();
}

export function useAppTheme(): AppTheme {
  return useSyncExternalStore(
    (listener) => {
      listeners.add(listener);
      return () => listeners.delete(listener);
    },
    () => current,
  );
}

// Another window (or the same one, reopened) changed it.
if (typeof window !== "undefined") {
  window.addEventListener("storage", (event) => {
    if (event.key !== appThemeKey) return;
    current = stored();
    applyAppTheme();
    for (const listener of listeners) listener();
  });
}
