// Port of LearnLayer/Settings/GeneralSettingsTab.swift @ ref 2026-11-04: subject and exam, the language, the
// introduction, and how to use the app. On Windows also Alt-click (CLAUDE.md 3.1), which the Mac keeps in Permissions.
// Since 2026-12-12 the window's look comes first, and the voice, the mascot and the talk key have their own page
// (Voice & mascot, TutorPane.tsx), each tried before it is chosen.

import { useEffect, useState } from "react";
import { Mascot, storedMascotColor } from "../../../components/Mascot";
import { Icon } from "../../../components/Icon";
import {
  SettingsButton,
  SettingsGroup,
  SettingsPage,
  SettingsRow,
  SettingsSelect,
  SettingsToggle,
} from "../../../components/settings/SettingsKit";
import { usePlatformName, useT } from "../../../i18n";
import { anywhereEnabled, isTauri, setAnywhereEnabled, setStartsWithSystem, startsWithSystem } from "../../../native";
import type { HomeRoute } from "@core/account/homeRoute";
import { appThemeDetail, appThemes, appThemeTitle, setAppTheme, useAppTheme } from "../../../styles/themes";
import { premiumVoiceEnabled, tutorVoice, tutorLanguage, voiceEnabled } from "../../../voice/speaker";
import { galleryVoice } from "../../../voice/voiceGallery";
import { VoicePlanet } from "../../../voice/VoicePlanet";

export const examSubjects = [
  "Mathematics A",
  "Mathematics B",
  "MACS",
  "Physics and Chemistry A",
  "Biology and Geology",
  "Portuguese",
  "Philosophy",
  "History A",
  "Geography A",
  "English",
  "French",
  "Descriptive Geometry A",
  "Economics A",
] as const;

export const preferences = {
  subject: "preferredSubject",
  examDate: "examDate",
  voice: "voiceEnabled",
  mascot: "mascotEnabled",
  language: "appLanguage",
  onboarding: "onboardingRestart",
};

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

