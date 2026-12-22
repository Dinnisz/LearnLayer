export const fold = (s: string) =>
  s
    .normalize("NFKD")
    .replace(/\p{M}/gu, "")
    .toLowerCase()
    .match(/[\p{L}\p{N}]+/gu)
    ?.join(" ") ?? "";
export const requested = (doubt?: string | null) =>
  /\b(analogias?|metaforas?|compar[a-z]*|dia a dia|vida real|imagem mental|analogy|analogies|metaphors?|nao percebo o que|everyday|real life)\b/.test(
    fold(doubt ?? ""),
  );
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
