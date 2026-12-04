import { useEffect, useState, useSyncExternalStore } from "react";
import { allowReward, awardCorrect, decodeProgress, rewardKey } from "@core/voice/studyRewards";
import type { MascotTransient } from "@core/voice/mascotMotion";
import { useT } from "../i18n";
const storageKey = "learnlayer.study-progress.v1";
/** `label` is a key of the String Catalog, `count` its number (CLAUDE.md, rule 10): translated where it is shown. */
type Cue = { cue: MascotTransient; label: string; count?: number };
class Feedback {
  value: Cue | null = null;
  private listeners = new Set<() => void>();
  private timer: ReturnType<typeof setTimeout> | null = null;
  private last = "";
  accept(event: string, suppressed: boolean) {
    if (suppressed) {
      this.last = event;
      this.clear();
      return false;
    }
    if (event === this.last) return false;
    this.last = event;
    return true;
  }
  private memory = decodeProgress(null);
  subscribe = (listener: () => void) => {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  };
  snapshot = () => this.value;
  clear = () => {
    if (this.timer !== null) clearTimeout(this.timer);
    this.timer = null;
    this.value = null;
    for (const f of this.listeners) f();
  };
  show(cue: Cue) {
    this.clear();
    this.value = cue;
    for (const f of this.listeners) f();
    this.timer = setTimeout(this.clear, 1350);
  }
  correct(identity: string) {
    let progress = this.memory;
    try {
      progress = decodeProgress(localStorage.getItem(storageKey));
    } catch {
      /* Memory fallback. */
    }
    const awarded = awardCorrect(progress, rewardKey(identity), new Date(), false);
    this.memory = awarded.progress;
    if (!awarded.reward) return;
    try {
      localStorage.setItem(storageKey, JSON.stringify(awarded.progress));
    } catch {
      /* Memory fallback. */
    }
    this.show(
      awarded.reward === "levelUp"
        ? { cue: awarded.reward, label: "Level %lld!", count: 1 + Math.floor(awarded.progress.correct / 10) }
        : awarded.reward === "streak"
          ? { cue: awarded.reward, label: "%lld days in a row!", count: awarded.progress.streak }
          : { cue: awarded.reward, label: "That’s right." },
    );
  }
}
export function useStudyReward(input: {
  identity: string;
  result: string | null;
  hint: boolean;
  reading: boolean;
  narrating: boolean;
}) {
  const { identity, result, hint, reading, narrating } = input;
  const t = useT();
  const [feedback] = useState(() => new Feedback());
  const cue = useSyncExternalStore(feedback.subscribe, feedback.snapshot);
  useEffect(() => {
    const event = `${identity}:${result}:${hint}`;
    if (!feedback.accept(event, !allowReward(reading, narrating, false))) return;
    if (result === "matches") feedback.correct(identity);
    else if (result === "differs") feedback.show({ cue: "wrong", label: "Let’s try again." });
    else if (hint) feedback.show({ cue: "hint", label: "Here’s a hint." });
  }, [feedback, identity, result, hint, reading, narrating]);
  useEffect(() => () => feedback.clear(), [feedback]);
  if (reading || narrating || !cue) return null;
  return { cue: cue.cue, label: cue.count === undefined ? t(cue.label) : t(cue.label, cue.count) };
}
