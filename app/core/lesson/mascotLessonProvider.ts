import { traceLesson, type LocalTrace } from "../metaphors/diagnostics";
import type { MetaphorCandidate } from "../metaphors/selection";
import { catalogMessage } from "../metaphors/metaphorPrompt";
import { review, validate, type Review } from "../metaphors/metaphorLesson";
// Port of LearnLayer/Lesson/MascotLessonProvider.swift and LessonFeed (LearnLayer/Lesson/LessonRun.swift)
// @ ref 2026-11-04: one lesson call, streamed beat by beat, kept in a cache, asked once however often it is wanted,
// and asked of Sonnet when the lesson model's reply is not a lesson.

import { cacheKey, type DiskCache } from "../ai/diskCache";
import { AISettings } from "../ai/modelRouting";
import { ModelError, type ModelClient, type ModelOptions } from "../ai/modelClient";
import { PartialJSON } from "../ai/partialJSON";
import type { TutorLanguage } from "../problems/solutionRequest";
import { VoiceTutorRouting } from "../voice/voiceTutorPrompt";
import {
  decodeBeat,
  LessonFailure,
  LessonStream,
  MascotLessons,
  type LessonBeat,
  type LessonSummary,
  type MascotLesson,
} from "./mascotLesson";
import { requested } from "../metaphors/intent";
import { LessonIdea } from "./lessonIdea";
import { MascotLessonPrompt } from "./mascotLessonPrompt";
import { figureUseV15 } from "./mascotLessonPromptV15";

/** Everything one lesson call needs. Equal requests have the same key, so a lesson asked twice is bought once. */
export interface LessonRequest {
  metaphors?: MetaphorCandidate[];
  analogyEmphasis?: "more" | "less" | "default";
  doubt: string | null;
  /**
   * An analogy asked aloud before the written solution is on screen: only the 3D idea is told, never the exercise's
   * steps, results or answer (`LessonIdea`).
   */
  ideaOnly?: boolean;
  questionText: string;
  optionLines: Readonly<Record<string, string>>;
  optionLetters: readonly string[];
  subject: string | null;
  /** What the student already read (the solution on screen); null when there is none yet. */
  work: string | null;
  /** The solution's own wording, to keep the lesson from repeating it. */
  solutionTexts: readonly string[];
  figureLabels?: readonly string[];
  picture?: Uint8Array | null;
  statementPicture?: Uint8Array | null;
  language: TutorLanguage;
  needsStrongModel: boolean;
  /** The option the written answer names ("B"), kept off-limits for the mascot's marks. */
  correctOption: string | null;
  figure3D?: string | null;
  /** One of the app's 2D figures with sliders, as `LessonFigure2DText.describe` tells it (a Windows addition). */
  figure2D?: string | null;
  /** The solution's curve the mascot may move, as `LessonGraphText.describe` tells it (a Windows addition). */
  graph?: string | null;
  /** Set on the copy asked again of Sonnet. */
  modelOverride?: string | null;
}

