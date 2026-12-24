// Port of LearnLayer/Problems/SolutionProvider.swift and QuestionClassifier.classify @ ref 2026-11-04. The debug
// switches (-stage, -items, -route, bypassCache) and the shared answer cache (off on the Mac) are not ported.

import type { DiskCache } from "../ai/diskCache";
import { imagesDigest, solutionCacheKey } from "../ai/diskCache";
import {
  isBlocked,
  isSignedOut,
  ModelError,
  withFirstTextDeadline,
  type ModelClient,
  type ModelOptions,
} from "../ai/modelClient";
import {
  AISettings,
  ModelRouting,
  type Area,
  type ModelChoice,
  type Plan,
  type RoutingConfig,
  type SolverRoute,
} from "../ai/modelRouting";
import { ProblemPrompt, QuestionClassifier } from "../prompts/problemPrompt";
import { decodeProblemSolution, restrictedTo, type Part, type ProblemSolution } from "./problemSolution";
import { decodeFromContent } from "../ai/replyDecoding";
import { decodeVariant, VariantPrompt, type ProblemVariant } from "./problemVariant";
import { RouteDecision, type Classification, type RouteOutcome } from "./routeDecision";
import {
  ChangePlanPrompt,
  decodeChangePlan,
  decodeStepRewrite,
  mockChangePlan,
  StepRewritePrompt,
  type ChangePlan,
  type StepRewrite,
} from "./solutionChange";
import { solution as plainSolution, streamedSolution, TutorLanguage, type SolveOptions } from "./solutionRequest";

/** What the solver needs from the app: where answers are saved, how to reach a model, and the settings. */
export interface SolverServices {
  /** `solutions.json`, at most 100 answers. */
  solutions: DiskCache<ProblemSolution>;
  /** `escalated-answers.json`: answers the stronger model wrote after the first failed. */
  escalated: DiskCache<boolean>;
  /** A model client for `options` (the gateway chooses the transport). */
  client(options: ModelOptions): ModelClient;
  /** False until signed in (or a local key in debug): the classifier is then skipped. */
  hasCredentials(): boolean;
  config(): RoutingConfig;
  plan(): Plan;
  /** `TutorLanguage.promptName` of the language to answer in: Settings' choice, or the question's own (`forQuestion`). */
  language(question?: string): string;
  /** The figure model from Settings; the strong model when empty. */
  figureModel?(): string;
  /** Development without the API: every solve answers with `MockSolution.json` after half a second (the request
   * lets a sample question have its own answer). */
  mockSolution?: (request: SolveRequest) => ProblemSolution;
  /** A small JPEG (512 px, quality 0.45) for the classifier; null when it can't be made. */
  thumbnail?(image: Uint8Array): Promise<Uint8Array | null>;
  /** `CostFlags.skipsClassifierForKnownSubject` (off by default). */
  skipsClassifierForKnownSubject?: boolean;
  /** The solve transcribes the question from its picture (`QuestionTranscription.isRequested`). */
  transcribing?(images: readonly Uint8Array[]): Promise<boolean>;
  sleep?(seconds: number): Promise<void>;
  /**
   * Maths with no figure goes to Haiku with its picture (`SolveRequest.hasFigure`). Off or absent: any picture counts
   * as a figure, as before (`ModelRouting.figureRoutingKey`).
   */
  routesByFigure?(): boolean;
  /** One line per solve to the timing log (`model-timings.jsonl`): times, models and cost, never the question. */
  timing?(entry: SolveTiming): void;
}

