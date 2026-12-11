// The tutor's paid voices (Dinis, 2026-12-11): Google's Gemini 3.8 Flash TTS through OpenRouter, chosen from samples
// for being natural and about three times cheaper than ElevenLabs' cheapest model (~$0.014 a minute of speech against
// ~$0.04). The voices have no accent of their own: the `instructions` sent with each line fix it (British, American,
// European Portuguese, never Brazilian). Gemini answers only raw PCM (16-bit, mono, 24 kHz), wrapped here in a WAV
// header so the page can play it.

import type { TutorLanguage } from "../problems/solutionRequest";

export const geminiSpeechModel = "google/gemini-3.8-flash-tts";
/**
 * Kokoro 82M through OpenRouter (Dinis, 2026-12-11): the American female voice «Heart», the one the Mac said English
 * in. About $0.99 a million characters, some 15 times cheaper than Gemini, so it is marked the most economical. It
 * answers the same raw PCM (16-bit, mono, 24 kHz) and takes no `instructions`: its voices have their accent built in.
 */
export const kokoroSpeechModel = "hexgrad/kokoro-82m";

export type TutorVoiceID = "achernar-pt" | "charon-pt" | "leda-gb" | "charon-gb" | "orus-us" | "heart-us";

export interface TutorVoice {
  id: TutorVoiceID;
  language: TutorLanguage;
  /** The speech model on OpenRouter. */
  model: string;
  /** The model's own name for the voice. */
  voice: string;
  /** Shown in Settings › General (an English key of the translation files). */
  title: string;
  /** How the line is said: the accent and the tone (Gemini only; Kokoro's voices carry their accent). */
  instructions?: string;
  /** Shown after the title in the picker: the voice that spends the fewest credits. */
  economical?: true;
}

const europeanPortuguese =
  "Fala em português europeu de Portugal (sotaque de Lisboa), nunca brasileiro. Tom calmo, natural e próximo, como " +
  "um explicador a ajudar um aluno.";
const british =
  "Speak in a natural British (Southern English) accent, warm and clear, like a friendly tutor explaining to a student.";
const american =
  "Speak in a natural General American accent, warm and clear, like a friendly tutor explaining to a student.";

export const tutorVoices: readonly TutorVoice[] = [
  {
    id: "achernar-pt",
    language: "pt",
    model: geminiSpeechModel,
    voice: "Achernar",
    title: "Achernar (female, Portugal)",
    instructions: europeanPortuguese,
  },
  {
    id: "charon-pt",
    language: "pt",
    model: geminiSpeechModel,
    voice: "Charon",
    title: "Charon (male, Portugal)",
    instructions: europeanPortuguese,
  },
  {
    id: "leda-gb",
    language: "en",
    model: geminiSpeechModel,
    voice: "Leda",
    title: "Leda (female, UK)",
    instructions: british,
  },
  {
    id: "charon-gb",
    language: "en",
    model: geminiSpeechModel,
    voice: "Charon",
    title: "Charon (male, UK)",
    instructions: british,
  },
  {
    id: "orus-us",
    language: "en",
    model: geminiSpeechModel,
    voice: "Orus",
    title: "Orus (male, US)",
    instructions: american,
  },
  {
    id: "heart-us",
    language: "en",
    model: kokoroSpeechModel,
    voice: "af_heart",
    title: "Heart (female, US)",
    economical: true,
  },
];

/** The voice a language starts with: Achernar in Portuguese (it replaced ElevenLabs' Joana), Leda in English. */
const defaults: Record<TutorLanguage, TutorVoiceID> = { pt: "achernar-pt", en: "leda-gb" };

export const TutorVoicePlan = {
  /** Where the student's choice is kept, one per language. */
  settingKey: (language: TutorLanguage) => `tutorVoice.${language}`,

  options: (language: TutorLanguage) => tutorVoices.filter((voice) => voice.language === language),

  /** The stored choice when it is a voice of that language, else the language's default. */
  chosen(language: TutorLanguage, stored: string | null): TutorVoice {
    const own = TutorVoicePlan.options(language);
    return own.find((voice) => voice.id === stored) ?? own.find((voice) => voice.id === defaults[language])!;
  },

  /** The body of `POST /v1/audio/speech` for one line. */
  request(voice: TutorVoice, input: string): Record<string, unknown> {
    return {
      model: voice.model,
      input,
      voice: voice.voice,
      ...(voice.instructions ? { instructions: voice.instructions } : {}),
      response_format: "pcm",
    };
  },
};

/** Gemini's and Kokoro's PCM: signed 16-bit little-endian, one channel, 24 kHz. */
export const geminiPCM = { sampleRate: 24_000, channels: 1, bitsPerSample: 16 };

/** `pcm` with a 44-byte WAV header in front; null when there is nothing to play. */
export function wavFromPCM(pcm: Uint8Array, format = geminiPCM): Uint8Array | null {
  const length = pcm.length - (pcm.length % 2);
  if (length <= 0) return null;
  const blockAlign = (format.channels * format.bitsPerSample) / 8;
  const out = new Uint8Array(44 + length);
  const view = new DataView(out.buffer);
  const text = (offset: number, value: string) => {
    for (let index = 0; index < value.length; index += 1) out[offset + index] = value.charCodeAt(index);
  };
  text(0, "RIFF");
  view.setUint32(4, 36 + length, true);
  text(8, "WAVE");
  text(12, "fmt ");
  view.setUint32(16, 16, true);
  view.setUint16(20, 1, true);
  view.setUint16(22, format.channels, true);
  view.setUint32(24, format.sampleRate, true);
  view.setUint32(28, format.sampleRate * blockAlign, true);
  view.setUint16(32, blockAlign, true);
  view.setUint16(34, format.bitsPerSample, true);
  text(36, "data");
  view.setUint32(40, length, true);
  out.set(pcm.subarray(0, length), 44);
  return out;
}
