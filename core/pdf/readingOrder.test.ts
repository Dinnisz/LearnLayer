import { describe, expect, it } from "vitest";
import { ReadingOrder } from "./readingOrder";

describe("a stem whose sentence ends after its options", () => {
  it("gets its last words back before the options", () => {
    expect(ReadingOrder.stemBeforeOptions("Qual é o valor de\n(A) 1\n(B) 2\nquando x tende para zero?")).toBe(
      "Qual é o valor de quando x tende para zero?\n(A) 1\n(B) 2",
    );
  });

  it("leaves blanks to fill alone: «(a)» and «(b)» with nothing after them are not options (Português 2026, 3)", () => {
    const text =
      "nessa passagem, a ideia de (a) .\nreflete sobre (b) .\n(a) (b)\n(1) monumentalidade\n(3) a oposição entre as especificidades do\nespaço social lisboeta e o espaço físico\nenvolvente";
    expect(ReadingOrder.stemBeforeOptions(text)).toBe(text);
  });
});
