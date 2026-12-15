// Port of the playing half of LearnLayer/Voice/TutorSpeaker.swift and VoiceTutorSession.narrate @ ref 2026-11-04.
//
// With the premium voice on (the default) and the student signed in, the tutor speaks with the voice chosen in
// Settings › General (`TutorVoicePlan`: Gemini 3.8 Flash TTS through the LearnLayer API), sentence by sentence, each
// clip bought once per launch. Portuguese starts with Achernar (it replaced ElevenLabs' Joana, Dinis 2026-12-11) and
// English with Leda (UK).
// Without the premium voice or a session, English is said by Kokoro "af_heart" on this computer when an install is
// configured (src-tauri/src/kokoro.rs, the Mac's KokoroSpeech): free, nothing sent anywhere.
// Otherwise — or when the paid voice fails — Windows speaks: the Web Speech API of WebView2 with the system's voices,
// pt-PT only from a Portugal voice ("Microsoft Helia"), never a Brazilian one.
// Nothing is billed without the premium voice (CLAUDE.md §3.4).

import { TutorLanguage } from "@core/problems/solutionRequest";
import { NarrationSentences, SpokenText } from "@core/voice/spokenText";
import { spokenSymbols } from "@core/voice/spokenSymbols";
import { SpeechPlaybackPlan, SpeechPrice, SystemVoicePlan, type SpeechEngine } from "@core/voice/speechPlan";
import { TutorVoicePlan, type TutorVoice } from "@core/voice/tutorVoices";
import { VoiceMeter } from "@core/voice/voiceMeter";
import { hasCredentials, requestSpeech, usesMock } from "../ai/solver";
import { dataFiles, invoke, isTauri } from "../native";

/**
 * Development builds: what the voice did with each line (the context's state, a wake that failed, a clock that stood
 * still, the element or system voice that took over), in voice-log.jsonl, to see why the mascot was not heard
 * (Dinis, 2026-12-07, with OBS open). Never in a release build, and never the words said.
 */
let traceLines: string[] | null = null;
let traceWrite: Promise<void> = Promise.resolve();
function trace(event: string, detail: Record<string, unknown> = {}): void {
  if (!import.meta.env.DEV || typeof window === "undefined") return;
  const line = JSON.stringify({ at: new Date().toISOString(), event, ...detail });
  traceWrite = traceWrite
    .then(async () => {
      traceLines ??= ((await dataFiles.read("voice-log.jsonl")) ?? "").split("\n").filter((kept) => kept !== "");
      traceLines.push(line);
      traceLines = traceLines.slice(-400);
      await dataFiles.write("voice-log.jsonl", traceLines.join("\n") + "\n");
    })
    .catch(() => {});
}

/** The explanations the premium voice read this month (Settings › AI & Usage). */
export const voiceMeter = new VoiceMeter({
  getItem: (key) => readPreference(key),
  setItem: (key, value) => {
    try {
      localStorage.setItem(key, value);
    } catch {
      // Not counted when nothing can be kept.
    }
  },
});

export const premiumVoiceKey = "premiumVoiceEnabled";

const readPreference = (key: string) => {
  try {
    return localStorage.getItem(key);
  } catch {
    return null;
  }
};

/** The voice is on unless the student turns it off (Settings › General). */
export const voiceEnabled = () => readPreference("voiceEnabled") !== "0";

/** On unless the student turns it off (Settings › General), as on the Mac. */
export const premiumVoiceEnabled = () => readPreference(premiumVoiceKey) !== "0";

/** The tutor's language now (Settings › Language, else the system's). */
/** With `text`, the language it is written in when Settings follows the system (`TutorLanguage.forQuestion`). */
export const tutorLanguage = (text?: string | null) =>
  TutorLanguage.forQuestion(readPreference(TutorLanguage.settingKey), navigator.languages, text ?? null);

