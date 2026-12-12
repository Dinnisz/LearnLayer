import { existsSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { tutorVoices } from "@core/voice/tutorVoices";
import { galleryVoices, voicesFor } from "./voiceGallery";

const publicFile = (path: string) => fileURLToPath(new URL(`../public${path}`, import.meta.url));

describe("the voice gallery (Settings › Voice & mascot)", () => {
  it("shows every tutor voice once, with the name Settings gives it", () => {
    expect(galleryVoices.map((voice) => voice.id).sort()).toEqual(tutorVoices.map((voice) => voice.id).sort());
    for (const voice of tutorVoices) {
      const shown = galleryVoices.find((candidate) => candidate.id === voice.id)!;
      expect(voice.title.startsWith(`${shown.name} (`), voice.id).toBe(true);
      expect(shown.language).toBe(voice.language);
    }
  });

  it("has a recorded sample, a flag and the loudness of each sample", () => {
    for (const voice of galleryVoices) {
      expect(existsSync(publicFile(voice.sample.replace(/^.*\/voices\//u, "/voices/"))), voice.sample).toBe(true);
      expect(existsSync(publicFile(voice.flag.replace(/^.*\/voices\//u, "/voices/"))), voice.flag).toBe(true);
      expect(voice.levels.length).toBeGreaterThan(200);
      expect(voice.levels.every((level) => level >= 0 && level <= 1)).toBe(true);
      expect(voice.colors).toHaveLength(4);
    }
  });

  it("lists the student's language first", () => {
    expect(voicesFor(["pt", "en"]).map((voice) => voice.language)).toEqual(["pt", "pt", "en", "en", "en", "en"]);
    expect(voicesFor(["en"]).every((voice) => voice.language === "en")).toBe(true);
  });
});
