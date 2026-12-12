import { describe, expect, it } from "vitest";
import { appThemeDetail, appThemes, appThemeTitle } from "./themes";
import en from "../../core/i18n/windows/added.en.json";
import pt from "../../core/i18n/windows/added.pt-PT.json";

// That each theme is styled: scripts/themes.test.ts.
describe("the window's themes (Settings › General › Appearance)", () => {
  it("names and describes each theme in English and in European Portuguese", () => {
    const tables: Record<string, string>[] = [en, pt];
    for (const theme of appThemes)
      for (const key of [appThemeTitle[theme], appThemeDetail[theme]])
        for (const table of tables) expect(table[key], key).toBeTruthy();
  });
});
