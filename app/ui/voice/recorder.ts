// The microphone while the talk key is held (the Mac's OnDeviceListener records the same way before it transcribes):
// mono samples, a level for the waveform, and a 16 kHz WAV when the key is let go.

import { encodeWAV, resample, SpeechToText } from "@core/voice/speechToText";
import { borrowAudio, returnAudio } from "./speaker";

/**
 * Why `start` gave false: refused (or no microphone), the system never answered within the time given, or the page's
 * audio would not wake without a click on it (`asleep`).
 */
export type RecorderFailure = "unavailable" | "timeout" | "asleep";

export class Recorder {
  /** Set when `start` gives false. */
  failure: RecorderFailure | null = null;
  /** Set by `stop`: a request still pending when it was called lets go of the microphone as soon as it arrives. */
  private stopped = false;
  private stream: MediaStream | null = null;
  private context: AudioContext | null = null;
  private source: MediaStreamAudioSourceNode | null = null;
  private processor: ScriptProcessorNode | null = null;
  private chunks: Float32Array[] = [];
  private startedAt = 0;
  /** When the key went down (`start` was called), on `performance.now()`'s clock. */
  startedAtMs = 0;

  /**
   * Starts listening; false when there is no microphone, it is not allowed, or (with `timeoutMs`) the system's
   * answer did not come in time. A Windows VM was seen leaving the request pending with no prompt on screen (launch
   * report I1), so the introduction gives up waiting and offers a way on instead of waiting forever.
   */
  async start(
    onLevel?: (level: number, seconds: number) => void,
    options: { timeoutMs?: number; keepSamples?: boolean } = {},
  ): Promise<boolean> {
    const keep = options.keepSamples ?? true;
    this.startedAtMs = performance.now();
    this.failure = null;
    this.stopped = false;
    const request = navigator.mediaDevices?.getUserMedia
      ? navigator.mediaDevices.getUserMedia({
          audio: { channelCount: 1, echoCancellation: true, noiseSuppression: true },
        })
      : Promise.reject(new Error("no media devices"));
    let timer = 0;
    const timeout = new Promise<"timeout">((resolve) => {
      if (options.timeoutMs !== undefined) timer = window.setTimeout(() => resolve("timeout"), options.timeoutMs);
    });
    let stream: MediaStream;
    try {
      const answer = await Promise.race([request, timeout]);
      if (answer === "timeout") {
        // The answer may still come: let go of the microphone then.
        request.then(release, () => {});
        this.failure = "timeout";
        return false;
      }
      stream = answer;
    } catch {
      this.failure = "unavailable";
      return false;
    } finally {
      window.clearTimeout(timer);
    }
    // Stopped while the request was pending (the screen went away): the microphone is not kept on.
    if (this.stopped) {
      release(stream);
      this.failure = "unavailable";
      return false;
    }
    // The page's own context, awake: one made here, on a key pressed in another app, never starts on the Mac.
    const context = await borrowAudio();
    if (!context || this.stopped) {
      if (context) returnAudio(context);
      release(stream);
      this.failure = context ? "unavailable" : "asleep";
      return false;
    }
    try {
      this.stream = stream;
      this.context = context;
      this.source = context.createMediaStreamSource(stream);
      this.processor = context.createScriptProcessor(4096, 1, 1);
      this.chunks = [];
      this.startedAt = performance.now();
      this.processor.onaudioprocess = (event) => {
        const samples = new Float32Array(event.inputBuffer.getChannelData(0));
        // Only the level is wanted while the introduction listens for a «hi»: nothing piles up in memory then.
        if (keep) this.chunks.push(samples);
        let sum = 0;
        for (const sample of samples) sum += sample * sample;
        onLevel?.(Math.min(1, Math.sqrt(sum / samples.length) * 6), samples.length / event.inputBuffer.sampleRate);
      };
      this.source.connect(this.processor);
      this.processor.connect(context.destination);
    } catch {
      release(stream);
      this.letGo();
      this.failure = "unavailable";
      return false;
    }
    return true;
  }

  /** The nodes taken off the page's context, and the context given back (it stays open for the voice). */
  private letGo() {
    this.processor?.disconnect();
    this.source?.disconnect();
    if (this.processor) this.processor.onaudioprocess = null;
    if (this.context) returnAudio(this.context);
    this.processor = null;
    this.source = null;
    this.context = null;
  }

  /** Stops and returns what was said as WAV, or null when the key was only tapped. */
  async stop(): Promise<Uint8Array | null> {
    this.stopped = true;
    const seconds = (performance.now() - this.startedAt) / 1000;
    const rate = this.context?.sampleRate ?? SpeechToText.sampleRate;
    this.stream?.getTracks().forEach((track) => track.stop());
    this.stream = null;
    this.letGo();
    if (seconds < SpeechToText.shortestSeconds || this.chunks.length === 0) return null;
    const total = this.chunks.reduce((sum, chunk) => sum + chunk.length, 0);
    const samples = new Float32Array(total);
    let at = 0;
    for (const chunk of this.chunks) {
      samples.set(chunk, at);
      at += chunk.length;
    }
    this.chunks = [];
    return encodeWAV(resample(samples, rate, SpeechToText.sampleRate), SpeechToText.sampleRate);
  }
}

function release(stream: MediaStream) {
  stream.getTracks().forEach((track) => track.stop());
}
