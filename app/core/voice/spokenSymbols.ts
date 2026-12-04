// Maths signs left in a sentence the voice reads (≥, →, √, ∞, x²), said as words. Sent as they are, the speech model
// read them badly or not at all (Mac report D, point 11.3). European Portuguese words, never Brazilian.

const words: Record<"pt" | "en", [RegExp, string][]> = {
  pt: [
    [/≥|⩾/gu, " maior ou igual a "],
    [/≤|⩽/gu, " menor ou igual a "],
    [/≠/gu, " diferente de "],
    [/≈/gu, " aproximadamente "],
    [/±/gu, " mais ou menos "],
    [/[⇒⟹]/gu, ", logo, "],
    [/[⇔⟺]/gu, " se e só se "],
    [/→/gu, " tende para "],
    [/∞/gu, " infinito "],
    [/√\s*\(?/gu, " raiz de "],
    [/∈/gu, " pertence a "],
    [/[×·]/gu, " vezes "],
    [/÷/gu, " a dividir por "],
    [/π/gu, " pi "],
    [/²/gu, " ao quadrado "],
    [/³/gu, " ao cubo "],
    [/′′|''/gu, " duas linhas "],
    [/′/gu, " linha "],
  ],
  en: [
    [/≥|⩾/gu, " greater than or equal to "],
    [/≤|⩽/gu, " less than or equal to "],
    [/≠/gu, " not equal to "],
    [/≈/gu, " approximately "],
    [/±/gu, " plus or minus "],
    [/[⇒⟹]/gu, ", so, "],
    [/[⇔⟺]/gu, " if and only if "],
    [/→/gu, " tends to "],
    [/∞/gu, " infinity "],
    [/√\s*\(?/gu, " the square root of "],
    [/∈/gu, " is in "],
    [/[×·]/gu, " times "],
    [/÷/gu, " divided by "],
    [/π/gu, " pi "],
    [/²/gu, " squared "],
    [/³/gu, " cubed "],
    [/′′|''/gu, " double prime "],
    [/′/gu, " prime "],
  ],
};

/** `text` with the maths signs a voice can't read said in `language`'s words. */
export function spokenSymbols(text: string, language: "pt" | "en"): string {
  let spoken = text;
  for (const [sign, said] of words[language]) spoken = spoken.replace(sign, said);
  return spoken
    .replace(/ {2,}/gu, " ")
    .replace(/ ([,.;:!?])/gu, "$1")
    .trim();
}
