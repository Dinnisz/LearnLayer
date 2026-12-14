// The microphone while the talk key is held (the Mac's OnDeviceListener records the same way before it transcribes):
// mono samples, a level for the waveform, and a 16 kHz WAV when the key is let go.

import { encodeWAV, resample, SpeechToText } from "@core/voice/speechToText";

/** Why `start` gave false: refused (or no microphone), or the system never answered within the time given. */
export type RecorderFailure = "unavailable" | "timeout";

export class Recorder {
  /** Set when `start` gives false. */
  failure: RecorderFailure | null = null;
  /** Set by `stop`: a request still pending when it was called lets go of the microphone as soon as it arrives. */
  private stopped = false;
  private stream: MediaStream | null = null;
  private context: AudioContext | null = null;
  private processor: ScriptProcessorNode | null = null;
  private chunks: Float32Array[] = [];
  private startedAt = 0;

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
    try {
      this.stream = stream;
      this.context = new AudioContext();
      const source = this.context.createMediaStreamSource(stream);
      this.processor = this.context.createScriptProcessor(4096, 1, 1);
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
      source.connect(this.processor);
      this.processor.connect(this.context.destination);
    } catch {
      release(stream);
      this.stream = null;
      void this.context?.close().catch(() => {});
      this.context = null;
      this.processor = null;
      this.failure = "unavailable";
      return false;
    }
    return true;
  }

  /** Stops and returns what was said as WAV, or null when the key was only tapped. */
  async stop(): Promise<Uint8Array | null> {
    this.stopped = true;
    const seconds = (performance.now() - this.startedAt) / 1000;
    const rate = this.context?.sampleRate ?? SpeechToText.sampleRate;
    this.processor?.disconnect();
    this.stream?.getTracks().forEach((track) => track.stop());
    // Closing the context may never settle (an input that went away, a virtual device): the samples are already
    // here, so the recording is not held up by it.
    const closing = this.context?.close().catch(() => {});
    if (closing) await Promise.race([closing, new Promise((resolve) => setTimeout(resolve, 300))]);
    this.processor = null;
    this.stream = null;
    this.context = null;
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
