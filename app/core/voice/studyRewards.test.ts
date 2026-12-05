import { expect, it } from "vitest";
import { allowReward, awardCorrect, decodeProgress, emptyProgress, localDay } from "./studyRewards";
import { VoiceMascot, MascotConfetti } from "./mascotMotion";
it("rewards correct answers once, consecutive days and new levels", () => {
  const today = new Date(2026, 10, 25, 23, 59),
    tomorrow = new Date(2026, 10, 26, 0, 1);
  const first = awardCorrect(emptyProgress(), "one", today, false);
  expect(first.reward).toBe("correct");
  expect(awardCorrect(first.progress, "one", today, false).reward).toBeNull();
  const next = awardCorrect(first.progress, "two", tomorrow, false);
  expect(next.reward).toBe("streak");
  expect(next.progress.streak).toBe(2);
  expect(awardCorrect({ ...next.progress, correct: 9 }, "three", tomorrow, false).reward).toBe("levelUp");
  expect(awardCorrect(next.progress, "four", new Date(2026, 10, 28), false).progress.streak).toBe(1);
  expect(localDay(tomorrow) - localDay(today)).toBe(1);
});
it("never rewards reading or animates with reduced motion", () => {
  expect(awardCorrect(emptyProgress(), "one", new Date(), true).reward).toBeNull();
  for (const flags of [
    [true, false, false],
    [false, true, false],
    [false, false, true],
  ])
    expect(allowReward(...(flags as [boolean, boolean, boolean]))).toBe(false);
  expect(MascotConfetti.particles(1.3)).toHaveLength(0);
  expect(VoiceMascot.frame({ presence: "idle", transient: "levelUp", level: 0, reduceMotion: true }).animates).toBe(
    false,
  );
  expect(decodeProgress('{"correct":-2}')).toEqual(emptyProgress());
});
it("exposes distinct thinking, explaining, celebrating and worried expressions", () => {
  expect(VoiceMascot.expression("thinking", false, null)).toBe("thinking");
  expect(VoiceMascot.expression("speaking", false, null)).toBe("explaining");
  expect(VoiceMascot.expression("idle", false, "streak")).toBe("celebrating");
  expect(VoiceMascot.expression("idle", false, "wrong")).toBe("worried");
});
