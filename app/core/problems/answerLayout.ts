// How a written answer (a question about the exercise, a selected passage) is laid out on the stage: each item the
// model returns is cut into its lines, and a line is a sentence, a formula on its own (`$$…$$`, `\[…\]`) or the item of
// a list ("- …", "1. …"). Before this, an item's lines ran together in one paragraph and a formula meant to stand
// apart sat in the middle of the words (Dinis, 2026-12-19).

export type AnswerBlock =
  | { kind: "text"; text: string }
  | { kind: "formula"; latex: string }
  | { kind: "list"; ordered: boolean; items: string[] };

const displayed = /^(?:\$\$([\s\S]+?)\$\$|\\\[([\s\S]+?)\\\])[.,;:]?$/u;
const bullet = /^[-•*–]\s+(.+)$/u;
const numbered = /^\d{1,2}[.)]\s+(.+)$/u;

/** Markdown emphasis the model may write («**Resposta:**») without its marks: the stage has its own type. */
const withoutEmphasis = (text: string) =>
  text.replace(/\*\*(.+?)\*\*/gu, "$1").replace(/(?<![\w*])__(.+?)__(?![\w*])/gu, "$1");

export const AnswerLayout = {
  blocks(paragraph: string): AnswerBlock[] {
    const text = paragraph.trim();
    if (text === "") return [];
    // A program keeps its lines exactly as they are: the code block is drawn by the text view.
    if (text.includes("```")) return [{ kind: "text", text }];
    // A displayed formula may run across lines: it is joined into one before the lines are read.
    const joined = text.replace(
      /\$\$([\s\S]+?)\$\$/gu,
      (_, latex: string) => `$$${latex.trim().replace(/\s*\n\s*/gu, " ")}$$`,
    );
    const blocks: AnswerBlock[] = [];
    for (const raw of joined.split(/\n+/u)) {
      const line = withoutEmphasis(raw.trim());
      if (line === "") continue;
      const formula = displayed.exec(line);
      if (formula) {
        blocks.push({ kind: "formula", latex: (formula[1] ?? formula[2] ?? "").trim() });
        continue;
      }
      const dotted = bullet.exec(line);
      const item = dotted ?? numbered.exec(line);
      if (item) {
        const ordered = dotted === null;
        const last = blocks[blocks.length - 1];
        if (last?.kind === "list" && last.ordered === ordered) last.items.push(item[1]!);
        else blocks.push({ kind: "list", ordered, items: [item[1]!] });
        continue;
      }
      blocks.push({ kind: "text", text: line });
    }
    return blocks;
  },
};
