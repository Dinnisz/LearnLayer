// When each quote of a text answer is marked, as LearnLayer/Problems/EvidenceAnswerView.swift (lines 79–107) sweeps
// them: 0.4 s, then for each quote a run at reading pace (0.018 s a character, from 0.6 to 1.6 s), a 0.25 s pause and
// the 0.55 s its key point takes to fly to the list.

export interface MarkerTiming {
  /** Seconds from the solution showing to the marker starting on the quote. */
  start: number;
  /** Seconds the marker takes to run over the whole quote. */
  duration: number;
}

export const MarkerSweep = {
  firstDelay: 0.4,
  pause: 0.25,
  flight: 0.55,

  /** How long the marker runs over a quote `length` characters long. */
  duration(length: number): number {
    return Math.min(1.6, Math.max(0.6, length * 0.018));
  },

  /** The start and run of each quote, in the order they are read. */
  timings(lengths: readonly number[]): MarkerTiming[] {
    let start = MarkerSweep.firstDelay;
    return lengths.map((length) => {
      const duration = MarkerSweep.duration(length);
      const timing = { start, duration };
      start += duration + MarkerSweep.pause + MarkerSweep.flight;
      return timing;
    });
  },

  /**
   * The part of a quote's run that falls on one of its pieces (a quote broken over lines is marked line after line):
   * the piece `from` characters into the quote and `length` long.
   */
  piece(timing: MarkerTiming, total: number, from: number, length: number): MarkerTiming {
    const share = total > 0 ? timing.duration / total : 0;
    return { start: timing.start + from * share, duration: Math.max(0.05, length * share) };
  },
};
