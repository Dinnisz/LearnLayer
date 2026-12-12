import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";

// The window's themes (ui/styles/themes.ts): each one but Classic has its styles, and each its picture in the picker.
describe("the window's themes", () => {
  it("are all styled in themes.css", () => {
    const list = /appThemes = \[([^\]]+)\]/u.exec(readFileSync("ui/styles/themes.ts", "utf8"))![1]!;
    const themes = [...list.matchAll(/"(\w+)"/gu)].map((match) => match[1]!);
    expect(themes).toContain("classic");
    expect(themes.length).toBeGreaterThan(1);
    const css = readFileSync("ui/styles/themes.css", "utf8");
    for (const theme of themes) {
      if (theme !== "classic") expect(css, theme).toContain(`:root[data-theme="${theme}"] {`);
      expect(css, theme).toContain(`.theme-preview-${theme}`);
    }
  });
});
