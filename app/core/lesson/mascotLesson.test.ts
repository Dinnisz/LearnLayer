// MascotLessonTests.swift, the decoding and guard cases: what the app accepts from the model before it plays a lesson.

import { describe, expect, it } from "vitest";
import { MascotLessonPromptV15 as MascotLessonPrompt, MascotLessonPromptV14 } from "./mascotLessonPrompt";
import {
  CalcCheck,
  LessonStream,
  MascotLessons,
  RepeatGuard,
  type LessonBeat,
  type MascotLesson,
} from "./mascotLesson";

const reply = `Here you go:
{"beats":[
  {"kind":"wrong","say":"Quase toda a gente pensa que a corrente se divide ao meio.","show":[{"op":"crossOut","option":"C","quote":null,"box":null,"note":null},{"op":"zoom","option":"C","quote":null,"box":null,"note":null}],"calc":null,"check":null},
  {"kind":"explain","say":"Imagina dois canos lado a lado.","show":[{"op":"wiggle","option":null,"quote":"12 V","box":null,"note":null}],"calc":null,"check":null},
  {"kind":"play","say":"Com números pequenos fica claro.","show":[],"calc":{"line":"6 ÷ 2 = 4 A","fly":"12 V"},"check":null},
  {"kind":"play","say":"Agora com a fonte a doze volts.","show":[],"calc":{"line":"12 ÷ 3 = 4 A","fly":null},"check":null},
  {"kind":"check","say":"Antes de continuarmos, diz-me:","show":[],"calc":null,"check":{"ask":"Mais resistência dá mais corrente?","options":["Sim","Não"],"correct":1,"right":"Isso mesmo.","wrong":"Não, dá menos."}},
  {"kind":"explain","say":"Por isso a resposta é a B.","show":[{"op":"circle","option":"B","quote":null,"box":null,"note":null}],"calc":null,"check":null}
],
"summary":{"say":"Mais resistência, menos corrente.","key":"menos corrente"}}`;

const beat = (say: string, extra: Partial<LessonBeat> = {}): LessonBeat => ({
  kind: "explain",
  say,
  show: [],
  ...extra,
});
const lesson = (beats: LessonBeat[], summary: MascotLesson["summary"] = null): MascotLesson => ({ beats, summary });

