// FastTranscriptionTests.swift, the reader's cases (the race with the solve is in questionSession.test.ts): the
// reply is read as the Mac reads it, one call per picture, a failed call is not repeated, a reading set aside is
// asked for once more. The fast model's reply is scripted, so nothing is spent.
// It also holds the clock cases of QuestionReadingLatencyTests.swift: the deadline that waits for the first words, the
// stalled call given up on time, the placeholder giving way, and the first accepted reading.

import { describe, expect, it, vi } from "vitest";
import { DiskCache, type DataFiles } from "../ai/diskCache";
import { ModelError, type ModelClient } from "../ai/modelClient";
import { FastTranscription } from "../prompts/problemPrompt";
import {
  closedQuestion,
  FastDeadline,
  FastTranscriptionReader,
  type FastTiming,
  firstWholeQuestion,
  shareOfCorners,
  transcriptionFromContent,
  withLatexEscapesRepaired,
} from "./fastTranscription";
import {
  decodeBlock,
  formulaWithoutDelimiters,
  Transcriptions,
  type QuestionTranscription,
} from "./questionTranscription";

const fastReply = JSON.stringify({
  question: [
    { type: "text", text: "Calcula 12 e 30 e 4 e 7 no circuito (fast).", box: [40, 20, 960, 180], caption: null },
    { type: "figure", text: "stray", box: [500, 200, 900, 700], caption: "Figura 1" },
  ],
});
const ocr = "Calcula 12 e 30 e 4 e 7 no circuito";

function memoryFiles(): DataFiles {
  const files = new Map<string, string>();
  return {
    read: async (name) => files.get(name) ?? null,
    write: async (name, contents) => void files.set(name, contents),
  };
}

let counter = 0;
/** A picture no other test has used. */
const picture = () => [new TextEncoder().encode(`picture-${(counter += 1)}-${Math.random()}`)];

function reader(fetcher: (images: readonly Uint8Array[]) => Promise<string>, files: DataFiles = memoryFiles()) {
  const calls = { value: 0 };
  const cache = new DiskCache<QuestionTranscription>("fast-questions.json", 200, files);
  const made = new FastTranscriptionReader({
    cache,
    isAvailable: () => true,
    client: () => {
      throw new Error("no network in tests");
    },
    fetcher: (images) => {
      calls.value += 1;
      return fetcher(images);
    },
    untypesetMath: (found) => (Transcriptions.plainText(found).includes("\\undrawable") ? "\\undrawable" : null),
  });
  return { reader: made, calls, files };
}

const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