export interface SpeakOptions {
  /** How far the speech is, in UTF-16 units of the spoken text (for marks lit on their words). */
  onProgress?(throughUTF16: number, length: number): void;
  /** The voice's loudness now, 0…1, for the pill's waveform and the mascot. */
  onLevel?(level: number): void;
  signal?: AbortSignal;
  /**
   * The language of the whole explanation, when the caller knows it (a lesson's): every line is said in it. Without
   * it, the line's own words decide, and a short English line with too few common words fell back to Portuguese and
   * was read by the pt-PT voice (Dinis, 2026-11-27: «a voz em inglês não parece a Kokoro»).
   */
  language?: TutorLanguage;
}

export interface SpeakResult {
  engine: SpeechEngine;
  /** Said once when the paid voice was wanted and Windows had to speak instead. */
  notice: string | null;
  /** Nothing could say it (no voice for the language here): the caller paces the words itself. */
  silent?: boolean;
  /** The text as it was spoken, cleaned. */
  spoken: string;
}

/** The paid voice the student chose for `language` (Settings › General), else the language's default. */
export const tutorVoice = (language: TutorLanguage): TutorVoice =>
  TutorVoicePlan.chosen(language, readPreference(TutorVoicePlan.settingKey(language)));

/** Each premium clip bought once per launch: a sentence said again plays from here, ready to play. */
const clips = new Map<string, Promise<Uint8Array | null>>();

function clip(sentence: string, voice: TutorVoice, signal?: AbortSignal): Promise<Uint8Array | null> {
  const key = `${voice.id}|${sentence}`;
  let pending = clips.get(key);
  if (!pending) {
    pending = requestSpeech(TutorVoicePlan.request(voice, sentence), signal)
      .then(({ status, bytes }) => (status >= 200 && status < 300 ? TutorVoicePlan.audio(voice, bytes) : null))
      .catch(() => null);
    clips.set(key, pending);
    // A failed clip is not kept: the next turn may get it.
    void pending.then((audio) => audio === null && clips.delete(key));
  }
  return pending;
}

let context: AudioContext | null = null;
/** Sources playing on each context: a context let go is closed only once its last line has ended. */
const playing = new WeakMap<AudioContext, number>();
const retired = new WeakSet<AudioContext>();

/**
 * Lets the page's audio context go: the next line makes a new one, on the output the Mac uses now. A context made
 * before the output changed (OBS opened, headphones, a virtual device) can stay «running» while nothing is heard, or
 * never wake again, and every later line of the mascot was silent until the app was restarted (Dinis, 2026-12-07:
 * «não estou a conseguir ouvir a mascote», after opening OBS).
 */
function retireAudio(old: AudioContext | null = context): void {
  if (!old) return;
  trace("retire", { state: old.state, playing: playing.get(old) ?? 0 });
  if (context === old) context = null;
  retired.add(old);
  if ((playing.get(old) ?? 0) === 0) void old.close().catch(() => {});
}

/**
 * The page's one audio context, made and woken on a click (`unlockAudio`): the Mac's WebView lets a page play sound
 * only after a gesture, and a lesson's first line comes seconds after «Explica-me». A plain audio element started then
 * was refused, and the Mac's own voice spoke instead (Dinis, 2026-11-28: «parece que é a voz do Mac que fala»).
 * A closed or interrupted context is replaced.
 */
function audioContext(): AudioContext | null {
  try {
    const state = context?.state as string | undefined;
    if (context && (state === "closed" || state === "interrupted")) retireAudio(context);
    if (!context) {
      context = new AudioContext();
      trace("context", { state: context.state, sampleRate: context.sampleRate });
    }
    return context;
  } catch {
    return null;
  }
}

/** How long a context may take to wake before it is taken as stuck. */
const wakeWait = 1_500;

/** Wakes `audio`; false when it is still not running after `wakeWait` (its `resume` may never settle). */
async function awake(audio: AudioContext): Promise<boolean> {
  if (audio.state === "running") return true;
  let timer: ReturnType<typeof setTimeout> | undefined;
  await Promise.race([
    audio.resume().catch(() => {}),
    new Promise<void>((resolve) => (timer = setTimeout(resolve, wakeWait))),
  ]);
  clearTimeout(timer);
  // Read again: `resume` changed it.
  return (audio.state as string) === "running";
}

