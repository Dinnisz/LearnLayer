import { describe, expect, it } from "vitest";
import questions from "./fixtures/whenOffered.json";
import { ModelRouting } from "../ai/modelRouting";
import { headings, MetaphorSelector } from "./selection";

const offered = (question: string, subject: string, work: string) =>
  MetaphorSelector.candidates({ question, work, area: ModelRouting.area(subject as never), subject }).map((s) => s.id);

describe("when an analogy is offered", () => {
  it.each(questions.offered.map((x) => [x.id, x.q, x] as const))("%s for «%s»", (id, _, { q, subject, work }) => {
    expect(offered(q, subject, work)).toContain(id);
  });
  it.each(questions.silent.map((x) => [x.q, x] as const))("none for «%s»", (_, { q, subject, work }) => {
    expect(offered(q, subject, work)).toEqual([]);
  });
});

describe("the written solution as evidence", () => {
  const thrown = "Uma bola é lançada verticalmente para cima a 10 m/s. Que altura atinge?";
  const solution = (title: string, note: string) =>
    `Subject: Física\nTopic: Mecânica\nStep 1: ${title}\n  Why: ${note}`;
  it("counts what its headings name, not a word in a note", () => {
    expect(offered(thrown, "Física", solution("Altura", "Usa-se a lei de Hooke noutro caso"))).toEqual([]);
    expect(offered(thrown, "Física", solution("Lei de Hooke", "x"))).toContain("spring-mass");
  });
  it("has no headings when it is plain text", () => {
    expect(headings("Distribuição binomial")).toBeNull();
    expect(headings("Topic: A\nStep 1: B\n  Why: C")).toBe(" A\n B");
  });
  it("leaves out a topic of the group that the item's solution never names", () => {
    const group =
      "Uma mola está numa mesa. ".padEnd(450, "O texto do grupo continua. ") + "2. Calcule a massa da esfera.";
    expect(offered(group, "Física", solution("Massa da esfera", "m = ρV"))).not.toContain("spring-mass");
    expect(offered(group, "Física", solution("Massa da esfera", "Pela constante elástica da mola"))).toContain(
      "spring-mass",
    );
  });
});

it("reads «em série» as the phrase, not a series of powers", () => {
  expect(offered("Desenvolve a função numa série de potências.", "Física", "")).toEqual([]);
  expect(offered("Duas lâmpadas em série.", "Física", "")).toEqual(["water-circuit"]);
});