/** A solve's clock, for `model-timings.jsonl`. Seconds from the call. */
export interface SolveTiming {
  /** «solve»: the first answer, streamed. «plain»: asked whole (the stronger model's check, or a broken stream's retry). */
  kind: "solve" | "plain";
  /** The model asked for, and the one OpenRouter says answered. */
  model: string;
  served: string | null;
  provider: string | null;
  /** The question has a figure (what picks the figure model), and the pictures sent with it. */
  hasFigure: boolean;
  images: number;
  /** The first word of the reply, its answer's first word, and the end. Null when it never came. */
  firstWord: number | null;
  answer: number | null;
  end: number;
  outcome: "reply" | "error";
  /** US dollars, as the reply reports it. */
  cost: number | null;
  /** What went wrong, by kind and code («gateway 402 quota_daily», «cutOff 16000»): never the reply's text. */
  failure?: string;
}

/** A failure's kind and its code or status, for the timing log; never the reply or the question. */
function failureOf(error: unknown): string {
  if (!(error instanceof ModelError)) return error instanceof Error ? error.name : "unknown";
  const failure = error.failure;
  switch (failure.kind) {
    case "http":
      return `http ${failure.status}`;
    case "gateway":
      return `gateway ${failure.status} ${failure.code}`;
    case "cutOff":
      return `cutOff ${failure.tokens}`;
    case "network":
      return `network ${failure.reason}`;
    case "stream":
      return `stream ${failure.reason.slice(0, 60)}`;
    default:
      return failure.kind;
  }
}

const clock = () => performance.now() / 1000;
/** The reply so far has its answer's words: `"answer": {"text": "…` with a letter in it. */
const hasAnswerText = (content: string) => /"answer"\s*:\s*\{\s*"text"\s*:\s*"[^"\s]/u.test(content);

const wait = (seconds: number) => new Promise<void>((resolve) => setTimeout(resolve, seconds * 1000));

export interface SolveRequest {
  groupText: string;
  labels: readonly string[];
  figureNote: string | null;
  images: readonly Uint8Array[];
  route: SolverRoute;
  /**
   * The question has a figure, graph, table or document: the figure model reads it. A picture sent only because the
   * text layer garbled the maths is not one (`QuestionFigure`). Absent: any picture counts, as before.
   */
  hasFigure?: boolean;
  /** False: the question is already on screen as read, so the model doesn't write it out again. */
  transcribes?: boolean;
}

export class SolutionProvider {
  /** Stronger-model passes on their way, by question and model, so reopening never asks twice. */
  private readonly confirmations = new Map<string, Promise<ProblemSolution>>();
  /** Classifier verdicts by question, and calls on their way. */
  private readonly verdicts = new Map<string, { classification: Classification | null; raw: string }>();
  private readonly pendingVerdicts = new Map<string, Promise<{ classification: Classification | null; raw: string }>>();

  constructor(readonly services: SolverServices) {}

  private get usesMock(): boolean {
    return this.services.mockSolution !== undefined;
  }

  /** Whether a request counts as having a figure: its own `hasFigure` when routing by figure is on, else any picture. */
  hasFigure(request: { images: readonly Uint8Array[]; hasFigure?: boolean }): boolean {
    if (request.images.length === 0) return false;
    if (!(this.services.routesByFigure?.() ?? false)) return true;
    return request.hasFigure ?? true;
  }

  private figureModel(): string {
    const stored = this.services.figureModel?.().trim() ?? "";
    return stored === "" ? AISettings.strongModel : stored;
  }

  /** Keyed by the pages sent too, so a change to which pages go with a question isn't hidden by an older answer. */
  async key(
    groupText: string,
    figureNote: string | null,
    images: readonly Uint8Array[],
    route: SolverRoute,
  ): Promise<string> {
    return solutionCacheKey({
      groupText,
      figureNote,
      imagesKey: await imagesDigest(images),
      route,
      promptVersion: ProblemPrompt.version,
      config: this.services.config(),
      language: TutorLanguage.fromPromptName(this.services.language(groupText)),
      usesMock: this.usesMock,
    });
  }

  async cached(
    groupText: string,
    figureNote: string | null,
    images: readonly Uint8Array[],
    route: SolverRoute,
  ): Promise<ProblemSolution | null> {
    return this.services.solutions.cached(await this.key(groupText, figureNote, images, route));
  }

