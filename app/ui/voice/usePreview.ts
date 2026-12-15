import { useCallback, useEffect, useRef, useState } from "react";
import type { TutorLanguage } from "@core/problems/solutionRequest";
import { previewFreeVoice, stopSpeaking } from "./speaker";
import type { GalleryVoice } from "./voiceGallery";

const freeSample: Record<TutorLanguage, string> = {
  pt: "Olá! Eu sou o teu tutor. Vamos resolver isto passo a passo.",
  en: "Hi! I'm your tutor. Let's work through this one step by step.",
};

export type Choice = { kind: "premium"; voice: GalleryVoice } | { kind: "free"; language: TutorLanguage };
export const choiceId = (choice: Choice) => (choice.kind === "premium" ? choice.voice.id : `free-${choice.language}`);

/** What plays now: the sample of a voice, or the free voice saying a line. Time and loudness for the planet. */
export function usePreview() {
  const audio = useRef<HTMLAudioElement | null>(null);
  const stopFree = useRef<AbortController | null>(null);
  const [playing, setPlaying] = useState<string | null>(null);
  const [clock, setClock] = useState({ time: 0, energy: 0, duration: 0 });
  const [failed, setFailed] = useState<string | null>(null);
  // The landing page's speed button: 0.75×, 1×, 1.25×, 1.5×, kept for every sample played here.
  const [rate, setRate] = useState(1);
  const level = useRef(0);

  const stop = useCallback(() => {
    audio.current?.pause();
    stopFree.current?.abort();
    stopFree.current = null;
    stopSpeaking();
    setPlaying(null);
    level.current = 0;
    setClock((last) => ({ ...last, energy: 0 }));
  }, []);

  useEffect(() => stop, [stop]);

  // The planet and the mascot move with the voice, about 30 times a second.
  useEffect(() => {
    if (!playing) return;
    let frame = 0;
    let last = 0;
    let energy = 0;
    const started = performance.now();
    const tick = (now: number) => {
      frame = requestAnimationFrame(tick);
      if (now - last < 32) return;
      last = now;
      const element = audio.current;
      const sampleTime = element && !element.paused ? element.currentTime : (now - started) / 1000;
      const target = level.current;
      energy += (target - energy) * (target > energy ? 0.52 : 0.16);
      setClock({
        time: sampleTime,
        energy,
        duration: element && Number.isFinite(element.duration) ? element.duration : 0,
      });
    };
    frame = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(frame);
  }, [playing]);

  const play = useCallback(
    (choice: Choice) => {
      const id = choiceId(choice);
      if (playing === id) return stop();
      stop();
      setFailed(null);
      setPlaying(id);
      if (choice.kind === "premium") {
        const voice = choice.voice;
        const element = (audio.current ??= new Audio());
        element.src = voice.sample;
        element.defaultPlaybackRate = element.playbackRate = rate;
        element.ontimeupdate = () => {
          level.current = voice.levels[Math.floor(element.currentTime * 40)] ?? 0;
        };
        element.onended = () => stop();
        element.play().catch((reason: Error) => {
          if (reason.name === "AbortError") return;
          setFailed(id);
          stop();
        });
        // The loudness read 40 times a second, finer than timeupdate.
        const follow = () => {
          if (element.paused) return;
          level.current = voice.levels[Math.floor(element.currentTime * 40)] ?? 0;
          requestAnimationFrame(follow);
        };
        element.onplay = () => requestAnimationFrame(follow);
      } else {
        const controller = new AbortController();
        stopFree.current = controller;
        void previewFreeVoice(freeSample[choice.language], choice.language, {
          signal: controller.signal,
          onLevel: (value) => (level.current = value),
        }).then((said) => {
          if (controller.signal.aborted) return;
          if (!said) setFailed(id);
          stop();
        });
      }
    },
    [playing, rate, stop],
  );

  const cycleRate = useCallback(() => {
    setRate((last) => {
      const next = last >= 1.5 ? 0.75 : last + 0.25;
      if (audio.current) audio.current.defaultPlaybackRate = audio.current.playbackRate = next;
      return next;
    });
  }, []);

  /** Moves the sample that plays to `seconds` (the landing page's seek bar over the waveform). */
  const seek = useCallback((seconds: number) => {
    const element = audio.current;
    if (!element || element.paused) return;
    element.currentTime = seconds;
  }, []);

  return { playing, clock, failed, play, stop, rate, cycleRate, seek };
}

export function formatTime(seconds: number) {
  return `${Math.floor(seconds / 60)}:${String(Math.floor(seconds % 60)).padStart(2, "0")}`;
}
