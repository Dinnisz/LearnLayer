// Port of LearnLayer/Onboarding/OnboardingView.swift, OnboardingScreens.swift and OnboardingModel.swift
// @ ref 2026-11-04: the first-run card, one idea per screen, one big button. It is the only thing in the main window
// while it shows (the sidebar and panes wait behind a plain background); the permissions screen is only on a Mac (core/onboarding), where the keycaps are
// ⌃ and ⌥ instead of Ctrl, Win and Alt (Mac report M5).

import { useCallback, useEffect, useMemo, useRef, useState, useSyncExternalStore, type ReactNode } from "react";
import { PlanDefaults } from "@core/account/accountModel";
import type { Language } from "@core/i18n";
import {
  onboardingChoiceKeys,
  onboardingClip,
  OnboardingPresentation,
  type OnboardingCoordinator,
  type OnboardingStep,
} from "@core/onboarding/onboarding";
import { SpeechCheck } from "@core/onboarding/speechCheck";
import { useAccount } from "../account/accountStore";
import {
  AnimatedMascot,
  mascotColorKey,
  mascotColors,
  storedMascotColor,
  type MascotColor,
} from "../components/Mascot";
import { LocalizationProvider, useLanguage, usePlatformName, useT } from "../i18n";
import {
  departToPill,
  isTauri,
  pillPlacement,
  onTalkKey,
  openMicrophoneSettings,
  setMainWindowShape,
  requestPermission,
  systemPermissions,
  type SystemPermissions,
} from "../native";
import { usePracticeShortcut } from "./usePracticeShortcut";
import { Recorder } from "../voice/recorder";
import { TutorVoicePlan } from "@core/voice/tutorVoices";
import { voicesFor, galleryVoice } from "../voice/voiceGallery";
import { usePreview, formatTime } from "../voice/usePreview";
import { VoicePlanet } from "../voice/VoicePlanet";
import { playClip, premiumVoiceKey, tutorVoice } from "../voice/speaker";

const read = (key: string) => {
  try {
    return localStorage.getItem(key);
  } catch {
    return null;
  }
};
const write = (key: string, value: string | null) => {
  try {
    if (value === null) localStorage.removeItem(key);
    else localStorage.setItem(key, value);
  } catch {
    // Kept for this launch only.
  }
};

export const onboardingMutedKey = "onboarding.muted";
export const sampleQuestion = "A car goes from 0 to 20 m/s in 5 s. What is its acceleration?";

interface Voice {
  level: number;
  speaking: boolean;
  muted: boolean;
  setMuted: (muted: boolean) => void;
  play: (clip: OnboardingStep | "talkReply", delay?: number) => void;
}

/** The screen's recorded line, its loudness for the mascot, and the mute that is remembered (OnboardingVoice). */
function useVoice(language: "pt" | "en"): Voice {
  const platform = usePlatformName();
  const [level, setLevel] = useState(0);
  const [speaking, setSpeaking] = useState(false);
  const [muted, setMutedState] = useState(() => read(onboardingMutedKey) === "1");
  const playing = useRef<AbortController | null>(null);
  const stop = useCallback(() => {
    playing.current?.abort();
    playing.current = null;
    setSpeaking(false);
    setLevel(0);
  }, []);
  const play = useCallback(
    (clip: OnboardingStep | "talkReply", delay = 0) => {
      stop();
      // Keep the microphone calibration free of the tutor’s own voice.
      if (clip === "mic") return;
      const path = onboardingClip(clip, language, platform);
      if (!path || read(onboardingMutedKey) === "1") return;
      const controller = new AbortController();
      playing.current = controller;
      window.setTimeout(() => {
        if (controller.signal.aborted) return;
        setSpeaking(true);
        void playClip(path, { onLevel: setLevel, signal: controller.signal }).finally(() => {
          if (playing.current === controller) {
            setSpeaking(false);
            setLevel(0);
          }
        });
      }, delay);
    },
    [language, platform, stop],
  );
  useEffect(() => stop, [stop]);
  return {
    level,
    speaking,
    muted,
    setMuted: (next) => {
      write(onboardingMutedKey, next ? "1" : "0");
      setMutedState(next);
      if (next) stop();
    },
    play,
  };
}

export function OnboardingCard({ coordinator }: { coordinator: OnboardingCoordinator }) {
  const state = useSyncExternalStore(
    (listener) => coordinator.subscribe(listener),
    () => coordinator.state,
  );
  const appLanguage = useLanguage();
  const [language, setLanguage] = useState<"pt" | "en">(() => {
    const stored = read("appLanguage");
    if (stored) return stored.startsWith("pt") ? "pt" : "en";
    return appLanguage === "pt-PT" ? "pt" : OnboardingPresentation.initialLanguage(navigator.languages ?? []);
  });
  const shown: Language = language === "pt" ? "pt-PT" : "en";
  const platform = usePlatformName();
  return (
    <LocalizationProvider language={shown} platform={platform}>
      <CardBody coordinator={coordinator} step={state.current} language={language} setLanguage={setLanguage} />
    </LocalizationProvider>
  );
}