export const LessonRequests = {
  key(request: LessonRequest): Promise<string> {
    const doubt = (request.doubt ?? "").trim().toLowerCase();
    return cacheKey(
      MascotLessonPrompt.version,
      request.language,
      request.questionText,
      doubt,
      request.work ?? "",
      request.figure3D ?? "",
      // Only when there is one, so the Mac's keys (and lessons already saved) stay the same without it.
      ...(request.figure2D && !request.figure3D ? [request.figure2D] : []),
      ...(request.metaphors?.length
        ? ["metaphors:" + request.metaphors.map((c) => c.id).join(",") + "@" + request.metaphors[0].version]
        : []),
      ...(request.ideaOnly ? ["idea"] : []),
      ...(request.graph ? [`graph:${request.graph}`] : []),
    );
  },

  /** A solved question is taught by the lesson model, with Sonnet behind it; an unsolved one follows its route. */
  modelID(request: LessonRequest): string {
    if (request.modelOverride) return request.modelOverride;
    if ((request.work ?? "") !== "" || request.ideaOnly) return AISettings.lessonModel;
    return VoiceTutorRouting.modelID(request.needsStrongModel);
  },

  /** The same request asked of Sonnet; null when this one is not on the lesson model (Sonnet is asked once). */
  fallback(request: LessonRequest): LessonRequest | null {
    if (request.modelOverride || LessonRequests.modelID(request) !== AISettings.lessonModel) return null;
    return { ...request, modelOverride: AISettings.strongModel };
  },

  /** How many lines the written solution numbers ("Step 1:", "Step 2:"…), 0 when there is none. */
  stepCount(request: LessonRequest): number {
    const numbers = (request.work ?? "")
      .split("\n")
      .map((line) => /^Step (\d+):/u.exec(line))
      .filter((match): match is RegExpExecArray => match !== null)
      .map((match) => Number(match[1]));
    return numbers.length ? Math.max(...numbers) : 0;
  },

  /**
   * An analogy was asked for, a scene was offered, and the reply does not show one: Sonnet is asked before giving up.
   * Not when the app itself refused the scene as false for this exercise: another model cannot change that.
   */
  missesScene(request: LessonRequest, lesson: MascotLesson): boolean {
    return (
      requested(request.doubt) &&
      !!request.metaphors?.length &&
      !lesson.review?.playable &&
      !(lesson.review?.level === "R1" && lesson.review.idea === false)
    );
  },

  /** Enough beats and, for «Explica-me» on a written solution, every step lit at least once. */
  isGoodEnough(request: LessonRequest, beats: readonly LessonBeat[]): boolean {
    if (beats.length < MascotLessons.minimumBeats) return false;
    const count = LessonRequests.stepCount(request);
    if (request.doubt !== null || count === 0) return true;
    const shown = new Set(beats.flatMap((beat) => beat.show.map((show) => show.step).filter((step) => step != null)));
    return Array.from({ length: count }, (_, index) => index + 1).every((step) => shown.has(step));
  },

  userText(request: LessonRequest): string {
    return figureUseV15(
      MascotLessonPrompt.user({
        doubt: request.doubt,
        question: request.questionText,
        options: request.optionLines,
        optionLetters: request.optionLetters,
        subject: request.subject,
        work: request.work,
        hasPicture: request.picture != null,
        hasStatementPicture: request.statementPicture != null,
        figureLabels: request.figureLabels ?? [],
        figure3D: request.figure3D ?? null,
      }) +
        (request.figure3D ? "" : (request.figure2D ?? "")) +
        (request.graph ?? "") +
        catalogMessage(request) +
        (request.ideaOnly ? LessonIdea.instruction : ""),
    );
  },

  images(request: LessonRequest): Uint8Array[] {
    return [request.picture, request.statementPicture].filter((image): image is Uint8Array => image != null);
  },

  sanitize(request: LessonRequest, lesson: MascotLesson): MascotLesson {
    return LessonRequests.checked(
      request,
      MascotLessons.sanitized(lesson, {
        solutionTexts: request.solutionTexts,
        withholding: request.correctOption,
        hasOptions: request.optionLetters.length > 0,
      }),
    );
  },

  /** The analogy checked against the page and, when only the idea was asked for, nothing else kept. */
  checked(request: LessonRequest, lesson: MascotLesson): MascotLesson {
    const whole = validate(request, lesson);
    return request.ideaOnly ? LessonIdea.kept(whole) : whole;
  },
};

/** The beats of a lesson as they arrive, its closing at the end, and who is listening. */
export class LessonFeed {
  review?: Review;
  onReview?: (review: Review) => void;
  beats: LessonBeat[] = [];
  summary: LessonSummary | null = null;
  isFinished = false;
  /** The whole lesson, once the reply was read to its end; null while it arrives or when it broke off. */
  lesson: MascotLesson | null = null;
  failure: unknown = null;
  private readonly listeners = new Set<() => void>();

  static of(lesson: MascotLesson): LessonFeed {
    const feed = new LessonFeed();
    feed.finish(lesson);
    return feed;
  }

  append(beat: LessonBeat): void {
    if (this.isFinished) return;
    this.beats.push(beat);
    this.notify();
  }

  /** The reply is in: `lesson.beats` starts with the beats already here. */
  finish(lesson: MascotLesson): void {
    if (this.isFinished) return;
    this.beats = [...lesson.beats];
    this.summary = lesson.summary;
    if (!this.review && lesson.review) this.onReview?.(lesson.review);
    this.review = lesson.review;
    this.lesson = lesson;
    this.isFinished = true;
    this.notify();
  }

  /** The reply broke off: what arrived is played, without a closing. */
  end(failure: unknown): void {
    if (this.isFinished) return;
    this.failure = failure;
    this.isFinished = true;
    this.notify();
  }

  /** Resolves at the next change (a beat, the end). */
  changed(): Promise<void> {
    if (this.isFinished) return Promise.resolve();
    return new Promise((resolve) => {
      const once = () => {
        this.listeners.delete(once);
        resolve();
      };
      this.listeners.add(once);
    });
  }

  async whole(): Promise<MascotLesson> {
    while (!this.isFinished) await this.changed();
    if (this.lesson) return this.lesson;
    throw this.failure ?? new LessonFailure("unreadable");
  }

  subscribe(listener: () => void): () => void {
    this.listeners.add(listener);
    return () => this.listeners.delete(listener);
  }

  private notify(): void {
    for (const listener of [...this.listeners]) listener();
  }
}

/** Reads the beats out of a lesson reply while it streams in and puts them through the guards. A beat is read once it
 * is whole: when the next one has begun, or the reply is over. */