describe("FastTranscription", () => {
  it("reads the object, the bare array and a fenced reply", () => {
    const object = transcriptionFromContent(fastReply)!;
    expect(object.blocks).toHaveLength(2);
    const bare = transcriptionFromContent('[{"type":"text","text":"A) 5 Ω","box":null,"caption":null}]')!;
    expect(Transcriptions.plainText(bare)).toBe("A) 5 Ω");
    expect(transcriptionFromContent("```json\n" + fastReply + "\n```")).toEqual(object);
  });

  it("brings boxes from corners on a thousand scale to shares", () => {
    const found = transcriptionFromContent(fastReply)!;
    const box = found.blocks[0]!.box!;
    [0.04, 0.02, 0.92, 0.16].forEach((value, index) => expect(box[index]).toBeCloseTo(value, 9));
    // A figure carries no text, whatever the model put there, and its box is a usable rectangle.
    expect(found.blocks[1]!.text).toBeNull();
    expect(Transcriptions.rect(found.blocks[1]!)).not.toBeNull();
    // Shares are tolerated; an empty or inverted box is no box.
    const shares = shareOfCorners([0.1, 0.2, 0.5, 0.6])!;
    [0.1, 0.2, 0.4, 0.4].forEach((value, index) => expect(shares[index]).toBeCloseTo(value, 9));
    expect(shareOfCorners([500, 500, 400, 600])).toBeNull();
    expect(shareOfCorners([1, 2, 3])).toBeNull();
  });

  it("marks a line in bare LaTeX as maths", () => {
    const formula = transcriptionFromContent(
      JSON.stringify({ question: [{ type: "formula", text: "\\frac{1}{x}", box: null, caption: null }] }),
    )!;
    expect(formula.blocks[0]!.text).toBe("\\frac{1}{x}");
    const lines = transcriptionFromContent(
      JSON.stringify([
        { type: "text", text: "g(x) = \\frac{x}{1+x^2}", box: null, caption: null },
        { type: "text", text: "Seja \\alpha o ângulo", box: null, caption: null },
      ]),
    )!;
    expect(lines.blocks[0]!.text).toBe("$g(x) = \\frac{x}{1+x^2}$");
    expect(lines.blocks[1]!.text).toBe("Seja \\alpha o ângulo");
  });

  it("finds nothing in a reply with no question in it", () => {
    expect(transcriptionFromContent("I cannot help with that.")).toBeNull();
    expect(transcriptionFromContent('{"answer":"42"}')).toBeNull();
    expect(Transcriptions.isUsable(transcriptionFromContent('{"question":[]}')!)).toBe(false);
  });

  it("tells the fast model to read only the picture, in its own words", () => {
    const prompt = FastTranscription.system;
    expect(prompt).toContain("Transcribe only what is in the picture");
    expect(prompt).toContain("never add a part");
    expect(prompt).toContain('"arcsen"');
    expect(prompt).toContain('never "sin", "arcsin" or "arcsec"');
    expect(prompt).toContain("Transcribe only the question");
    expect(prompt).toContain("No Markdown");
    expect(FastTranscription.promptVersion).toBe("fq5");
  });

  it("never keeps or accepts maths the renderer can't draw", async () => {
    const undrawable = JSON.stringify({
      question: [{ type: "text", text: "$\\undrawable{x}$", box: null, caption: null }],
    });
    const { reader: fast, calls } = reader(async () => undrawable);
    const images = picture();
    expect(await fast.transcription(images)).toBeNull();
    expect(await fast.cachedTranscription(images)).toBeNull();
    expect(calls.value).toBe(1);
    const ahead = picture();
    await fast.store(transcriptionFromContent(undrawable)!, ahead);
    expect(await fast.cachedTranscription(ahead)).toBeNull();
    expect(await fast.read(picture(), () => null)).toBeNull();
  });

  it("reads a question once however often it is opened, and keeps it on disk", async () => {
    const files = memoryFiles();
    const { reader: fast, calls } = reader(async () => fastReply, files);
    const images = picture();
    for (let round = 0; round < 3; round += 1) expect(await fast.read(images, () => null)).not.toBeNull();
    expect(calls.value).toBe(1);
    // A new launch: memory is gone, the saved reading is not.
    const again = reader(async () => fastReply, files);
    expect(await again.reader.transcription(images)).not.toBeNull();
    expect(again.calls.value).toBe(0);
    // Another picture is another question.
    await fast.transcription(picture());
    expect(calls.value).toBe(2);
  });

  it("shares one call between two openings at once", async () => {
    const { reader: fast, calls } = reader(async () => {
      await sleep(50);
      return fastReply;
    });
    const images = picture();
    const both = await Promise.all([fast.transcription(images), fast.transcription(images)]);
    expect(both.every((found) => found !== null && Transcriptions.isUsable(found))).toBe(true);
    expect(calls.value).toBe(1);
  });

  it("doesn't repeat a failed call for the same question", async () => {
    const { reader: fast, calls } = reader(async () => {
      throw new Error("offline");
    });
    const images = picture();
    for (let round = 0; round < 3; round += 1) expect(await fast.transcription(images)).toBeNull();
    expect(calls.value).toBe(1);
  });

  it("still lets a click ask after a reading ahead failed", async () => {
    let offline = true;
    const { reader: fast, calls } = reader(async () => {
      if (offline) throw new Error("offline");
      return fastReply;
    });
    const images = picture();
    await fast.transcription(images, true);
    expect(calls.value).toBe(1);
    // Read ahead again: not asked.
    await fast.prefetch([images]);
    await fast.transcription(images, true);
    expect(calls.value).toBe(1);
    // The click asks once, and its reading is kept for the next.
    offline = false;
    expect(await fast.transcription(images)).not.toBeNull();
    expect(await fast.cachedTranscription(images)).not.toBeNull();
    expect(calls.value).toBe(2);
  });

  it("reads only the part whose label it carries", () => {
    const stem = { type: "text", text: "3. Considere a função f definida por", box: [0, 0, 1000, 300], caption: null };
    const three = transcriptionFromContent(
      JSON.stringify({
        question: [
          stem,
          { type: "text", text: "(iii) Averigue a existência de extremos locais.", box: null, caption: null },
        ],
      }),
    )!;
    const two = transcriptionFromContent(
      JSON.stringify({
        question: [stem, { type: "text", text: "(ii) A função f é diferenciável?", box: null, caption: null }],
      }),
    )!;
    expect([...Transcriptions.partLabels(three)]).toEqual(["iii"]);
    expect(Transcriptions.isOf(two, "ii")).toBe(true);
    expect(Transcriptions.isOf(three, "ii")).toBe(false);
    expect(Transcriptions.isOf(three, null)).toBe(true);
    const text = (value: string): QuestionTranscription => ({
      blocks: [{ type: "text", text: value, box: null, caption: null }],
    });
    expect(Transcriptions.isOf({ blocks: [...two.blocks, ...text("(iii) Averigue.").blocks] }, "ii")).toBe(false);
    expect(Transcriptions.isOf(text("A função f é diferenciável?"), "ii")).toBe(false);
    expect([...Transcriptions.partLabels(text("3(ii) Determine f'."))]).toEqual(["ii"]);
    expect([...Transcriptions.partLabels(text("ii) Determine f'."))]).toEqual(["ii"]);
    expect(Transcriptions.partLabels(text("f (x) = x, se x > 0\nA) 2\nUse o resultado de (i).")).size).toBe(0);
    expect(Transcriptions.part("3(ii)", "3")).toBe("ii");
    expect(Transcriptions.part("3", "3")).toBeNull();
  });

  it("asks once more for a reading of another part and keeps the right one", async () => {
    const readsThree = JSON.stringify({
      question: [{ type: "text", text: "(iii) Averigue.", box: null, caption: null }],
    });
    const readsTwo = JSON.stringify({
      question: [{ type: "text", text: "(ii) Determine.", box: null, caption: null }],
    });
    let round = 0;
    const { reader: fast, calls } = reader(async () => ((round += 1) === 1 ? readsThree : readsTwo));
    const images = picture();
    const found = await fast.accepted(images, (reading) => Transcriptions.isOf(reading, "ii"));
    expect([...Transcriptions.partLabels(found!)]).toEqual(["ii"]);
    expect(calls.value).toBe(2);
    // The accepted retry is saved in place of the reading set aside.
    expect([...Transcriptions.partLabels((await fast.transcription(images))!)]).toEqual(["ii"]);
    expect(calls.value).toBe(2);
    // Another part twice is nothing.
    const { reader: wrong, calls: wrongCalls } = reader(async () => readsThree);
    expect(await wrong.accepted(picture(), (reading) => Transcriptions.isOf(reading, "ii"))).toBeNull();
    expect(wrongCalls.value).toBe(2);
  });

  // The Mac's aQuestionSetAsideTwiceIsNotAskedForAgainOnTheNextClick @ 5701363.
  it("does not ask again for a question set aside twice", async () => {
    const readsThree = JSON.stringify({
      question: [{ type: "text", text: "(iii) Averigue.", box: null, caption: null }],
    });
    const { reader: fast, calls } = reader(async () => readsThree);
    const images = picture();
    const ofTwo = (reading: QuestionTranscription) => Transcriptions.isOf(reading, "ii");
    expect(await fast.accepted(images, ofTwo)).toBeNull();
    expect(calls.value).toBe(2);
    // Clicked again (and again): the saved reading is checked, and no third reading is paid for.
    expect(await fast.accepted(images, ofTwo)).toBeNull();
    expect(await fast.accepted(images, ofTwo)).toBeNull();
    expect(calls.value).toBe(2);
    // A check the saved reading passes still gets it.
    expect(await fast.accepted(images, () => true)).not.toBeNull();
    expect(calls.value).toBe(2);
  });

  // CDI sheet 1(f) came back as «rac{rac{x}{x+1}}{x-1}»: \f is a JSON escape (@ 5701363).
  it("keeps a LaTeX command written with one backslash", () => {
    const reply = String.raw`{"question":[{"type":"formula","text":"\frac{\frac{x}{x+1}}{x-1} \times 2 \neq \theta","box":null,"caption":null}]}`;
    const found = transcriptionFromContent(reply)!;
    expect(found.blocks[0]!.text).toBe(String.raw`\frac{\frac{x}{x+1}}{x-1} \times 2 \neq \theta`);
    // Already escaped, or a real escape before a word: left alone.
    expect(withLatexEscapesRepaired(String.raw`"\\frac{1}{2}"`)).toBe(String.raw`"\\frac{1}{2}"`);
    expect(withLatexEscapesRepaired(String.raw`"a\nb"`)).toBe(String.raw`"a\nb"`);
    expect(withLatexEscapesRepaired(String.raw`"\frame"`)).toBe(String.raw`"\frame"`);
  });

  it("keeps the numbers the computer read, or asks once more", async () => {
    const stemOnly = JSON.stringify({
      question: [{ type: "text", text: "Calcula no circuito (fast).", box: null, caption: null }],
    });
    let round = 0;
    const { reader: fast, calls } = reader(async () => ((round += 1) === 1 ? stemOnly : fastReply));
    const found = await fast.read(picture(), (reading) => Transcriptions.rejection(reading, null, ocr));
    expect(Transcriptions.plainText(found!)).toContain("12");
    expect(calls.value).toBe(2);
  });

  it("reads the reply as soon as its question array closes", async () => {
    const closed = '{"question":[{"type":"text","text":"Calcula 12.","box":null,"caption":null}]';
    expect(closedQuestion('{"question":[{"type":"text","text":"Calcula')).toBeNull();
    expect(closedQuestion('{"question":[{"type":"text","text":"Calcula 12.","box":[1,2,3,4]')).toBeNull();
    expect(closedQuestion('{"question":[{"type":"text","text":"Calcula 12.","box":null,"caption":null}')).toBeNull();
    expect(closedQuestion(closed)).not.toBeNull();
    const start = Date.now();
    const content = await firstWholeQuestion(async (onContent) => {
      onContent(closed);
      await sleep(1500);
      return closed + "}";
    });
    expect(Date.now() - start).toBeLessThan(1000);
    expect(Transcriptions.plainText(transcriptionFromContent(content)!)).toBe("Calcula 12.");
  });

  it("reads a page ahead two at a time, once each, and a click joins it", async () => {
    let running = 0;
    let most = 0;
    const { reader: fast, calls } = reader(async () => {
      running += 1;
      most = Math.max(most, running);
      await sleep(60);
      running -= 1;
      return fastReply;
    });
    const [a, b, c] = [picture(), picture(), picture()];
    const ahead = fast.prefetch([a, b, c, a]);
    await sleep(20);
    expect(await fast.read(a, () => null)).not.toBeNull();
    await ahead;
    expect(calls.value).toBe(3);
    expect(most).toBeLessThanOrEqual(FastTranscription.prefetchWidth);
    for (const images of [a, b, c]) expect(await fast.transcription(images)).not.toBeNull();
    await fast.prefetch([a, b, c]);
    expect(calls.value).toBe(3);
  });

  it("gives up by the clock: no word in time, or the whole limit", async () => {
    expect(FastDeadline.expired(7, false, 12, 6)).toBe(true);
    expect(FastDeadline.expired(7, true, 12, 6)).toBe(false);
    expect(FastDeadline.expired(12, true, 12, 6)).toBe(true);
    expect(FastDeadline.expired(5, false, 12, null)).toBe(false);
    let aborted = false;
    await expect(
      FastDeadline.run(
        0.05,
        null,
        (_, signal) =>
          new Promise<string>((resolve) => {
            signal.addEventListener("abort", () => (aborted = true));
            setTimeout(() => resolve("late"), 1000);
          }),
        { tick: 0.01 },
      ),
    ).rejects.toThrow();
    expect(aborted).toBe(true);
    expect(FastTranscriptionReader.placeholderGivesWay(12, false)).toBe(true);
    expect(FastTranscriptionReader.placeholderGivesWay(1, true)).toBe(true);
    expect(FastTranscriptionReader.placeholderGivesWay(1, false)).toBe(false);
  });
});

