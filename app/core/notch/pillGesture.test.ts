import { describe, expect, it } from "vitest";
import { isPillDrag, PillOpener, pillGestureTiming, pillResting, pillStandsOut, type PillTimers } from "./pillGesture";

/** Timers that only run when the test moves the clock. */
function fakeTimers() {
  let time = 0;
  let next = 1;
  const pending = new Map<number, { at: number; run: () => void }>();
  const timers: PillTimers = {
    set: (run, ms) => {
      const id = next++;
      pending.set(id, { at: time + ms, run });
      return id;
    },
    clear: (id) => {
      if (id !== undefined) pending.delete(id);
    },
    now: () => time,
  };
  const advance = (ms: number) => {
    time += ms;
    for (const [id, timer] of [...pending].sort((a, b) => a[1].at - b[1].at)) {
      if (timer.at <= time) {
        pending.delete(id);
        timer.run();
      }
    }
  };
  return { timers, advance };
}

function opener() {
  const clock = fakeTimers();
  const changes: boolean[] = [];
  const pill = new PillOpener((open) => changes.push(open), clock.timers);
  return { pill, changes, advance: clock.advance };
}

describe("PillOpener", () => {
  it("opens when the mouse rests on it, not when it only passes over", () => {
    const { pill, changes, advance } = opener();
    pill.pointerEnter("mouse");
    advance(pillGestureTiming.dwellMs - 100);
    pill.pointerLeave("mouse");
    advance(1000);
    expect(changes).toEqual([]);

    pill.pointerEnter("mouse");
    advance(pillGestureTiming.dwellMs);
    expect(changes).toEqual([true]);
  });

  it("closes a moment after the mouse leaves, unless it comes back", () => {
    const { pill, changes, advance } = opener();
    pill.tap();
    pill.pointerLeave("mouse");
    advance(pillGestureTiming.collapseMs - 50);
    pill.pointerEnter("mouse");
    advance(1000);
    expect(pill.isOpen).toBe(true);
    pill.pointerLeave("mouse");
    advance(pillGestureTiming.collapseMs);
    expect(changes).toEqual([true, false]);
  });

  it("a click or a tap opens and closes it", () => {
    const { pill, changes, advance } = opener();
    pill.tap();
    advance(1000);
    pill.tap();
    expect(changes).toEqual([true, false]);
  });

  it("touch has no hover: the leave that follows a tap doesn't close it", () => {
    const { pill, advance } = opener();
    pill.pointerEnter("touch");
    pill.tap();
    pill.pointerLeave("touch");
    advance(5000);
    expect(pill.isOpen).toBe(true);
  });

  it("a click right after the rest opened it keeps it open", () => {
    const { pill, changes, advance } = opener();
    pill.pointerEnter("mouse");
    advance(pillGestureTiming.dwellMs);
    advance(100);
    pill.tap();
    expect(changes).toEqual([true]);
    advance(pillGestureTiming.tapGraceMs);
    pill.tap();
    expect(changes).toEqual([true, false]);
  });

  it("close() cancels a rest that was about to open it", () => {
    const { pill, changes, advance } = opener();
    pill.pointerEnter("pen");
    pill.close();
    advance(5000);
    expect(changes).toEqual([]);
  });
});

describe("pill gestures", () => {
  it("a press that moves a few pixels is a drag", () => {
    expect(isPillDrag(2, 2)).toBe(false);
    expect(isPillDrag(pillGestureTiming.dragThreshold, 0)).toBe(true);
    expect(isPillDrag(-4, -5)).toBe(true);
  });

  it("stands out only with something to show", () => {
    expect(pillStandsOut("idle", false)).toBe(false);
    expect(pillStandsOut("idle", true)).toBe(true);
    expect(pillStandsOut("exercise", false)).toBe(true);
    expect(pillStandsOut("speaking", false)).toBe(true);
    expect(pillStandsOut("listening", false)).toBe(true);
  });
});

describe("pillResting", () => {
  it("rests with nothing going on, or with only an exercise open", () => {
    expect(pillResting("idle", false)).toBe(true);
    expect(pillResting("exercise", false)).toBe(true);
  });

  it("wakes when open or when the tutor speaks or listens", () => {
    expect(pillResting("idle", true)).toBe(false);
    expect(pillResting("hover", true)).toBe(false);
    expect(pillResting("speaking", false)).toBe(false);
    expect(pillResting("listening", false)).toBe(false);
  });
});