export class LessonStreamReader {
  private taken = 0;
  private readLength = 0;

  constructor(private readonly guards: LessonStream) {}

  read(content: string, ended = false): LessonBeat[] {
    // Only a brace can close one beat or open the next: anything else is not worth parsing again.
    const added = content.slice(this.readLength);
    this.readLength = content.length;
    if (!ended && !added.includes("{") && !added.includes("}")) return [];
    const ready: LessonBeat[] = [];
    const root = PartialJSON.value(content);
    const beats =
      typeof root === "object" && root !== null && !Array.isArray(root)
        ? (root as Record<string, unknown>)["beats"]
        : undefined;
    if (Array.isArray(beats)) {
      const whole = ended ? beats.length : beats.length - 1;
      while (this.taken < whole) {
        const beat = decodeBeat(beats[this.taken]);
        if (beat) ready.push(...this.guards.add(beat));
        this.taken += 1;
      }
    }
    if (ended) ready.push(...this.guards.finish());
    return ready;
  }

  /** The reply broke off: the beats read and still waiting are decided as they are. */
  finish(): LessonBeat[] {
    return this.guards.finish();
  }
}

export interface LessonServices {
  localTrace?: LocalTrace;
  /** `lessons.json`: the lessons already bought. */
  cache: DiskCache<MascotLesson>;
  client(options: ModelOptions): ModelClient;
  /** Development without the API: a lesson made from the written solution, after a moment. */
  mock?(request: LessonRequest): MascotLesson | string;
  /** Only the development host supplies a recorder. */
  recordReply?(lesson: MascotLesson, content: string): void;
}

/** A stream that broke, or a reply that was not a lesson: worth asking once more. */
const isWorthAskingAgain = (error: unknown) =>
  error instanceof LessonFailure || (error instanceof ModelError && error.failure.kind === "stream");

export class MascotLessonProvider {
  private readonly inFlight = new Map<string, Promise<void>>();

  constructor(private readonly services: LessonServices) {}

  private traced(request: LessonRequest, lesson: MascotLesson, raw?: string, model = LessonRequests.modelID(request)) {
    if (this.services.localTrace) {
      try {
        traceLesson(this.services.localTrace, request, model, lesson, raw);
      } catch {
        /* Diagnostics cannot stop a lesson. */
      }
    }
    return lesson;
  }

  private decode(content: string) {
    const lesson = MascotLessons.decode(content);
    this.services.recordReply?.(lesson, content);
    return lesson;
  }

  /** The lesson for `request`, into a feed as it is written: the cache's at once, one on its way joined, else one
   * streamed call (the first beat is said while the model writes the rest). */
  feed(request: LessonRequest, signal?: AbortSignal): LessonFeed {
    const feed = new LessonFeed();
    void this.fill(request, feed, signal).catch((error: unknown) => feed.end(error));
    return feed;
  }

  private async fill(request: LessonRequest, feed: LessonFeed, signal?: AbortSignal): Promise<void> {
    const key = await LessonRequests.key(request);
    const saved = await this.services.cache.cached(key);
    if (saved) return feed.finish(this.traced(request, saved, undefined, "cache"));
    const mock = this.services.mock;
    if (mock) {
      await new Promise((resolve) => setTimeout(resolve, 400));
      const response = mock(request);
      const lesson = LessonRequests.sanitize(request, typeof response === "string" ? this.decode(response) : response);
      await this.services.cache.store(lesson, key);
      return feed.finish(
        this.traced(request, lesson, typeof response === "string" ? response : JSON.stringify(response), "fixture"),
      );
    }
    // One call per request: a second feed for the same lesson waits for the first one's and reads the cache.
    const pending = this.inFlight.get(key);
    if (pending) {
      await pending.catch(() => {});
      const lesson = await this.services.cache.cached(key);
      if (lesson) return feed.finish(this.traced(request, lesson, undefined, "cache"));
    }
    const work = this.stream(request, feed, signal).then(async () => {
      if (feed.lesson) await this.services.cache.store(feed.lesson, key);
    });
    this.inFlight.set(key, work);
    try {
      await work;
    } finally {
      this.inFlight.delete(key);
    }
  }

