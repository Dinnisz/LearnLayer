// Port of LearnLayerTests/SolveScopeTests.swift, the session cases of QuestionDetectorTests and SolutionRevealTests,
// and the escalation rules of QuestionSession.show/confirm @ ref 2026-11-04, with a solver that never calls a network.

import { describe, expect, it } from "vitest";
import mockSolution from "../mocks/MockSolution.json";
import { DiskCache, type DataFiles } from "../ai/diskCache";
import { ProblemPrompt } from "../prompts/problemPrompt";
import { decodeProblemSolution, restrictedTo, type ProblemSolution } from "./problemSolution";
import { QuestionPages } from "./questionPages";
import type { ExamQuestion } from "./questionDetector";
import { QuestionSession, QuestionSessionRules } from "./questionSession";
import { SolutionProvider, type SolverServices } from "./solutionProvider";
import { TutorLanguage } from "./solutionRequest";
import { typedNumber, Variant } from "./problemVariant";
import { Graphs } from "../illustrations/graph";
import { framedTestPage } from "../testing/testPages";
import { questionsOn } from "./questionDetector";

function memoryFiles(): DataFiles {
  const files = new Map<string, string>();
  return {
    read: async (name) => files.get(name) ?? null,
    write: async (name, contents) => void files.set(name, contents),
  };
}

