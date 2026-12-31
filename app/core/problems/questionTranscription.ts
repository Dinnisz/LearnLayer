// Port of LearnLayer/Problems/QuestionTranscription.swift @ ref 2026-11-04 (the prompt rules are in
// core/prompts/problemPrompt.ts; `looksGarbled` is `transcriptionLooksGarbled` in textChecks.ts).
//
// The question as a model read it from the picture, in order: prose with inline maths, display formulas, and where
// the figures are. The app typesets it, so the student never sees the raw crop or the computer's own (garbled)
// reading of it.

import { Rects, type Rect } from "../pdf/page";
import { imagesFingerprint } from "../ai/diskCache";

export interface TranscriptionBlock {
  /** "text", "formula" or "figure". */
  type: string;
  /** Prose with `$…$` for typeset maths (text), or LaTeX (formula). */
  text: string | null;
  /** Where it is in the picture: x, y, width, height as shares (0 to 1) of the picture. */
  box: number[] | null;
  /** A figure's label ("A", "Figura 1"), shown under it. */
  caption: string | null;
}

export interface QuestionTranscription {
  blocks: TranscriptionBlock[];
}

const optionalString = (value: unknown) => (typeof value === "string" ? value : null);

/** One block as the model wrote it: a missing or odd field is empty, the type lower-cased ("text" by default). */
/**
 * A formula block's LaTeX without the one pair of maths delimiters round all of it («$f(x) = …$», «\[ … \]»): the
 * block is maths already, and KaTeX can't read a «$» (Mac report B: the fast model's piecewise function was dropped
 * for it, and the stage stayed on the crop).
 */
export function formulaWithoutDelimiters(latex: string): string {
  const text = latex.trim();
  const pairs: [string, string][] = [
    ["$$", "$$"],
    ["\\[", "\\]"],
    ["\\(", "\\)"],
    ["$", "$"],
  ];
  for (const [open, close] of pairs) {
    if (text.length <= open.length + close.length || !text.startsWith(open) || !text.endsWith(close)) continue;
    const inner = text.slice(open.length, text.length - close.length);
    // «$a$ and $b$», «\(a\) + \(b\)»: two pieces, not one wrapped formula.
    if (inner.includes("$") || inner.includes(open) || inner.includes(close)) return latex;
    return inner.trim();
  }
  return latex;
}

export function decodeBlock(value: unknown): TranscriptionBlock {
  const record = typeof value === "object" && value !== null ? (value as Record<string, unknown>) : {};
  const box =
    Array.isArray(record["box"]) && record["box"].every((item) => typeof item === "number") ? record["box"] : null;
  const type = (optionalString(record["type"]) ?? "text").toLowerCase();
  const text = optionalString(record["text"]);
  const formula = type === "formula" && text !== null ? formulaWithoutDelimiters(text) : text;
  // Several formulas with words between them, each in its own `$…$` («i) $a$, ii) $b$»), are a line of text.
  const isLine = type === "formula" && formula !== null && /^(?:[^$]*\$[^$]+\$)+[^$]*$/u.test(formula);
  return {
    type: isLine ? "text" : type,
    text: formula,
    box: box as number[] | null,
    caption: optionalString(record["caption"]),
  };
}

/** A list of blocks, or null when it is not a list of objects. */
export function decodeBlocks(value: unknown): TranscriptionBlock[] | null {
  if (
    !Array.isArray(value) ||
    !value.every((item) => typeof item === "object" && item !== null && !Array.isArray(item))
  )
    return null;
  return value.map(decodeBlock);
}

const partLabelPattern = /^\s*(?:\d+\s*\.?\s*)?\(?([ivx]+|[a-z])\)(?=\s|$)/gmu;
const numberPattern = /\d+(?:[.,]\d+)?/gu;
const optionPattern = /^\s*\(?[A-Ha-h][.)]\s/u;

