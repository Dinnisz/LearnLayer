// Settings › Voice & mascot: how the tutor sounds and looks, each tried before it is chosen. The six voices are the
// landing page's planets (landing/src/components/Voices.astro): a click picks one and plays its recorded sample, so
// trying a voice costs nothing; the free voice is said by this computer. The mascot is shown in every colour, and the
// chosen one says the sample along with the voice. Before 2026-12-12 these lived in General as pop-up menus and dots.

import { useCallback, useEffect, useRef, useState } from "react";
import {
  AnimatedMascot,
  mascotColorKey,
  mascotColors,
  storedMascotColor,
  type MascotColor,
} from "../../../components/Mascot";
import { Icon } from "../../../components/Icon";
import { SettingsGroup, SettingsPage, SettingsToggle } from "../../../components/settings/SettingsKit";
import { usePlatformName, useT } from "../../../i18n";
import { setTalkKey, talkKeyChoice, type TalkKeyChoice } from "../../../native";
import { TutorLanguage } from "@core/problems/solutionRequest";
import { TutorVoicePlan, type TutorVoiceID } from "@core/voice/tutorVoices";
import { premiumVoiceKey, previewFreeVoice, stopSpeaking, tutorVoice } from "../../../voice/speaker";
import { galleryVoice, voicesFor, type GalleryVoice } from "../../../voice/voiceGallery";
import { VoicePlanet } from "../../../voice/VoicePlanet";
import { preferences } from "./GeneralPane";

const read = (key: string) => {
  try {
    return localStorage.getItem(key);
  } catch {
    return null;
  }
};
const write = (key: string, value: string) => {
  try {
    localStorage.setItem(key, value);
  } catch {
    // Kept for this launch only.
  }
};

/** The free voice drawn as a planet too: grey, as the computer's own voice. */
const freeColors = ["#f2f2f5", "#b4b8c2", "#6b707c", "#2e3038"];
const freeSample: Record<TutorLanguage, string> = {
  pt: "Olá! Eu sou o teu tutor. Vamos resolver isto passo a passo.",
  en: "Hi! I'm your tutor. Let's work through this one step by step.",
};

type Choice = { kind: "premium"; voice: GalleryVoice } | { kind: "free"; language: TutorLanguage };
const choiceId = (choice: Choice) => (choice.kind === "premium" ? choice.voice.id : `free-${choice.language}`);

