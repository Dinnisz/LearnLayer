// Port of LearnLayer/Lesson/MascotLessonPrompt.swift @ ref 2026-11-04 (prompt v14): the mascot teaches from the
// written solution on screen, line by line, in its own words, pointing at the solution's lines and at the question.
// The user message comes word for word from the Swift (core/prompts/swift/MascotLessonPrompt.json); since 2026-11-27
// the system prompt and the schema are this app's own version 15 (`mascotLessonPromptV15.ts`, docs/DECISOES.md).

import { swiftSchema, swiftText, type JSONSchema } from "../prompts/swiftText";
import type { TutorLanguage } from "../problems/solutionRequest";
import { figureUseV15, lessonEnglishSwapsV15, lessonPromptV15, lessonSchemaV15 } from "./mascotLessonPromptV15";

const text = (key: string, values?: Record<string, string>) => swiftText("MascotLessonPrompt", key, values);
const prefix = (value: string, count: number) => Array.from(value).slice(0, count).join("");

/** The Mac's v14 system prompt, as it was ported (kept for comparison and its tests). */
export const MascotLessonPromptV14 = {
  version: text("version#0"),
  system(language: TutorLanguage): string {
    const portuguese = text("portuguese#0");
    if (language !== "en") return portuguese;
    const swaps: [string, string][] = Array.from({ length: 5 }, (_, pair) => [
      text(`englishSwaps#${pair * 2}`),
      text(`englishSwaps#${pair * 2 + 1}`),
    ]);
    return swaps.reduce((prompt, [from, to]) => prompt.replaceAll(from, to), portuguese);
  },
  schema: swiftSchema("MascotLessonPrompt.schema") as JSONSchema,
};

export const MascotLessonPromptV15 = {
  version: "15",
  /** Six to ten beats of up to 34 words, with more shows each, need more room than v14's 5000. */
  maxTokens: 8000,

  system(language: TutorLanguage): string {
    if (language !== "en") return lessonPromptV15;
    return lessonEnglishSwapsV15.reduce((prompt, [from, to]) => prompt.replaceAll(from, to), lessonPromptV15);
  },

  user(options: {
    doubt: string | null;
    question: string;
    /** Each option's text by its letter, when the options are written out. */
    options: Readonly<Record<string, string>>;
    optionLetters: readonly string[];
    subject: string | null;
    work: string | null;
    hasPicture: boolean;
    hasStatementPicture?: boolean;
    figureLabels?: readonly string[];
    figure3D?: string | null;
  }): string {
    let message = "";
    if (options.subject) message += text("subject#0", { subject: options.subject });
    const asked = (options.doubt ?? "").trim();
    message += text("asked#1");
    message += asked === "" ? text("asked#2") : prefix(asked, 1_000);
    message += text("asked#3") + prefix(options.question, 6_000);
    if (options.optionLetters.length > 0) {
      message += text("asked#4") + options.optionLetters.join(text("asked#5")) + text("asked#6");
      const written = options.optionLetters.flatMap((letter) =>
        options.options[letter] === undefined ? [] : [text("written#0", { letter, $0: options.options[letter]! })],
      );
      message += written.length > 0 ? text("written#1") + written.join(text("written#2")) : text("written#3");
    }
    const labels = options.figureLabels ?? [];
    if (labels.length > 0) message += text("written#4") + labels.join(text("written#5"));
    message += options.hasPicture ? text("written#6") : text("written#7");
    if (options.hasPicture && options.hasStatementPicture) message += text("written#8");
    const figure3D = options.figure3D ?? "";
    if (figure3D !== "") {
      message += text("figure3D#0") + figure3D;
      for (let piece = 1; piece <= 9; piece += 1) message += text(`figure3D#${piece}`);
    }
    const shown = (options.work ?? "").trim();
    message += shown === "" ? text("shown#1") : text("shown#2") + prefix(shown, 8_000);
    return figureUseV15(message);
  },

  schema: lessonSchemaV15,
};

import { lessonPromptV18, lessonEnglishSwapsV18, lessonSchemaV18 } from "./mascotLessonPromptV18";
export const MascotLessonPrompt = {
  ...MascotLessonPromptV15,
  version: "18",
  maxTokens: 9000,
  schema: lessonSchemaV18,
  system(language: TutorLanguage) {
    return language === "en"
      ? lessonEnglishSwapsV18.reduce((s, [from, to]) => s.replaceAll(from, to), lessonPromptV18)
      : lessonPromptV18;
  },
};
