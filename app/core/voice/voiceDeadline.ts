// How long each part of a spoken turn may take before the turn gives up and says so. The mascot was seen stuck on its
// «listening» and «thinking» screens with nothing coming (Dinis, 2026-12-14): a transcription, an answer, a recorded
// opener or a voice that never settled kept the turn waiting forever. Each part now has a limit; past it the part is
// stopped and the turn ends with a notice the student can see.

/** A part of the turn ran past its limit. */
export class VoiceTimeout extends Error {
  constructor(readonly part: string) {
    super(`voice ${part} took too long`);
    this.name = "VoiceTimeout";
  }
}

export const VoiceDeadlines = {
  /** The talk key held longer than this is let go for the student (a release the app never heard). */
  listeningMs: 60_000,
  /** The microphone let go: its recording must be in by then. */
  recordingMs: 2_000,
  /** What was said, as text. */
  transcriptionMs: 20_000,
  /** The tutor's answer, written. */
  replyMs: 40_000,
  /** A recorded opener («Vamos ao ponto 2»): a few seconds of audio. */
  openerMs: 10_000,

  /**
   * How long an answer of `characters` may take to be said: a slow voice says about 12 characters a second, so twice
   * that time and a margin for the first clip to arrive.
   */
  speakingMs(characters: number): number {
    return 15_000 + Math.max(0, characters) * 170;
  },
};

/**
 * Runs `work` with a signal of its own, stopped when `parent` stops or after `ms`: then `work` is aborted and the
 * promise rejects with `VoiceTimeout`. A stop by `parent` rejects with its reason, as `work` would.
 */
export function withDeadline<T>(
  part: string,
  ms: number,
  work: (signal: AbortSignal) => Promise<T>,
  parent?: AbortSignal,
): Promise<T> {
  const controller = new AbortController();
  return new Promise<T>((resolve, reject) => {
    let settled = false;
    const settle = (finish: () => void) => {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      parent?.removeEventListener("abort", onParent);
      finish();
    };
    const onParent = () =>
      settle(() => {
        controller.abort();
        reject(parent?.reason ?? new DOMException("Aborted", "AbortError"));
      });
    const timer = setTimeout(
      () =>
        settle(() => {
          controller.abort();
          reject(new VoiceTimeout(part));
        }),
      ms,
    );
    if (parent?.aborted) return onParent();
    parent?.addEventListener("abort", onParent, { once: true });
    let running: Promise<T>;
    try {
      running = work(controller.signal);
    } catch (error) {
      return settle(() => reject(error));
    }
    running.then(
      (value) => settle(() => resolve(value)),
      (error: unknown) => settle(() => reject(error)),
    );
  });
}

/** `promise`, or `fallback` once `ms` have passed without it settling (it is left to finish on its own). */
export function settledWithin<T>(promise: Promise<T>, ms: number, fallback: T): Promise<T> {
  let timer: ReturnType<typeof setTimeout> | undefined;
  return Promise.race([
    promise.catch(() => fallback),
    new Promise<T>((resolve) => (timer = setTimeout(() => resolve(fallback), ms))),
  ]).finally(() => clearTimeout(timer));
}