function CardBody({
  coordinator,
  step,
  language,
  setLanguage,
}: {
  coordinator: OnboardingCoordinator;
  step: OnboardingStep;
  language: "pt" | "en";
  setLanguage: (language: "pt" | "en") => void;
}) {
  const t = useT();
  const state = coordinator.state;
  const voice = useVoice(language);
  const [confirmingSkipAll, setConfirmingSkipAll] = useState(false);
  const [leaving, setLeaving] = useState(false);
  const [bottom, setBottom] = useState(false);
  useEffect(() => {
    if (step === "plan")
      void pillPlacement()
        .then((spot) => setBottom(spot?.edge === "bottom"))
        .catch(() => {});
  }, [step]);
  const [name, setNameState] = useState(() => read(onboardingChoiceKeys.name) ?? "");
  const setName = (value: string) => {
    write(onboardingChoiceKeys.name, value);
    setNameState(value);
  };
  const { play } = voice;

  // This screen's line, when it appears (and again when the language changes).
  useEffect(() => {
    play(step);
  }, [step, play]);

  const next = useCallback(() => {
    if (step === "plan" && !window.matchMedia("(prefers-reduced-motion: reduce)").matches) setLeaving(true);
    else coordinator.send({ kind: "next" });
  }, [coordinator, step]);
  useEffect(() => {
    if (!leaving) return;
    let active = true;
    const animation = new Promise<void>((resolve) => window.setTimeout(resolve, 650));
    void Promise.all([animation, departToPill(bottom).catch(() => {})]).then(() => {
      if (active) coordinator.send({ kind: "next" });
    });
    return () => {
      active = false;
    };
  }, [leaving, coordinator, bottom]);
  const back = () => coordinator.send({ kind: "back" });
  const skip = () => {
    if (OnboardingPresentation.skipEndsFlow(state)) setConfirmingSkipAll(true);
    else coordinator.send({ kind: "skip" });
  };

  useEffect(() => {
    void setMainWindowShape("card");
    document.documentElement.classList.add("onboarding-window");
    return () => {
      document.documentElement.classList.remove("onboarding-window");
      void setMainWindowShape("normal");
    };
  }, []);

  useEffect(() => {
    if (leaving) return;
    const onKey = (event: KeyboardEvent) => {
      if (event.defaultPrevented) return;
      if (event.key === "Escape") {
        event.preventDefault();
        if (confirmingSkipAll) setConfirmingSkipAll(false);
        else coordinator.send({ kind: "dismiss" });
      } else if (event.key === "Enter" && !confirmingSkipAll && !(event.target instanceof HTMLButtonElement)) {
        event.preventDefault();
        next();
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [coordinator, confirmingSkipAll, leaving, next]);

  const platform = usePlatformName();
  const position = OnboardingPresentation.position(state);
  const muteLabel = voice.muted ? t("Unmute") : t("Mute");

  return (
    <div className="onboarding-backdrop" data-native-glass={isTauri ? platform : undefined}>
      {/* The card's own empty space (its top edge included) moves the window, which has no title bar. */}
      <section
        className="onboarding-card"
        data-step={step}
        inert={leaving}
        data-leaving={leaving}
        data-bottom={bottom}
        onPointerMove={(event) => {
          const card = event.currentTarget;
          const face = card.querySelector(".onboarding-mascot");
          if (!face) return;
          const rect = face.getBoundingClientRect();
          const dx = event.clientX - rect.left - rect.width / 2,
            dy = event.clientY - rect.top - rect.height / 2;
          const distance = Math.max(80, Math.hypot(dx, dy));
          card.style.setProperty("--look-x", (dx * 6) / distance + "px");
          card.style.setProperty("--look-y", (dy * 5) / distance + "px");
        }}
        onPointerLeave={(event) => {
          event.currentTarget.style.removeProperty("--look-x");
          event.currentTarget.style.removeProperty("--look-y");
        }}
        role="dialog"
        aria-modal="true"
        aria-label="LearnLayer"
        data-tauri-drag-region
      >
        <header className="onboarding-top" data-tauri-drag-region>
          {/* Tauri drags only from the element that carries the attribute, so the header's children carry it too. */}
          <div className="onboarding-top-side" data-tauri-drag-region>
            {OnboardingPresentation.canGoBack(state) && (
              <button type="button" className="onboarding-quiet" onClick={back}>
                <svg width="15" height="15" viewBox="0 0 16 16" aria-hidden="true">
                  <path
                    d="M10 3 5 8l5 5"
                    fill="none"
                    stroke="currentColor"
                    strokeWidth="1.7"
                    strokeLinecap="round"
                    strokeLinejoin="round"
                  />
                </svg>
                {t("Back")}
              </button>
            )}
          </div>
          <div
            className="onboarding-dots"
            data-tauri-drag-region
            role="progressbar"
            aria-label={t("Step %lld of %lld", position.index, position.total)}
            aria-valuemin={1}
            aria-valuemax={position.total}
            aria-valuenow={position.index}
          >
            {OnboardingPresentation.dots(state).map((dot) => (
              <span key={dot.step} className={dot.isCurrent ? "current" : dot.isPast ? "past" : undefined} />
            ))}
          </div>
          <div className="onboarding-top-side end" data-tauri-drag-region>
            {OnboardingPresentation.canSkip(state) && (
              <button type="button" className="onboarding-quiet" onClick={skip}>
                {t("Skip")}
              </button>
            )}
          </div>
        </header>

        <div className="onboarding-screen" key={step}>
          <Screen
            step={step}
            voice={voice}
            language={language}
            name={name}
            setName={setName}
            chooseLanguage={(chosen) => {
              setLanguage(chosen);
              write("appLanguage", chosen === "pt" ? "pt-PT" : "en");
            }}
          />
        </div>

        <footer className="onboarding-bottom">
          <button
            type="button"
            className="onboarding-quiet onboarding-mute"
            onClick={() => voice.setMuted(!voice.muted)}
            aria-label={muteLabel}
            title={muteLabel}
          >
            <SpeakerIcon muted={voice.muted} />
          </button>
          <button type="button" className="onboarding-primary" onClick={next}>
            {t(OnboardingPresentation.primaryTitle(step))}
            <svg width="19" height="19" viewBox="0 0 20 20" fill="none" aria-hidden="true">
              <path
                d="M3 10h13m-5-5 5 5-5 5"
                stroke="currentColor"
                strokeLinecap="round"
                strokeLinejoin="round"
                strokeWidth="1.7"
              />
            </svg>
          </button>
        </footer>

        {confirmingSkipAll && (
          <div className="onboarding-confirm" role="alertdialog" aria-label={t("Skip the introduction?")}>
            <h2>{t("Skip the introduction?")}</h2>
            <p>{t("You can do this again in Settings › General.")}</p>
            <div>
              <button type="button" className="onboarding-quiet" onClick={() => setConfirmingSkipAll(false)}>
                {t("Cancel")}
              </button>
              <button
                type="button"
                className="onboarding-primary small"
                onClick={() => {
                  setConfirmingSkipAll(false);
                  coordinator.send({ kind: "skipAll" });
                }}
              >
                {t("Skip")}
              </button>
            </div>
          </div>
        )}
      </section>
    </div>
  );
}

function SpeakerIcon({ muted }: { muted: boolean }) {
  return (
    <svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true">
      <path d="M2 6h3l4-3v10L5 10H2z" fill="currentColor" />
      {muted ? (
        <path d="M11 6l4 4M15 6l-4 4" stroke="currentColor" strokeWidth="1.4" strokeLinecap="round" />
      ) : (
        <path
          d="M11 5.5a3.5 3.5 0 0 1 0 5M12.6 3.6a6 6 0 0 1 0 8.8"
          stroke="currentColor"
          strokeWidth="1.4"
          fill="none"
          strokeLinecap="round"
        />
      )}
    </svg>
  );
}

function Header({
  voice,
  title,
  subtitle,
  scale = 1,
  success = false,
  colour,
  listeningLevel,
}: {
  voice: Voice;
  title: string;
  subtitle?: string;
  scale?: number;
  success?: boolean;
  colour?: MascotColor;
  listeningLevel?: number;
}) {
  return (
    <div className="onboarding-header">
      <div
        className="onboarding-mascot"
        style={
          {
            height: 84 * scale,
            "--glow": success ? "var(--success)" : colour ? mascotColors[colour][0] : undefined,
          } as React.CSSProperties
        }
        aria-hidden="true"
      >
        <div className="onboarding-art">
          {listeningLevel !== undefined && (
            <div
              className="onboarding-signal"
              style={{ "--pulse": Math.min(1, listeningLevel * 4) } as React.CSSProperties}
            >
              {[1, 2, 3].map((n) => (
                <i key={n} />
              ))}
            </div>
          )}
        </div>
        <AnimatedMascot
          color={colour}
          transient={success ? "correct" : null}
          size={Math.round(64 * scale)}
          level={voice.level}
          speaking={voice.speaking}
        />
      </div>
      <h1>{title}</h1>
      {subtitle && <p>{subtitle}</p>}
    </div>
  );
}

function Layout({ children, ...header }: Parameters<typeof Header>[0] & { children?: ReactNode }) {
  return (
    <div className="onboarding-layout">
      <Header {...header} />
      {children}
    </div>
  );
}

function Chip({ text, selected = false }: { text: string; selected?: boolean }) {
  return <span className={`onboarding-chip${selected ? " selected" : ""}`}>{text}</span>;
}

function Status({ text, positive = false }: { text: string; positive?: boolean }) {
  return <span className={`onboarding-status${positive ? " positive" : ""}`}>{text}</span>;
}

/** A step the student did right: green, with a tick, and it stays. */
function Verified({ text }: { text: string }) {
  return (
    <span className="onboarding-status verified" role="status">
      <svg width="14" height="14" viewBox="0 0 14 14" aria-hidden="true">
        <circle cx="7" cy="7" r="7" fill="currentColor" />
        <path d="M3.8 7.2l2.1 2.1 4.3-4.6" stroke="#000" strokeWidth="1.6" fill="none" strokeLinecap="round" />
      </svg>
      {text}
    </span>
  );
}

interface ScreenProps {
  step: OnboardingStep;
  voice: Voice;
  language: "pt" | "en";
  name: string;
  setName: (name: string) => void;
  chooseLanguage: (language: "pt" | "en") => void;
}

function Screen(props: ScreenProps) {
  switch (props.step) {
    case "welcome":
      return <Welcome {...props} />;
    case "language":
      return <LanguageChoice {...props} />;
    case "voice":
      return <VoiceChoice {...props} />;
    case "mic":
      return <Mic {...props} />;
    case "talk":
      return <Talk {...props} />;
    case "permissions":
      // Only on a Mac's path (Windows asks for none of these).
      return <Permissions {...props} />;
    case "tryIt":
      return <TryIt {...props} />;
    case "look":
      return <Look {...props} />;
    case "plan":
      return <Plan {...props} />;
  }
}

function Welcome({ voice, name, setName }: ScreenProps) {
  const t = useT();
  return (
    <Layout
      voice={voice}
      title={t("Hi! I’m LearnLayer.")}
      subtitle={t("I’ll show you how to ask a question and follow the answer.")}
      scale={1.85}
    >
      <div className="onboarding-name">
        <svg
          width="20"
          height="20"
          viewBox="0 0 24 24"
          fill="none"
          stroke="currentColor"
          strokeWidth="1.6"
          strokeLinecap="round"
          aria-hidden="true"
        >
          <circle cx="12" cy="8" r="3.8" />
          <path d="M4.5 20c0-7.5 15-7.5 15 0" />
        </svg>
        <input
          className="onboarding-field"
          placeholder={t("Your name (optional)")}
          aria-label={t("Your name (optional)")}
          value={name}
          onChange={(event) => setName(event.target.value)}
        />
        <button
          type="button"
          className="onboarding-round"
          onClick={() => voice.play("welcome")}
          title={t("Hear it again")}
          aria-label={t("Hear it again")}
        >
          <svg width="13" height="13" viewBox="0 0 13 13" aria-hidden="true">
            <path d="M3 1.5v10l8.5-5z" fill="currentColor" />
          </svg>
        </button>
      </div>
    </Layout>
  );
}

function LanguageChoice({ voice, language, chooseLanguage }: ScreenProps) {
  const t = useT();
  const card = (value: "pt" | "en", title: string, detail: string) => (
    <button
      type="button"
      className={`onboarding-language${language === value ? " selected" : ""}`}
      aria-pressed={language === value}
      onClick={() => chooseLanguage(value)}
    >
      <img alt="" src={value === "pt" ? "/voices/pt.svg" : "/voices/gb.svg"} />
      <strong>{title}</strong>
      <span>{detail}</span>
      <i aria-hidden="true">{language === value ? "✓" : ""}</i>
    </button>
  );
  return (
    <Layout voice={voice} title={t("Choose your language")} subtitle={t("You can change this later.")}>
      <div className="onboarding-row">
        {card("pt", "Português (Portugal)", "Voz e texto em português europeu")}
        {card("en", "English", "Voice and text in English")}
      </div>
    </Layout>
  );
}

function LevelBars({ level }: { level: number }) {
  // Animate from the microphone envelope. No audio samples are kept.
  const count = 23;
  return (
    <div className="onboarding-bars" aria-hidden="true">
      {Array.from({ length: count }, (_, index) => {
        const centre = Math.sin((index * Math.PI) / (count - 1));
        const energy = Math.min(1, level * 3) * (0.25 + 0.75 * centre) * (0.65 + 0.35 * Math.sin(index * 2.2) ** 2);
        return (
          <span
            key={index}
            className={energy > 0.06 ? "on" : undefined}
            style={{ height: 5 + 6 * centre + 25 * energy }}
          />
        );
      })}
    </div>
  );
}

/** How long the mic screen waits for the system's answer before it offers a way on (launch report I1). */
export const microphoneAnswerTimeoutMs = 8000;

function Mic({ voice }: ScreenProps) {
  const t = useT();
  const [status, setStatus] = useState<"waiting" | "allowed" | "denied" | "noAnswer">("waiting");
  const [level, setLevel] = useState(0);
  const [heard, setHeard] = useState(false);
  const [attempt, setAttempt] = useState(0);
  useEffect(() => {
    const check = new SpeechCheck();
    let elapsed = 0;
    // Asking for the microphone is what shows Windows' (or macOS') prompt; the samples only move the bars. The
    // screen never waits on it: Continue, Skip and Back work the whole time, and after a few seconds with no answer
    // it says so and offers to try again.
    const recorder = new Recorder();
    let live = true;
    void recorder
      .start(
        (value, seconds) => {
          if (!live) return;
          setLevel(value);
          elapsed += seconds;
          check.add(value, seconds, elapsed > 0.25);
          if (check.heard) setHeard(true);
        },
        { timeoutMs: microphoneAnswerTimeoutMs, keepSamples: false },
      )
      .then((started) => {
        if (!live) {
          if (started) void recorder.stop();
          return;
        }
        setStatus(started ? "allowed" : recorder.failure === "timeout" ? "noAnswer" : "denied");
      });
    return () => {
      live = false;
      void recorder.stop();
    };
  }, [attempt]);
  return (
    <Layout
      voice={voice}
      listeningLevel={level}
      title={t("Test your microphone")}
      success={heard}
      subtitle={t("Say “Hello, LearnLayer” and watch the sound waves.")}
    >
      <div className="onboarding-stack">
        <div className="onboarding-mic-meter" data-active={heard}>
          <svg
            width="23"
            height="23"
            viewBox="0 0 24 24"
            fill="none"
            stroke="currentColor"
            strokeWidth="1.8"
            strokeLinecap="round"
            aria-hidden="true"
          >
            <rect x="9" y="2" width="6" height="13" rx="3" />
            <path d="M5 10v1a7 7 0 0 0 14 0v-1M12 18v4M9 22h6" />
          </svg>
          <LevelBars level={level} />
        </div>
        {status === "denied" || status === "noAnswer" ? (
          <div className="onboarding-stack tight">
            <Status
              text={status === "denied" ? t("The microphone is off") : t("No answer about the microphone yet.")}
            />
            <div className="onboarding-row">
              <button
                type="button"
                className="onboarding-quiet"
                onClick={() => {
                  setStatus("waiting");
                  setAttempt((count) => count + 1);
                }}
              >
                {t("Try Again")}
              </button>
              <button type="button" className="onboarding-quiet" onClick={() => void openMicrophoneSettings()}>
                {t("Open System Settings")}
              </button>
            </div>
            <span className="onboarding-dim">{t("You can go on now and allow the microphone later.")}</span>
          </div>
        ) : status === "allowed" ? (
          heard ? (
            <Verified text={t("I can hear you!")} />
          ) : (
            <Status text={t("listening…")} positive />
          )
        ) : (
          <Status text={t("Waiting for your permission…")} />
        )}
      </div>
    </Layout>
  );
}

function Keycap({
  symbol,
  label,
  down = false,
  verified = false,
}: {
  symbol: string;
  label?: string;
  down?: boolean;
  verified?: boolean;
}) {
  return (
    <span className={`onboarding-keycap${down ? " down" : ""}${verified ? " verified" : ""}`}>
      <span>{symbol}</span>
      {label && <small>{label}</small>}
    </span>
  );
}

/** How long after the keys are let go the last readings of the microphone are still waited for. */
const talkSettleMs = 250;

type TalkPhase = "waiting" | "listening" | "notHeard" | "noMicrophone" | "speaking" | "verified";

function Talk({ voice }: ScreenProps) {
  const t = useT();
  const mac = usePlatformName() === "macos";
  const [phase, setPhase] = useState<TalkPhase>("waiting");
  const [level, setLevel] = useState(0);
  const phaseRef = useRef(phase);
  const { play } = voice;
  useEffect(() => {
    phaseRef.current = phase;
  }, [phase]);
  useEffect(() => {
    // The keys alone are not proof (a tester held them in silence and was told they had been heard): the microphone
    // stays open on this screen, only its loudness is read (nothing is recorded or sent), and a «hi» counts only when
    // a voice was heard while the keys were down (core/onboarding/speechCheck).
    const check = new SpeechCheck();
    const recorder = new Recorder();
    let held = false;
    let microphone: "starting" | "on" | "off" = "starting";
    let live = true;
    const timers: number[] = [];
    void recorder
      .start(
        (value, seconds) => {
          if (!live) return;
          check.add(value, seconds, held);
          setLevel(value);
        },
        { timeoutMs: microphoneAnswerTimeoutMs, keepSamples: false },
      )
      .then((started) => {
        if (!live) {
          if (started) void recorder.stop();
          return;
        }
        microphone = started ? "on" : "off";
      });
    const onHeld = (down: boolean) => {
      const now = phaseRef.current;
      if (down && now !== "listening" && now !== "speaking") {
        check.reset();
        held = true;
        setPhase("listening");
      } else if (!down && now === "listening") {
        // The last readings come a moment after the keys are let go.
        timers.push(
          window.setTimeout(() => {
            held = false;
            if (!live) return;
            if (check.heard) {
              setPhase("speaking");
              play("talkReply", 150);
              timers.push(window.setTimeout(() => live && setPhase("verified"), 2400));
            } else {
              setPhase(microphone === "on" ? "notHeard" : "noMicrophone");
            }
          }, talkSettleMs),
        );
      }
    };
    // The global talk key (the hook), and the same keys pressed in this window (where the browser sees them):
    // Ctrl + Win, or Control + Option on a Mac.
    const stop = onTalkKey(onHeld);
    const second = mac ? "Alt" : "Meta";
    const onKey = (event: KeyboardEvent) => {
      const chord = mac
        ? event.ctrlKey && event.altKey && !event.metaKey && !event.shiftKey
        : event.ctrlKey && event.metaKey && !event.altKey && !event.shiftKey;
      if (event.type === "keydown" && chord) onHeld(true);
      if (event.type === "keyup" && (event.key === "Control" || event.key === second)) onHeld(false);
    };
    window.addEventListener("keydown", onKey);
    window.addEventListener("keyup", onKey);
    return () => {
      live = false;
      timers.forEach((timer) => window.clearTimeout(timer));
      void recorder.stop();
      window.removeEventListener("keydown", onKey);
      window.removeEventListener("keyup", onKey);
      void stop.then((unlisten) => unlisten());
    };
  }, [play, mac]);
  const listening = phase === "listening";
  const verified = phase === "speaking" || phase === "verified";
  return (
    <Layout
      voice={voice}
      success={verified}
      listeningLevel={listening ? level : voice.level}
      title={t("Talk to LearnLayer")}
      subtitle={t("Hold both keys, say hello, then release them.")}
    >
      <div className="onboarding-stack">
        <div className="onboarding-row">
          {mac ? (
            <Keycap symbol="⌃" label={t("control")} down={listening} verified={verified} />
          ) : (
            <Keycap symbol="Ctrl" down={listening} verified={verified} />
          )}
          <span className="onboarding-dim">+</span>
          {mac ? (
            <Keycap symbol="⌥" label={t("option")} down={listening} verified={verified} />
          ) : (
            <Keycap symbol="Win" down={listening} verified={verified} />
          )}
        </div>
        {listening ? <LevelBars level={level} /> : <Chip text={t("“Hello, LearnLayer!”")} />}
        {phase === "waiting" ? (
          <Status text={t("waiting for you…")} />
        ) : phase === "listening" ? (
          <Status text={t("listening…")} positive />
        ) : phase === "notHeard" ? (
          <Status text={t("I didn’t hear anything. Hold the keys again and say hi.")} />
        ) : phase === "noMicrophone" ? (
          <Status text={t("The microphone is off")} />
        ) : (
          <Verified text={t("I heard you. Talking works.")} />
        )}
      </div>
    </Layout>
  );
}

/**
 * The Swift app's OnboardingPermissions, on a Mac: Accessibility (⌥-click, the talk key) and Screen Recording (the
 * window picture), each with its state, read again every second, and a button that asks for it. Each is optional.
 */
function Permissions({ voice }: ScreenProps) {
  const t = useT();
  const [state, setState] = useState<SystemPermissions | null>(null);
  useEffect(() => {
    let live = true;
    const read = () => void systemPermissions().then((found) => live && setState(found));
    read();
    const timer = window.setInterval(read, 1000);
    return () => {
      live = false;
      window.clearInterval(timer);
    };
  }, []);
  const row = (title: string, purpose: string, granted: boolean | undefined, ask: () => void) => (
    <div className="onboarding-permission">
      <div>
        <strong>{t(title)}</strong>
        <small>{t(purpose)}</small>
      </div>
      {granted ? (
        <Status text={t("Allowed")} positive />
      ) : (
        <button type="button" className="onboarding-secondary" onClick={ask}>
          {t("Open")}
        </button>
      )}
    </div>
  );
  return (
    <Layout
      voice={voice}
      title={t("Permissions")}
      subtitle={t("One at a time. Each one is optional, and you can change it later in Settings.")}
    >
      <div className="onboarding-stack">
        {row(
          "Accessibility",
          "This lets me read the question you’re looking at.",
          state?.accessibility,
          () => void requestPermission("accessibility"),
        )}
        {row(
          "Screen Recording",
          "This lets me see the part of the screen you choose.",
          state?.screenRecording,
          () => void requestPermission("screenRecording"),
        )}
        <span className="onboarding-dim">{t("Restart LearnLayer so macOS applies it.")}</span>
        {/* The two prompts that come later with no word from the app (Mac report 2026-11-23, A2). */}
        <span className="onboarding-dim">
          {t(
            "Later, macOS may ask for your Mac’s password to keep your sign-in in the Keychain, and to let me open the PDF you’re reading (once per folder). Both stay on this Mac.",
          )}
        </span>
      </div>
    </Layout>
  );
}

function TryIt({ voice }: ScreenProps) {
  const t = useT();
  const mac = usePlatformName() === "macos";
  const held = usePracticeShortcut(true);
  const [attempt, setAttempt] = useState<"none" | "plainClick" | "done">("none");
  const [nudge, setNudge] = useState(0);
  return (
    <Layout
      voice={voice}
      success={attempt === "done"}
      title={t("Try it on a question")}
      subtitle={t("Hold Alt while you click the question.")}
    >
      <div className="onboarding-stack">
        {/* A click in LearnLayer's own window is never taken by the hook: the card answers Alt-click (⌥-click on a
            Mac) itself. A plain click only says to hold the key: the point of the screen is the real gesture. */}
        <button
          type="button"
          className={`onboarding-sample${attempt === "done" ? " verified" : held ? " held" : ""}`}
          onClick={(event) => {
            if (!event.altKey) {
              setAttempt((now) => (now === "done" ? now : "plainClick"));
              setNudge((count) => count + 1);
              return;
            }
            setAttempt("done");
          }}
        >
          <small>{t("Sample question")}</small>
          <span>{t(sampleQuestion)}</span>
        </button>
        <div className="onboarding-row">
          {mac ? (
            <Keycap symbol="⌥" label={t("option")} down={held && attempt !== "done"} verified={attempt === "done"} />
          ) : (
            <Keycap symbol="Alt" down={held && attempt !== "done"} verified={attempt === "done"} />
          )}
          <span className="onboarding-dim">+</span>
          <svg width="26" height="26" viewBox="0 0 26 26" aria-hidden="true">
            <path d="M8 4l12 9-5.5 1 3 6-2.4 1.1-3-6L8 19z" fill="currentColor" />
          </svg>
        </div>
        {attempt === "done" ? (
          <Verified text={t("That’s it. This is how you open any question.")} />
        ) : attempt === "plainClick" ? (
          <span key={nudge} className="onboarding-status onboarding-nudge" role="status">
            {t("Hold Alt while you click the question.")}
          </span>
        ) : null}
      </div>
    </Layout>
  );
}

function Look({ voice }: ScreenProps) {
  const t = useT();
  const [colour, setColour] = useState<MascotColor>(storedMascotColor());
  const [open, setOpen] = useState(false);
  const [attribution, setAttribution] = useState(() => read(onboardingChoiceKeys.attribution));
  return (
    <Layout
      voice={voice}
      colour={colour}
      title={t("Pick a colour")}
      subtitle={t("This only changes my colour. The rest of the app stays the same.")}
    >
      <div className="onboarding-stack">
        <div className="onboarding-row" role="radiogroup" aria-label={t("Mascot colour")}>
          {(Object.keys(mascotColors) as MascotColor[]).map((option) => (
            <button
              key={option}
              type="button"
              role="radio"
              aria-checked={colour === option}
              className={`onboarding-swatch${colour === option ? " selected" : ""}`}
              onClick={() => {
                write(mascotColorKey, option);
                setColour(option);
              }}
            >
              <span
                style={{
                  background: `linear-gradient(135deg, ${mascotColors[option][1]}, ${mascotColors[option][0]})`,
                }}
              />
              <small>{t(option)}</small>
            </button>
          ))}
        </div>
        <div className="onboarding-disclosure">
          <button type="button" className="onboarding-quiet" aria-expanded={open} onClick={() => setOpen(!open)}>
            {t("How did you hear about us? (optional)")} <span aria-hidden="true">{open ? "▾" : "▸"}</span>
          </button>
          {open && (
            <div className="onboarding-chips">
              {OnboardingPresentation.attributionChoices.map((choice) => (
                <button
                  key={choice}
                  type="button"
                  aria-pressed={attribution === choice}
                  onClick={() => {
                    const value = attribution === choice ? null : choice;
                    write(onboardingChoiceKeys.attribution, value);
                    setAttribution(value);
                  }}
                >
                  <Chip text={t(choice)} selected={attribution === choice} />
                </button>
              ))}
            </div>
          )}
        </div>
      </div>
    </Layout>
  );
}

function Plan({ voice }: ScreenProps) {
  const t = useT();
  const language = useLanguage();
  const { state, model } = useAccount();
  useEffect(() => write(onboardingChoiceKeys.plan, "free"), []);
  // "free", "plus" or "pro". An older server's "paid" is Plus.
  const planID = state.snapshot?.plan.id ?? "free";
  const currentID = planID === "paid" ? "plus" : planID;
  const offer = (...ids: string[]) => state.plans.find((plan) => ids.includes(plan.id));
  const free = offer("free");
  const plus = offer("plus", "paid");
  const pro = offer("pro");
  const price = useMemo(
    () => (cents: number) =>
      new Intl.NumberFormat(language, { style: "currency", currency: "EUR", maximumFractionDigits: 0 }).format(
        cents / 100,
      ),
    [language],
  );
  const body = (title: string, cents: number, monthly: boolean, count: number, note: string) => (
    <>
      <strong>{t(title)}</strong>
      <div className="onboarding-price">
        <span>{price(cents)}</span>
        {monthly && <small>{t("/ month")}</small>}
      </div>
      <p>{t("%lld credits a month.", count)}</p>
      <em>{t(note)}</em>
    </>
  );
  // A paid plan is a button: checkout on the site, as in Settings › Plan and usage (Plus to Pro is a change of the
  // subscription, on the account page). The plan already paid for is the highlighted one, and not a button.
  const paid = (id: "plus" | "pro", title: string, cents: number, count: number) => {
    const current = currentID === id;
    const note = current ? "Current plan" : "Upgrade now";
    if (current || !model) {
      return (
        <div className={`onboarding-plan${current ? " available" : ""}`}>{body(title, cents, true, count, note)}</div>
      );
    }
    return (
      <button
        type="button"
        className="onboarding-plan upgrade"
        onClick={() => (id === "pro" && currentID === "plus" ? model.openAccountSite() : model.upgrade(id))}
      >
        {body(title, cents, true, count, note)}
      </button>
    );
  };
  return (
    <Layout voice={voice} title={t("Choose your plan")} subtitle={t("Start free. Change any time.")}>
      <div className="onboarding-plans">
        <div className={`onboarding-plan${currentID === "free" ? " available" : ""}`}>
          {body(
            "Free",
            free?.monthlyPriceCents ?? 0,
            false,
            free?.monthlyCreditLimit ?? PlanDefaults.freeMonthlyCredits,
            "No card needed.",
          )}
        </div>
        {paid(
          "plus",
          "Plus",
          plus?.monthlyPriceCents ?? PlanDefaults.paidMonthlyCents,
          plus?.monthlyCreditLimit ?? PlanDefaults.paidMonthlyCredits,
        )}
        {paid(
          "pro",
          "Pro",
          pro?.monthlyPriceCents ?? PlanDefaults.proMonthlyCents,
          pro?.monthlyCreditLimit ?? PlanDefaults.proMonthlyCredits,
        )}
      </div>
      <span className="onboarding-dim">{t("Paying opens the LearnLayer site in your browser.")}</span>
    </Layout>
  );
}

function VoiceChoice({ language, voice }: ScreenProps) {
  const t = useT();
  const preview = usePreview();
  const { stop } = preview;
  useEffect(() => {
    if (voice.muted) stop();
  }, [voice.muted, stop]);
  const [chosen, setChosen] = useState(() => tutorVoice(language).id);
  const current = galleryVoice(chosen);
  const duration = current.levels.length / 40;
  const playing = preview.playing === chosen;
  const time = playing ? preview.clock.time : 0;
  const still = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  return (
    <div className="onboarding-layout onboarding-voices">
      <div className="onboarding-header">
        <h1>{t("Choose a voice")}</h1>
        <p>{t("Select a voice to hear a free sample.")}</p>
      </div>
      <div
        className="onboarding-options"
        data-language={language}
        style={{ "--planet": current.colors[1] } as React.CSSProperties}
      >
        {voicesFor([language]).map((item) => {
          const active = item.id === chosen;
          return (
            <button
              type="button"
              className="onboarding-voice"
              key={item.id}
              aria-pressed={active}
              onClick={() => {
                write(TutorVoicePlan.settingKey(language), item.id);
                write(premiumVoiceKey, "1");
                setChosen(item.id);
                if (!voice.muted) preview.play({ kind: "premium", voice: item });
              }}
            >
              <VoicePlanet
                colors={item.colors}
                resolution={language === "pt" ? 160 : 96}
                time={active && !still ? time : 0}
                energy={active && !still ? preview.clock.energy : 0}
              />
              <span>
                <strong>
                  {item.name}
                  <img src={item.flag} alt="" />
                </strong>
                <small>{t(item.kind)}</small>
              </span>
              {item.id === "kokoro-us" && <span className="onboarding-economy">{t("Most economical")}</span>}
              {active && (
                <span className="onboarding-check" aria-hidden="true">
                  ✓
                </span>
              )}
            </button>
          );
        })}
      </div>
      <div className="onboarding-player">
        <button
          type="button"
          aria-label={playing ? t("Stop") : t("Play sample")}
          onClick={() => {
            if (voice.muted) voice.setMuted(false);
            preview.play({ kind: "premium", voice: current });
          }}
        >
          {playing ? "■" : "▶"}
        </button>
        <span>{formatTime(time)}</span>
        <div className="onboarding-wave">
          {Array.from({ length: 44 }, (_, i) => (
            <i
              key={i}
              style={{
                height: 4 + 24 * (current.levels[Math.floor((i * current.levels.length) / 44)] ?? 0),
                opacity: i < (44 * time) / duration ? 1 : 0.32,
              }}
            />
          ))}
          <input
            type="range"
            min={0}
            max={duration}
            step={0.1}
            value={time}
            aria-label={t("Playback position")}
            aria-valuetext={formatTime(time)}
            disabled={!playing}
            onChange={(event) => preview.seek(event.target.valueAsNumber)}
          />
        </div>
        <span>{formatTime(duration)}</span>
        <button type="button" aria-label={t("Playback speed") + " · " + preview.rate + "×"} onClick={preview.cycleRate}>
          {preview.rate}×
        </button>
      </div>
      {preview.failed && <span role="alert">{t("Couldn’t play the sample.")}</span>}
    </div>
  );
}