/** What plays now: the sample of a voice, or the free voice saying a line. Time and loudness for the planet. */
function usePreview() {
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

function formatTime(seconds: number) {
  return `${Math.floor(seconds / 60)}:${String(Math.floor(seconds % 60)).padStart(2, "0")}`;
}

export function TutorPane() {
  const t = useT();
  const mac = usePlatformName() === "macos";
  const [voiceOn, setVoiceOn] = useState(() => read(preferences.voice) !== "0");
  const [premium, setPremium] = useState(() => read(premiumVoiceKey) !== "0");
  const [chosen, setChosen] = useState<Record<TutorLanguage, TutorVoiceID>>(() => ({
    pt: tutorVoice("pt").id,
    en: tutorVoice("en").id,
  }));
  const [mascotOn, setMascotOn] = useState(() => read(preferences.mascot) !== "0");
  const [colour, setColour] = useState<MascotColor>(storedMascotColor());
  const [talk, setTalk] = useState<TalkKeyChoice>(talkKeyChoice());
  const preview = usePreview();

  // The voices follow Settings › General › Language; following the system, both languages are offered.
  const language = read(preferences.language) ?? "";
  const languages: TutorLanguage[] =
    language === "" ? ["pt", "en"] : [TutorLanguage.resolve(language, navigator.languages)];
  const ownLanguage = languages[0]!;

  // The one shown big: what plays, else the chosen voice of the student's language.
  const [focus, setFocus] = useState<Choice>(() =>
    premium ? { kind: "premium", voice: galleryVoice(chosen[ownLanguage]) } : { kind: "free", language: ownLanguage },
  );
  const focusId = choiceId(focus);
  const focusPlaying = preview.playing === focusId;
  const focusColors = focus.kind === "premium" ? focus.voice.colors : freeColors;

  const isChosen = (choice: Choice) =>
    choice.kind === "premium"
      ? premium && chosen[choice.voice.language] === choice.voice.id
      : !premium && choice.language === ownLanguage;

  const choose = (choice: Choice) => {
    setFocus(choice);
    if (choice.kind === "premium") {
      write(TutorVoicePlan.settingKey(choice.voice.language), choice.voice.id);
      setChosen((last) => ({ ...last, [choice.voice.language]: choice.voice.id }));
      write(premiumVoiceKey, "1");
      setPremium(true);
    } else {
      write(premiumVoiceKey, "0");
      setPremium(false);
    }
    preview.play(choice);
  };

  const bars = 40;
  const levels = focus.kind === "premium" ? focus.voice.levels : [];
  const duration = preview.clock.duration || levels.length / 40 || 1;
  const played = focusPlaying ? preview.clock.time / duration : 0;

  const focusName = focus.kind === "premium" ? focus.voice.name : t("Computer voice");
  const focusKind =
    focus.kind === "premium"
      ? t(focus.voice.kind)
      : t(
          focus.language === "pt"
            ? "Free · Portuguese voice of this computer"
            : "Free · English voice of this computer",
        );

  return (
    <SettingsPage
      title={t("Voice & mascot")}
      subtitle={t("How your tutor sounds and looks. Try each one first.")}
      data-wide="true"
    >
      <section className="tutor-section" aria-labelledby="tutor-voice-title">
        <div className="tutor-section-head">
          <h2 id="tutor-voice-title">{t("Voice")}</h2>
          <SettingsToggle
            label={t("Read explanations aloud")}
            checked={voiceOn}
            onChange={(on) => {
              write(preferences.voice, on ? "1" : "0");
              setVoiceOn(on);
              if (!on) preview.stop();
            }}
          />
        </div>
        <p className="tutor-section-lead">
          {voiceOn
            ? t("Click a voice to hear it. The one you click is the one your tutor uses.")
            : t("Explanations are shown without being read aloud.")}
        </p>

        <div className={voiceOn ? "voice-stage" : "voice-stage off"} aria-disabled={!voiceOn}>
          <div className="voice-player">
            <button
              type="button"
              className="voice-hero"
              aria-label={`${focusPlaying ? t("Pause") : t("Play")} ${focusName}`}
              style={
                { "--energy": focusPlaying ? preview.clock.energy : 0, "--glow": focusColors[1] } as React.CSSProperties
              }
              onClick={() => preview.play(focus)}
              disabled={!voiceOn}
            >
              <VoicePlanet
                colors={focusColors}
                resolution={300}
                time={focusPlaying ? preview.clock.time : 0}
                energy={focusPlaying ? preview.clock.energy : 0}
              />
              <span className="voice-hero-play" aria-hidden="true">
                <Icon symbol={focusPlaying ? "stop.fill" : "speaker.wave.2"} size={16} />
              </span>
            </button>
            <div className="voice-player-name" aria-live="polite">
              <h3>
                {focusName}
                {focus.kind === "premium" ? <img src={focus.voice.flag} alt="" /> : null}
              </h3>
              <p>{focusKind}</p>
            </div>
            <div className="voice-transport">
              <button
                type="button"
                className="voice-speed"
                aria-label={`${t("Playback speed")} · ${preview.rate.toLocaleString(language || undefined)}×`}
                onClick={preview.cycleRate}
                disabled={!voiceOn || focus.kind !== "premium"}
              >
                {preview.rate.toLocaleString(language || undefined)}×
              </button>
              <span className="voice-time">{formatTime(focusPlaying ? preview.clock.time : 0)}</span>
              <div className="voice-wave">
                {Array.from({ length: bars }, (_, index) => {
                  const width = Math.max(1, Math.floor(levels.length / bars));
                  const slice = levels.slice(index * width, (index + 1) * width);
                  const peak = slice.length ? Math.max(...slice) : 0.25 + 0.2 * Math.sin(index * 1.7) ** 2;
                  return (
                    <i
                      key={index}
                      aria-hidden="true"
                      className={index / bars < played ? "past" : undefined}
                      style={{ height: 4 + 22 * peak }}
                    />
                  );
                })}
                <input
                  type="range"
                  min={0}
                  max={duration}
                  step={0.1}
                  value={focusPlaying ? preview.clock.time : 0}
                  aria-label={t("Playback position")}
                  aria-valuetext={formatTime(focusPlaying ? preview.clock.time : 0)}
                  disabled={!focusPlaying || focus.kind !== "premium"}
                  onChange={(event) => preview.seek(event.target.valueAsNumber)}
                />
              </div>
              <span className="voice-time">{focus.kind === "premium" ? formatTime(duration) : "–:––"}</span>
            </div>
            {preview.failed === focusId ? (
              <p className="voice-error" role="alert">
                {focus.kind === "free" && focus.language === "pt"
                  ? t("This computer has no Portuguese (Portugal) voice installed.")
                  : t("Could not play this voice.")}
              </p>
            ) : null}
          </div>

          <div className="voice-grid">
            {languages.map((voiceLanguage) => (
              <div key={voiceLanguage} className="voice-language">
                {languages.length > 1 ? (
                  <h4>{t(voiceLanguage === "pt" ? "Portuguese voices" : "English voices")}</h4>
                ) : null}
                <div className="voice-cards">
                  {voicesFor([voiceLanguage]).map((voice) => {
                    const choice: Choice = { kind: "premium", voice };
                    const id = choiceId(choice);
                    const active = preview.playing === id;
                    return (
                      <VoiceCard
                        key={voice.id}
                        name={voice.name}
                        flag={voice.flag}
                        kind={t(voice.kind)}
                        colors={voice.colors}
                        badge={voice.id === "kokoro-us" ? t("Most economical") : null}
                        chosen={isChosen(choice)}
                        playing={active}
                        time={active ? preview.clock.time : 0}
                        energy={active ? preview.clock.energy : 0}
                        disabled={!voiceOn}
                        onClick={() => choose(choice)}
                        playLabel={active ? t("Pause") : t("Play")}
                      />
                    );
                  })}
                </div>
              </div>
            ))}
            <div className="voice-language">
              <h4>{t("Free")}</h4>
              <div className="voice-cards">
                {(() => {
                  const choice: Choice = { kind: "free", language: ownLanguage };
                  const id = choiceId(choice);
                  const active = preview.playing === id;
                  return (
                    <VoiceCard
                      name={t("Computer voice")}
                      flag={null}
                      kind={t("Read by this computer, never counted.")}
                      colors={freeColors}
                      badge={t("Free")}
                      chosen={isChosen(choice)}
                      playing={active}
                      time={active ? preview.clock.time : 0}
                      energy={active ? preview.clock.energy : 0}
                      disabled={!voiceOn}
                      onClick={() => choose(choice)}
                      playLabel={active ? t("Pause") : t("Play")}
                    />
                  );
                })()}
              </div>
            </div>
          </div>
        </div>
        <p className="tutor-note">
          {t("The natural voices are counted apart from explanations. Samples here are free.")}
        </p>
      </section>

      <section className="tutor-section" aria-labelledby="tutor-mascot-title">
        <div className="tutor-section-head">
          <h2 id="tutor-mascot-title">{t("Mascot")}</h2>
          <SettingsToggle
            label={t("Mascot")}
            checked={mascotOn}
            onChange={(on) => {
              write(preferences.mascot, on ? "1" : "0");
              setMascotOn(on);
            }}
          />
        </div>
        <p className="tutor-section-lead">
          {mascotOn
            ? t("It explains next to the exercise, pointing at what it says.")
            : t("Explanations open without the mascot.")}
        </p>
        <div className={mascotOn ? "mascot-stage" : "mascot-stage off"}>
          <div className="mascot-scene" aria-hidden="true">
            <div className="mascot-scene-paper">
              <span className="mascot-scene-label">2.1.</span>
              <span className="mascot-scene-line" />
              <span className="mascot-scene-line short" />
              <span className="mascot-scene-math">
                f(x) = x<sup>2</sup> − 4x + 3
              </span>
              <span className="mascot-scene-line" />
            </div>
            <div className="mascot-scene-tutor">
              <AnimatedMascot
                size={128}
                color={colour}
                level={preview.playing ? preview.clock.energy : 0}
                speaking={Boolean(preview.playing)}
              />
              <span className="mascot-scene-bubble">
                {preview.playing ? t("Let's look at step 2 together.") : t("Hi! Click a voice and I'll say it.")}
              </span>
            </div>
          </div>
          <div className="mascot-colours" role="radiogroup" aria-label={t("Mascot colour")}>
            {(Object.keys(mascotColors) as MascotColor[]).map((name) => (
              <button
                key={name}
                type="button"
                role="radio"
                aria-checked={colour === name}
                className="mascot-colour"
                disabled={!mascotOn}
                onClick={() => {
                  write(mascotColorKey, name);
                  setColour(name);
                }}
              >
                <AnimatedMascot size={64} color={name} level={0} speaking={false} />
                <span>{t(name)}</span>
                <svg className="tutor-check" viewBox="0 0 20 20" aria-hidden="true">
                  <path d="m5 10 3 3 7-7" fill="none" stroke="currentColor" strokeWidth="2" />
                </svg>
              </button>
            ))}
          </div>
        </div>
      </section>

      <SettingsGroup
        header={t("Talk to the tutor")}
        footer={t("Hold the key to talk, then release to send. The microphone button does the same.")}
      >
        <div className="talk-keys" role="radiogroup" aria-label={t("Talk key")}>
          {(
            [
              { value: "controlWindows", keys: mac ? ["⌃", "⌥"] : ["Ctrl", "Win"], title: t("Ctrl + Win") },
              ...(mac
                ? []
                : [
                    { value: "copilot" as const, keys: ["Copilot"], title: t("Copilot key") },
                    { value: "rightControl" as const, keys: [t("Right Ctrl")], title: t("Right Ctrl") },
                  ]),
              { value: "none" as const, keys: [], title: t("Microphone button only") },
            ] as { value: TalkKeyChoice; keys: string[]; title: string }[]
          ).map((option) => (
            <button
              key={option.value}
              type="button"
              role="radio"
              aria-checked={talk === option.value}
              className="talk-key"
              onClick={() => {
                setTalk(option.value);
                void setTalkKey(option.value);
              }}
            >
              <span className="talk-key-caps" aria-hidden="true">
                {option.keys.length === 0 ? (
                  <Icon symbol="mic.fill" size={16} />
                ) : (
                  option.keys.map((key, index) => (
                    <span key={key}>
                      {index > 0 ? <span className="talk-key-plus">+</span> : null}
                      <kbd>{key}</kbd>
                    </span>
                  ))
                )}
              </span>
              <span className="talk-key-title">{option.title}</span>
            </button>
          ))}
        </div>
      </SettingsGroup>
    </SettingsPage>
  );
}

function VoiceCard({
  name,
  flag,
  kind,
  colors,
  badge,
  chosen,
  playing,
  time,
  energy,
  disabled,
  onClick,
  playLabel,
}: {
  name: string;
  flag: string | null;
  kind: string;
  colors: string[];
  badge: string | null;
  chosen: boolean;
  playing: boolean;
  time: number;
  energy: number;
  disabled: boolean;
  onClick: () => void;
  playLabel: string;
}) {
  return (
    <button
      type="button"
      className={playing ? "voice-card playing" : "voice-card"}
      aria-pressed={chosen}
      aria-label={`${playLabel} ${name}, ${kind}`}
      disabled={disabled}
      onClick={onClick}
      style={{ "--energy": energy, "--glow": colors[1] } as React.CSSProperties}
    >
      <span className="voice-card-planet">
        <VoicePlanet colors={colors} resolution={112} time={time} energy={energy} />
      </span>
      <span className="voice-card-text">
        <strong>
          {name}
          {flag ? <img src={flag} alt="" /> : null}
        </strong>
        <span className="voice-card-kind">{kind}</span>
        {badge ? <span className="voice-card-badge">{badge}</span> : null}
      </span>
      <svg className="tutor-check" viewBox="0 0 20 20" aria-hidden="true">
        <path d="m5 10 3 3 7-7" fill="none" stroke="currentColor" strokeWidth="2" />
      </svg>
    </button>
  );
}