describe("MascotLesson", () => {
  it("is read from the model's reply even with words around it", () => {
    const read = MascotLessons.decode(reply);
    expect(read.beats).toHaveLength(6);
    expect(read.beats[0]!.show.map((show) => show.op)).toEqual(["crossOut", "zoom"]);
    expect(read.summary?.key).toBe("menos corrente");
    expect(() => MascotLessons.decode("no json here")).toThrow();
    expect(() => MascotLessons.decode('{"beats":[{"say":"  "}],"summary":null}')).toThrow();
  });

  it("drops what it cannot draw or trust", () => {
    const read = MascotLessons.sanitized(MascotLessons.decode(reply));
    // "wiggle" is not a verb the app draws.
    expect(read.beats[1]!.show).toEqual([]);
    // 6 ÷ 2 is not 4: the line is not shown. 12 ÷ 3 = 4 is.
    expect(read.beats[2]!.calc).toBeNull();
    expect(read.beats[3]!.calc?.line).toBe("12 ÷ 3 = 4 A");
  });

  it("never stops the lesson to quiz the student (Dinis, 2026-12-07)", () => {
    const read = MascotLessons.sanitized(MascotLessons.decode(reply));
    // The check and its lead-in («Antes de continuarmos, diz-me:») are gone; the lesson goes straight on.
    expect(read.beats.every((item) => !item.check && item.kind !== "check")).toBe(true);
    expect(read.beats.map((item) => item.say)).not.toContain("Antes de continuarmos, diz-me:");
    expect(read.beats.at(-1)!.say).toBe("Por isso a resposta é a B.");
    // A check on a beat that also teaches: the beat stays, without the question.
    const teaching = MascotLessons.decode(reply);
    teaching.beats[4]!.say = "A corrente diminui quando a resistência aumenta.";
    teaching.beats[4]!.show = [{ ...teaching.beats[0]!.show[0]! }];
    const kept = MascotLessons.sanitized(teaching).beats.find((item) => item.say.startsWith("A corrente diminui"));
    expect(kept?.check).toBeNull();
    expect(kept?.kind).toBe("explain");
  });

  it("keeps the closing key only when it is in the closing sentence", () => {
    const read = MascotLessons.sanitized(lesson([beat("Olá.")], { say: "A ideia é simples.", key: "outra coisa" }));
    expect(read.summary?.key).toBeNull();
  });

  it("drops a beat that retells the solution", () => {
    const solution = [
      "Associamos as resistências em paralelo e calculamos a resistência equivalente total do circuito",
    ];
    const retold = "Associamos as resistências em paralelo e calculamos a resistência equivalente do circuito";
    expect(RepeatGuard.overlap(retold, solution)).toBeGreaterThan(RepeatGuard.limit);
    expect(
      RepeatGuard.overlap("Imagina dois canos lado a lado, a água escolhe o caminho mais fácil.", solution),
    ).toBeLessThan(0.3);
    const read = MascotLessons.sanitized(
      lesson([
        beat(retold),
        beat("Imagina dois canos lado a lado, a água escolhe o caminho mais fácil."),
        beat("Se uma das resistências fosse zero, a corrente fugia toda por ali."),
        beat("Por isso o total é sempre menor do que a mais pequena."),
      ]),
      { solutionTexts: solution },
    );
    expect(read.beats).toHaveLength(3);
    expect(read.beats.some((item) => item.say === retold)).toBe(false);
  });

  it("checks a calculation before it is shown", () => {
    expect(CalcCheck.isSound("6 ÷ 2 = 3 A")).toBe(true);
    expect(CalcCheck.isSound("I = 12 / 4 = 3 A")).toBe(true);
    expect(CalcCheck.isSound("2 × (3 + 1) = 8")).toBe(true);
    expect(CalcCheck.isSound("1,5 + 1,5 = 3 kΩ")).toBe(true);
    expect(CalcCheck.isSound("6 ÷ 2 = 4 A")).toBe(false);
    expect(CalcCheck.isSound("2 + 2 = 5")).toBe(false);
    expect(CalcCheck.isSound("R = 2 Ω")).toBe(true);
  });

  it("lets the streamed guards keep what the whole lesson keeps", () => {
    const raw = MascotLessons.decode(reply);
    for (const texts of [[], ["Quase toda a gente pensa que a corrente se divide ao meio."]]) {
      for (const count of [2, 4, 5, 6]) {
        const whole = lesson(raw.beats.slice(0, count), raw.summary);
        const stream = new LessonStream(texts);
        const streamed = [...whole.beats.flatMap((item) => stream.add(item)), ...stream.finish()];
        expect(streamed, `${count} beats, solution ${texts.length}`).toEqual(
          MascotLessons.sanitized(whole, { solutionTexts: texts }).beats,
        );
      }
    }
    // A plain first beat is let through at once, before the rest has arrived.
    expect(new LessonStream(["outra coisa"]).add(raw.beats[0]!)).toHaveLength(1);
  });

  it("doesn't drop a beat about a step for sharing words with it", () => {
    const solution = [
      "Substituir valores: usam-se as percentagens como massas relativas e as massas molares do hidrogénio e do oxigénio.",
    ];
    const line = "Usam-se as percentagens como massas relativas e as massas molares do hidrogénio e do oxigénio.";
    const pointing = beat(line, { show: [{ op: "highlight", step: 1 }] });
    const others = [0, 1, 2].map((index) => beat(`Outra ideia diferente número ${index} sobre pesos e bolas.`));
    const kept = MascotLessons.sanitized(lesson([pointing, beat(line), ...others]), { solutionTexts: solution });
    expect(kept.beats.some((item) => item.say === line && item.show.length > 0)).toBe(true);
    expect(kept.beats.some((item) => item.say === line && item.show.length === 0)).toBe(false);
  });

  it("never marks the correct option, and an invented unit drops the calculation", () => {
    const wrong = beat("Olha para as duas.", {
      show: [
        { op: "zoom", option: "B" },
        { op: "zoom", option: "C" },
      ],
      calc: { line: "65 ÷ 16 ≈ 4 átomos por grama", fly: null },
    });
    const cleaned = MascotLessons.sanitized(lesson([wrong]), { withholding: "B" });
    expect(cleaned.beats[0]!.show.map((show) => show.option)).toEqual(["C"]);
    expect(cleaned.beats[0]!.calc).toBeNull();
    expect(MascotLessons.sanitized(lesson([wrong])).beats[0]!.show).toHaveLength(2);
  });

  it("cuts a long quote to its first six words", () => {
    const long = "átomos de hidrogénio e o número de átomos de oxigénio";
    const cleaned = MascotLessons.sanitized(lesson([beat("Repara.", { show: [{ op: "zoom", quote: long }] })]));
    expect(cleaned.beats[0]!.show[0]!.quote).toBe("átomos de hidrogénio e o número");
  });

  it("drops beats about options when the question has none, and LaTeX quotes", () => {
    const beats = [
      beat("Repara no termo A barra B.", {
        show: [
          { op: "zoom", quote: "AB\\bar{C}" },
          { op: "underline", quote: "ABC" },
        ],
      }),
      beat("A opção B tem um C negado.", { show: [{ op: "crossOut", option: "B" }] }),
      beat("Imagina B desligado."),
    ];
    const cleaned = MascotLessons.sanitized(lesson(beats), { hasOptions: false });
    expect(cleaned.beats.map((item) => item.say)).toEqual(["Repara no termo A barra B.", "Imagina B desligado."]);
    expect(cleaned.beats[0]!.show.map((show) => show.quote)).toEqual(["ABC"]);
    expect(MascotLessons.sanitized(lesson(beats)).beats).toHaveLength(3);
  });

  it("never strikes out a line of the solution for a mistake it explains (test of 0.1.4)", () => {
    const strike = {
      op: "crossOut",
      step: 2,
      term: "f_x(1, 1) = -2(1) = -2",
      mistake: "deixar as derivadas em x e y",
      why: "o plano precisa de números",
    };
    const shown = (show: LessonBeat["show"]) =>
      MascotLessons.sanitized(lesson([beat("Repara neste passo."), beat("Cuidado aqui.", { show })])).beats[1]?.show ??
      [];
    expect(shown([strike]).map((show) => [show.op, show.step, show.term ?? null])).toEqual([["pitfall", 2, null]]);
    // An option struck out is still struck out.
    expect(shown([{ op: "crossOut", option: "B" }]).map((show) => show.op)).toEqual(["crossOut"]);
  });

  it("never lets the voice read LaTeX", () => {
    expect(MascotLessons.spokenWithoutLatex("o termo A\\bar{B}, e o que sobra?")).toBe(
      "o termo A B negado, e o que sobra?",
    );
    expect(MascotLessons.spokenWithoutLatex("sem comandos")).toBe("sem comandos");
  });
});

