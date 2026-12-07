import { describe, expect, it } from "vitest";
import { VoiceDoubt } from "./voiceDoubt";

describe("a question asked aloud, for the lesson", () => {
  const steps = ["Derivar f", "Igualar a zero", "Estudar o sinal"];

  it("keeps the student's words", () => {
    expect(VoiceDoubt.doubt("  explica a pergunta ", steps)).toBe("explica a pergunta");
  });

  it("names the step the student asks about", () => {
    expect(VoiceDoubt.doubt("explica o passo 3 melhor", steps)).toBe(
      'explica o passo 3 melhor\n(They mean Step 3 of the written solution: "Estudar o sinal". Point at it.)',
    );
    expect(VoiceDoubt.doubt("não percebi o último passo", steps)).toContain("Step 3");
  });

  it("leaves a step that is not there alone", () => {
    expect(VoiceDoubt.doubt("explica o passo 7", steps)).toBe("explica o passo 7");
  });
});