describe("a reading that drops a formula", () => {
  it("is not shown: the crop stays", () => {
    const dropped = {
      blocks: [
        { type: "text", text: "2. Seja $f$ a função, de domínio $R$, definida por", box: null, caption: null },
        { type: "formula", text: null, box: null, caption: null },
        { type: "text", text: "2.2. Estude a função f.", box: null, caption: null },
      ],
    } as unknown as QuestionTranscription;
    expect(Transcriptions.dropsFormula(dropped)).toBe(true);
    expect(Transcriptions.rejection(dropped, null, null)).toBe("dropsFormula");
    const kept = {
      blocks: [{ type: "formula", text: "f(x) = x^2", box: null, caption: null }],
    } as unknown as QuestionTranscription;
    expect(Transcriptions.rejection(kept, null, null)).toBeNull();
  });
});

describe("a reading that loses a digit of an exponent (MatA 2026 11, live test 2026-11-24)", () => {
  // The computer's reading of the picture, line by line, as Windows OCR gave it.
  const ocr = [
    "11. Resolva este item sem recorrer à calculadora.",
    "+ i37",
    "Considere, em C , conjunto dos números complexos, o número w =",
    "2e 6",
    "Determine as soluções da equação z2 = w .",
    "Apresente as soluções na forma a + bi , com a, b e R .",
  ].join("\n");
  const reading = (exponent: string) =>
    ({
      blocks: [
        { type: "text", text: "11. Resolva este item sem recorrer à calculadora.", box: null, caption: null },
        {
          type: "text",
          text: `Considere, em $\\mathbb{C}$, o número $w = \\frac{-\\sqrt{3}+i^${exponent}}{2e^{i(-\\frac{5\\pi}{6})}}$.`,
          box: null,
          caption: null,
        },
        { type: "text", text: "Determine as soluções da equação $z^2 = w$.", box: null, caption: null },
      ],
    }) as unknown as QuestionTranscription;

  it("is not shown: «i³» for «i³⁷»", () => {
    expect(Transcriptions.rejection(reading("3"), null, ocr)).toBe("droppedExponent 37");
  });

  it("is shown when it keeps the exponent", () => {
    expect(Transcriptions.rejection(reading("{37}"), null, ocr)).toBeNull();
  });
});

