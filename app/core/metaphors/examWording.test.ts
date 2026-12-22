import { candidateBlock } from "./metaphorPrompt";
import { describe, expect, it } from "vitest";
import questions from "./fixtures/examWording.json";
import { MetaphorCatalog } from "./catalog";
import { agrees, invariantFailure } from "./invariants";
import { contradicted, illustration, isBarbara, turns } from "./illustration";
import { initial } from "./spec";
import ohm from "./fixtures/parallel-ohm.lesson.json";
import { grounded } from "./binding";
import { declaration, validate } from "./metaphorLesson";
import { moment } from "./metaphorScript";
import { MascotLessons } from "../lesson/mascotLesson";
import { requested } from "./intent";
import { launched } from "./integrated";
import { MetaphorSelector } from "./selection";
import { ModelRouting } from "../ai/modelRouting";
import { VoiceDoubt } from "../lesson/voiceDoubt";
import { LessonRequests } from "../lesson/mascotLessonProvider";

const offered = (question: string, subject: string, doubt: string | null) =>
  MetaphorSelector.candidates({
    question,
    work: "",
    area: ModelRouting.area(subject as never),
    subject: subject as never,
    doubt,
  }).map((s) => s.id);

describe("the way exams word a topic", () => {
  it("has a question for every scene the app offers", () =>
    expect(questions.map((q) => q.id).sort()).toEqual([...launched].sort()));

  // House and river belong to reading subjects, where a scene only comes when it is asked for.
  const silent = ["house-argumentative-text", "river-causes-history"];
  it.each(questions.map((q) => [q.id, q] as const))("offers %s", (id, { q, subject }) => {
    expect(offered(q, subject, "Dá-me uma analogia para eu perceber isto")).toContain(id);
    expect(offered(q, subject, null).includes(id)).toBe(!silent.includes(id));
  });

  it("does not take a neglected air resistance for the topic", () => {
    const two = questions.find((q) => q.id === "two-balls-drop")!;
    const text = two.q + " Despreze a resistência do ar.";
    expect(offered(text, two.subject, null)).toContain("two-balls-drop");
    expect(offered(text, two.subject, null)).not.toContain("water-circuit");
  });
});

describe("asking for an analogy", () => {
  it.each([
    "Dá-me uma analogia",
    "tens analogias para isto?",
    "explica com uma metáfora",
    "compara isto com uma coisa do dia a dia",
    "mostra-me isto em 3D",
    "é como se fosse o quê?",
    "Can you give me an analogy?",
  ])("hears «%s»", (words) => expect(requested(words)).toBe(true));
  it.each(["não percebi o passo 2", "compara os dois resultados", "compara os gráficos", "qual é a resposta?"])(
    "does not hear it in «%s»",
    (words) => expect(requested(words)).toBe(false),
  );

  it("keeps the student's words and holds the answer back before the solution is open", () => {
    const idea = VoiceDoubt.idea(" Dá-me uma analogia ");
    expect(idea.startsWith("Dá-me uma analogia\n")).toBe(true);
    expect(idea).toContain("Never say, compute, point at or hint at the answer");
    expect(requested(idea)).toBe(true);
  });

  it("asks the stronger model only when an offered scene was asked for and none came", () => {
    const scene = MetaphorCatalog.byId("water-circuit")!;
    const miss = (doubt: string | null, metaphors: unknown[], playable: boolean) =>
      LessonRequests.missesScene({ doubt, metaphors } as never, { review: { playable } } as never);
    expect(miss("Dá-me uma analogia", [scene], false)).toBe(true);
    expect(miss("Dá-me uma analogia", [scene], true)).toBe(false);
    expect(miss("Dá-me uma analogia", [], false)).toBe(false);
    expect(miss(null, [scene], false)).toBe(false);
  });
});