/**
 * The page's audio context for the microphone, awake, kept open until `returnAudio`; null when it will not wake.
 * The talk key is pressed in another app, so it is no gesture of this page: a context made then stays suspended on the
 * Mac and hears nothing, and every turn spoken with Control+Option went back to rest in silence (Dinis, 2026-12-15).
 * The one woken by an earlier click or key on the stage is used instead; while the microphone is on, the WebView also
 * lets a sleeping one wake.
 */
export async function borrowAudio(): Promise<AudioContext | null> {
  const audio = audioContext();
  if (!audio) return null;
  playing.set(audio, (playing.get(audio) ?? 0) + 1);
  if (await awake(audio)) return audio;
  trace("borrow.asleep", { state: audio.state });
  returnAudio(audio);
  return null;
}

/** Gives back a context from `borrowAudio`. */
export function returnAudio(audio: AudioContext): void {
  const left = Math.max(0, (playing.get(audio) ?? 1) - 1);
  playing.set(audio, left);
  if (left === 0 && retired.has(audio)) void audio.close().catch(() => {});
}

/** Wakes the audio on the student's click («Explica-me», the mascot, the talk key), so later lines may play. */
export function unlockAudio(): void {
  const before = context;
  let audio = audioContext();
  // A context that is not running on a click may be bound to an output that is gone: a new one is made now, while the
  // click lets it start, rather than after the click when the WebView would not let it (a line seconds later).
  if (audio && audio === before && audio.state !== "running" && (playing.get(audio) ?? 0) === 0) {
    trace("unlock.replace", { state: audio.state });
    retireAudio(audio);
    audio = audioContext();
  }
  if (audio && audio.state !== "running") void audio.resume().catch(() => {});
}

// Every click or key on the stage wakes it: «Explica-me», the mascot, the talk key, a step.
if (typeof document !== "undefined") {
  document.addEventListener("pointerdown", unlockAudio, { capture: true });
  document.addEventListener("keydown", unlockAudio, { capture: true });
}

// A new output (OBS, headphones, AirPods, a virtual device): the next line plays on a new context.
if (typeof navigator !== "undefined")
  navigator.mediaDevices?.addEventListener?.("devicechange", () => {
    trace("devicechange");
    retireAudio();
  });

/**
 * Plays MP3 or WAV, reporting its share played and its loudness. Decoded into a buffer and played by the audio context
 * (never through `createMediaElementSource`, whose resampling in the Mac's WebView put artefacts in the 24 kHz voices);
 * an audio element when the context can't decode it, doesn't wake, or its clock stands still (the output it played to is gone).
 */
export async function playAudio(
  bytes: Uint8Array,
  onFraction: (fraction: number) => void,
  onLevel: ((level: number) => void) | undefined,
  signal?: AbortSignal,
  type = "audio/mpeg",
): Promise<boolean> {
  // A context that does not wake is let go and made again once; if that one does not wake either, the audio element
  // plays the line.
  let audio = audioContext();
  trace("play", { state: audio?.state ?? "none", type, bytes: bytes.length });
  if (audio && !(await awake(audio))) {
    trace("wake.failed", { state: audio.state });
    retireAudio(audio);
    audio = audioContext();
    if (audio && !(await awake(audio))) {
      trace("wake.failed", { state: audio.state, again: true });
      audio = null;
    }
  }
  if (signal?.aborted) return false;
  if (audio) {
    let buffer: AudioBuffer | null = null;
    try {
      buffer = await audio.decodeAudioData(bytes.slice().buffer as ArrayBuffer);
    } catch {
      // Not decodable here: the audio element below tries it.
      trace("decode.failed");
    }
    if (signal?.aborted) return false;
    if (buffer) {
      const before = audio.currentTime;
      const played = await playBuffer(audio, buffer, onFraction, onLevel, signal);
      trace("buffer", {
        played,
        state: audio.state,
        duration: Math.round(buffer.duration * 100) / 100,
        clock: Math.round((audio.currentTime - before) * 100) / 100,
      });
      if (played !== "stalled") return played;
      // Its clock stood still: the output it played to is gone. The next line gets a new context; this one is said by
      // the audio element, on the output in use now.
      retireAudio(audio);
    }
  }
  const element = await playElement(bytes, onFraction, onLevel, signal, type);
  trace("element", { played: element });
  return element;
}