describe("the fast model's timings", () => {
  // A stand-in client: streams the reply in two pieces, or fails with a provider's 503 first.
  const fakeClient = (served: string, failsFirst: boolean, calls: { count: number }) =>
    ({
      complete: async (request: { onContent?: (content: string) => void }) => {
        calls.count += 1;
        if (failsFirst && calls.count === 1) throw new ModelError({ kind: "http", status: 503, message: "busy" });
        request.onContent?.(fastReply.slice(0, 20));
        request.onContent?.(fastReply);
        return { content: fastReply, cost: 0, served, provider: "SomeHost" };
      },
    }) as unknown as ModelClient;

  const timedReader = (failsFirst: boolean) => {
    const calls = { count: 0 };
    const timings: FastTiming[] = [];
    const reader = new FastTranscriptionReader({
      cache: new DiskCache<QuestionTranscription>("fast-questions.json", 200, memoryFiles()),
      isAvailable: () => true,
      client: ({ sortsByLatency }) => fakeClient(sortsByLatency ? "quick/model" : "any/model", failsFirst, calls),
      timing: (entry) => timings.push(entry),
    });
    return { reader, timings };
  };
  const picture = () => [new TextEncoder().encode(`picture-${Math.random()}`)];

  it("records the first word, the end, the model and the provider, and never the question", async () => {
    const { reader, timings } = timedReader(false);
    expect(await reader.transcription(picture())).not.toBeNull();
    expect(timings).toHaveLength(1);
    const [timing] = timings;
    expect(timing).toMatchObject({ route: "quickest", outcome: "reply", served: "quick/model", provider: "SomeHost" });
    expect(timing!.firstWord).not.toBeNull();
    expect(timing!.end).toBeGreaterThanOrEqual(timing!.firstWord!);
    expect(JSON.stringify(timing)).not.toContain("circuito");
  });

  it("lets a slow first provider finish, with another beside it, and keeps the first to answer", async () => {
    vi.useFakeTimers();
    try {
      const read = async (quickest: number, any: number) => {
        vi.clearAllTimers();
        const timings: FastTiming[] = [];
        const reader = new FastTranscriptionReader({
          cache: new DiskCache<QuestionTranscription>("fast-questions.json", 200, memoryFiles()),
          isAvailable: () => true,
          now: () => Date.now() / 1000,
          client: ({ sortsByLatency }) =>
            ({
              complete: (request: { signal?: AbortSignal }) =>
                new Promise((resolve, reject) => {
                  request.signal?.addEventListener("abort", () => reject(new Error("stopped")));
                  const served = sortsByLatency ? "quick/model" : "any/model";
                  setTimeout(
                    () => resolve({ content: fastReply, cost: 0, served, provider: "SomeHost" }),
                    (sortsByLatency ? quickest : any) * 1000,
                  );
                }),
            }) as unknown as ModelClient,
          timing: (entry) => timings.push(entry),
        });
        let found: QuestionTranscription | null | undefined;
        void reader.transcription(picture()).then((value) => (found = value));
        // The key is a digest, computed outside the fake clock.
        await vi.waitFor(() => expect(vi.getTimerCount()).toBeGreaterThan(0));
        await vi.advanceTimersByTimeAsync(25_000);
        return { found, replies: timings.filter((each) => each.outcome === "reply").map((each) => each.served) };
      };
      // 8 s to answer: given up at 6 s before, and asked again from the start.
      const slow = await read(8, 9);
      expect(slow.found).not.toBeNull();
      expect(slow.replies).toEqual(["quick/model"]);
      const stuck = await read(60, 3);
      expect(stuck.found).not.toBeNull();
      expect(stuck.replies).toEqual(["any/model"]);
      expect((await read(60, 60)).found).toBeNull();
    } finally {
      vi.useRealTimers();
    }
  });

  it("records the busy provider and the retry with any provider apart", async () => {
    const { reader, timings } = timedReader(true);
    expect(await reader.transcription(picture())).not.toBeNull();
    expect(timings.map((each) => [each.route, each.outcome])).toEqual([
      ["quickest", "error"],
      ["any", "reply"],
    ]);
    expect(timings[0]!.firstWord).toBeNull();
    expect(timings[1]!.served).toBe("any/model");
  });
});

