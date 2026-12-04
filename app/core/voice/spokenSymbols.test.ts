import { describe, expect, it } from "vitest";
import { spokenSymbols } from "./spokenSymbols";

describe("maths signs said as words (Mac report D, point 11.3)", () => {
  it("in European Portuguese", () => {
    expect(spokenSymbols("Como x ≥ 0, a raiz √3 existe.", "pt")).toBe(
      "Como x maior ou igual a 0, a raiz raiz de 3 existe.",
    );
    expect(spokenSymbols("Quando x → ∞, f′ é x².", "pt")).toBe(
      "Quando x tende para infinito, f linha é x ao quadrado.",
    );
  });

  it("in English", () => {
    expect(spokenSymbols("x ≤ 2 and y ≠ 0", "en")).toBe("x less than or equal to 2 and y not equal to 0");
  });

  it("leaves plain words alone", () => {
    expect(spokenSymbols("Vamos ao passo dois.", "pt")).toBe("Vamos ao passo dois.");
  });
});