describe("a scene as a picture, with no numbers", () => {
  const draw = (id: string, question: string, variant?: string, values = {}, work = "") => {
    const spec = MetaphorCatalog.byId(id)!;
    return illustration(spec, variant ?? spec.variants[0]!, values, question, work);
  };
  it("draws what the exercise says, not what the model said", () => {
    expect(draw("water-circuit", "Duas resistências R1 e R2 em paralelo", "series2")?.variant).toBe("parallel2");
    expect(draw("water-circuit", "Três resistências R1, R2 e R3 em série", "parallel2")?.variant).toBe("series3");
    expect(draw("duck-doppler", "A ambulância afasta-se do peão", "towards")?.variant).toBe("away");
    expect(draw("duck-doppler", "A ambulância aproxima-se do peão", "away")?.variant).toBe("towards");
    expect(draw("bike-wheel-valve", "α pertence ao segundo quadrante")?.values.angle).toBe(127);
    expect(draw("marble-bag", "Um saco tem 5 bolas azuis e 3 verdes. Tiram-se duas sem reposição.")).toMatchObject({
      variant: "remove",
      values: { total: 8 },
    });
  });
  it("carries no result of its own, and points at the column asked for", () => {
    const thrown = draw("galton-board", "Lança-se uma moeda 8 vezes. Probabilidade de sair face exatamente 5 vezes?");
    expect(thrown).toMatchObject({ pictured: true, values: { n: 8, k: 5 } });
    expect(draw("galton-board", "Lança-se uma moeda 8 vezes.")?.values.k).toBe(4);
  });
  it("knows a step-up transformer from a step-down one", () => {
    const text = "Um transformador tem 1000 espiras no primário e 50 espiras no secundário.";
    expect(turns(text)).toEqual([1000, 50]);
    expect(draw("gears-transformer", text)?.values).toMatchObject({ Np: 100, Ns: 50 });
    expect(draw("gears-transformer", text.replace("1000", "20"))?.values).toMatchObject({ Np: 50, Ns: 100 });
    expect(draw("gears-transformer", "Um transformador ideal.")).toBeNull();
    const wheels = (Np: number, Ns: number) => {
      const spec = MetaphorCatalog.byId("gears-transformer")!;
      const { parts } = spec.simulate(initial(spec, "standard", { Np, Ns }), "turn", 1.5);
      return [parts.drive!.scale![0], parts.driven!.scale![0]] as const;
    };
    // The side with more turns is the larger wheel.
    expect(wheels(1000, 50)[0]).toBeGreaterThan(wheels(1000, 50)[1]);
    expect(wheels(50, 1000)[0]).toBeLessThan(wheels(50, 1000)[1]);
  });
  it("shows nested sets only for a syllogism that chains", () => {
    expect(
      isBarbara(
        "Todos os filósofos são curiosos. Todos os estoicos são filósofos. Logo, todos os estoicos são curiosos.",
      ),
    ).toBe(true);
    expect(isBarbara("Todos os cães são animais. Todos os gatos são animais. Logo, todos os gatos são cães.")).toBe(
      false,
    );
  });
  it.each([
    ["bucket-rate", "O tanque esvazia a 5 L/min"],
    ["two-balls-drop", "Um projétil é lançado com um ângulo de 30°"],
    ["doubling-jar", "A massa reduz-se a metade a cada 8 dias"],
    ["newspaper-pile-strata", "A série de estratos está invertida por uma dobra"],
    ["speedometer-odometer", "O carro trava e a velocidade diminui"],
    ["water-circuit", "Resistências R1, R2, R3 e R4 em paralelo"],
    ["galton-board", "Lança-se uma moeda 40 vezes"],
    ["full-bus-saturation", "Calcule a concentração da solução"],
  ])("does not draw %s when it would be false: «%s»", (id, question) => expect(draw(id, question)).toBeNull());
  it("never draws over a contradiction with the solution, nor a scene that was not launched", () => {
    expect(contradicted("Solution mismatch")).toBe(true);
    expect(contradicted("Negative volume")).toBe(true);
    expect(contradicted("Incomplete rate model")).toBe(false);
    const other = MetaphorCatalog.all().find((s) => !launched.includes(s.id))!;
    expect(illustration(other, other.variants[0]!, {}, "", "")).toBeNull();
  });
});