describe("a reading set aside", () => {
  it("is logged by its check's name only", async () => {
    const checks: string[] = [];
    const reader = new FastTranscriptionReader({
      cache: new DiskCache<QuestionTranscription>("fast-questions.json", 200, memoryFiles()),
      isAvailable: () => true,
      client: () => {
        throw new Error("no network in tests");
      },
      fetcher: async () => fastReply,
      setAside: (check) => checks.push(check),
    });
    const picture = [new TextEncoder().encode(`picture-${Math.random()}`)];
    expect(await reader.read(picture, () => "agrees(withReading:), missing 12 30 of 12 30 4 7")).toBeNull();
    expect(checks.length).toBeGreaterThan(0);
    expect(checks.every((check) => check === "agrees")).toBe(true);
  });
});

describe("a reply that can't be kept", () => {
  it("is logged as unreadable, or by the commands of the maths that can't be drawn", async () => {
    const checks: string[] = [];
    const reader = (reply: string, untypeset: string | null) =>
      new FastTranscriptionReader({
        cache: new DiskCache<QuestionTranscription>("fast-questions.json", 200, memoryFiles()),
        isAvailable: () => true,
        client: () => {
          throw new Error("no network in tests");
        },
        fetcher: async () => reply,
        untypesetMath: () => untypeset,
        setAside: (check) => checks.push(check),
      });
    const picture = () => [new TextEncoder().encode(`picture-${Math.random()}`)];
    expect(await reader("not json at all", null).transcription(picture())).toBeNull();
    expect(await reader(fastReply, String.raw`\weird{x} + \frac{1}{2} \weird`).transcription(picture())).toBeNull();
    // Words that are no question are asked for once more; maths that can't be drawn is not.
    const unreadable = "unreadable, 15 characters";
    expect(checks).toEqual([unreadable, unreadable, String.raw`untypesetMath \weird \frac`]);
  });

  it("is asked for once more when it has no words, and a page read ahead is not", async () => {
    const empty = JSON.stringify({ question: [{ type: "text", text: null, box: [0, 0, 900, 90], caption: null }] });
    const reader = (replies: string[], checks: string[]) =>
      new FastTranscriptionReader({
        cache: new DiskCache<QuestionTranscription>("fast-questions.json", 200, memoryFiles()),
        isAvailable: () => true,
        client: () => {
          throw new Error("no network in tests");
        },
        fetcher: async () => replies.shift()!,
        setAside: (check) => checks.push(check),
      });
    const picture = () => [new TextEncoder().encode(`picture-${Math.random()}`)];
    const checks: string[] = [];
    const left = [empty, fastReply, fastReply];
    expect((await reader(left, checks).transcription(picture()))?.blocks[0]?.text).toContain("Calcula 12");
    expect(left).toHaveLength(1);
    expect(checks).toEqual(["isUsable, 1 blocks, 0 captions"]);
    const ahead = [empty, fastReply];
    expect(await reader(ahead, []).transcription(picture(), true)).toBeNull();
    expect(ahead).toHaveLength(1);
  });
});