function question(
  label: string,
  groupText: string,
  groupLabels: string[],
  text = groupText,
  group = label.split(/[.(]/)[0]!,
): ExamQuestion {
  const zero = { x: 0, y: 0, width: 0, height: 0 };
  return {
    label,
    group,
    pageIndex: 0,
    labelBounds: zero,
    bounds: zero,
    text,
    groupText,
    groupLabels,
    groupBounds: null,
    startsOnPreviousPage: false,
    statementBounds: null,
    statementPageIndex: null,
  };
}

/** A solver answering with `solution` (from "the model", after no wait), counting its calls. */
function provider(answer: () => ProblemSolution, extra: Partial<SolverServices> = {}) {
  const calls = { solves: 0 };
  const services: SolverServices = {
    solutions: new DiskCache<ProblemSolution>("solutions.json", 100, memoryFiles()),
    escalated: new DiskCache<boolean>("escalated-answers.json", 300, memoryFiles()),
    client: () => {
      throw new Error("no network in tests");
    },
    hasCredentials: () => false,
    config: () => "cheapFirst",
    plan: () => "paid",
    language: () => "English",
    mockSolution: () => {
      calls.solves += 1;
      return answer();
    },
    sleep: async () => {},
    ...extra,
  };
  return { provider: new SolutionProvider(services), calls };
}

function session(q: ExamQuestion, answer: () => ProblemSolution, subject: string | null = null) {
  const solver = provider(answer);
  return {
    session: new QuestionSession({ question: q }, { provider: solver.provider, config: () => "cheapFirst", subject }),
    calls: solver.calls,
  };
}

const until = async (condition: () => boolean) => {
  for (let tries = 0; tries < 200 && !condition(); tries += 1) await new Promise((resolve) => setTimeout(resolve, 5));
};

function answered(
  parts: [string, string][],
  subject = "Matemática A",
  extra: Record<string, unknown> = {},
): ProblemSolution {
  return decodeProblemSolution({
    subject,
    parts: parts.map(([label, text]) => ({
      label,
      asks: "a",
      hint: "h",
      steps: [],
      answer: { text, expression: null },
    })),
    ...extra,
  });
}

const romanGroup = ["3", "3(i)", "3(ii)", "3(iii)", "3(iv)"];

describe("Solve scope", () => {
  it("keeps only the asked question in a solution", () => {
    const four = answered(
      ["1", "2", "3", "4"].map((label) => [label, "A"]),
      "Biologia e Geologia",
    );
    expect(restrictedTo(four, ["1"]).parts.map((part) => part.label)).toEqual(["1"]);
    expect(restrictedTo(four, ["2", "3"]).parts.map((part) => part.label)).toEqual(["2", "3"]);
    expect(
      restrictedTo(
        answered([
          ["2(a)", "A"],
          ["2(b)", "A"],
          ["3", "A"],
        ]),
        ["2(a)", "2(b)"],
      ).parts.length,
    ).toBe(2);
    expect(
      restrictedTo(
        answered([
          ["a)", "A"],
          ["b)", "A"],
        ]),
        ["(b)"],
      ).parts.map((part) => part.label),
    ).toEqual(["b)"]);
    expect(
      restrictedTo(
        answered([
          ["x", "A"],
          ["y", "A"],
        ]),
        ["1"],
      ).parts.length,
    ).toBe(2);
    expect(
      restrictedTo(
        answered([
          ["x", "A"],
          ["y", "A"],
        ]),
        [],
      ).parts.length,
    ).toBe(2);
  });

  it("shows a clicked part's own answer from the group's solution", () => {
    const group = answered([
      ["3(i)", "contínua"],
      ["3(ii)", "crescente"],
      ["3(iii)", "mínimo 0"],
      ["3(iv)", "[0, +∞["],
    ]);
    const part = QuestionSessionRules.part("3(iii)", group, romanGroup, true)!;
    expect(part.label).toBe("3(iii)");
    expect(part.answer.text).toBe("mínimo 0");
    expect(QuestionSessionRules.showsAlone("3(iii)", group, romanGroup)).toBe(true);
    const bare = answered([
      ["(i)", "contínua"],
      ["(ii)", "crescente"],
      ["(iii)", "mínimo 0"],
      ["(iv)", "[0, +∞["],
    ]);
    expect(QuestionSessionRules.part("3(iii)", bare, romanGroup, true)?.answer.text).toBe("mínimo 0");
    expect(QuestionSessionRules.part("3(ii)", bare, romanGroup, true)?.answer.text).toBe("crescente");
  });

  it("does not show a combined group answer for one part", () => {
    const combined = answered([["3", "(i) contínua (ii) crescente (iii) mínimo 0 (iv) [0, +∞["]]);
    expect(QuestionSessionRules.showsAlone("3(iii)", combined, romanGroup)).toBe(false);
    expect(QuestionSessionRules.part("3(iii)", combined, romanGroup, false)).toBeNull();
    expect(QuestionSessionRules.part("3(iii)", combined, romanGroup, true)).not.toBeNull();
  });

  it("names only the asked labels in the request", () => {
    const message = ProblemPrompt.user("1. Pergunta um.", ["1"], null, false);
    expect(message).toContain("Use exactly these labels for the parts, one part each: 1");
    expect(message).toContain("Answer only these");
  });

  it("solves a clicked part alone with the group as context", () => {
    expect(QuestionSessionRules.solveLabels("3(i)", romanGroup)).toEqual(["3(i)"]);
    expect(QuestionSessionRules.solveLabels("2.2", ["2.1", "2.2", "2.3"])).toEqual(["2.2"]);
    expect(QuestionSessionRules.solveLabels("3", romanGroup)).toEqual(romanGroup);
    expect(QuestionSessionRules.solveLabels("1", ["1", "10"])).toEqual(["1"]);
    expect(QuestionSessionRules.solveLabels("4", ["4"])).toEqual(["4"]);
    expect(QuestionSessionRules.solveLabels("4", ["4.1", "4.2"])).toEqual(["4.1", "4.2"]);
  });

  it("asks the session only for the clicked part but keeps the group", () => {
    const groupText =
      "3. Seja f(x) = x/(1+x^2).\n(i) Estude a continuidade.\n(ii) Estude a monotonia.\n(iii) Calcule os extremos.\n(iv) Indique o contradomínio.";
    const { session: clicked } = session(
      question("3(i)", groupText, romanGroup, "(i) Estude a continuidade.", "3"),
      () => answered([]),
    );
    // «3» is only its parts' statement, as «4» is over «4.1» (overnight test of 2026-12-12).
    expect(clicked.partLabels).toEqual(romanGroup.slice(1));
    expect(clicked.solveLabels).toEqual(["3(i)"]);
    expect(clicked.requestText.startsWith(groupText)).toBe(true);
    expect(clicked.requestText.endsWith(QuestionSessionRules.onlyPartNote("3(i)"))).toBe(true);
    const message = ProblemPrompt.user(clicked.requestText, clicked.solveLabels, null, false);
    expect(message).toContain("one part each: 3(i).");
    expect(message).toContain("do not solve");
  });

  // Overnight test of 2026-12-12 (N01, N03): a click on an AP free-response question's shared statement («1. The
  // temperature of coffee…», over «(a)»…«(d)») solved «II.1» as a part of its own: «See parts (a), (b), and (c).»
  it("solves a statement's lettered parts when it is clicked, and shows the first", () => {
    const labels = ["II.1", "II.1(a)", "II.1(b)", "II.1(c)", "II.1(d)"];
    const groupText =
      "1. The temperature of coffee in a cup at time t minutes is modeled by a decreasing differentiable function C.\n" +
      "(a) Approximate C'(5).\n(b) Use a left Riemann sum.\n(c) Find the average rate.\n(d) Is C concave?";
    const { session: clicked } = session(question("II.1", groupText, labels, groupText, "II"), () => answered([]));
    expect(clicked.partLabels).toEqual(labels.slice(1));
    expect(clicked.solveLabels).toEqual(labels.slice(1));
    expect(clicked.requestText).not.toContain(QuestionSessionRules.onlyPartNote("II.1"));
    const solution = answered([
      ["II.1(a)", "−4"],
      ["II.1(b)", "985"],
    ]);
    expect(QuestionSessionRules.part("II.1", solution, labels, true)?.answer.text).toBe("−4");
    const bare = answered([
      ["(a)", "−4"],
      ["(b)", "985"],
    ]);
    expect(QuestionSessionRules.part("II.1", bare, labels, true)?.answer.text).toBe("−4");
    // A part clicked alone is still that part, with the others as context.
    expect(QuestionSessionRules.solveLabels("II.1(b)", labels.slice(1))).toEqual(["II.1(b)"]);
    expect(QuestionSessionRules.part("II.1(b)", solution, labels, true)?.answer.text).toBe("985");
  });

  it("gives a part solve a smaller budget", () => {
    expect(ProblemPrompt.maxTokens(["3(i)"])).toBe(7000);
    expect(ProblemPrompt.maxTokens(["3(i)", "3(ii)"])).toBe(16000);
  });

  it("sends a clean one-page question without its picture", () => {
    const page = framedTestPage("x");
    const q = (text: string) => question("2.1", text, ["2.1"], text, "2");
    expect(QuestionPages.textSuffices(q("2.1. Calcule o limite da função no ponto a."), [page])).toBe(true);
    expect(QuestionPages.textSuffices(q("2.1. Observe a figura 1 e calcule a área."), [page])).toBe(false);
    expect(QuestionPages.textSuffices(q("2.1. Seja f(x) =\narcsen x 1+x2"), [page])).toBe(false);
    expect(QuestionPages.textSuffices(q("2.1. Calcule o limite da função no ponto a."), [page, page])).toBe(false);
  });
});

describe("QuestionSession labels from the detector", () => {
  it("keeps separate numbered questions apart", () => {
    const page = framedTestPage(
      [
        "1. Calcule o valor de 2 + 3 e justifique a resposta.",
        "2. Resolva a equação x + 1 = 4 no conjunto dos reais.",
        "3. Determine a derivada da função f(x) = x².",
        "4. Indique o domínio da função g(x) = 1/x.",
      ].join("\n"),
    );
    for (const found of questionsOn(page)) {
      expect(session(found, () => answered([])).session.partLabels).toEqual([found.label]);
    }
  });

  it("solves the leaves of a nested item", () => {
    const page = framedTestPage(
      [
        "1. Enunciado da questão um com texto suficiente para a identificar.",
        "1.1. Primeira subquestão com o seu próprio enunciado e dados.",
        "1.2. Segunda subquestão com outro enunciado completamente distinto.",
        "1.2.1. Terceiro nível dentro da segunda subquestão com texto.",
        "1.2.2 Outro item do terceiro nível, sem ponto final no rótulo.",
        "1.2.2.1 Quarto nível dentro do item anterior com mais texto.",
      ].join("\n"),
    );
    const deep = questionsOn(page).find((found) => found.label === "1.2.1")!;
    expect(new Set(session(deep, () => answered([])).session.partLabels)).toEqual(new Set(["1.1", "1.2.1", "1.2.2.1"]));
  });
});

describe("QuestionSession solving", () => {
  const mockQuestion = () =>
    question(
      "I.1",
      "I.1) The potential V(z) on the axis of the disc.",
      ["I.1", "I.2", "I.3"],
      "I.1) The potential.",
      "I",
    );

  it("opens quietly without a call and solves on the first choice, once", async () => {
    const { session: open, calls } = session(mockQuestion(), () => decodeProblemSolution(mockSolution));
    await open.openQuietly();
    expect(calls.solves).toBe(0);
    expect(open.solution).toBeNull();
    open.choose("hint");
    open.choose("solution");
    await until(() => open.state.kind === "ready");
    expect(open.state.kind).toBe("ready");
    expect(open.part?.label).toBe("I.1");
    expect(calls.solves).toBe(1);
    expect(open.usedHint && open.sawSolution).toBe(true);
  });

  it("finds a saved answer when the question is opened again", async () => {
    const solver = provider(() => decodeProblemSolution(mockSolution));
    const services = { provider: solver.provider, config: () => "cheapFirst" as const };
    const first = new QuestionSession({ question: mockQuestion() }, services);
    first.choose("solution");
    await until(() => first.state.kind === "ready");
    const again = new QuestionSession({ question: mockQuestion() }, services);
    await again.openQuietly();
    await until(() => again.state.kind === "ready");
    expect(again.part?.label).toBe("I.1");
    expect(solver.calls.solves).toBe(1);
  });

  it("does not confirm an answer whose check fails, and does when the checks pass", async () => {
    const failing = () =>
      answered([["1", "x = 3"]], "Matemática A", { checks: [{ kind: "equal", left: "2 + 2", right: "5" }] });
    const { session: wrong, calls: wrongCalls } = session(
      question("1", "1. Quanto é 2 + 2?", ["1"]),
      failing,
      "Matemática A",
    );
    // The first answer is not confirmed: the failed check sends the question to the stronger model, and only its
    // answer counts as confirmed. (Waiting for that second answer keeps the test from racing it.)
    wrong.choose("hint");
    await until(() => wrong.state.kind === "ready" && wrongCalls.solves >= 2 && !wrong.isConfirming);
    expect(wrongCalls.solves).toBe(2);
    expect(wrong.solvedByStrongerModel).toBe(true);
    const passing = () =>
      answered([["1", "4"]], "Matemática A", { checks: [{ kind: "equal", left: "2 + 2", right: "4" }] });
    const { session: right, calls: rightCalls } = session(
      question("1", "1. Quanto é 2 + 2?", ["1"]),
      passing,
      "Matemática A",
    );
    right.choose("hint");
    await until(() => right.state.kind === "ready");
    await new Promise((resolve) => setTimeout(resolve, 30));
    expect(right.isConfirmed).toBe(true);
    expect(right.solvedByStrongerModel).toBe(false);
    expect(rightCalls.solves).toBe(1);
  });

  it("does not confirm a step formula with a «?» where a value should be (EO 3.2.9)", async () => {
    const placeholder = () =>
      decodeProblemSolution({
        subject: "Física",
        parts: [
          {
            label: "1",
            asks: "i?",
            hint: "h",
            steps: [],
            answer: { text: "i = 60 mA", expression: null },
            cards: [{ title: "Malha", note: null, latex: String.raw`i_1 = \frac{6 - (-?)}{50}` }],
          },
        ],
        checks: [{ kind: "equal", left: "2 + 2", right: "4" }],
      });
    const { session: shown, calls } = session(question("1", "1. Determine a corrente.", ["1"]), placeholder, "Física");
    shown.choose("hint");
    await until(() => shown.state.kind === "ready" && calls.solves >= 2 && !shown.isConfirming);
    expect(calls.solves).toBe(2);
  });

  it("checks the student's attempt numerically, and waits for confirmation before saying it differs", async () => {
    const solution = () =>
      decodeProblemSolution({
        subject: "Física",
        parts: [
          { label: "1", asks: "v?", hint: "h", steps: [], answer: { text: "v = 22 m/s", expression: "12 + 2*5" } },
        ],
        checks: [{ kind: "equal", left: "12 + 2*5", right: "22" }],
      });
    const { session: attempt } = session(question("1", "1. Um carro…", ["1"]), solution, "Física");
    attempt.choose("tryIt");
    await until(() => attempt.state.kind === "ready" && !attempt.isConfirming);
    attempt.check("22");
    expect(attempt.attemptResult).toBe("matches");
    expect(attempt.solvedAlone).toBe(true);
    attempt.check("((");
    expect(attempt.attemptResult).toBe("unreadable");
    attempt.check("21");
    expect(attempt.attemptResult).toBe("differs");
    // Written as on the exam: a unit, a decimal comma, a name before «=» (Mac report M3).
    for (const typed of ["22 m/s", "22m/s", "v = 22 m/s", "22,0 m s^-1", "22 m·s⁻¹"]) {
      attempt.check(typed);
      expect(attempt.attemptResult, typed).toBe("matches");
    }
    attempt.check("21 m/s");
    expect(attempt.attemptResult).toBe("differs");
  });

  it("checks a list of solutions as a set, and says when one is missing (Mac report 2026-11-23, A5)", async () => {
    const solution = () =>
      decodeProblemSolution({
        subject: "Matemática",
        parts: [
          {
            label: "3",
            asks: "θ?",
            hint: "h",
            steps: [],
            answer: { text: "θ = π/6 ou θ = 5π/6", expression: "pi/6, 5*pi/6" },
          },
        ],
        checks: [{ kind: "equal", left: "sin(pi/6)", right: "1/2" }],
      });
    const { session: attempt } = session(
      question("3", "3. Solve sin θ = 1/2 for 0 ≤ θ < 2π.", ["3"]),
      solution,
      "Matemática",
    );
    attempt.choose("tryIt");
    await until(() => attempt.state.kind === "ready" && !attempt.isConfirming);
    expect(attempt.canTry).toBe(true);
    for (const typed of ["pi/6, 5pi/6", "5pi/6, pi/6", "θ = π/6 ou θ = 5π/6", "30°, 150°", "{pi/6; 5pi/6}"]) {
      attempt.check(typed);
      expect(attempt.attemptResult, typed).toBe("matches");
    }
    attempt.check("pi/6");
    expect(attempt.attemptResult).toBe("partial");
    attempt.check("pi/6, 7pi/6");
    expect(attempt.attemptResult).toBe("differs");
  });

  it("keeps an attempt typed before the answer came, and checks it when it does (Mac report 2026-11-23, B1)", async () => {
    const solution = () =>
      decodeProblemSolution({
        subject: "Física",
        parts: [
          { label: "1", asks: "v?", hint: "h", steps: [], answer: { text: "v = 22 m/s", expression: "12 + 2*5" } },
        ],
        checks: [{ kind: "equal", left: "12 + 2*5", right: "22" }],
      });
    const { session: attempt } = session(question("1", "1. Um carro…", ["1"]), solution, "Física");
    attempt.choose("tryIt");
    attempt.check("22");
    expect(attempt.attemptResult).toBe("checking");
    await until(() => attempt.attemptResult === "matches");
    expect(attempt.attemptResult).toBe("matches");
  });

  it("takes an option's letter in any subject, and never answers nothing (Mac report 2026-11-23, B16)", async () => {
    const group = [
      "1. Segundo Kuhn, a ciência normal",
      "(A) testa paradigmas.",
      "(B) resolve enigmas.",
      "(C) refuta teorias.",
      "(D) cria revoluções.",
    ].join("\n");
    const { session: attempt } = session(
      question("1", group, ["1"]),
      () => answered([["1", "(B) resolve enigmas."]], "Filosofia"),
      "Filosofia",
    );
    attempt.choose("tryIt");
    await until(() => attempt.state.kind === "ready" && !attempt.isConfirming);
    expect(attempt.canTry).toBe(true);
    expect(attempt.choiceAnswer?.right).toBe("B");
    attempt.check("b");
    expect(attempt.attemptResult).toBe("matches");
    attempt.check("resolve enigmas");
    expect(attempt.attemptResult).toBe("unreadable");
  });

  it("offers no field for an answer it can't read", async () => {
    const { session: attempt } = session(
      question("1", "1. Explique a ideia de paradigma.", ["1"]),
      () => answered([["1", "Um paradigma é…"]], "Filosofia"),
      "Filosofia",
    );
    attempt.choose("tryIt");
    await until(() => attempt.state.kind === "ready" && !attempt.isConfirming);
    expect(attempt.canTry).toBe(false);
    attempt.check("algo");
    expect(attempt.attemptResult).toBe("unverifiable");
  });

  it("accepts any function that solves the part's differential equation", async () => {
    const solution = () =>
      decodeProblemSolution({
        subject: "Matemática",
        parts: [
          {
            label: "1",
            asks: "y?",
            hint: "h",
            steps: [],
            answer: { text: "y = C e^{2t}" },
            equation: { variable: "t", left: "y1", right: "2*y", nonZero: true },
          },
        ],
      });
    const { session: attempt } = session(question("1", "1. Resolve y′ = 2y.", ["1"]), solution, "Matemática A");
    attempt.choose("tryIt");
    await until(() => attempt.state.kind === "ready" && !attempt.isConfirming);
    attempt.check("y = 3*exp(2t)");
    expect(attempt.attemptResult).toBe("matches");
    attempt.check("exp(3t)");
    expect(attempt.attemptResult).toBe("differs");
  });

  it("asks for a transcript instead of solving a listening item", async () => {
    const { session: listening, calls } = session(
      question(
        "1",
        "You will hear a conversation about a school trip.\n1. The speaker is calling to\n(A) cancel\n(B) change",
        ["1"],
      ),
      () => answered([["1", "A"]], "Inglês"),
    );
    expect(listening.needsTranscript).toBe(true);
    listening.choose("solution");
    await until(() => listening.state.kind === "ready");
    expect(calls.solves).toBe(0);
    listening.provideTranscript("Anna: I need to cancel my booking.");
    await until(() => listening.solution !== null);
    expect(calls.solves).toBe(1);
    expect(listening.requestText).toContain("Transcript of the recording, as given by the student:");
  });
});

describe("QuestionSession cascade", () => {
  const statement = "Um carro parte com v0 = 12 m/s e acelera com a = 2 m/s² durante t = 5 s.";
  const json = {
    subject: "Física",
    parts: [
      {
        label: "1",
        asks: "Calcule a velocidade final.",
        hint: "Use v = v0 + a t.",
        answer: "22 m/s",
        cards: [
          { title: "Dados", note: "Os dados.", latex: "", quotes: ["v0 = 12 m/s"] },
          { title: "Aceleração", note: "Durante 5 s.", latex: "", quotes: ["a = 2 m/s²", "t = 5 s"] },
          { title: "Velocidade", note: "Somar.", latex: "v = 12 + 2 \\cdot 5 = 22" },
        ],
      },
    ],
  };

  async function opened() {
    const { session: open } = session(question("1", statement, ["1"]), () => decodeProblemSolution(json), "Física");
    open.choose("solution");
    await until(() => open.state.kind === "ready");
    return open;
  }

  it("starts the whole solution with no steps on screen and the answer there", async () => {
    const open = await opened();
    expect(open.stepCount).toBe(3);
    expect(open.cascadingCount).toBe(0);
    expect(open.visibleSolutionSteps).toBe(0);
    expect(open.cascadeFinished).toBe(false);
    expect(open.showsFinalAnswer).toBe(true);
    expect(open.revealingStep).toBeNull();
    expect(open.figureRevealed).toBe(false);
    expect(open.figureStep).toBe(0);
  });

  it("underlines and draws the step coming in, and the pointer still wins", async () => {
    const open = await opened();
    let now = 0;
    const controller = new AbortController();
    const run = open.runCascade({
      reduceMotion: true,
      now: () => now,
      signal: controller.signal,
      sleep: async (seconds) => {
        if (open.visibleSolutionSteps >= 2) controller.abort();
        now += seconds;
      },
    });
    await run;
    expect(open.visibleSolutionSteps).toBe(2);
    expect(open.revealingStep).toBe(1);
    expect(open.underlinedStep).toBe(1);
    expect(open.figureStep).toBe(2);
    open.hover(0, true);
    expect(open.underlinedStep).toBe(0);
  });

  it("ends with every step and the answer, and stays", async () => {
    const open = await opened();
    let now = 0;
    await open.runCascade({ reduceMotion: true, now: () => now, sleep: async (seconds) => void (now += seconds) });
    expect(open.cascadingCount).toBeNull();
    expect(open.visibleSolutionSteps).toBe(3);
    expect(open.figureRevealed).toBe(true);
    await open.runCascade({ reduceMotion: true, now: () => now, sleep: async (seconds) => void (now += seconds) });
    expect(open.visibleSolutionSteps).toBe(3);
  });

  it("brings in a later step the voice names", async () => {
    const open = await opened();
    open.beginCascadeForTesting(1);
    expect(open.visibleSolutionSteps).toBe(1);
    open.voiceSaid("Accelerating at a = 2 m/s² for t = 5 s.");
    expect(open.spokenStep).toBe(1);
    expect(open.visibleSolutionSteps).toBe(2);
    expect(open.underlinedStep).toBe(1);
    open.voiceSaid(null);
    expect(open.spokenStep).toBeNull();
    expect(open.visibleSolutionSteps).toBe(2);
  });

  it("shows everything at once when finished for checks", async () => {
    const open = await opened();
    open.finishCascade();
    expect(open.cascadingCount).toBeNull();
    expect(open.visibleSolutionSteps).toBe(3);
  });

  it("does not cascade outside the whole solution", async () => {
    const open = await opened();
    open.choose("hint");
    open.nextStep();
    expect(open.cascadingCount).toBeNull();
    expect(open.revealingStep).toBeNull();
    expect(open.underlinedStep).toBe(0);
  });
});

describe("QuestionSession help ladder (council of 2026-11-23)", () => {
  const statement = "Um carro parte com v0 = 12 m/s e acelera com a = 2 m/s² durante t = 5 s.";
  const solution = () =>
    decodeProblemSolution({
      subject: "Física",
      parts: [
        {
          label: "1",
          asks: "Calcule a velocidade final.",
          hint: "Use v = v0 + a t.",
          answer: { text: "22 m/s", expression: "12 + 2*5" },
          cards: [
            { title: "Dados", note: "Os dados.", latex: "" },
            { title: "Velocidade", note: "Somar.", latex: "v = 12 + 2 \\cdot 5 = 22" },
          ],
        },
      ],
    });

  it("climbs from the hint, step by step, to the whole solution", async () => {
    const { session: open } = session(question("1", statement, ["1"]), solution, "Física");
    open.moreHelp();
    expect(open.mode).toBe("hint");
    await until(() => open.state.kind === "ready");
    const steps = open.revealedSteps;
    open.moreHelp();
    expect(open.revealedSteps).toBe(steps + 1);
    while (open.hasMoreSolution) open.moreHelp();
    expect(open.mode).toBe("hint");
    open.moreHelp();
    expect(open.mode).toBe("solution");
  });

  it("offers «Let me try» only where the answer can be checked", async () => {
    const checkable = session(question("1", statement, ["1"]), solution, "Física").session;
    expect(checkable.offersTry).toBe(true);
    checkable.choose("hint");
    await until(() => checkable.state.kind === "ready");
    expect(checkable.offersTry).toBe(true);

    const essay = session(
      question("1", "Explique a tese do autor.", ["1"]),
      () => answered([["1", "O autor defende que…"]], "Filosofia"),
      "Filosofia",
    ).session;
    essay.choose("hint");
    await until(() => essay.state.kind === "ready");
    expect(essay.offersTry).toBe(false);
  });
});

describe("QuestionSession similar question", () => {
  it("writes the numbers in, works out the answer from the verified formula, and checks the student's", async () => {
    const reply = JSON.stringify({
      kind: "number",
      statement: "Um carro parte a {v0} e acelera a {a} durante {t}. Qual é a velocidade final?",
      values: [
        { name: "v0", value: 10, unit: "m/s" },
        { name: "a", value: 3, unit: "m/s²" },
        { name: "t", value: 4, unit: "s" },
      ],
      unit: "m/s",
      hint: "Use v = v0 + a t.",
      variable: null,
      left: null,
      right: null,
      nonZero: null,
      example: null,
    });
    const fakeClient = { complete: async () => ({ content: reply, cost: 0 }) } as unknown as ModelClientStandIn;
    const solver = provider(
      () =>
        decodeProblemSolution({
          subject: "Física",
          parts: [{ label: "1", asks: "v?", hint: "h", steps: [], answer: { text: "22 m/s", expression: "v0 + a*t" } }],
          checks: [{ kind: "equal", left: "12 + 2*5", right: "22" }],
        }),
      { client: () => fakeClient },
    );
    const open = new QuestionSession(
      { question: question("1", "1. Um carro…", ["1"]) },
      { provider: solver.provider, config: () => "cheapFirst", subject: "Física" },
    );
    open.choose("solution");
    await until(() => open.state.kind === "ready");
    expect(open.canPractiseVariant).toBe(true);
    await open.tryVariant();
    expect(open.variantState).toBe("ready");
    expect(open.variantText).toBe("Um carro parte a 10 m/s e acelera a 3 m/s² durante 4 s. Qual é a velocidade final?");
    expect(open.variantAnswer).toBe(22);
    open.checkVariant("22,1");
    expect(open.variantResult).toBe("matches");
    open.checkVariant("30");
    expect(open.variantResult).toBe("differs");
    open.backToOriginal();
    expect(open.mode).toBe("solution");
  });

  it("offers no variant for an answer written as a constant (Mac report D, point 1)", async () => {
    const constant = new QuestionSession(
      { question: question("1", "1. Find the exact value of cos(2π/3).", ["1"]) },
      {
        provider: provider(() =>
          decodeProblemSolution({
            subject: "Matemática",
            parts: [{ label: "1", asks: "cos?", hint: "h", steps: [], answer: { text: "-1/2", expression: "-1/2" } }],
          }),
        ).provider,
        config: () => "cheapFirst",
        subject: "Matemática A",
      },
    );
    constant.choose("solution");
    await until(() => constant.state.kind === "ready");
    expect(constant.canPractiseVariant).toBe(false);
  });

  it("offers no variant for a tangent plane written as the answer (Codex report, P8)", async () => {
    const plane = new QuestionSession(
      {
        question: question(
          "3.1",
          "3.1. Determina uma equação do plano tangente à superfície z = x² + y² no ponto (1, 2, 5).",
          ["3.1"],
        ),
      },
      {
        provider: provider(() =>
          decodeProblemSolution({
            subject: "Matemática",
            parts: [
              {
                label: "3.1",
                asks: "plano?",
                hint: "h",
                steps: [],
                answer: { text: "z = 2x + 4y − 5", expression: "2*x+4*y-5" },
                answerLatex: "z = 2x + 4y - 5",
              },
            ],
          }),
        ).provider,
        config: () => "cheapFirst",
        subject: "Matemática A",
      },
    );
    plane.choose("solution");
    await until(() => plane.state.kind === "ready");
    expect(plane.canPractiseVariant).toBe(false);
  });

  it("asks again for a variant that changes a number in its words, not in a placeholder (Codex report, P8)", async () => {
    const changed = {
      kind: "number",
      statement: "Um carro parte a {v0} e acelera a {a} durante {t}, e depois trava durante 7 s. Velocidade?",
      values: [
        { name: "v0", value: 10, unit: "m/s" },
        { name: "a", value: 3, unit: "m/s²" },
        { name: "t", value: 4, unit: "s" },
      ],
      unit: "m/s",
      hint: "",
      variable: null,
      left: null,
      right: null,
      nonZero: null,
      example: null,
    };
    const replies = [changed, { ...changed, statement: "Um carro parte a {v0} e acelera a {a} durante {t}." }];
    let asked = 0;
    const fakeClient = {
      complete: async () => ({ content: JSON.stringify(replies[Math.min(asked++, 1)]), cost: 0 }),
    } as unknown as ModelClientStandIn;
    const solver = provider(
      () =>
        decodeProblemSolution({
          subject: "Física",
          parts: [{ label: "1", asks: "v?", hint: "h", steps: [], answer: { text: "22 m/s", expression: "v0 + a*t" } }],
        }),
      { client: () => fakeClient },
    );
    const open = new QuestionSession(
      { question: question("1", "1. Um carro parte a 2 m/s e acelera a 1 m/s² durante 3 s.", ["1"]) },
      { provider: solver.provider, config: () => "cheapFirst", subject: "Física" },
    );
    open.choose("solution");
    await until(() => open.state.kind === "ready");
    await open.tryVariant();
    expect(asked).toBe(2);
    expect(open.variantText).toBe("Um carro parte a 10 m/s e acelera a 3 m/s² durante 4 s.");
  });

  it("reads an exact value typed for a variant", () => {
    expect(typedNumber("-sqrt(3)/2")).toBeCloseTo(-Math.sqrt(3) / 2);
    expect(typedNumber("−√3/2")).toBeCloseTo(-Math.sqrt(3) / 2);
    expect(typedNumber("-3^(1/2)/2")).toBeCloseTo(-Math.sqrt(3) / 2);
    expect(typedNumber("-0,866")).toBeCloseTo(-0.866);
    expect(Variant.agrees(typedNumber("-0.866")!, -Math.sqrt(3) / 2)).toBe(true);
    expect(Variant.agrees(typedNumber("-0.5")!, -Math.sqrt(3) / 2)).toBe(false);
  });
});

type ModelClientStandIn = ReturnType<SolverServices["client"]>;

describe("the tutor's language on a Mac set to English", () => {
  it("follows a Portuguese question, for the notation and the drawings and for the language check", () => {
    const asked: (string | undefined)[] = [];
    const english = (text?: string) => {
      asked.push(text);
      return TutorLanguage.promptName(TutorLanguage.forQuestion(null, ["en-GB"], text ?? null));
    };
    const q = question("1", "Determine o valor de f(2) sabendo que a função f é contínua em todo o seu domínio.", [
      "1",
    ]);
    const solver = provider(() => decodeProblemSolution(mockSolution)!);
    const portuguese = new QuestionSession(
      { question: q },
      { provider: solver.provider, config: () => "cheapFirst", subject: null, language: english },
    );
    expect(portuguese.notationLanguage).toBe("Portuguese (Portugal)");
    expect(asked).toContain(q.groupText);
  });
});

describe("the curve beside a function study read from a flattened PDF (live test 2026-11-23)", () => {
  it("is the function from the model's reading of the question, not a factor of f' nor a made-up sketch", async () => {
    const solution = () =>
      decodeProblemSolution({
        subject: "Matemática A",
        question: [
          {
            type: "text",
            text: "Seja f definida por\nf(x) = 4 - e^{3-x}(x+1) - (1/2)x^2 se x ≤ 3\n2.2. Estude f quanto à monotonia.",
          },
        ],
        parts: [
          {
            label: "2.2",
            asks: "Monotonia.",
            hint: "h",
            steps: ["f'(x) < 0 para x < 0"],
            answer: { text: "f é decrescente em ]-∞, 0] e crescente em [0, 3[; mínimo em x = 0." },
            signTable: {
              variable: "x",
              points: [
                { text: "-∞", value: null },
                { text: "0", value: 0 },
                { text: "3", value: 3 },
              ],
              rows: [
                { name: "x", expression: "x", cells: ["-", "0", "+"] },
                { name: "e^{3-x}-1", expression: "exp(3-x)-1", cells: ["+", "+", "0"] },
                { name: "f'(x)", expression: "x*(exp(3-x)-1)", cells: ["-", "0", "+"] },
              ],
              variation: { name: "f", expression: null, cells: ["↘", "4-e^3", "↗"] },
            },
          },
        ],
      });
    // The PDF's text layer: the formula flattened past reading.
    const { session: open } = session(
      question("2.2", "2. Seja f a função definida por\nf x\ne x x x\n4 1\n2.2. Estude f quanto à monotonia.", ["2.2"]),
      solution,
      "Matemática A",
    );
    open.choose("hint");
    await until(() => open.state.kind === "ready");
    const graph = open.graph;
    expect(graph).not.toBeNull();
    expect(Graphs.y(graph!, 0)).toBeCloseTo(4 - Math.exp(3), 3);
  });
});

describe("«Let me try» on a multiple-choice item (live test 2026-11-23, FQA 2026 1.3)", () => {
  it("checks an option's letter, not a formula named B", async () => {
    const solution = () =>
      decodeProblemSolution({
        subject: "Física e Química A",
        parts: [
          {
            label: "1.3",
            asks: "Percentagem.",
            hint: "h",
            steps: [],
            answer: { text: "(B) 2,5 × 10^-5 %", expression: "2.5e-5" },
          },
        ],
        checks: [{ kind: "equal", left: "0.25e-6*100", right: "2.5e-5" }],
      });
    const { session: attempt } = session(
      question(
        "1.3",
        "1.3. A percentagem, em massa, correspondente a 0,25 ppm é\n(A) 2,5 × 10^-3 %.\n(B) 2,5 × 10^-5 %.\n(C) 2,5 × 10^-7 %.\n(D) 2,5 × 10^-9 %.",
        ["1.3"],
      ),
      solution,
      "Física e Química A",
    );
    attempt.choose("tryIt");
    await until(() => attempt.state.kind === "ready" && !attempt.isConfirming);
    for (const typed of ["B", "b", "(B)", " B. "]) {
      attempt.check(typed);
      expect(attempt.attemptResult, typed).toBe("matches");
    }
    attempt.check("C");
    expect(attempt.attemptResult).toBe("differs");
  });
});

describe("the passage beside a reading question", () => {
  it("leaves out the group's other questions (Mac report 2026-11-23, B20)", () => {
    const groupText = [
      "Leia o texto.",
      "A ciência normal resolve enigmas.",
      "13. Explique a ideia de paradigma.",
      "Na sua resposta, use o texto.",
      "14. Compare Kuhn e Popper.",
      "15. Avalie a tese.",
    ].join("\n");
    expect(QuestionSessionRules.ownLines({ label: "13", groupText, groupLabels: ["13", "14", "15"] })).toEqual([
      "Leia o texto.",
      "A ciência normal resolve enigmas.",
      "13. Explique a ideia de paradigma.",
      "Na sua resposta, use o texto.",
    ]);
    expect(
      QuestionSessionRules.ownLines({
        label: "2.1",
        groupText: "2. Seja f…\n2.1. Calcule.\n2.2. Estude.",
        groupLabels: ["2", "2.1", "2.2"],
      }),
    ).toEqual(["2. Seja f…", "2.1. Calcule."]);
  });

  it("keeps a passage's line numbers, even when a question has that number (review of 2026-11-23)", () => {
    const groupText = [
      "Leia o texto.",
      "Era uma vez um homem",
      "5",
      "que vivia no campo",
      "10",
      "Ao fim do dia descansava.",
      "1. Explique…",
      "3. Caracterize o homem.",
      "5. Refira o tema.",
    ].join("\n");
    expect(QuestionSessionRules.ownLines({ label: "3.", groupLabels: ["1.", "3.", "5."], groupText })).toEqual([
      "Leia o texto.",
      "Era uma vez um homem",
      "5",
      "que vivia no campo",
      "10",
      "Ao fim do dia descansava.",
      "3. Caracterize o homem.",
    ]);
    // «1» is not the stem of «13».
    expect(
      QuestionSessionRules.ownLines({
        label: "13",
        groupLabels: ["1", "13"],
        groupText: "1. Leia.\nTexto.\n13. Explique.",
      }),
    ).toEqual(["13. Explique."]);
  });
});

describe("the progress while a reading question is solved", () => {
  it("reads the passage, not equations (Mac report 2026-11-23, A3)", () => {
    const { session: reading } = session(
      question("2", "Leia o texto.\n2. Explique, com base no excerto, o sentido da expressão.", ["2"]),
      () => answered([["2", "a"]], "Português"),
      "Português",
    );
    reading.choose("solution");
    // Dinis, 2026-11-24: the phrases fit the exercise; a reading question looks for its evidence, then writes.
    expect(reading.progressPhrase("equations")).toBe("Finding the evidence in the text…");
    expect(reading.progressPhrase("solving")).toBe("Writing the answer…");
    const { session: maths } = session(
      question("1", "1. Resolva a equação 2x + 1 = 5.", ["1"]),
      () => answered([["1", "x = 2"]]),
      "Matemática A",
    );
    maths.choose("solution");
    expect(maths.progressPhrase("equations")).toBe("Setting up the equations…");
    expect(maths.progressPhrase("solving")).toBe("Solving…");
  });

  it("never sets up equations for a Portuguese item with no subject known nor «texto» in it (Dinis, 2026-11-24)", () => {
    const { session: unknown } = session(
      question("4", "4. Refira duas características da personagem de Simão, fundamentando com os versos 5 a 8.", ["4"]),
      () => answered([["4", "a"]], "Português"),
      null,
    );
    unknown.choose("solution");
    expect(unknown.progressPhrase("equations")).toBe("Finding the evidence in the text…");
    expect(unknown.progressPhrase("solving")).toBe("Writing the answer…");
    // A history item with a year is still words.
    const { session: history } = session(
      question("2", "2. Explique as consequências do terramoto de 1755 para Lisboa.", ["2"]),
      () => answered([["2", "a"]], "História A"),
      null,
    );
    history.choose("solution");
    expect(history.progressPhrase("solving")).toBe("Writing the answer…");
    // With no subject known, maths stays maths.
    const { session: maths } = session(
      question("3", "3. Determine f(2), sendo f(x) = x² − 1.", ["3"]),
      () => answered([["3", "3"]]),
      null,
    );
    maths.choose("solution");
    expect(maths.progressPhrase("equations")).toBe("Setting up the equations…");
  });

  it("relates the data in biology and geology", () => {
    const { session: biology } = session(
      question("1", "1. Explique a variação da taxa fotossintética ao longo do dia.", ["1"]),
      () => answered([["1", "a"]], "Biologia e Geologia"),
      "Biologia e Geologia",
    );
    biology.choose("solution");
    expect(biology.progressPhrase("equations")).toBe("Relating the data…");
  });
});

describe("a value the answer states against its own steps", () => {
  it("is never confirmed while the stronger model repeats it (review of 2026-11-23, C2)", async () => {
    const inconsistent = () =>
      decodeProblemSolution({
        subject: "Matemática A",
        parts: [
          {
            label: "2.3",
            asks: "Prove que existe c.",
            hint: "h",
            steps: [],
            answer: { text: "Como g(−1) = 7/2 > 0 e g(0) = 4 − e³ < 0, existe c.", expression: null },
            cards: [
              {
                title: "Extremos",
                note: null,
                latex: String.raw`g(-1) = 4 - e^{4}\cdot 0 - \frac{1}{2} - 1 = \frac{5}{2}`,
              },
            ],
          },
        ],
        checks: [{ kind: "equal", left: "4 - 1/2 - 1", right: "5/2" }],
      });
    const { session: shown, calls } = session(
      question("2.3", "2.3. Mostre que existe c em ]−1, 0[ tal que f(c) = −c.", ["2.3"]),
      inconsistent,
      "Matemática A",
    );
    shown.choose("solution");
    await until(() => shown.state.kind === "ready" && calls.solves >= 2 && !shown.isConfirming);
    expect(calls.solves).toBe(2);
    expect(shown.isConfirmed).toBe(false);
  });
});

describe("an attempt typed before an answer that never comes", () => {
  it("is not left checking for ever (review of 2026-11-23, B1)", async () => {
    const { session: attempt } = session(
      question("1", "1. Um carro…", ["1"]),
      () => {
        throw new Error("the model's reply could not be read");
      },
      "Física",
    );
    attempt.choose("tryIt");
    attempt.check("22");
    expect(attempt.attemptResult).toBe("checking");
    await until(() => attempt.state.kind === "failed");
    expect(attempt.state.kind).toBe("failed");
    expect(attempt.attemptResult).toBe("unverifiable");
  });
});

describe("an answer to a sister item", () => {
  it("is never shown as the clicked item's (review of 2026-11-23, C1)", async () => {
    const { session: shown, calls } = session(
      question(
        "5.2",
        "5. Uma solução aquosa…\n5.2. O valor de pH lido no medidor é",
        ["5.2"],
        "5.2. O valor de pH lido no medidor é",
        "5",
      ),
      () => answered([["5.1", "V = 9,5 × 10² dm³"]], "Física e Química A"),
      "Física e Química A",
    );
    shown.choose("solution");
    await until(() => shown.state.kind === "ready" && calls.solves >= 2 && !shown.isConfirming);
    expect(calls.solves).toBe(2);
    expect(shown.part).toBeNull();
    expect(QuestionSessionRules.isSisterItem("5.1", "5.2")).toBe(true);
    expect(QuestionSessionRules.isSisterItem("5", "5.2")).toBe(false);
    expect(QuestionSessionRules.isSisterItem("(a)", "5.2")).toBe(false);
  });
});

describe("a matching item", () => {
  it("takes the blanks' numbers in «Let me try» (review of 2026-11-23, B22)", async () => {
    const { session: attempt } = session(
      question("II.1", "II.1. Complete o texto com as opções.", ["II.1"]),
      () => answered([["II.1", "(a) -- (3); (b) -- (2); (c) -- (3); (d) -- (1)"]], "História A"),
      "História A",
    );
    attempt.choose("tryIt");
    await until(() => attempt.state.kind === "ready" && !attempt.isConfirming);
    expect(attempt.canTry).toBe(true);
    expect(attempt.part?.answer.text).toBe("(a) – (3); (b) – (2); (c) – (3); (d) – (1)");
    attempt.check("3 2 3 1");
    expect(attempt.attemptResult).toBe("matches");
  });
});

describe("a reading question's hint", () => {
  it("comes with the lines the question cites (review of 2026-11-23, P9)", () => {
    const lines = Array.from({ length: 40 }, (_, index) => ({ number: index + 1, text: `linha ${index + 1}` }));
    const solver = provider(() => answered([["3", "a"]], "Português"));
    const reading = new QuestionSession(
      {
        question: question("3", "3. Explique o sentido das expressões citadas (linhas 27 a 29).", ["3"]),
        passageLines: lines,
      },
      { provider: solver.provider, config: () => "cheapFirst", subject: "Português" },
    );
    expect(reading.citedPassage?.text).toBe("linha 27\nlinha 28\nlinha 29");
    const none = new QuestionSession(
      { question: question("1", "1. Explique a ideia central do texto.", ["1"]), passageLines: lines },
      { provider: solver.provider, config: () => "cheapFirst", subject: "Português" },
    );
    expect(none.citedPassage).toBeNull();
  });
});

describe("an answer with no value to test", () => {
  it("is not sent to the stronger model for checks it can't read (prompt of 2026-11-24, 2)", async () => {
    const matrix = () =>
      decodeProblemSolution({
        subject: "Matemática",
        parts: [
          {
            label: "1(a)",
            asks: "e^{At}",
            hint: "h",
            steps: [],
            answer: { text: "e^{At} = …", expression: null },
            cards: [{ title: "Exponencial", note: null, latex: "e^{At}" }],
          },
        ],
        checks: [{ kind: "equal", left: "e^(A*t)", right: "[[1,0],[0,1]]" }],
      });
    const { session: shown, calls } = session(
      question("1(a)", "(1) (a) Determine e^{At}.", ["1(a)"]),
      matrix,
      "Matemática",
    );
    shown.choose("solution");
    await until(() => shown.state.kind === "ready" && !shown.isConfirming);
    expect(calls.solves).toBe(1);
    expect(shown.confirmReasons).toEqual([]);
  });
});

describe("a vector the steps multiply out (x' = Ax and x' = Bx, live test 2026-11-25)", () => {
  it("is not sent to the stronger model because the matrix rows read as sums", async () => {
    const vectors = () =>
      decodeProblemSolution({
        subject: "Cálculo Diferencial",
        parts: [
          {
            label: "1.",
            asks: "x(t) não constante solução de x' = Ax e x' = Bx",
            hint: "h",
            steps: [],
            answer: { text: "x(t) = e^{2t}(1, 1, 0)", expression: null },
            cards: [
              {
                title: "Vetor próprio comum",
                note: null,
                latex: String.raw`A\begin{pmatrix}1\\1\\0\end{pmatrix}=\begin{pmatrix}3-1\\1+1\\0\end{pmatrix}=\begin{pmatrix}2\\2\\0\end{pmatrix}=2\begin{pmatrix}1\\1\\0\end{pmatrix}`,
              },
              {
                title: "Também para B",
                note: null,
                latex: String.raw`B\begin{pmatrix}1\\1\\0\end{pmatrix}=\begin{pmatrix}0+2\\0+2\\0\end{pmatrix}=\begin{pmatrix}2\\2\\0\end{pmatrix}=2\begin{pmatrix}1\\1\\0\end{pmatrix}`,
              },
            ],
          },
        ],
        checks: [{ kind: "equal", left: "3*1-1*1", right: "2*1" }],
      });
    const { session: shown, calls } = session(
      question("1.", "1. Determine um vetor x(t) não constante, solução de x' = Ax e de x' = Bx.", ["1."]),
      vectors,
      "Matemática",
    );
    shown.choose("solution");
    await until(() => shown.state.kind === "ready" && !shown.isConfirming);
    expect(shown.confirmReasons).toEqual([]);
    expect(calls.solves).toBe(1);
  });
});

describe("English chosen in Settings, a Portuguese exam (live test 2026-11-26)", () => {
  const mixed = () =>
    decodeProblemSolution({
      subject: "Vector calculus",
      parts: [
        {
          label: "5.2",
          topic: "Rotacional e fluxo",
          asks: "Flux of curl F",
          hint: "Compute the curl of F first.",
          steps: ["On S the normal is (0, 0, 1), so the integrand is 6."],
          answer: { text: "The flux of curl F through S is 6π.", expression: "6*pi" },
          cards: [
            { title: "Cálculo da rotação", note: "The curl is the cross product of ∇ with F.", latex: "(0,0,6)" },
            { title: "Valor do fluxo para o disco", note: "The normal is constant on the disk.", latex: "6" },
          ],
        },
      ],
    });
  const solve = (text: string) => {
    const solver = provider(mixed);
    const shown = new QuestionSession(
      { question: question("5.2", text, ["5.2"]) },
      { provider: solver.provider, config: () => "cheapFirst", subject: null, language: () => "English" },
    );
    return { shown, calls: solver.calls };
  };

  it("keeps the exam's own terms as titles without sending the answer to the stronger model", async () => {
    const { shown, calls } = solve(
      "5.2. Calcule o fluxo do rotacional de F através do disco S, com a normal (0, 0, 1), sabendo que F é dado.",
    );
    shown.choose("solution");
    await until(() => shown.state.kind === "ready" && !shown.isConfirming);
    expect(shown.confirmReasons).not.toContain("language mismatch");
    expect(calls.solves).toBe(1);
  });

  it("still checks an English exam answered with Portuguese titles", async () => {
    const { shown } = solve("5.2. Calculate the flux of the curl of F through the disk S, with the normal (0, 0, 1).");
    shown.choose("solution");
    await until(() => shown.confirmReasons.length > 0 || shown.state.kind === "ready");
    expect(shown.confirmReasons).toContain("language mismatch");
  });
});