describe("comparing with the written solution", () => {
  const spring = MetaphorCatalog.byId("spring-mass")!;
  const failure = (work: string) => invariantFailure(spring, { m: 0.5, k: 200, amplitude: 0.1 }, "standard", work);
  it("reads the result of a line, not the first number of its formula", () => {
    expect(failure("T = 2π √(m/k)\nT = 2π √(0,50/200) = 0,31 s")).toBeNull();
    expect(failure("T = 2π √(0,50/200) = 0,62 s")).toBe("Solution mismatch: period");
    expect(failure("T = 2π √(m/k)\nω = 20 rad/s")).toBeNull();
    expect(failure("T = 0,62 s")).toBe("Solution mismatch: period");
  });
  it("accepts a rounded value and still refuses a wrong one", () => {
    expect(agrees("0.31", 0.31416)).toBe(true);
    expect(agrees("0.32", 0.31416)).toBe(false);
    expect(agrees("0.3", 0.36)).toBe(false);
    expect(agrees("2", 2.4)).toBe(false);
    expect(agrees("1.2e5", 124650)).toBe(true);
  });
});

it("writes no result while the solution is not open", () => {
  const questionText =
    "Duas resistências, R₁ = 6 Ω e R₂ = 3 Ω, estão ligadas em paralelo a uma pilha de 12 V. Determine a corrente fornecida pela pilha.";
  const play = (work: string | null) => {
    const ctx = {
      questionText,
      work,
      language: "pt" as const,
      metaphors: MetaphorSelector.scored({ question: questionText, work: "" }),
    };
    const lesson = validate(ctx, MascotLessons.decode(JSON.stringify(ohm)));
    return lesson.beats.flatMap((beat) => moment(lesson.review, beat, null) ?? []);
  };
  expect(play("Answer: 6 A").at(-1)!.state).not.toHaveProperty("pictured");
  const held = play(null);
  expect(held.length).toBeGreaterThanOrEqual(3);
  for (const m of held) expect(m.state).toMatchObject({ pictured: true, readouts: {} });
});

it("reads a value quoted with or without its unit, and a name copied with it", () => {
  const { params } = MetaphorCatalog.byId("two-balls-drop")!;
  const read = (value: number, symbol: string, unit: string, page: string) =>
    grounded({ param: "h", value, unit, symbol }, params.h!, page);
  const page = "Uma bola cai de uma mesa com 0,80 m de altura.";
  expect(read(0.8, "0,80 m", "m", page)).toBe(true);
  expect(read(0.8, "0,80", "m", page)).toBe(true);
  expect(read(0.8, "0,80", "metros", page.replace("0,80 m", "0,80 metros"))).toBe(true);
  // Another number, another unit, or a number with no unit declared or printed is not confirmed.
  expect(read(0.9, "0,90", "m", page)).toBe(false);
  expect(read(0.8, "0,80", "m", page.replace("0,80 m", "0,80 kg"))).toBe(false);
  expect(read(0.8, "0,80", "m", page.replace("0,80 m", "0,80"))).toBe(false);
  // A tank in litres is not drawn with numbers in cubic metres.
  const { q } = questions.find((x) => x.id === "bucket-rate")!;
  expect(
    grounded(
      { param: "inflow", value: 15, unit: "L/min", symbol: "15" },
      MetaphorCatalog.byId("bucket-rate")!.params.inflow!,
      q,
    ),
  ).toBe(false);
  expect(
    declaration({ bindings: [{ param: "source(m/s)", value: 30, unit: "m/s", symbol: "30 m/s" }] }).bindings[0]!.param,
  ).toBe("source");
});

it("tells the model what each launched scene's movement means", () => {
  for (const { id } of questions) expect(candidateBlock(id), id).toMatch(/\nmeans .{30,}/);
  expect(questions).toHaveLength(25);
});
