import type { Part } from "../problems/problemSolution";

/** For a student who can't send from the app. */
export const supportAddress = "ola@getlearnlayer.com";

/**
 * What can be wrong with an explanation, in the order of the menu; the label is its translation key. The server
 * refuses any other kind (backend/src/reports.ts).
 */
export const reportKinds = [
  ["wrong_answer", "The answer or a step is wrong"],
  ["misread", "It read the question wrong"],
  ["unclear", "I can’t follow the explanation"],
  ["figure", "The figure is wrong"],
  ["inappropriate", "It’s offensive or unsuitable"],
  ["other", "Something else"],
] as const;

export type ReportKind = (typeof reportKinds)[number][0];

/** The server's limit on the student's own words. */
export const maxReportDetails = 2000;

/** The exercise a report is about: its statement and the explanation, as plain text. */
export interface ReportSubject {
  question: string;
  solution: string;
  subject: string | null;
}

export interface ExplanationReport extends ReportSubject {
  kind: ReportKind;
  details: string;
  version: string;
  platform: string;
}

/** A solution as text to read in the admin panel: the answer, then each step with its formula and its reason. */
export function solutionText(part: Pick<Part, "answer" | "cards" | "steps" | "paragraphs">): string {
  const steps =
    part.cards && part.cards.length > 0
      ? part.cards.map((card) =>
          [
            card.title,
            card.latex,
            ...(card.branches ?? []).map((branch) => `${branch.title}: ${branch.latex}`),
            card.note ?? "",
          ]
            .filter((line) => line.trim() !== "")
            .join("\n"),
        )
      : part.steps;
  return [
    part.answer.text,
    ...steps.map((step, index) => `${index + 1}. ${step}`),
    ...(part.paragraphs ?? []).map((paragraph) => paragraph.text),
  ]
    .filter((block) => block.trim() !== "")
    .join("\n\n");
}
