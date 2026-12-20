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

  it("dress the title bar in the same light or dark as the page", () => {
    const source = readFileSync("ui/styles/themes.ts", "utf8");
    const table = /appThemeScheme[^=]*= \{([^}]+)\}/u.exec(source)![1]!;
    const schemes = Object.fromEntries(
      [...table.matchAll(/(\w+): (?:"(\w+)"|null)/gu)].map((m) => [m[1]!, m[2] ?? null]),
    );
    const css = readFileSync("ui/styles/themes.css", "utf8");
    expect(schemes.classic).toBeNull();
    for (const [theme, scheme] of Object.entries(schemes)) {
      if (theme === "classic") continue;
      const block = css.split(`:root[data-theme="${theme}"] {`)[1]!.split("}")[0]!;
      expect(/color-scheme: (\w+);/u.exec(block)?.[1], theme).toBe(scheme);
    }
  });
});