  /** The route a saved answer was made on (strong first, when both are saved); null when none is saved. */
  async savedRoute(
    groupText: string,
    figureNote: string | null,
    images: readonly Uint8Array[],
  ): Promise<SolverRoute | null> {
    for (const route of ["strong", "fast"] as const) {
      if ((await this.cached(groupText, figureNote, images, route)) !== null) return route;
    }
    return null;
  }

  /** True when the saved answer is the stronger model's second pass. */
  async wasEscalated(
    groupText: string,
    figureNote: string | null,
    images: readonly Uint8Array[],
    route: SolverRoute,
  ): Promise<boolean> {
    return (await this.services.escalated.cached(await this.key(groupText, figureNote, images, route))) === true;
  }

  /**
   * The model that solves a question, after the cheap classifier. An obvious equation or unit, garbled text,
   * near-identical choices, or a maths or science subject is strong and skips the call.
   */
  async classifiedRoute(
    groupText: string,
    images: readonly Uint8Array[],
    subject: string | null,
  ): Promise<RouteOutcome> {
    const hard = RouteDecision.hardOverride(groupText);
    if (hard) return hard;
    const named = subject?.trim() ?? "";
    if (named !== "" && RouteDecision.subjectPushesStrong(named)) {
      return { needsStrongModel: true, reason: "quantitative subject", kind: "unclassified", classifierJSON: "" };
    }
    if (this.services.skipsClassifierForKnownSubject) {
      const known = RouteDecision.knownSubject(named);
      if (known) return known;
    }
    const classified = await this.classify(groupText, images);
    const outcome = RouteDecision.decide(classified.classification, subject);
    if (classified.raw !== "") outcome.classifierJSON = classified.raw;
    return outcome;
  }

  /** One cheap call: what kind of question this is. A failure, bad JSON or a timeout is null (strong). */
  async classify(
    groupText: string,
    images: readonly Uint8Array[],
  ): Promise<{ classification: Classification | null; raw: string }> {
    if (this.usesMock || !this.services.hasCredentials()) return { classification: null, raw: "" };
    const key = groupText + String.fromCharCode(0x1f) + (await imagesDigest(images));
    const known = this.verdicts.get(key);
    if (known) return known;
    let pending = this.pendingVerdicts.get(key);
    if (!pending) {
      pending = this.askClassifier(groupText, images);
      this.pendingVerdicts.set(key, pending);
    }
    try {
      const verdict = await pending;
      // A failed reading is not kept: asking again may work.
      if (verdict.classification) this.verdicts.set(key, verdict);
      return verdict;
    } finally {
      this.pendingVerdicts.delete(key);
    }
  }

  private async askClassifier(
    groupText: string,
    images: readonly Uint8Array[],
  ): Promise<{ classification: Classification | null; raw: string }> {
    const pictures = await this.classifierPictures(images, groupText);
    if (pictures === null) return { classification: null, raw: "" };
    try {
      const reply = await this.services.client({ model: AISettings.defaultModel }).complete({
        system: QuestionClassifier.system,
        user: Array.from(groupText).slice(0, QuestionClassifier.maxTextCharacters).join(""),
        images: pictures,
        schemaName: "classify",
        schema: QuestionClassifier.schema,
        maxTokens: QuestionClassifier.maxTokens,
        timeout: QuestionClassifier.timeout,
      });
      return { classification: RouteDecision.parseClassifier(reply.content), raw: reply.content };
    } catch (error) {
      if (isBlocked(error) || isSignedOut(error)) throw error;
      return { classification: null, raw: "" };
    }
  }

  /** Text when the crop has a paragraph; one small picture when it does not; null when there is nothing to send. */
  private async classifierPictures(images: readonly Uint8Array[], text: string): Promise<Uint8Array[] | null> {
    const letters = Array.from(text).filter((character) => /\p{L}/u.test(character)).length;
    if (letters >= 80) return [];
    const first = images[0];
    const small = first && this.services.thumbnail ? await this.services.thumbnail(first) : null;
    if (!small) return letters >= 12 ? [] : null;
    return [small];
  }

