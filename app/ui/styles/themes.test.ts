import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { appThemeDetail, appThemes, appThemeTitle } from "./themes";
import en from "../../core/i18n/windows/added.en.json";
import pt from "../../core/i18n/windows/added.pt-PT.json";

const css = readFileSync(fileURLToPath(new URL("./themes.css", import.meta.url)), "utf8");

describe("the window's themes (Settings › General › Appearance)", () => {
  it("each theme but Classic is styled, and each has its picture in the picker", () => {
    for (const theme of appThemes) {
      if (theme !== "classic") expect(css, theme).toContain(`:root[data-theme="${theme}"] {`);
      expect(css, theme).toContain(`.theme-preview-${theme}`);
    }
  });

  it("names and describes each theme in English and in European Portuguese", () => {
    const tables: Record<string, string>[] = [en, pt];
    for (const theme of appThemes)
      for (const key of [appThemeTitle[theme], appThemeDetail[theme]])
        for (const table of tables) expect(table[key], key).toBeTruthy();
  });
});
