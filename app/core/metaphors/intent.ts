export const fold = (s: string) =>
  s
    .normalize("NFKD")
    .replace(/\p{M}/gu, "")
    .toLowerCase()
    .match(/[\p{L}\p{N}]+/gu)
    ?.join(" ") ?? "";
/** The student asks for a picture of the idea, in the words people use for it. */
const asks =
  /\b(?:analog[a-z]*|metafora[a-z]*|metaphor[a-z]*|compar(?:a|ar|es|e|acao|acoes|ison|isons)|dia a dia|everyday|vida real|real life|nao percebo o que|como se fosse[a-z]*|e como se|e como o que|imagem mental|(?:algo|alguma coisa|uma coisa) (?:parecid[ao]|do quotidiano)|quotidiano|(?:exemplo|example) (?:simples|pratico|concreto|visual|simple|practical)|(?:mostra|explica|ve|ver|show|explain)[a-z ]{0,18} (?:em|in) (?:3d|tres dimensoes)|like i m (?:five|5)|como se (?:eu )?tivesse [a-z0-9]+ anos)\b/;
/** Asking the mascot to compare two things of the exercise is not asking for an analogy. */
const comparesData =
  /\bcompar[a-z]+ (?:os|as|o|a) (?:dois|duas|resultados?|valor(?:es)?|alineas?|opc(?:ao|oes)|graficos?)\b/;
export const requested = (doubt?: string | null) => {
  const text = fold(doubt ?? "");
  return asks.test(text) && !comparesData.test(text);
};
const small = new Set(
  "a o as os um uma uns umas de do da dos das e em no na nos nas ao aos ou the an of in on and to".split(" "),
);
/** One word in its singular: «reações» and «reação», «resistências» and «resistência» match each other. */
const singular = (word: string) =>
  word.length < 4
    ? word
    : word
        .replace(/oes$/, "ao")
        .replace(/ais$/, "al")
        .replace(/eis$/, "el")
        // «electrons», «equations», before «nuvens», «jovens».
        .replace(/(..)ons$/, "$1on")
        .replace(/ns$/, "m")
        .replace(/res$/, "r")
        .replace(/s$/, "");
/**
 * The words that carry the meaning, in the singular, with the small ones left out: a trigger «declive de uma reta»
 * also finds «o declive da reta». A phrase made only of small words keeps them.
 */
export const terms = (text: string): string[] => {
  const words = fold(text).split(" ").filter(Boolean);
  const kept = words.filter((word) => !small.has(word));
  return (kept.length ? kept : words).map(singular);
};
