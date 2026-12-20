export const fold = (s: string) =>
  s
    .normalize("NFKD")
    .replace(/\p{M}/gu, "")
    .toLowerCase()
    .match(/[\p{L}\p{N}]+/gu)
    ?.join(" ") ?? "";
export const requested = (doubt?: string | null) =>
  /\b(analogia|compar[a-z]*|dia a dia|analogy|analogies|nao percebo o que|everyday)\b/.test(fold(doubt ?? ""));