/** How long a context's clock may stand still while a line plays before the line is taken as unheard. */
const stallWait = 1_200;

async function playBuffer(
  audio: AudioContext,
  buffer: AudioBuffer,
  onFraction: (fraction: number) => void,
  onLevel: ((level: number) => void) | undefined,
  signal?: AbortSignal,
): Promise<boolean | "stalled"> {
  const source = audio.createBufferSource();
  source.buffer = buffer;
  const analyser = audio.createAnalyser();
  analyser.fftSize = 256;
  source.connect(analyser);
  analyser.connect(audio.destination);
  const samples = new Uint8Array(analyser.fftSize);
  let frame = 0;
  let watch: ReturnType<typeof setInterval> | undefined;
  const started = audio.currentTime;
  const meter = () => {
    if (onLevel) {
      analyser.getByteTimeDomainData(samples);
      let sum = 0;
      for (const sample of samples) sum += ((sample - 128) / 128) ** 2;
      onLevel(Math.min(1, Math.sqrt(sum / samples.length) * 4));
    }
    if (buffer.duration > 0) onFraction(Math.min(1, (audio.currentTime - started) / buffer.duration));
    frame = requestAnimationFrame(meter);
  };
  playing.set(audio, (playing.get(audio) ?? 0) + 1);
  try {
    return await new Promise<boolean | "stalled">((resolve) => {
      const halt = () => {
        try {
          source.stop();
        } catch {
          // Already ended.
        }
      };
      signal?.addEventListener(
        "abort",
        () => {
          halt();
          resolve(false);
        },
        { once: true },
      );
      source.addEventListener("ended", () => resolve(!signal?.aborted), { once: true });
      source.start();
      frame = requestAnimationFrame(meter);
      // The clock is watched: one that stands still plays nothing anyone hears.
      let last = audio.currentTime;
      let still = 0;
      const step = 300;
      watch = setInterval(() => {
        const now = audio.currentTime;
        still = now > last ? 0 : still + step;
        last = now;
        if (still >= stallWait) {
          halt();
          resolve("stalled");
        }
      }, step);
    });
  } finally {
    clearInterval(watch);
    cancelAnimationFrame(frame);
    onLevel?.(0);
    source.disconnect();
    analyser.disconnect();
    const left = (playing.get(audio) ?? 1) - 1;
    playing.set(audio, left);
    if (left === 0 && retired.has(audio)) void audio.close().catch(() => {});
  }
}

async function playElement(
  bytes: Uint8Array,
  onFraction: (fraction: number) => void,
  onLevel: ((level: number) => void) | undefined,
  signal?: AbortSignal,
  type = "audio/mpeg",
): Promise<boolean> {
  const url = URL.createObjectURL(new Blob([bytes as BlobPart], { type }));
  const audio = new Audio(url);
  let frame = 0;
  const meter = () => {
    if (audio.duration > 0) onFraction(audio.currentTime / audio.duration);
    frame = requestAnimationFrame(meter);
  };
  let watch: ReturnType<typeof setInterval> | undefined;
  try {
    return await new Promise<boolean>((resolve) => {
      const stop = () => {
        audio.pause();
        resolve(false);
      };
      signal?.addEventListener("abort", stop, { once: true });
      audio.addEventListener("ended", () => resolve(true), { once: true });
      audio.addEventListener("error", () => resolve(false), { once: true });
      // As with the context's clock: a line whose time stands still is heard by no one, and its «ended» never comes
      // (an output that went away). Nor does a line that never starts.
      let last = -1;
      let still = 0;
      const step = 300;
      watch = setInterval(() => {
        const now = audio.currentTime;
        still = now > last ? 0 : still + step;
        last = now;
        if (still >= elementStallWait) {
          trace("element.stalled", { at: Math.round(now * 100) / 100 });
          stop();
        }
      }, step);
      audio.play().then(
        () => (frame = requestAnimationFrame(meter)),
        (error: unknown) => {
          trace("element.refused", { error: error instanceof Error ? error.name : String(error) });
          resolve(false);
        },
      );
    });
  } finally {
    clearInterval(watch);
    cancelAnimationFrame(frame);
    onLevel?.(0);
    URL.revokeObjectURL(url);
  }
}