export const Transcriptions = {
  isFigure: (block: TranscriptionBlock) => block.type === "figure",

  /**
   * The text or formula block a step's focus falls in, by index (`RenderedQuestion.focus` @ 5701363): the first one
   * whose band of the picture holds the focus's centre. Null when the centre is on a figure (`figures`, the figure
   * boxes as drawn: the figure has its own mark) or on no block with a box, so no mark is better than a wrong one.
   */
  focusedBlock(
    focus: { x: number; y: number; w: number; h: number },
    blocks: readonly TranscriptionBlock[],
    figures: readonly Rect[],
  ): number | null {
    const centre = { x: focus.x + focus.w / 2, y: focus.y + focus.h / 2 };
    if (![centre.x, centre.y].every(Number.isFinite)) return null;
    const onFigure = figures.some(
      (box) =>
        centre.x >= box.x - 0.01 &&
        centre.x <= box.x + box.width + 0.01 &&
        centre.y >= box.y - 0.01 &&
        centre.y <= box.y + box.height + 0.01,
    );
    if (onFigure) return null;
    const index = blocks.findIndex((block) => {
      if (block.type === "figure") return false;
      const box = Transcriptions.rect(block);
      return box !== null && centre.y >= box.y && centre.y <= box.y + box.height;
    });
    return index >= 0 ? index : null;
  },

  /** The box as a rectangle in the unit square, kept inside it; null when it is not one. */
  rect(block: TranscriptionBlock): Rect | null {
    const box = block.box;
    if (!box || box.length !== 4 || !box.every(Number.isFinite)) return null;
    const x = Math.min(Math.max(box[0]!, 0), 1);
    const y = Math.min(Math.max(box[1]!, 0), 1);
    const width = Math.min(Math.max(box[2]!, 0), 1 - x);
    const height = Math.min(Math.max(box[3]!, 0), 1 - y);
    if (width <= 0.01 || height <= 0.005) return null;
    return { x, y, width, height };
  },

  /**
   * Where the figure of block `index` is in the picture: the model's box, grown to the whole figure the app found in
   * the ink when the box covers part of it (a circuit was shown without its left side and its base, live test
   * 2026-12-30). Not when another figure of the reading is in the same ink: the model told them apart. A block without
   * a box takes the figure found in its turn. When the reading has one figure and the ink one figure at another
   * height of the same column, the ink is right: the model gives heights on another scale, and a strip of text was shown (circuit
   * question 4, live test 2026-12-31).
   */
  figureRect(transcription: QuestionTranscription, index: number, found: readonly Rect[]): Rect | null {
    const figures = transcription.blocks.flatMap((block, at) => (block.type === "figure" ? [at] : []));
    const block = transcription.blocks[index];
    if (!block) return null;
    const box = Transcriptions.rect(block);
    if (!box) return found[figures.indexOf(index)] ?? null;
    const shared = (a: Rect, b: Rect) => {
      const both = Rects.intersection(a, b);
      return both ? (both.width * both.height) / Math.min(a.width * a.height, b.width * b.height) : 0;
    };
    const ink = found[0];
    if (figures.length === 1 && found.length === 1 && ink) {
      const across = Math.min(box.x + box.width, ink.x + ink.width) - Math.max(box.x, ink.x);
      const sameColumn = across >= 0.5 * Math.min(box.width, ink.width);
      const isHigher =
        box.y < ink.y - 0.02 && box.y + box.height < ink.y + ink.height - Math.max(0.02, 0.2 * ink.height);
      if (sameColumn && (isHigher || shared(box, ink) < 0.5)) return ink;
    }
    const others = figures.flatMap((at) => (at === index ? [] : [Transcriptions.rect(transcription.blocks[at]!)]));
    return found
      .filter((ink) => shared(box, ink) >= 0.5 && !others.some((other) => other && shared(other, ink) > 0.1))
      .reduce((whole, ink) => Rects.union(whole, ink) ?? whole, box);
  },

  /**
   * The question with one lettered part alone: the statement, the figures and `label`'s part («b)»), without its
   * sisters, as a question of a PDF shows the clicked item (Dinis, 2026-12-31). Everything when the parts can't be told
   * apart. For the screen only: the model still gets the whole question.
   */
  onlyPart(transcription: QuestionTranscription, label: string): QuestionTranscription {
    const wanted = /^\(?([a-z]|[ivx]+)\)$/u.exec(label.trim())?.[1];
    if (wanted === undefined) return transcription;
    const starts = /^\s*\(?([a-z]|[ivx]+)\)\s/u;
    // A block holding several parts, one a line, is one block a part.
    const blocks = transcription.blocks.flatMap((block) =>
      block.type === "text" && block.text !== null
        ? block.text.split(/\n(?=\s*\(?(?:[a-z]|[ivx]+)\)\s)/u).map((text) => ({ ...block, text }))
        : [block],
    );
    const letters = blocks.map((block) => (block.type === "text" ? starts.exec(block.text ?? "")?.[1] : undefined));
    const found = letters.filter((letter) => letter !== undefined);
    if (found.length < 2 || found.filter((letter) => letter === wanted).length !== 1) return transcription;
    // Two parts run together in one line can't be told apart.
    const next = String.fromCharCode(wanted.charCodeAt(0) + 1);
    const mine = blocks[letters.indexOf(wanted)]!.text ?? "";
    if (wanted.length === 1 && !found.includes(next) && new RegExp(`\\s\\(?${next}\\)\\s`, "u").test(mine))
      return transcription;
    const last = letters.findLastIndex((letter) => letter !== undefined);
    // Since the last letter: whose part a block goes on with. After a figure, or as text under the last part, it is the
    // question's own (its data, a note), and stays.
    let current: string | null = null;
    return {
      ...transcription,
      blocks: blocks.filter((block, index) => {
        if (block.type === "figure" || (index > last && block.type === "text")) current = null;
        else current = letters[index] ?? current;
        return current === null || current === wanted;
      }),
    };
  },

  /** What is worth showing: at least one block with something in it. */
  isUsable(transcription: QuestionTranscription): boolean {
    return transcription.blocks.some((block) => block.type === "figure" || (block.text ?? "").trim() !== "");
  },

  /** A formula block left empty: the reader saw a formula there and wrote none (a Windows rule; see DECISOES). */
  dropsFormula(transcription: QuestionTranscription): boolean {
    return transcription.blocks.some((block) => block.type === "formula" && (block.text ?? "").trim() === "");
  },

  /** The text the highlights are looked up in: prose with the `$` marks dropped and formulas as their LaTeX. */
  plainText(transcription: QuestionTranscription): string {
    return transcription.blocks
      .filter((block) => block.type !== "figure" && block.text !== null)
      .map((block) => block.text!.replaceAll("$", ""))
      .join("\n");
  },

  /** The numbers in a text, an exponent or index written as «³» or «₂» among them, as in `x^{3}` («12x³ − 5x³» read by
   * the computer as «12x3 - 5x3» was set aside as if every 3 were lost: SAT question 3, live test 2026-12-31). */
  numbers(text: string): string[] {
    const plain = text.replace(/[⁰¹²³⁴-⁹₀-₉]+/gu, (digits) => ` ${digits.normalize("NFKC")} `);
    return [...plain.matchAll(numberPattern)].map((match) => match[0].replaceAll(",", "."));
  },

  /**
   * An exponent of two digits or more the computer read glued to its letter («i37» for i³⁷) that the transcription
   * does not have: it lost a digit. MatA 2026 11 was shown with «i³» (live test 2026-11-24), one number in seven, which
   * `agrees` lets through. Null when every such exponent is there.
   */
  droppedExponent(transcription: QuestionTranscription, reading: string): string | null {
    const shown = new Set(Transcriptions.numbers(texts(transcription)));
    for (const match of reading.matchAll(/(?<=\p{L})\d{2,}(?![\d.,])/gu)) {
      if (!shown.has(match[0])) return match[0];
    }
    return null;
  },

  /**
   * A transcription that drops or changes the numbers the computer read is not shown: a wrong digit stated with
   * confidence is worse than a clean crop. With too few numbers to judge by, the transcription stands.
   */
  agrees(transcription: QuestionTranscription, reading: string): boolean {
    const expected = Transcriptions.numbers(reading);
    if (expected.length < 3) return true;
    const shown = new Set(Transcriptions.numbers(texts(transcription)));
    const missing = expected.filter((number) => !shown.has(number)).length;
    return missing / expected.length <= 0.4;
  },

  /** The part labels ("(ii)", "b)", "3(iii)") that open a block or a line of one, as "ii", "b", "iii". */
  partLabels(transcription: QuestionTranscription): Set<string> {
    const found = new Set<string>();
    for (const block of transcription.blocks) {
      if (block.text === null) continue;
      for (const match of block.text.matchAll(partLabelPattern)) found.add(match[1]!);
    }
    return found;
  },

  /**
   * This reading of a part's own picture with `label` («l)», «(b)»), the label the PDF prints, at the start of its
   * first line: what the reader put there in its place («1)», «I)», «|)» for «l)», «9)» for «q)») is replaced, and
   * with nothing read there the label is put in front. Unchanged when it already carries that label alone
   * (`QuestionTranscription.withPartLabel` @ 5701363).
   */
  withPartLabel(transcription: QuestionTranscription, label: string): QuestionTranscription {
    const bare = label.replace(/^[()[\] ]+|[()[\] ]+$/g, "");
    const labels = Transcriptions.partLabels(transcription);
    if (!bare || (labels.size === 1 && labels.has(bare))) return transcription;
    const index = transcription.blocks.findIndex(
      (block) => block.type !== "figure" && (block.text ?? "").trim() !== "",
    );
    const text = index >= 0 ? transcription.blocks[index]!.text : null;
    if (text === null || text === undefined) return transcription;
    const match = /^(\s*)(\$\s*)?[([]?[0-9A-Za-z|]{1,4}[)\]](?:\s+|(?=\$)|$)/.exec(text);
    const blocks = [...transcription.blocks];
    blocks[index] = {
      ...blocks[index]!,
      text: match
        ? `${label} ${match[2] !== undefined ? "$" : ""}${text.slice(match[0].length)}`
        : `${label} ${text.trim()}`,
    };
    return { blocks };
  },

  /** The letters a reader takes a part's letter for, in a label («1)», «I)» or «|)» for «l)», «9)» for «q)»). */
  labelLookalikes: { l: "1I|", i: "1l|", q: "9", g: "9", o: "0", s: "5", z: "2", b: "6" } as Readonly<
    Record<string, string>
  >,

  /**
   * This reading with the clicked part's letter in its label where the reader wrote a lookalike («1) \ln…» for part
   * l): only when it carries no part label and exactly one line opens with such a label. Unchanged otherwise
   * (`QuestionTranscription.withLookalikeLabel` @ 5701363).
   */
  withLookalikeLabel(transcription: QuestionTranscription, part: string | null): QuestionTranscription {
    const letters = part !== null ? Transcriptions.labelLookalikes[part] : undefined;
    if (part === null || letters === undefined || Transcriptions.partLabels(transcription).size > 0)
      return transcription;
    const escaped = letters.replace(/[\\\]^|-]/g, (character) => `\\${character}`);
    const pattern = new RegExp(`^(\\s*(?:\\$\\s*)?\\(?)([${escaped}])(\\))(?=\\s|\\$|$)`, "gm");
    const hits = transcription.blocks.flatMap((block, index) =>
      Array.from((block.text ?? "").matchAll(pattern), () => index),
    );
    if (hits.length !== 1) return transcription;
    const index = hits[0]!;
    const blocks = [...transcription.blocks];
    blocks[index] = {
      ...blocks[index]!,
      text: (blocks[index]!.text ?? "").replace(pattern, (_, open: string, __, close: string) => open + part + close),
    };
    return { blocks };
  },

  /** A reading of the clicked part `part` ("ii"): it carries that part's label and no other. */
  isOf(transcription: QuestionTranscription, part: string | null): boolean {
    if (part === null) return true;
    const labels = Transcriptions.partLabels(transcription);
    return labels.size === 1 && labels.has(part);
  },

  /**
   * A line of maths the computer read in the picture and the reading has nothing of: the model left the formula out
   * and wrote the words round it alone («…o valor do integral», with no integral: Calculus question 3, live test
   * 2026-12-31). The computer reads formulas badly, so only a line with almost no pair of characters in common counts,
   * and none when the reading has a figure (its labels are lines too) or already has a formula of its own.
   */
  missesFormula(transcription: QuestionTranscription, reading: string): boolean {
    if (transcription.blocks.some((block) => block.type !== "text")) return false;
    const bare = (text: string) =>
      text
        .replace(/\\(?:operatorname|mathrm|mathbb|text|left|right|frac|sqrt|quad|begin|end)(?![A-Za-z])/gu, " ")
        .normalize("NFKD")
        .toLowerCase()
        .replace(/[^\p{L}\p{N}]+/gu, "");
    const shown = bare(texts(transcription));
    return reading.split("\n").some((line) => {
      // Prose, an option and a label are not a formula's line, nor is a word cut at the window's edge.
      if (/\p{L}{4,}/u.test(line) || optionPattern.test(line) || !/[^\p{L}\s]/u.test(line)) return false;
      if (/^\s*(?:\d{1,2}|\(?[\d.,]+\)?|[★*✱]?\s*\d[\d.]*\(?\S*)\s*$/u.test(line)) return false;
      const letters = bare(line);
      if (letters.length < 2) return false;
      const pairs = Array.from({ length: letters.length - 1 }, (_, at) => letters.slice(at, at + 2));
      return pairs.filter((pair) => shown.includes(pair)).length / pairs.length < 0.3;
    });
  },

  /** Which check a reading fails, said for a log; null when it may be shown. `reading` is the text whose numbers it
   * must keep (null: no such check). */
  rejection(transcription: QuestionTranscription, part: string | null, reading: string | null): string | null {
    if (!Transcriptions.isUsable(transcription)) return "isUsable";
    // A formula block with nothing in it is a formula the reader saw and could not write: shown, the question would
    // lose its data (live test 2026-11-21: «f(x) = {4 − e^{3−x}… se x ≤ 3; …}» gone from MatA 2.2). The crop stays.
    if (Transcriptions.dropsFormula(transcription)) return "dropsFormula";
    if (!Transcriptions.isOf(transcription, part)) {
      const labels = [...Transcriptions.partLabels(transcription)].sort().join(", ");
      return `isOf(part: ${part ?? "-"}), labels [${labels}]`;
    }
    if (reading !== null && Transcriptions.missesFormula(transcription, reading)) return "missesFormula";
    if (reading !== null) {
      const dropped = Transcriptions.droppedExponent(transcription, reading);
      if (dropped !== null) return `droppedExponent ${dropped}`;
    }
    if (reading !== null && !Transcriptions.agrees(transcription, reading)) {
      const shown = new Set(Transcriptions.numbers(texts(transcription)));
      const all = Transcriptions.numbers(reading);
      const missing = all.filter((number) => !shown.has(number));
      return `agrees(withReading:), missing ${missing.join(" ")} of ${all.join(" ")}`;
    }
    return null;
  },

  /** The part a question's label names ("3(ii)" in group "3" is "ii"); null for a whole question. */
  part(label: string, group: string): string | null {
    if (label === group || !label.startsWith(group)) return null;
    const token = label
      .slice(group.length)
      .replace(/^[(). ]+|[(). ]+$/gu, "")
      .toLowerCase();
    return /^([ivx]+|[a-z])$/u.test(token) ? token : null;
  },

  /** This reading with `figures` in place of its own figure blocks: the i-th figure takes the i-th place, any left
   * over goes before the first option (or last), and a figure with no replacement is dropped. */
  replacingFigures(
    transcription: QuestionTranscription,
    figures: readonly TranscriptionBlock[],
  ): QuestionTranscription {
    const out: TranscriptionBlock[] = [];
    let next = 0;
    for (const block of transcription.blocks) {
      if (block.type !== "figure") {
        out.push(block);
        continue;
      }
      if (next < figures.length) out.push(figures[next++]!);
    }
    if (next < figures.length) {
      let at = out.findIndex((block) => optionPattern.test(block.text ?? ""));
      if (at < 0) at = out.length;
      out.splice(at, 0, ...figures.slice(next));
    }
    return { blocks: out };
  },

  /** Readings of pictures stacked one under the other as one question, each block's box brought to a share of the
   * whole from `share`, where its picture sits. A block with no box is given its picture's place. */
  stacked(pieces: readonly { transcription: QuestionTranscription; share: Rect }[]): QuestionTranscription {
    const blocks: TranscriptionBlock[] = [];
    for (const { transcription, share } of pieces) {
      for (const block of transcription.blocks) {
        const own = Transcriptions.rect(block) ?? { x: 0, y: 0, width: 1, height: 1 };
        blocks.push({
          ...block,
          box: [
            share.x + own.x * share.width,
            share.y + own.y * share.height,
            own.width * share.width,
            own.height * share.height,
          ],
        });
      }
    }
    return { blocks };
  },

  /** The question's own text as blocks, when nothing was read from a picture: one block per line. */
  fromPlainText(text: string): QuestionTranscription {
    const blocks = text
      .split("\n")
      .map((line) => line.trim())
      .filter((line) => line !== "")
      .map((line) => ({ type: "text", text: line.replaceAll("$", ""), box: null, caption: null }));
    return { blocks };
  },
};

function texts(transcription: QuestionTranscription): string {
  return transcription.blocks
    .map((block) => block.text)
    .filter((text): text is string => text !== null)
    .join(" ");
}

/**
 * Which picture sets are to be transcribed: the picture of a question shown by the app itself asks the model to
 * transcribe it; a question read from a PDF page, shown as the page, does not.
 */
export class TranscriptionRequests {
  private readonly requested = new Set<string>();

  async request(images: readonly Uint8Array[]): Promise<void> {
    if (images.length === 0) return;
    this.requested.add(await imagesFingerprint(images));
  }

  async isRequested(images: readonly Uint8Array[]): Promise<boolean> {
    if (images.length === 0) return false;
    return this.requested.has(await imagesFingerprint(images));
  }
}
