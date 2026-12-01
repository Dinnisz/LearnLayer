// Whether the student really said something while holding the talk key, in the introduction's «say hi» screen.
// Pressing the keys is not enough (a tester held them in silence and was told they had been heard): the microphone's
// loudness has to rise above the room's own noise for long enough to be a word. Nothing leaves the computer: no
// transcription, only the level the waveform already uses (the recorder's RMS × 6, from 0 to 1).

/** The quietest level that can count as speech, whatever the room. */
export const speechFloor = 0.08;
/** How far above the room's noise a voice must be. */
export const speechOverNoise = 2.5;
/** Seconds of voice that make a word: a short «hi» is about a quarter of a second. */
export const speechSeconds = 0.18;

export class SpeechCheck {
  private noise: number | null = null;
  private voiced = 0;

  /**
   * One reading of the microphone, lasting `seconds`. `held` says whether the talk key is down: readings while it
   * is up only teach the room's noise, readings while it is down may count as voice.
   */
  add(level: number, seconds: number, held: boolean) {
    if (!Number.isFinite(level) || !Number.isFinite(seconds) || seconds <= 0) return;
    const value = Math.max(0, Math.min(1, level));
    if (!held) {
      // The room's noise: follows a quieter room at once, a louder one slowly (so a word said a little early does
      // not become «noise»).
      this.noise = this.noise === null ? value : value < this.noise ? value : this.noise * 0.95 + value * 0.05;
      return;
    }
    if (value >= this.threshold) this.voiced += seconds;
  }

  /** The level a reading needs, now, to count as voice. */
  get threshold(): number {
    return Math.max(speechFloor, (this.noise ?? 0) * speechOverNoise);
  }

  /** Whether enough voice was heard since the key went down. */
  get heard(): boolean {
    return this.voiced >= speechSeconds;
  }

  /** The key went down again: what counts starts from zero (the room's noise is kept). */
  reset() {
    this.voiced = 0;
  }
}