  /** The model (and thinking budget) that writes the first answer. A figure model set in Settings wins for a figure page. */
  firstChoice(
    route: SolverRoute,
    images: readonly Uint8Array[],
    subject: string | null,
    hasFigure: boolean = images.length > 0,
  ): ModelChoice {
    const config = this.services.config();
    const figureModel = this.figureModel();
    const figure = this.hasFigure({ images, hasFigure });
    if (config === "current" && route === "strong" && figure && figureModel !== AISettings.strongModel) {
      return { model: figureModel, reasoningBudget: null };
    }
    return ModelRouting.choice(route, ModelRouting.area(subject), figure, this.services.plan(), config);
  }

  /** The model a failed or untested answer goes to; never the figure model twice in a row. */
  escalationModel(hasImages: boolean, firstModel: string | null): string {
    const figureModel = this.figureModel();
    if (!hasImages || figureModel === firstModel) return AISettings.strongModel;
    return figureModel;
  }

  /**
   * The first solution (or the saved one), from the route's model. With `onPartial`, the reply streams and each
   * piece is passed on as it arrives; a cheaper model that writes nothing in `firstTextDeadline` is given up on.
   */
  async solution(
    request: SolveRequest & { subject: string | null; onPartial?: (content: string) => void; signal?: AbortSignal },
  ): Promise<ProblemSolution> {
    const key = await this.key(request.groupText, request.figureNote, request.images, request.route);
    const hasFigure = this.hasFigure(request);
    const choice = this.firstChoice(request.route, request.images, request.subject, hasFigure);
    const area = ModelRouting.area(request.subject);
    const fetch = async (): Promise<ProblemSolution> => {
      const onPartial = request.onPartial;
      if (onPartial) {
        // The deadline's signal and the stage's both stop the call (and its cost).
        const streamed = (pass: (content: string) => void, thinking: () => void, deadline?: AbortSignal) => {
          const signals = [request.signal, deadline].filter((signal): signal is AbortSignal => signal !== undefined);
          const signal = signals.length > 1 ? AbortSignal.any(signals) : signals[0];
          return this.streamedRequest({ ...request, signal, hasFigure }, choice, area, pass, thinking);
        };
        // Sonnet is the fallback, so only a cheaper model is given up on.
        if (choice.model === AISettings.strongModel) return streamed(onPartial, () => {});
        return withFirstTextDeadline(ModelRouting.firstTextDeadline, onPartial, streamed);
      }
      return this.request({ ...request, hasFigure }, choice.model, choice.reasoningBudget, request.route, area);
    };
    // An answer saved before the parts were cut back may still hold other questions.
    return restrictedTo(await this.services.solutions.script(key, fetch), request.labels);
  }

  /** A practice variant of one part, from the fast model (never saved: each one should differ). */
  async variant(request: {
    groupText: string;
    label: string;
    asks: string;
    formula: string;
    avoiding: readonly string[];
  }): Promise<ProblemVariant> {
    const reply = await this.services.client({ model: AISettings.defaultModel }).complete({
      system: VariantPrompt.system(this.services.language(request.groupText)),
      user: VariantPrompt.user(request.groupText, request.label, request.asks, request.formula, request.avoiding),
      schemaName: "variant",
      schema: VariantPrompt.schema,
    });
    return decodeFromContent(reply.content, decodeVariant);
  }

