import { existsSync, readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { tutorVoices } from "../core/voice/tutorVoices";

// Settings › Voice & mascot plays each tutor voice's recorded sample (ui/voice/voiceGallery.ts): the files it names.
describe("the voice samples of Settings", () => {
  it("each tutor voice has its sample, its flag and its loudness", () => {
    const levels = JSON.parse(readFileSync("ui/voice/voiceLevels.json", "utf8")) as Record<string, string>;
    for (const voice of tutorVoices) {
      expect(existsSync(`ui/public/voices/${voice.id}.mp3`), voice.id).toBe(true);
      expect(existsSync(`ui/public/voices/${voice.id.slice(-2)}.svg`), voice.id).toBe(true);
      expect(levels[voice.id], voice.id).toMatch(/^[0-9a-f]{200,}$/u);
    }
  });
});