/** How long the audio element's clock may stand still (or not start) before its line is taken as unheard. */
const elementStallWait = 3_000;

let kokoroReady: Promise<boolean> | null = null;

/** Whether Kokoro can speak English here (an install configured; the helper starts on the first sentence). */
function kokoroAvailable(): Promise<boolean> {
  if (!isTauri || usesMock()) return Promise.resolve(false);
  kokoroReady ??= invoke<boolean>("kokoro_available").catch(() => false);
  return kokoroReady;
}

/** Each Kokoro clip made once per launch, like the paid ones: a sentence said again plays from here. */
const kokoroClips = new Map<string, Promise<Uint8Array | null>>();
/** The helper makes one clip at a time: asked one after another, so they come out in the order they are said. */
let kokoroQueue: Promise<unknown> = Promise.resolve();

function kokoroClip(sentence: string): Promise<Uint8Array | null> {
  let pending = kokoroClips.get(sentence);
  if (!pending) {
    pending = kokoroQueue
      .then(() => invoke<ArrayBuffer>("kokoro_wav", { text: sentence }))
      .then((buffer) => (buffer.byteLength > 0 ? new Uint8Array(buffer) : null))
      .catch(() => null);
    kokoroQueue = pending;
    kokoroClips.set(sentence, pending);
    void pending.then((audio) => audio === null && kokoroClips.delete(sentence));
  }
  return pending;
}

/**
 * Up to this many characters, a text is one clip (Kokoro or the paid voice): pieced together sentence by sentence, each with its
 * own intonation and a gap between, it sounded choppy. The paid voice costs the same per character either way.
 */
const wholeClip = 320;

/** The clips a voice says `spoken` in: the whole of a short text (a lesson's line), else its sentences. */
export function linePieces(spoken: string): string[] {
  const text = spoken.trim();
  if (text === "") return [];
  return Array.from(text).length <= wholeClip ? [text] : NarrationSentences.split(text);
}

/** Starts Kokoro now, so the first English sentence does not wait for the model to load (`KokoroSpeech.warm`). */
export function warmEnglishVoice(): void {
  void kokoroAvailable().then((ready) => {
    if (ready) void kokoroClip("Okay.");
  });
}

/** The system voice for `locale`, chosen as the Mac chooses its own (`SystemVoicePlan`). */
async function systemVoice(locale: string): Promise<SpeechSynthesisVoice | null> {
  if (typeof speechSynthesis === "undefined") return null;
  let voices = speechSynthesis.getVoices();
  if (voices.length === 0) {
    await new Promise<void>((resolve) => {
      const done = () => resolve();
      speechSynthesis.addEventListener("voiceschanged", done, { once: true });
      setTimeout(done, 1000);
    });
    voices = speechSynthesis.getVoices();
  }
  const choice = SystemVoicePlan.pick(
    locale,
    voices.map((voice) => ({
      name: voice.name,
      language: voice.lang,
      identifier: voice.voiceURI,
      isDefault: voice.default,
    })),
  );
  return voices.find((voice) => voice.voiceURI === choice?.identifier) ?? null;
}

