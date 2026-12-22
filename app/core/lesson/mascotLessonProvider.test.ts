// MascotLessonTests.swift, the provider's cases: which model teaches, Sonnet behind the lesson model, every step lit,
// one call per lesson, and the first beat said before the reply has finished arriving. Scripted: nothing is spent.

import { MetaphorCatalog } from "../metaphors/catalog";
import { describe, expect, it } from "vitest";
import ammonia from "../metaphors/fixtures/ammonia.lesson.json";
import sample from "../metaphors/fixtures/ammonia.sample.json";
import { MetaphorSelector } from "../metaphors/selection";
import { DiskCache, type DataFiles } from "../ai/diskCache";
import { AISettings } from "../ai/modelRouting";
import type { CompleteRequest, ModelClient, ModelOptions } from "../ai/modelClient";
import type { MascotLesson } from "./mascotLesson";
import { LessonRequests, MascotLessonProvider, type LessonRequest } from "./mascotLessonProvider";

function memoryFiles(): DataFiles {
  const files = new Map<string, string>();
  return {
    read: async (name) => files.get(name) ?? null,
    write: async (name, contents) => void files.set(name, contents),
  };
}

const request = (extra: Partial<LessonRequest> = {}): LessonRequest => ({
  doubt: null,
  questionText: "Questão 1 - Uma fonte de 12 V alimenta duas resistências de 3 kΩ em paralelo.",
  optionLines: {},
  optionLetters: [],
  subject: null,
  work: "Step 1: associar em paralelo\nStep 2: lei de Ohm\nAnswer: 8 mA",
  solutionTexts: [],
  language: "pt",
  needsStrongModel: false,
  correctOption: null,
  ...extra,
});

const beat = (say: string, step: number | null) =>
  ({ kind: "explain", say, show: step === null ? [] : [{ op: "highlight", step }], calc: null, check: null }) as const;

const reply = (beats: unknown[]) =>
  JSON.stringify({ angle: "a", mistake: "m", beats, summary: { say: "Mais resistência, menos corrente.", key: null } });

const good = reply([
  beat("Primeiro juntamos as duas resistências lado a lado.", 1),
  beat("Imagina dois canos, a água divide-se pelos dois.", null),
  beat("Depois a lei de Ohm dá a corrente total.", 2),
]);
const skipping = reply([
  beat("Só o primeiro passo.", 1),
  beat("Outra ideia qualquer.", null),
  beat("E mais uma.", null),
]);

/** A model that answers `replies[model]`, streaming it in pieces, and counts its calls. */
function scripted(replies: Record<string, string>, record = false) {
  const calls: string[] = [];
  const client = (options: ModelOptions): ModelClient =>
    ({
      async complete(sent: CompleteRequest) {
        calls.push(options.model);
        const content = replies[options.model] ?? "nothing";
        if (sent.onContent) {
          for (let end = 40; end < content.length; end += 40) {
            sent.onContent(content.slice(0, end));
            await new Promise((resolve) => setTimeout(resolve, 1));
          }
        }
        return { content, cost: 0 };
      },
    }) as unknown as ModelClient;
  const files = memoryFiles();
  const provider = new MascotLessonProvider({
    cache: new DiskCache<MascotLesson>("lessons.json", 100, files),
    ...(record
      ? {
          recordReply(lesson: MascotLesson, content: string) {
            lesson.rawResponse = content;
          },
        }
      : {}),
    client,
  });
  return { provider, calls, files };
}

