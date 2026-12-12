import { describe, expect, it } from "vitest";
import { readdirSync, readFileSync, statSync } from "node:fs";
import { join } from "node:path";

// One accent (CLAUDE.md): the system blue, written only where its tokens are defined (ui/styles). Here, with the
// tests that read files from disk.
// The window's themes (Settings › General › Appearance, 2026-12-12) define their own accent tokens beside them.
const definitions = new Set(["ui/styles/base.css", "ui/styles/accent.ts", "ui/styles/themes.css"]);
// The mascot's own body colours (Mascot.swift), and the voice planets' (the landing page's Voices): not an accent.
const exempt = new Set(["ui/components/Mascot.tsx", "ui/voice/voiceGallery.ts"]);

function files(directory: string): string[] {
  return readdirSync(directory).flatMap((name) => {
    // Forward slashes on every system, so the sets above match on Windows too.
    const path = join(directory, name).replaceAll("\\", "/");
    if (statSync(path).isDirectory()) return files(path);
    return /\.(css|ts|tsx)$/u.test(name) && !/\.test\./u.test(name) ? [path] : [];
  });
}

/** Colours in `text` whose blue clearly leads and that are not violet (red under green): a blue. */
function blues(text: string): string[] {
  const found: string[] = [];
  for (const match of text.matchAll(/#([0-9a-f]{6})\b|rgba?\(\s*(\d{1,3})[\s,]+(\d{1,3})[\s,]+(\d{1,3})/giu)) {
    const [r, g, b] = match[1]
      ? [0, 2, 4].map((at) => Number.parseInt(match[1]!.slice(at, at + 2), 16))
      : [match[2], match[3], match[4]].map(Number);
    if (b! > 180 && b! - r! > 80 && g! >= r!) found.push(match[0]);
  }
  return found;
}

describe("the accent", () => {
  it("is written only as its tokens: no other blue anywhere in the interface", () => {
    const stray = files("ui")
      .filter((path) => !definitions.has(path) && !exempt.has(path))
      .flatMap((path) => blues(readFileSync(path, "utf8")).map((colour) => `${path}: ${colour}`));
    expect(stray).toEqual([]);
  });
});
