// Port of `RenderedQuestion.markup` (LearnLayer/Problems/TranscriptionRenderer.swift @ ref 2026-11-04): the model's
// Markdown is never shown as marks. `**…**` is set bold, a pipe table becomes rows of cells (tab-separated), and the
// rule under its header is dropped. A `**` inside `$…$` is maths, not a mark.

export interface Markup {
  text: string;
  /** Bold stretches of `text`, as [start, end) in UTF-16 units. */
  bold: [number, number][];
  /** Italic stretches (`*…*`, `_…_`), as [start, end). */
  italic: [number, number][];
  hasTable: boolean;
}

export function markup(source: string): Markup {
  // A table: lines that start with a pipe and have another one; the rule under its header is not a row.
  const lines: string[] = [];
  let hasTable = false;
  for (const line of source.split("\n")) {
    const trimmed = line.trim();
    if (!trimmed.startsWith("|") || !trimmed.slice(1).includes("|")) {
      lines.push(line);
      continue;
    }
    hasTable = true;
    let cells = trimmed.slice(1);
    if (cells.endsWith("|")) cells = cells.slice(0, -1);
    const row = cells.split("|").map((cell) => cell.trim());
    if (row.every((cell) => cell !== "" && /^[-:]+$/u.test(cell) && cell.includes("-"))) continue;
    lines.push(row.join("\t"));
  }
  // The exam's star on a compulsory item («✱ 2.») read as an asterisk: «* 2.» drops it (Mac report D, point 5).
  const joined = lines.map((line) => line.replace(/^(\s*)[*✱]\s*(?=\d)/u, "$1")).join("\n");
  // Bold marks outside `$…$`, and italic ones (`*…*`, `_…_` between words) that the fast models write though the
  // prompt asks for no Markdown: «*Memorial do Convento*» showed its stars.
  let text = "";
  const bold: [number, number][] = [];
  const italic: [number, number][] = [];
  let open: number | null = null;
  let slanted = null as { mark: string; at: number } | null;
  let inMath = false;
  const isWordChar = (ch: string | undefined) => ch !== undefined && /[\p{L}\p{N}]/u.test(ch);
  for (let index = 0; index < joined.length; index++) {
    const ch = joined[index]!;
    if (ch === "$") inMath = !inMath;
    if (!inMath && ch === "*" && joined[index + 1] === "*") {
      const at = text.length;
      if (open !== null) {
        if (at > open) bold.push([open, at]);
        open = null;
      } else open = at;
      index += 1;
      continue;
    }
    if (!inMath && (ch === "*" || ch === "_")) {
      const before = joined[index - 1];
      const after = joined[index + 1];
      if (slanted?.mark === ch && before !== undefined && !/\s/u.test(before) && before !== ch && !isWordChar(after)) {
        if (text.length > slanted.at) italic.push([slanted.at, text.length]);
        slanted = null;
        continue;
      }
      // Opens only before a word, after a space or the line's start, with a closing mark further on the same line.
      const rest = joined.slice(
        index + 1,
        joined.indexOf("\n", index + 1) === -1 ? undefined : joined.indexOf("\n", index + 1),
      );
      // A run of marks («____», a blank to write on) is never one.
      if (slanted === null && !isWordChar(before) && before !== ch && isWordChar(after) && rest.includes(ch)) {
        slanted = { mark: ch, at: text.length };
        continue;
      }
    }
    text += ch;
  }
  return { text, bold, italic, hasTable };
}

/**
 * Where the letters of a leading part label are in `text` («l)», «(b)», «iv)»), as [start, end) in UTF-16 units; null
 * when there is none. They are set in italic: upright, the text face's «l)» is read as «1)», and «I)» passes for «l)»;
 * in italic each letter has a shape of its own. A digit («1)») is not a part's label
 * (`RenderedQuestion.partLabelLetters` @ 5701363).
 */
export function partLabelLetters(text: string): [number, number] | null {
  const match = /^\s*\(?([a-z]|[ivx]{1,4})\)(?=\s|\uFFFC|$)/d.exec(text);
  const range = (match as (RegExpExecArray & { indices?: [number, number][] }) | null)?.indices?.[1];
  return range ? [range[0], range[1]] : null;
}
