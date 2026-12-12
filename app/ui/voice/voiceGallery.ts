// The six tutor voices as the landing page shows them (landing/src/components/Voices.astro @ b2d4f42): a name, a
// flag, who speaks, the planet's colours and a recorded sample. Settings › Voice & mascot plays the sample, so trying a
// voice costs nothing and needs no sign-in.

import type { TutorLanguage } from "@core/problems/solutionRequest";
import type { TutorVoiceID } from "@core/voice/tutorVoices";
import levels from "./voiceLevels.json";

export interface GalleryVoice {
  id: TutorVoiceID;
  language: TutorLanguage;
  /** The name the landing page and Settings both show. */
  name: string;
  /** Who speaks (an English key of the translation files). */
  kind: string;
  /** One line about the voice (an English key of the translation files). */
  body: string;
  flag: string;
  /** The planet's four colours, light to deep. */
  colors: string[];
  sample: string;
  /** The sample's loudness, one value 0…1 every 25 ms (landing/scripts/voice-levels.py). */
  levels: number[];
}

const base = import.meta.env.BASE_URL ?? "/";
const asset = (path: string) => `${base.replace(/\/$/, "")}/voices/${path}`;

const entries: readonly Omit<GalleryVoice, "flag" | "sample" | "levels">[] = [
  {
    id: "achernar-pt",
    language: "pt",
    name: "Aurora",
    kind: "European Portuguese, female",
    body: "Calm and close. The default Portuguese voice.",
    colors: ["#ffda74", "#ff873f", "#ff375a", "#bc1776"],
  },
  {
    id: "charon-pt",
    language: "pt",
    name: "Atlas",
    kind: "European Portuguese, male",
    body: "Deep and unhurried, for patient explanations.",
    colors: ["#ffae84", "#fc4563", "#a01779", "#48095d"],
  },
  {
    id: "leda-gb",
    language: "en",
    name: "Luna",
    kind: "British English, female",
    body: "Clear and warm. The default English voice.",
    colors: ["#dcff66", "#42f4c1", "#00c9c4", "#0077bd"],
  },
  {
    id: "charon-gb",
    language: "en",
    name: "Orion",
    kind: "British English, male",
    body: "Calm and assured, with a Southern English accent.",
    colors: ["#70eaff", "#4788ff", "#5133ee", "#360f98"],
  },
  {
    id: "orus-us",
    language: "en",
    name: "Kai",
    kind: "American English, male",
    body: "Direct and friendly, like a tutor sitting next to you.",
    colors: ["#a4ffce", "#10dfbd", "#008db8", "#003479"],
  },
  {
    id: "kokoro-us",
    language: "en",
    name: "Nova",
    kind: "American English, female",
    body: "Light and natural. The most economical voice.",
    colors: ["#ffdbb4", "#ff8ccb", "#b55afa", "#5531dd"],
  },
];

export const galleryVoices: readonly GalleryVoice[] = entries.map((entry) => ({
  ...entry,
  flag: asset(`${entry.id.slice(-2)}.svg`),
  sample: asset(`${entry.id}.mp3`),
  levels: Array.from((levels as Record<string, string>)[entry.id] ?? "", (digit) => parseInt(digit, 16) / 15),
}));

export const galleryVoice = (id: TutorVoiceID): GalleryVoice => galleryVoices.find((voice) => voice.id === id)!;

/** The voices of the languages shown, the student's own language first. */
export function voicesFor(languages: readonly TutorLanguage[]): GalleryVoice[] {
  return languages.flatMap((language) => galleryVoices.filter((voice) => voice.language === language));
}