export function GeneralPane({
  onRestartIntroduction,
  onNavigate,
}: {
  onRestartIntroduction?: () => void;
  onNavigate?: (route: HomeRoute) => void;
}) {
  const t = useT();
  // A Mac has no keyboard alternative to ⌥-click (Mac report M4).
  const mac = usePlatformName() === "macos";
  const stored = read(preferences.subject) ?? "";
  const isListed = (examSubjects as readonly string[]).includes(stored);
  const [subject, setSubject] = useState(stored === "" ? "" : isListed ? stored : "other");
  const [custom, setCustom] = useState(isListed ? "" : stored);
  const [examDate, setExamDate] = useState(read(preferences.examDate) ?? "");
  const [hasExam, setHasExam] = useState(examDate !== "");
  const shownLanguage = useState(() => read(preferences.language) ?? "")[0];
  const [language, setLanguage] = useState(shownLanguage);
  const [anywhere, setAnywhere] = useState(anywhereEnabled());
  const [startsWithWindows, setStartsWithWindows] = useState(false);
  const theme = useAppTheme();
  useEffect(() => {
    void startsWithSystem().then(setStartsWithWindows);
  }, []);

  const applySubject = (choice: string, text: string) => {
    write(preferences.subject, choice === "" ? null : choice === "other" ? text.trim() || null : choice);
  };

  // The tutor as it is set now, for the card that opens Voice & mascot.
  const premium = premiumVoiceEnabled();
  const voice = premium ? galleryVoice(tutorVoice(tutorLanguage()).id) : null;

  return (
    <SettingsPage title={t("General")} subtitle={t("The look of LearnLayer, your subject and your language.")}>
      <section className="settings-group">
        <h2>{t("Appearance")}</h2>
        <div className="theme-picker" role="radiogroup" aria-label={t("Appearance")}>
          {appThemes.map((name) => (
            <button
              key={name}
              type="button"
              role="radio"
              aria-checked={theme === name}
              className="theme-tile"
              onClick={() => setAppTheme(name)}
            >
              <span className={`theme-preview theme-preview-${name}`} aria-hidden="true">
                <span className="tp-side">
                  <i />
                  <i />
                  <i />
                </span>
                <span className="tp-main">
                  <b />
                  <span className="tp-card">
                    <i />
                    <em />
                  </span>
                  <span className="tp-card">
                    <i />
                    <em />
                  </span>
                </span>
              </span>
              <span className="theme-tile-name">{t(appThemeTitle[name])}</span>
              <span className="theme-tile-detail">{t(appThemeDetail[name])}</span>
            </button>
          ))}
        </div>
      </section>

      <button type="button" className="tutor-teaser" onClick={() => onNavigate?.("tutor")}>
        <span className="tutor-teaser-art" aria-hidden="true">
          {voice ? <VoicePlanet colors={voice.colors} resolution={96} /> : null}
          <Mascot size={56} color={storedMascotColor()} />
        </span>
        <span className="tutor-teaser-text">
          <strong>{t("Voice & mascot")}</strong>
          <span>
            {voiceEnabled()
              ? voice
                ? `${voice.name} · ${t(voice.kind)}`
                : t("Computer voice")
              : t("Explanations are shown without being read aloud.")}
          </span>
        </span>
        <span className="tutor-teaser-go">
          {t("Choose")}
          <Icon symbol="arrow.turn.down.right" size={12} />
        </span>
      </button>

      <SettingsGroup header={t("Study")}>
        <SettingsRow title={t("Default subject")} symbol="pencil.and.scribble">
          <SettingsSelect
            label={t("Default subject")}
            value={subject}
            options={[
              { value: "", title: t("Not set") },
              ...examSubjects.map((name) => ({ value: name, title: t(name) })),
              { value: "other", title: t("Other") },
            ]}
            onChange={(value) => {
              setSubject(value);
              applySubject(value, custom);
            }}
          />
        </SettingsRow>
        {subject === "other" && (
          <SettingsRow title={t("Add a subject")}>
            <input
              className="settings-field"
              value={custom}
              aria-label={t("Add a subject")}
              onChange={(event) => {
                setCustom(event.target.value);
                applySubject("other", event.target.value);
              }}
            />
          </SettingsRow>
        )}
        <SettingsRow
          title={t("I have an exam")}
          detail={t("Explanations stay shorter the day before.")}
          symbol="checkmark.circle.fill"
        >
          <SettingsToggle
            label={t("I have an exam")}
            checked={hasExam}
            onChange={(on) => {
              setHasExam(on);
              const date = on ? examDate || new Date().toISOString().slice(0, 10) : "";
              setExamDate(date);
              write(preferences.examDate, on ? date : null);
            }}
          />
        </SettingsRow>
        {hasExam && (
          <SettingsRow title={t("Exam date")}>
            <input
              type="date"
              className="settings-field"
              value={examDate}
              aria-label={t("Exam date")}
              onChange={(event) => {
                setExamDate(event.target.value);
                write(preferences.examDate, event.target.value || null);
              }}
            />
          </SettingsRow>
        )}
      </SettingsGroup>

      <SettingsGroup header={t("Language")}>
        <SettingsRow
          title={t("Language")}
          detail={t("The app, the explanations and the tutor's voice.")}
          symbol="text.cursor"
        >
          <SettingsSelect
            label={t("Language")}
            value={language}
            options={[
              { value: "", title: t("Same as the Mac") },
              { value: "en", title: "English" },
              { value: "pt-PT", title: "Português (Portugal)" },
            ]}
            onChange={(value) => {
              setLanguage(value);
              write(preferences.language, value === "" ? null : value);
            }}
          />
        </SettingsRow>
        {language !== shownLanguage && (
          <SettingsRow title={t("The new language shows after LearnLayer restarts.")}>
            <SettingsButton kind="prominent" onClick={() => window.location.reload()}>
              {t("Restart")}
            </SettingsButton>
          </SettingsRow>
        )}
      </SettingsGroup>

      <SettingsGroup header={t("Asking for help")}>
        <SettingsRow
          title={t("⌥-click in any app")}
          symbol="cursorarrow.click.2"
          detail={
            mac
              ? t("Lets Alt-click read the question under the pointer in other apps.")
              : `${t("Lets Alt-click read the question under the pointer in other apps.")} ${t("Ctrl + Shift + Space reads the question under the pointer, too.")}`
          }
        >
          <SettingsToggle
            label={t("⌥-click in any app")}
            checked={anywhere}
            onChange={(on) => {
              setAnywhere(on);
              void setAnywhereEnabled(on);
            }}
          />
        </SettingsRow>
        {isTauri && (
          <SettingsRow
            title={t("Start with Windows")}
            detail={t("Opens LearnLayer in the background when you sign in to Windows.")}
            symbol="arrow.triangle.2.circlepath"
          >
            <SettingsToggle
              label={t("Start with Windows")}
              checked={startsWithWindows}
              onChange={(on) => {
                setStartsWithWindows(on);
                void setStartsWithSystem(on).catch(() => setStartsWithWindows(!on));
              }}
            />
          </SettingsRow>
        )}
      </SettingsGroup>

      <section className="settings-group">
        <h2>{t("How to use")}</h2>
        <div className="howto">
          <div className="howto-card">
            <span className="howto-keys">
              <kbd>{t("Click")}</kbd>
            </span>
            <span>{t("Open a PDF and click an equation or an exercise.")}</span>
          </div>
          <div className="howto-card">
            <span className="howto-keys">
              {/* The same key the card names: ⌥ on a Mac, Alt on Windows (launch report, small fixes). */}
              <kbd>{mac ? "⌥" : "Alt"}</kbd>+<kbd>{t("Click")}</kbd>
            </span>
            <span>{t("Hold ⌥ and click in any other app to explain what is under the pointer.")}</span>
          </div>
          <div className="howto-card">
            <span className="howto-keys">
              <kbd>Esc</kbd>
            </span>
            <span>{t("Press Esc to close everything.")}</span>
          </div>
        </div>
        <div className="howto-again">
          <span>{t("Show the introduction again")}</span>
          <SettingsButton onClick={() => onRestartIntroduction?.()}>{t("Show")}</SettingsButton>
        </div>
      </section>
    </SettingsPage>
  );
}