  /** The streamed call. Before the first beat, a failure or a weak reply is asked again (of Sonnet when it was the
   * lesson model's); after it, what arrived is played without a closing. */
  private async stream(request: LessonRequest, feed: LessonFeed, signal?: AbortSignal): Promise<void> {
    // Keep the ordinary introduction streaming. Never flash an unverified
    // scene, even if the stream fails before the third movement arrives.
    const pending: LessonBeat[] = [];
    const append = (beat: LessonBeat) => {
      if (request.ideaOnly) {
        // Told only once its scenes are checked: without them the voice answers instead.
        pending.push(beat);
        return;
      }
      if (pending.length || beat.scene || (beat.kind === "analogy" && feed.review?.declaration.id)) pending.push(beat);
      else feed.append(beat);
    };
    const reader = new LessonStreamReader(
      new LessonStream(request.solutionTexts, request.correctOption, request.optionLetters.length > 0),
    );
    const fallback = LessonRequests.fallback(request);
    let tooWeak = false;
    let weak: MascotLesson | null = null;
    try {
      const completion = await this.services
        .client({ model: LessonRequests.modelID(request), continuesExplanation: true })
        .complete({
          system: MascotLessonPrompt.system(request.language),
          user: LessonRequests.userText(request),
          images: LessonRequests.images(request),
          schemaName: "lesson",
          schema: MascotLessonPrompt.schema,
          maxTokens: MascotLessonPrompt.maxTokens,
          timeout: 60,
          ...(signal ? { signal } : {}),
          onContent: (content) => {
            if (!feed.review && content.includes('"beats"')) {
              const root = PartialJSON.value(content) as { analogy?: unknown } | null;
              if (root?.analogy) {
                feed.review = review(request, root.analogy);
                feed.onReview?.(feed.review);
              }
            }
            reader.read(content).forEach(append);
          },
        });
      const whole = this.decode(completion.content);
      const last = reader.read(completion.content, true);
      // Nothing is being said yet: a reply short of a lesson, or one that skips a step, is Sonnet's to give.
      tooWeak =
        feed.beats.length === 0 && fallback !== null && !LessonRequests.isGoodEnough(request, [...pending, ...last]);
      if (tooWeak) weak = LessonRequests.sanitize(request, whole);
      else {
        const played = structuredClone([...feed.beats, ...pending, ...last]);
        const lesson = LessonRequests.checked(request, MascotLessons.finished(whole, played));
        if (feed.beats.length === 0 && fallback && LessonRequests.missesScene(request, lesson)) {
          tooWeak = true;
          weak = lesson;
        } else {
          feed.review = lesson.review ?? review(request, whole.analogy);
          feed.finish(this.traced(request, lesson, completion.content));
        }
      }
    } catch (error) {
      if (signal?.aborted) throw error;
      const again = fallback ?? (isWorthAskingAgain(error) ? request : null);
      if (feed.beats.length === 0 && again) return feed.finish(await this.lesson(again));
      if (feed.beats.length === 0) throw error;
      reader.finish().forEach(append);
      pending.forEach((b) => feed.append({ ...b, scene: null }));
      feed.end(error);
    }
    if (tooWeak && fallback) {
      try {
        feed.finish(await this.lesson(fallback));
      } catch (error) {
        // A lesson that skips a step is still better than none.
        if (signal?.aborted || !weak?.beats.length) throw error;
        feed.finish(this.traced(request, weak));
      }
    }
  }

  /** One call, not streamed. On the lesson model, a failure or a reply that is short or skips a step is asked of
   * Sonnet once; otherwise a reply that cannot be read is asked for once more. */
  async lesson(request: LessonRequest): Promise<MascotLesson> {
    const fallback = LessonRequests.fallback(request);
    if (!fallback) return this.ask(request, 2);
    let weak: MascotLesson | null = null;
    try {
      const lesson = await this.ask(request, 1);
      if (LessonRequests.isGoodEnough(request, lesson.beats) && !LessonRequests.missesScene(request, lesson))
        return lesson;
      weak = lesson;
    } catch {
      // Sonnet answers instead.
    }
    try {
      return await this.ask(fallback, 2);
    } catch (error) {
      if (!weak?.beats.length) throw error;
      return weak;
    }
  }

  private async ask(request: LessonRequest, attempts: number): Promise<MascotLesson> {
    let lastError: unknown = new LessonFailure("unreadable");
    for (let attempt = 0; attempt < attempts; attempt += 1) {
      try {
        const completion = await this.services
          .client({ model: LessonRequests.modelID(request), continuesExplanation: true })
          .complete({
            system: MascotLessonPrompt.system(request.language),
            user: LessonRequests.userText(request),
            images: LessonRequests.images(request),
            schemaName: "lesson",
            schema: MascotLessonPrompt.schema,
            maxTokens: MascotLessonPrompt.maxTokens,
            timeout: 60,
          });
        const lesson = LessonRequests.sanitize(request, this.decode(completion.content));
        // One beat is not a lesson: ask once more, and play what came back only if the second try is no better.
        if (lesson.beats.length < MascotLessons.minimumBeats && attempt + 1 < attempts) {
          lastError = new LessonFailure("empty");
          continue;
        }
        return this.traced(request, lesson, completion.content);
      } catch (error) {
        if (!(error instanceof LessonFailure)) throw error;
        lastError = error;
      }
    }
    throw lastError;
  }
}