  /** Re-solves with the stronger model (or `chosen`) and saves that instead. */
  async confirmedSolution(
    request: SolveRequest & { model?: string | null; after?: string | null; signal?: AbortSignal },
  ): Promise<ProblemSolution> {
    const model = request.model ?? this.escalationModel(request.images.length > 0, request.after ?? null);
    const saved = await this.key(request.groupText, request.figureNote, request.images, request.route);
    const id = saved + "|" + model;
    const running = this.confirmations.get(id);
    if (running) return running;
    const pass = (async () => {
      // A follow-up inside the explanation already shown (the server lets it run a little past the limit).
      const solution = await this.request(request, model, null, null, null, true);
      await this.services.solutions.store(solution, saved);
      await this.services.escalated.store(true, saved);
      return solution;
    })();
    this.confirmations.set(id, pass);
    try {
      return await pass;
    } finally {
      this.confirmations.delete(id);
    }
  }

  // MARK: Changing the solution on screen (`solutionChange.ts`)

  /** Whether the student's words ask to change the solution, and how. One cheap call; a failure is thrown. */
  async changePlan(request: {
    words: string;
    exercise: string;
    part: Part;
    signal?: AbortSignal;
  }): Promise<ChangePlan> {
    const steps = request.part.cards?.length || request.part.steps.length;
    if (this.usesMock) return mockChangePlan(request.words, steps);
    const language = TutorLanguage.fromPromptName(this.services.language(request.exercise));
    const reply = await this.services.client({ model: AISettings.defaultModel, continuesExplanation: true }).complete({
      system: ChangePlanPrompt.system(language),
      user: ChangePlanPrompt.user(request.words, request.exercise, request.part),
      schemaName: "changePlan",
      schema: ChangePlanPrompt.schema,
      maxTokens: ChangePlanPrompt.maxTokens,
      timeout: ChangePlanPrompt.timeout,
      signal: request.signal,
    });
    return decodeFromContent(reply.content, (value) => decodeChangePlan(value, steps));
  }

  /**
   * The exercise solved again the way the student asked (the note is already in `groupText`): by the model of a first
   * answer, or by the stronger one. Never saved: opening the question again shows its own solution.
   */
  alternativeSolution(
    request: SolveRequest & { subject: string | null; stronger: boolean; signal?: AbortSignal },
  ): Promise<ProblemSolution> {
    const asked = { ...request, transcribes: false };
    if (request.stronger) return this.request(asked, AISettings.strongModel, null, null, null, true);
    const choice = this.firstChoice(request.route, request.images, request.subject, this.hasFigure(request));
    const area = ModelRouting.area(request.subject);
    return this.request(asked, choice.model, choice.reasoningBudget, request.route, area, true);
  }

  /** One step written another way (`method`) or, with `method` null, in more detail. Never saved. */
  async stepRewrite(request: {
    words: string;
    exercise: string;
    part: Part;
    step: number;
    method: string | null;
    images: readonly Uint8Array[];
    model: string;
    signal?: AbortSignal;
  }): Promise<StepRewrite> {
    if (this.usesMock) {
      await (this.services.sleep ?? wait)(0.5);
      const card = request.part.cards![request.step]!;
      return {
        title: card.title,
        note: `${card.note ?? ""} (${request.words})`,
        latex: card.latex,
        say: "",
        quotes: card.quotes ?? [],
      };
    }
    const language = TutorLanguage.fromPromptName(this.services.language(request.exercise));
    const reply = await this.services.client({ model: request.model, continuesExplanation: true }).complete({
      system: StepRewritePrompt.system(language),
      user: StepRewritePrompt.user(request),
      images: request.images,
      schemaName: "stepRewrite",
      schema: StepRewritePrompt.schema,
      maxTokens: StepRewritePrompt.maxTokens,
      timeout: StepRewritePrompt.timeout,
      signal: request.signal,
    });
    return decodeFromContent(reply.content, decodeStepRewrite);
  }

  private options(request: SolveRequest & { signal?: AbortSignal }, transcribing: boolean): SolveOptions {
    return {
      groupText: request.groupText,
      labels: request.labels,
      figureNote: request.figureNote,
      images: request.images,
      language: this.services.language(request.groupText),
      transcribing,
      signal: request.signal,
    };
  }