describe("a formula the reading left out", () => {
  const blocks = (...texts: string[]) => ({ blocks: texts.map((text) => decodeBlock({ type: "text", text })) });
  // What the Mac read of Calculus question 3 at two zoom levels, and the reading that was shown without the integral.
  const statement = "3. Determine, usando a mudança de variável, t = eˣ, o valor do integral (4,0)";
  const first = "3. Determine, usando a mudança de variável, t = e*, o valor do integral (4,0)";

  it("is not shown", () => {
    for (const formula of ["2\n4 - 02x - d.x.", "2\n- d.x .\n4 - 22x", "2\nd.x."])
      expect(Transcriptions.rejection(blocks(statement), null, `${first}\n${formula}`)).toBe("missesFormula");
  });

  it("does not set aside a reading that has it, badly as the computer read it", () => {
    const integral = decodeBlock({ type: "formula", text: String.raw`\int_0^{\frac12} \frac{2}{4-e^{2x}} \, dx` });
    const whole = { blocks: [...blocks(statement).blocks, integral] };
    expect(Transcriptions.missesFormula(whole, `${first}\n2\n4 - 02x - d.x.`)).toBe(false);
    const inline = blocks(statement, String.raw`$\int_0^{\frac{1}{2}} \frac{2}{4-e^{2x}} \, dx$`);
    expect(Transcriptions.missesFormula(inline, `${first}\n2\n4 - 22x - d.x.`)).toBe(false);
    const sat = blocks("3", "Which expression is equivalent to $12x^{3}$ − $5x^{3}$ ?", "A) $7x^{6}$");
    expect(Transcriptions.missesFormula(sat, "3\nWhich expression is equivalent to 12x3- - 5x3?\nA) 7x°")).toBe(false);
    expect(Transcriptions.missesFormula(blocks("9.(AE2018) Mostre que"), "* 9.(AE2018)]\nMostre que")).toBe(false);
  });
});

