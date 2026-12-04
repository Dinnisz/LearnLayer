/** Local progress only. A level is ten distinct correct exercises; dates use the student's local calendar. */
export interface StudyProgress {
  correct: number;
  streak: number;
  day: number | null;
  seen: string[];
}
export type StudyReward = "correct" | "streak" | "levelUp";
export const emptyProgress = (): StudyProgress => ({ correct: 0, streak: 0, day: null, seen: [] });
export const localDay = (date: Date) =>
  Math.floor(Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()) / 86400000);
export function rewardKey(text: string): string {
  let h = 2166136261;
  for (const c of text.normalize("NFC")) {
    h ^= c.charCodeAt(0);
    h = Math.imul(h, 16777619);
  }
  return (h >>> 0).toString(36);
}
export function decodeProgress(raw: string | null): StudyProgress {
  try {
    const p = JSON.parse(raw ?? "null") as StudyProgress | null;
    if (
      p &&
      Number.isSafeInteger(p.correct) &&
      p.correct >= 0 &&
      Number.isSafeInteger(p.streak) &&
      p.streak >= 0 &&
      (p.day === null || Number.isSafeInteger(p.day)) &&
      Array.isArray(p.seen) &&
      p.seen.length <= 500 &&
      p.seen.every((s) => typeof s === "string" && s.length <= 32)
    )
      return p;
  } catch {
    /* Corrupt/old local state starts afresh. */
  }
  return emptyProgress();
}
export function awardCorrect(
  progress: StudyProgress,
  key: string,
  date: Date,
  reading: boolean,
): { progress: StudyProgress; reward: StudyReward | null } {
  const day = localDay(date);
  if (reading || !key || progress.seen.includes(key) || !Number.isFinite(day)) return { progress, reward: null };
  const newDay = progress.day === null || day > progress.day;
  const streak = newDay ? (progress.day === day - 1 ? progress.streak + 1 : 1) : progress.streak;
  const next = {
    correct: progress.correct + 1,
    streak,
    day: newDay ? day : progress.day,
    seen: [...progress.seen, key].slice(-500),
  };
  const level = Math.floor(next.correct / 10) > Math.floor(progress.correct / 10);
  return { progress: next, reward: level ? "levelUp" : newDay && streak > 1 ? "streak" : "correct" };
}
export function allowReward(reading: boolean, narrating: boolean, reduceMotion: boolean): boolean {
  return !reading && !narrating && !reduceMotion;
}