/** Windows speaks `text`; its word boundaries tell how far it is. */
async function speakWithSystem(text: string, locale: string, options: SpeakOptions): Promise<boolean> {
  if (typeof speechSynthesis === "undefined" || text === "") return false;
  const voice = await systemVoice(locale);
  if (options.signal?.aborted) return false;
  // A Portuguese voice of the wrong country is never used for pt-PT: then there is no system voice for it.
  if (!voice && locale.startsWith("pt")) return false;
  return new Promise<boolean>((resolve) => {
    const utterance = new SpeechSynthesisUtterance(text);
    utterance.lang = locale;
    if (voice) utterance.voice = voice;
    utterance.rate = 1;
    let pulse = 0;
    utterance.onboundary = (event) => {
      options.onProgress?.(event.charIndex, text.length);
      pulse = 0.6;
      options.onLevel?.(pulse);
    };
    const decay = setInterval(() => {
      pulse = Math.max(0, pulse - 0.12);
      options.onLevel?.(pulse);
    }, 60);
    // The system voice sometimes never says it has finished (or never starts): past a generous time for the text, the
    // line is taken as said, so the turn never waits on it for good.
    const limit = setTimeout(
      () => {
        speechSynthesis.cancel();
        finish(false);
      },
      8_000 + text.length * 150,
    );
    let done = false;
    const finish = (said: boolean) => {
      if (done) return;
      done = true;
      clearTimeout(limit);
      clearInterval(decay);
      options.onLevel?.(0);
      resolve(said);
    };
    utterance.onend = () => {
      options.onProgress?.(text.length, text.length);
      finish(true);
    };
    utterance.onerror = () => finish(false);
    options.signal?.addEventListener(
      "abort",
      () => {
        speechSynthesis.cancel();
        finish(false);
      },
      { once: true },
    );
    speechSynthesis.cancel();
    speechSynthesis.speak(utterance);
  });
}

/**
 * Says `text` aloud and returns when it has been said (or at once when stopped). A short line is one clip; a long text
 * goes sentence by sentence, every clip asked for at once, so the first plays as soon as it is in and the next is
 * ready when one ends.
 */
export async function speak(text: string, options: SpeakOptions = {}): Promise<SpeakResult> {
  // Settings › General › Voice off: nothing is said, the text is shown for its reading time instead.
  if (readPreference("voiceEnabled") === "0")
    return { engine: "system", notice: null, spoken: SpokenText.forSpeech(text, SpeechPrice.flashModel), silent: true };
  const language = options.language ?? tutorLanguage(text);
  const locale = TutorLanguage.locale(language);
  const premiumWanted = premiumVoiceEnabled();
  const engine = usesMock() ? "system" : SpeechPlaybackPlan.engine(await hasCredentials(), false, premiumWanted);
  // Signs left in the sentence (≥, →, √) said as words, in the language the voice speaks.
  const spoken = SpokenText.forSpeech(spokenSymbols(text, language), SpeechPrice.flashModel);
  if (spoken === "") return { engine, notice: null, spoken };
  trace("speak", { engine, language, characters: spoken.length });
  if (engine === "openRouter") {
    const sentences = linePieces(spoken);
    const voice = tutorVoice(language);
    const pending = sentences.map((sentence) => clip(sentence, voice, options.signal));
    let before = 0;
    let played = true;
    let counted = false;
    for (let index = 0; index < sentences.length && played; index += 1) {
      const audio = await pending[index]!;
      if (options.signal?.aborted) return { engine, notice: null, spoken };
      if (!audio) {
        played = false;
        break;
      }
      // One explanation read by the premium voice (VoiceTutorSession: `VoiceMeter.recordVoicedExplanation`).
      if (!counted) {
        voiceMeter.recordVoicedExplanation();
        counted = true;
      }
      const length = sentences[index]!.length;
      played = await playAudio(
        audio,
        (fraction) => options.onProgress?.(before + Math.floor(fraction * length), spoken.length),
        options.onLevel,
        options.signal,
        TutorVoicePlan.mime(voice),
      );
      before += length + 1;
    }
    if (played || options.signal?.aborted) return { engine, notice: null, spoken };
    // The paid voice failed: Windows says what is left, and the student is told once.
    const rest = spoken.slice(Math.min(before, spoken.length));
    const said = await speakWithSystem(rest === "" ? spoken : rest, locale, options);
    return {
      engine: "system",
      notice: "The paid voice isn’t available, so this Mac is speaking.",
      spoken,
      silent: !said,
    };
  }
  if (language === "en" && (await kokoroAvailable())) {
    // Kokoro Heart: a lesson's line (one or two sentences) in one clip, so its intonation runs across it; a longer text
    // sentence by sentence, every clip asked for at once (made in order), each played when it is in.
    const sentences = linePieces(spoken);
    const pending = sentences.map((sentence) => kokoroClip(sentence));
    let before = 0;
    let played = true;
    for (let index = 0; index < sentences.length && played; index += 1) {
      const audio = await pending[index]!;
      if (options.signal?.aborted) return { engine, notice: null, spoken };
      if (!audio) {
        trace("kokoro.empty");
        played = false;
        break;
      }
      const length = sentences[index]!.length;
      played = await playAudio(
        audio,
        (fraction) => options.onProgress?.(before + Math.floor(fraction * length), spoken.length),
        options.onLevel,
        options.signal,
        "audio/wav",
      );
      before += length + 1;
    }
    if (played || options.signal?.aborted) return { engine, notice: null, spoken };
    // Kokoro failed or was too slow: the system voice says what is left, as on the Mac.
    const rest = spoken.slice(Math.min(before, spoken.length));
    const said = await speakWithSystem(rest === "" ? spoken : rest, locale, options);
    trace("system", { after: "kokoro", said });
    return { engine, notice: null, spoken, silent: !said && !options.signal?.aborted };
  }
  const said = await speakWithSystem(spoken, locale, options);
  return { engine, notice: null, spoken, silent: !said && !options.signal?.aborted };
}

