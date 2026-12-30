import { describe, expect, it } from "vitest";
import { reportAddress, reportLink, reportLinkLimit, type ReportMail } from "./report";

const mail = (over: Partial<ReportMail> = {}): ReportMail => ({
  subject: "Explicação errada",
  prompt: "O que está errado?",
  excerpts: [
    { title: "Pergunta", text: "Calcula a área & o perímetro." },
    { title: "Resposta", text: "A = 12 cm²" },
  ],
  footer: "LearnLayer 0.1.4 · windows",
  ...over,
});

const body = (link: string) => new URL(link).searchParams.get("body") ?? "";

describe("reportLink", () => {
  it("writes to support with the question, the answer and the version", () => {
    const link = reportLink(mail());
    expect(link.startsWith(`mailto:${reportAddress}?subject=`)).toBe(true);
    expect(new URL(link).searchParams.get("subject")).toBe("Explicação errada");
    expect(body(link)).toContain("Calcula a área & o perímetro.");
    expect(body(link)).toContain("A = 12 cm²");
    expect(body(link)).toContain("LearnLayer 0.1.4 · windows");
  });

  it("leaves out an excerpt with no text", () => {
    const link = reportLink(mail({ excerpts: [{ title: "Resposta", text: "  " }] }));
    expect(body(link)).not.toContain("Resposta");
  });

  it("shortens long excerpts so the mail app accepts the link", () => {
    const long = "ação ∫ 😀 ".repeat(2000);
    const link = reportLink(
      mail({
        excerpts: [
          { title: "Pergunta", text: long },
          { title: "Resposta", text: long },
        ],
      }),
    );
    expect(link.length).toBeLessThanOrEqual(reportLinkLimit);
    expect(body(link)).toContain("Resposta");
    expect(body(link)).toContain("…");
  });
});