  private client(
    model: string,
    reasoningBudget: number | null,
    request: SolveRequest,
    route: SolverRoute | null,
    area: Area | null,
    continuesExplanation = false,
  ) {
    // «X-LearnLayer-Figure» says whether the question has a figure, not whether a picture goes: with «Figure: 0» and
    // «Area: math» the server picks Haiku, the image still attached (Dinis, 2026-11-24).
    const hasFigure = this.hasFigure(request);
    return this.services.client({
      model,
      reasoningBudget,
      routeArea: area,
      routeName: route,
      routeHasFigure: route !== null ? hasFigure : null,
      ...(continuesExplanation ? { continuesExplanation } : {}),
    });
  }

  /** Streamed; when the stream breaks off or ends unreadable, asked once more the plain way. */
  private async streamedRequest(
    request: SolveRequest & { signal?: AbortSignal },
    choice: ModelChoice,
    area: Area,
    onPartial: (content: string) => void,
    onThinking: () => void,
  ): Promise<ProblemSolution> {
    if (this.usesMock) return this.request(request, choice.model, choice.reasoningBudget, null, null);
    const transcribing = (await this.services.transcribing?.(request.images)) ?? false;
    const client = this.client(choice.model, choice.reasoningBudget, request, request.route, area);
    const start = clock();
    let firstWord: number | null = null;
    let answer: number | null = null;
    const record = (
      outcome: SolveTiming["outcome"],
      reply: { cost: number; served: string | null; provider: string | null } | null,
      failure?: string,
    ) =>
      this.services.timing?.({
        kind: "solve",
        model: choice.model,
        served: reply?.served ?? null,
        provider: reply?.provider ?? null,
        hasFigure: this.hasFigure(request),
        images: request.images.length,
        firstWord,
        answer,
        end: clock() - start,
        outcome,
        cost: reply?.cost ?? null,
        ...(failure ? { failure } : {}),
      });
    try {
      const reply = await streamedSolution(client, {
        ...this.options(request, transcribing),
        onContent: (content) => {
          if (firstWord === null && content.trim() !== "") firstWord = clock() - start;
          if (answer === null && hasAnswerText(content)) answer = clock() - start;
          onPartial(content);
        },
        onThinking,
      });
      record("reply", reply);
      return restrictedTo(reply.solution, request.labels);
    } catch (error) {
      record("error", null, failureOf(error));
      const broke =
        error instanceof ModelError && (error.failure.kind === "stream" || error.failure.kind === "network");
      if (!broke || request.signal?.aborted) throw error;
    }
    return this.request(request, choice.model, choice.reasoningBudget, null, null);
  }

  private async request(
    request: SolveRequest & { signal?: AbortSignal },
    model: string,
    reasoningBudget: number | null,
    route: SolverRoute | null,
    area: Area | null,
    continuesExplanation = false,
  ): Promise<ProblemSolution> {
    const mock = this.services.mockSolution;
    if (mock) {
      await (this.services.sleep ?? wait)(0.5);
      return decodeProblemSolution(JSON.parse(JSON.stringify(mock(request))));
    }
    const transcribing =
      request.transcribes !== false && ((await this.services.transcribing?.(request.images)) ?? false);
    const start = clock();
    const record = (outcome: SolveTiming["outcome"], cost: number | null, failure?: string) =>
      this.services.timing?.({
        kind: "plain",
        model,
        served: null,
        provider: null,
        hasFigure: this.hasFigure(request),
        images: request.images.length,
        firstWord: null,
        answer: null,
        end: clock() - start,
        outcome,
        cost,
        ...(failure ? { failure } : {}),
      });
    try {
      const reply = await plainSolution(
        this.client(model, reasoningBudget, request, route, area, continuesExplanation),
        this.options(request, transcribing),
      );
      record("reply", reply.cost);
      return restrictedTo(reply.solution, request.labels);
    } catch (error) {
      record("error", null, failureOf(error));
      throw error;
    }
  }
}