describe("MascotLessonProvider", () => {
  it("streams the introduction and gates the ammonia scenes until review and logs the exact reply before validation in development", async () => {
    const work = sample.solution.parts[0].steps.map((step, i) => `Step ${i + 1}: ${step}`).join("\n");
    const req = request({
      questionText: sample.question,
      work,
      metaphors: MetaphorSelector.scored({ question: sample.question, work }),
    });
    const raw: { beats: unknown[] } = structuredClone(ammonia);
    // This contradictory scene is dropped from playback but must survive in the raw log.
    raw.beats.splice(6, 0, {
      ...ammonia.beats[2],
      kind: "play",
      scene: { action: "showAngle", part: "knot", from: 0, to: 1, set: [{ param: "lone", value: 2 }] },
    });
    const content = "  " + JSON.stringify(raw) + "\n";
    const { provider, files } = scripted({ [AISettings.lessonModel]: content }, true);
    const feed = provider.feed(req);
    while (!feed.beats.length && !feed.isFinished) await feed.changed();
    expect(feed.isFinished).toBe(false);
    expect(feed.beats.some((b) => b.scene)).toBe(false);
    await feed.whole();
    expect(feed.beats.slice(1, 3).map((b) => b.scene)).toMatchObject(ammonia.beats.slice(1, 3).map((b) => b.scene));
    const lesson = await feed.whole();
    expect(lesson.review).toMatchObject({ level: "R0", state: { values: { bonding: 3, lone: 1, angle: 107 } } });
    expect(lesson.beats[6].scene).toBeNull();
    expect(lesson.rawResponse).toBe(content);
    await provider.feed(req).whole();
    const disk = JSON.parse((await files.read("lessons.json"))!);
    expect(disk[await LessonRequests.key(req)].script.rawResponse).toBe(content);
    expect((await provider.lesson(req)).rawResponse).toBe(content);
  });

  it("keeps raw content out of the default lesson record, even if the reply supplies that field", async () => {
    const content = JSON.stringify({ ...JSON.parse(good), rawResponse: "untrusted" });
    const { provider, files } = scripted({ [AISettings.lessonModel]: content });
    expect(await provider.feed(request()).whole()).not.toHaveProperty("rawResponse");
    expect(await provider.lesson(request())).not.toHaveProperty("rawResponse");
    await provider.feed(request()).whole();
    expect(await files.read("lessons.json")).not.toContain("rawResponse");
  });

  it("teaches a solved question with the lesson model and Sonnet behind it, an unsolved one by its route", () => {
    expect(LessonRequests.modelID(request())).toBe(AISettings.lessonModel);
    expect(LessonRequests.fallback(request())?.modelOverride).toBe(AISettings.strongModel);
    expect(LessonRequests.fallback(LessonRequests.fallback(request())!)).toBeNull();
    expect(LessonRequests.modelID(request({ work: null, needsStrongModel: true }))).toBe(AISettings.strongModel);
    expect(LessonRequests.modelID(request({ work: null }))).toBe(AISettings.defaultModel);
    expect(LessonRequests.fallback(request({ work: null }))).toBeNull();
  });

  it("wants every step of the written solution lit by «Explica-me»", () => {
    expect(LessonRequests.stepCount(request())).toBe(2);
    expect(LessonRequests.isGoodEnough(request(), JSON.parse(good).beats)).toBe(true);
    expect(LessonRequests.isGoodEnough(request(), JSON.parse(skipping).beats)).toBe(false);
    // A doubt need not walk every step.
    expect(LessonRequests.isGoodEnough(request({ doubt: "porquê?" }), JSON.parse(skipping).beats)).toBe(true);
  });

  it("plays the first beat before the reply has finished, and keeps the lesson", async () => {
    const { provider, calls } = scripted({ [AISettings.lessonModel]: good });
    const feed = provider.feed(request());
    await feed.changed();
    expect(feed.beats.length).toBeGreaterThanOrEqual(1);
    expect(feed.isFinished).toBe(false);
    const lesson = await feed.whole();
    expect(lesson.beats).toHaveLength(3);
    expect(lesson.summary?.say).toBe("Mais resistência, menos corrente.");
    // Asked again: the cache answers, nothing more is bought.
    expect((await provider.feed(request()).whole()).beats).toHaveLength(3);
    expect(calls).toEqual([AISettings.lessonModel]);
  });

  it("asks Sonnet when the lesson model's reply skips a step", async () => {
    const { provider, calls } = scripted({ [AISettings.lessonModel]: skipping, [AISettings.strongModel]: good });
    const lesson = await provider.lesson(request());
    expect(calls).toEqual([AISettings.lessonModel, AISettings.strongModel]);
    expect(lesson.beats.map((item) => item.say)[0]).toBe("Primeiro juntamos as duas resistências lado a lado.");
  });

  it("plays what a stream has started saying, and asks Sonnet only before the first beat", async () => {
    // A streamed weak reply whose first beat is already being said is played to its end, as on the Mac.
    const started = scripted({ [AISettings.lessonModel]: skipping, [AISettings.strongModel]: good });
    await started.provider.feed(request()).whole();
    expect(started.calls).toEqual([AISettings.lessonModel]);
    // A reply that breaks before any beat is Sonnet's to give.
    const broken = scripted({ [AISettings.lessonModel]: "nothing", [AISettings.strongModel]: good });
    const lesson = await broken.provider.feed(request()).whole();
    expect(broken.calls).toEqual([AISettings.lessonModel, AISettings.strongModel]);
    expect(lesson.beats).toHaveLength(3);
  });

  it("plays the lesson model's own lesson when it skips a step and Sonnet fails", async () => {
    const { provider, calls } = scripted({ [AISettings.lessonModel]: skipping });
    const lesson = await provider.lesson(request());
    expect(lesson.beats[0]!.say).toBe("Só o primeiro passo.");
    expect(calls.length).toBeGreaterThan(1);
  });

  it("asks Sonnet for the scene the student asked for, and keeps the first lesson when Sonnet has nothing", async () => {
    const wanted = () => request({ doubt: "Dá-me uma analogia", metaphors: [MetaphorCatalog.byId("water-circuit")!] });
    const analogy = reply([
      { ...beat("Imagina dois canos, a água divide-se pelos dois.", 1), kind: "analogy" },
      beat("Mais caminhos, menos oposição.", 2),
      beat("Por isso a corrente total sobe.", null),
    ]);
    for (const ask of ["lesson", "feed"] as const) {
      const none = scripted({ [AISettings.lessonModel]: analogy, [AISettings.strongModel]: "nothing" });
      const lesson =
        ask === "lesson" ? await none.provider.lesson(wanted()) : await none.provider.feed(wanted()).whole();
      expect(lesson.beats[0]!.say).toBe("Imagina dois canos, a água divide-se pelos dois.");
      if (ask === "lesson") expect(none.calls).toContain(AISettings.strongModel);
    }
    // Not asked for: nobody is asked twice.
    const plain = scripted({ [AISettings.lessonModel]: good, [AISettings.strongModel]: good });
    await plain.provider.lesson(request({ metaphors: [MetaphorCatalog.byId("water-circuit")!] }));
    expect(plain.calls).toEqual([AISettings.lessonModel]);
  });

  it("keeps an analogy asked before the solution apart, with the lesson model and nothing of the solution", async () => {
    const whole = request({ doubt: "dá-me uma analogia" });
    const idea = { ...whole, work: null, solutionTexts: [], ideaOnly: true };
    expect(await LessonRequests.key(idea)).not.toBe(await LessonRequests.key({ ...idea, ideaOnly: false }));
    const { provider, calls } = scripted({ [AISettings.lessonModel]: good });
    const lesson = await provider.feed(idea).whole();
    expect(calls[0]).toBe(AISettings.lessonModel);
    // No scene to play: nothing is said here, and the voice answers.
    expect(lesson.beats).toEqual([]);
  });

  it("buys a lesson asked twice at once only once", async () => {
    const { provider, calls } = scripted({ [AISettings.lessonModel]: good });
    const [first, second] = await Promise.all([provider.feed(request()).whole(), provider.feed(request()).whole()]);
    expect(first.beats).toHaveLength(3);
    expect(second.beats).toHaveLength(3);
    expect(calls).toHaveLength(1);
  });
});

describe("lessonFromWork", () => {
  it("walks the written steps, each lit while it is said", async () => {
    const { lessonFromWork } = await import("./readSteps");
    const lesson = lessonFromWork(
      "Alínea (question label): 1\nStep 1: Associar em paralelo\n  Why: as duas ligam aos mesmos pontos\nStep 2: Lei de Ohm\nAnswer: 8 mA",
    );
    expect(lesson.beats.map((beat) => beat.say)).toEqual([
      "Associar em paralelo. as duas ligam aos mesmos pontos",
      "Lei de Ohm",
    ]);
    expect(lesson.beats.map((beat) => beat.show[0]?.step)).toEqual([1, 2]);
    expect(lesson.summary?.say).toBe("8 mA");
  });
});