describe("a power written with a raised digit", () => {
  it("counts as the number the computer read", () => {
    const blocks = ["Which expression is equivalent to 12x³ − 5x³ ?", "A) 7x⁶", "B) 17x³", "C) 7x³", "D) 17x⁶"].map(
      (text) => decodeBlock({ type: "text", text }),
    );
    const read = "3\nWhich expression is equivalent to 12x3 - 5x3 ?\nA) 7x6\nB) 17x3\nC) 7x3\nD) 17x6";
    expect(Transcriptions.rejection({ blocks }, null, read)).toBeNull();
    const wrong = { blocks: blocks.map((block) => ({ ...block, text: block.text!.replace(/[³⁶]/gu, "²") })) };
    expect(Transcriptions.agrees(wrong, read)).toBe(false);
  });
});

describe("several formulas on one line", () => {
  it("are a line of text, not one formula", () => {
    const line = String.raw`i) $\frac{e^x}{x^2}$, ii) $\ln(x)$`;
    expect(decodeBlock({ type: "formula", text: line })).toMatchObject({ type: "text", text: line });
    expect(decodeBlock({ type: "formula", text: "$x^2$" })).toMatchObject({ type: "formula", text: "x^2" });
  });
});

describe("a subscript or a power written as code in the prose", () => {
  it("is typeset, and what is already maths or a file name is left as it is", () => {
    const read = (text: string) =>
      transcriptionFromContent(JSON.stringify({ question: [{ type: "text", text, box: null, caption: null }] }))
        ?.blocks[0]?.text;
    expect(read("a contribuição para a tensão V_[ab].")).toBe("a contribuição para a tensão $V_{ab}$.");
    expect(read("a tensão V_{ab} e $R_{1}$")).toBe("a tensão $V_{ab}$ e $R_{1}$");
    expect(read("equivalent to 12x^3 − 5x^3 ?")).toBe("equivalent to $12x^{3}$ − $5x^{3}$ ?");
    expect(read("A) 7x^6")).toBe("A) $7x^{6}$");
    expect(read("2,5 × 10^{-3} %")).toBe("2,5 × $10^{-3}$ %");
    expect(read("o ficheiro dados_[1].txt e x[1]")).toBe("o ficheiro dados_[1].txt e x[1]");
  });
});

describe("a formula block wrapped in maths delimiters", () => {
  const r = String.raw;
  it("loses the one pair round all of it", () => {
    const cases = r`f(x) = \begin{cases} 4 & \text{se } x \le 3 \\ 1 & \text{se } x > 3 \end{cases}`;
    for (const wrapped of [
      `$${cases}$`,
      `$$${cases}$$`,
      r`\[` + cases + r`\]`,
      r`\(` + cases + r`\)`,
      ` $ ${cases} $ `,
    ])
      expect(formulaWithoutDelimiters(wrapped), wrapped).toBe(cases);
    expect(decodeBlock({ type: "formula", text: `$${cases}$`, box: null, caption: null }).text).toBe(cases);
  });

  it("keeps two pieces, a bare formula and a text line as they are", () => {
    for (const latex of [r`$a$ = $b$`, r`\(a\) + \(b\)`, r`x^2 + 1`, "$", r`\$5`])
      expect(formulaWithoutDelimiters(latex), latex).toBe(latex);
    expect(decodeBlock({ type: "text", text: "$x$", box: null, caption: null }).text).toBe("$x$");
  });
});