describe("MascotLessonPrompt", () => {
  it("forbids retelling and names Portugal's Portuguese", () => {
    const pt = MascotLessonPrompt.system("pt");
    expect(MascotLessonPrompt.version).toBe("15");
    expect(MascotLessonPromptV14.version).toBe("14");
    expect(pt).toContain("European Portuguese (pt-PT)");
    expect(pt).toContain("TEACH THE WRITTEN SOLUTION, IN YOUR OWN WORDS");
    expect(pt).toContain('"step"');
    expect(pt).toContain("physically exact");
    expect(MascotLessons.minimumBeats).toBe(3);
    for (const word of ["crossOut", '"option"', '"quote"', '"box"']) expect(pt).toContain(word);
    const en = MascotLessonPrompt.system("en");
    expect(en).not.toContain("pt-PT");
    expect(en).not.toContain("você");
    const asked = MascotLessonPrompt.user({
      doubt: "porque não é a C?",
      question: "Q",
      options: { A: "2 mA" },
      optionLetters: ["A", "B"],
      subject: "Circuitos",
      work: "Step 1: parallel",
      hasPicture: true,
    });
    expect(asked).toContain("porque não é a C?");
    expect(asked).toContain("ON THE STUDENT'S SCREEN");
    expect(asked).toContain("A: 2 mA");
    const tap = MascotLessonPrompt.user({
      doubt: null,
      question: "Q",
      options: {},
      optionLetters: [],
      subject: null,
      work: null,
      hasPicture: false,
    });
    expect(tap).toContain("Explica-me");
    expect(tap).toContain("no written solution yet");
    expect(MascotLessonPrompt.schema["type"]).toBe("object");
  });

  it("v15 asks for a longer walk, an everyday picture, the step's exact part and the figure turned", () => {
    const pt = MascotLessonPrompt.system("pt");
    expect(pt).toContain("six to ten beats");
    expect(pt).toContain('"analogy"');
    expect(pt).toContain('"term"');
    expect(pt).toContain('"yaw"');
    const en = MascotLessonPrompt.system("en");
    // Every Portuguese example of the prompt has its English swap: nothing Portuguese is left for an English lesson.
    for (const word of [
      "Repara",
      "doze metros",
      "diz-me",
      "passo 1",
      "num exemplo meu",
      "duplicasse",
      "vamos pensar",
      "olha para isto",
      "fosse zero",
      "taxa de variação",
    ])
      expect(en).not.toContain(word);
    const properties = (
      MascotLessonPrompt.schema as {
        properties: {
          beats: { items: { properties: Record<string, { items?: { required?: string[] }; enum?: string[] }> } };
        };
      }
    ).properties.beats.items.properties;
    expect(properties["kind"]!.enum).toContain("analogy");
    expect(properties["show"]!.items!.required).toEqual(expect.arrayContaining(["term", "yaw", "point"]));
    const figured = MascotLessonPrompt.user({
      doubt: null,
      question: "Q",
      options: {},
      optionLetters: [],
      subject: null,
      work: "Step 1: x",
      hasPicture: false,
      figure3D: "the solid cone.",
    });
    expect(figured).toContain("in 3 to 5 beats");
    expect(figured).not.toContain("usually 2 or 3 beats");
  });

  it("keeps a step's term and reads a v15 analogy beat", () => {
    const lesson = MascotLessons.decode(
      JSON.stringify({
        angle: "a",
        mistake: "m",
        beats: [
          {
            kind: "analogy",
            say: "A derivada é o velocímetro da curva.",
            show: [{ op: "highlight", step: 2, term: "f'(x)", yaw: null, point: null }],
            calc: null,
            check: null,
          },
        ],
        summary: null,
      }),
    );
    expect(lesson.beats[0]!.kind).toBe("analogy");
    expect(lesson.beats[0]!.show[0]!.term).toBe("f'(x)");
  });
});