/** A recorded opener line, played as it is (nothing bought): "Vamos lá ver isto." */
export async function playOpener(fileName: string, options: SpeakOptions = {}): Promise<boolean> {
  const extension = fileName.startsWith("opener-en-") ? "m4a" : "mp3";
  try {
    const response = await fetch(`/clips/opener/${fileName}.${extension}`);
    if (!response.ok) return false;
    const bytes = new Uint8Array(await response.arrayBuffer());
    return playAudio(bytes, () => {}, options.onLevel, options.signal);
  } catch {
    return false;
  }
}

/** A recorded line of the app (an onboarding screen's), played as it is: nothing is bought. */
export async function playClip(path: string, options: SpeakOptions = {}): Promise<boolean> {
  try {
    const response = await fetch(`/${path}`);
    if (!response.ok) return false;
    const bytes = new Uint8Array(await response.arrayBuffer());
    return playAudio(bytes, () => {}, options.onLevel, options.signal);
  } catch {
    return false;
  }
}

/**
 * Asks for the voice of `text` before it is said, so the next line of a lesson is ready when this one ends
 * (`VoiceTutorSession.prepareNarration`). With the paid voice only its first clip (a short line is one clip); else in
 * English every clip in Kokoro (free); nothing when the system voice speaks.
 */
export async function prepareSpeech(text: string, known?: TutorLanguage): Promise<void> {
  if (readPreference("voiceEnabled") === "0" || usesMock()) return;
  const language = known ?? tutorLanguage(text);
  const spoken = SpokenText.forSpeech(spokenSymbols(text, language), SpeechPrice.flashModel);
  const pieces = linePieces(spoken);
  if (pieces.length === 0) return;
  if (SpeechPlaybackPlan.engine(await hasCredentials(), false, premiumVoiceEnabled()) === "openRouter") {
    void clip(pieces[0]!, tutorVoice(language));
    return;
  }
  if (language === "en" && (await kokoroAvailable())) for (const piece of pieces) void kokoroClip(piece);
}

/** Stops whatever the system voice is saying. */
export function stopSpeaking(): void {
  if (typeof speechSynthesis !== "undefined") speechSynthesis.cancel();
}

/**
 * Says `text` in the free voice, as an explanation would be said without the premium voice: Kokoro on this computer in
 * English when it is ready, else the system's voice (Settings › Voice & mascot, «Try it»). Nothing is bought or
 * counted. False when there is no free voice for the language here (no pt-PT system voice).
 */
export async function previewFreeVoice(
  text: string,
  language: TutorLanguage,
  options: SpeakOptions = {},
): Promise<boolean> {
  if (language === "en" && (await kokoroAvailable())) {
    const audio = await kokoroClip(text);
    if (options.signal?.aborted) return true;
    if (audio && (await playAudio(audio, () => {}, options.onLevel, options.signal, "audio/wav"))) return true;
  }
  return speakWithSystem(text, TutorLanguage.locale(language), options);
}
