import { useEffect, useState, useSyncExternalStore } from "react";
import { allowReward, awardCorrect, decodeProgress, rewardKey } from "@core/voice/studyRewards";
import type { MascotTransient } from "@core/voice/mascotMotion";
const storageKey = "learnlayer.study-progress.v1";
type Cue = { cue: MascotTransient; label: string };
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
    const label =
      awarded.reward === "levelUp"
        ? `Nível ${1 + Math.floor(awarded.progress.correct / 10)}!`
        : awarded.reward === "streak"
          ? `${awarded.progress.streak} dias seguidos!`
          : "Resposta certa!";
    this.show({ cue: awarded.reward, label });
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
  const [feedback] = useState(() => new Feedback());
  const cue = useSyncExternalStore(feedback.subscribe, feedback.snapshot);
  useEffect(() => {
    const event = `${identity}:${result}:${hint}`;
    if (!feedback.accept(event, !allowReward(reading, narrating, false))) return;
    if (result === "matches") feedback.correct(identity);
    else if (result === "differs") feedback.show({ cue: "wrong", label: "Vamos tentar outra vez." });
    else if (hint) feedback.show({ cue: "hint", label: "Uma pista." });
  }, [feedback, identity, result, hint, reading, narrating]);
  useEffect(() => () => feedback.clear(), [feedback]);
  return reading || narrating ? null : cue;
}
