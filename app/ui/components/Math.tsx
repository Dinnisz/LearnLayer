// LaTeX on screen: KaTeX, after the Mac's own clean-up (`LatexText.normalized`). The commands the Mac's renderer
// knows and KaTeX doesn't are macros here (docs/DECISOES.md). A formula KaTeX can't read is shown as plain Unicode,
// never as an error.

import katex from "katex";
import { memo, useLayoutEffect, useMemo, useRef } from "react";
import { latexToUnicode, normalized } from "@core/math/latexText";
import { CodeText } from "@core/code/codeText";
import { NoteMath } from "@core/math/noteMath";
import { latexOperators, readableOperators } from "@core/math/operators";
import { decimalQuantities, uprightSpecies } from "@core/math/units";
import { CodeBlockView } from "./CodeBlockView";

const macros: Record<string, string> = {
  "\\decimalcomma": "{,}",
  "\\sen": "\\operatorname{sen}",
  "\\tg": "\\operatorname{tg}",
  "\\cotg": "\\operatorname{cotg}",
  "\\arcsen": "\\operatorname{arcsen}",
  "\\arctg": "\\operatorname{arctg}",
  "\\cosec": "\\operatorname{cosec}",
  // The euro sign's packages («P = 160\\text{ \\euro}» was set as plain «Q_d(P) = Qₛ», 2027-01-01).
  "\\euro": "\\text{€}",
  "\\EUR": "\\text{€}",
  "\\texteuro": "\\text{€}",
};

/**
 * A matrix's fractions at full size, its rows a little apart: in `pmatrix` KaTeX sets each entry in text style, and
 * «1/(s²(s−1))» came out small and crammed against the row under it (prompt of 2026-11-24, point 4).
 */
export function roomyMatrices(latex: string): string {
  return arrowsKeepNext(latex).replace(
    /\\begin\{([pbvBV]?matrix)\}([\s\S]*?)\\end\{\1\}/gu,
    (_whole, kind: string, body: string) =>
      `\\begin{${kind}}${body.replace(/\\frac(?=\s*\{)/gu, "\\dfrac").replace(/\\\\(?!\s*\[)/gu, "\\\\[4pt]")}\\end{${kind}}`,
  );
}

/**
 * An arrow kept with what follows it: inline, KaTeX may break a line right after a relation, and «⇒» was left alone on
 * a line of MatA 2026 12's answer (live test 2026-11-24).
 */
export function arrowsKeepNext(latex: string): string {
  return latex.replace(/\\(Rightarrow|implies|Longrightarrow|Leftrightarrow|iff)(?![A-Za-z])/gu, "\\$1\\nobreak");
}

/** «\\[6pt]» as a plain row break «\\»: the spacing is put back after the clean-up (`roomyRows`, `roomyMatrices`). */
export function withoutRowSpacing(latex: string): string {
  return latex.replace(/\\\\\s*\[\s*-?\d*\.?\d+\s*(?:pt|em|ex|mm|mu)\s*\]/gu, "\\\\");
}

/** The branches of `cases` a little apart, as the model asks for: fractions on two rows otherwise touch. */
export function roomyRows(latex: string): string {
  return latex.replace(
    /\\begin\{(d?cases)\}([\s\S]*?)\\end\{\1\}/gu,
    (_whole, kind: string, body: string) =>
      `\\begin{${kind}}${body.replace(/\\\\(?!\s*\[)/gu, "\\\\[6pt]")}\\end{${kind}}`,
  );
}

/** `cases` as `dcases`, whose branches are set in display style. */
export const displayCases = (latex: string) =>
  latex.replace(/\\(begin|end)\{cases\}/g, (_whole, edge: string) => `\\${edge}{dcases}`);

/**
 * `latex` cleaned up for KaTeX. The Mac's clean-up drops `\begin{array}` and `\hline` because its renderer builds a
 * table from bare «&» and «\\»; KaTeX needs the environment, so a sign table in a step came out as one line of
 * plain text (Mac report B, Q14). A formula that is one table keeps it, and its cells are still cleaned up.
 */
export function readyForKatex(latex: string): string {
  const table = /^\s*\\begin\{array\}(\{[^{}]*\})([\s\S]*)\\end\{array\}\s*$/.exec(latex);
  // A decimal quantity's comma kept tight, its unit apart (`decimalQuantities`, Mac report 2026-11-23, B12).
  // The matrices' row spacing goes in after the clean-up: it read «\\[4pt]-1 … \\[4pt]» as an interval «]-1, …[» and
  // broke a column vector's formula into plain text (CDI3 1(b), live test 2026-11-24).
  // The model's own row spacing («\\[6pt]» between the branches of `cases`) is taken out before the clean-up too, which
  // read «[6pt] 0, b < r < c \\[6pt]» as an interval and set E(r) of a Gauss item in plain text (live test 2026-11-25),
  // and put back after it (`roomyRows`).
  const clean = (piece: string) =>
    roomyRows(roomyMatrices(normalized(latexOperators(decimalQuantities(withoutRowSpacing(piece))))));
  if (!table || /\\(?:begin|end)\{array\}/.test(table[2]!)) return clean(latex);
  const rows = table[2]!.split(/\\hline(?![A-Za-z])/);
  const body = rows.map(clean).join(" \\hline ");
  return `\\begin{array}${table[1]} ${body} \\end{array}`;
}

/** Why KaTeX can't read `latex` («Expected 'EOF', got '&'»), without the formula; null when it can. */
export function typesetError(latex: string, display = true): string | null {
  const ready = readyForKatex(latex);
  try {
    katex.renderToString(display ? displayCases(ready) : ready, {
      displayMode: display,
      throwOnError: true,
      macros: { ...macros },
      strict: "ignore",
      output: "html",
    });
    return null;
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    return message
      .replace(/^KaTeX parse error:\s*/u, "")
      .split(" at position")[0]!
      .slice(0, 80);
  }
}

/** HTML for `latex`, or null when KaTeX can't read it. */
export function typeset(latex: string, display = false): string | null {
  try {
    const ready = readyForKatex(latex);
    // A displayed piecewise formula keeps its fractions full size (`dcases`): in `cases` KaTeX sets each branch in text
    // style, and «(e^{x−3} − 1)/(x² − 9)» came out small beside the rest (Mac report B).
    return katex.renderToString(display ? displayCases(ready) : ready, {
      displayMode: display,
      throwOnError: true,
      macros: { ...macros },
      strict: "ignore",
      output: "html",
    });
  } catch {
    return null;
  }
}

/**
 * HTML for `latex` set in display style but inline, so a piece of a line typesets at the size the whole line has and
 * sits on a baseline (the equation morph measures pieces this way); null when KaTeX can't read it.
 */
export function typesetInlineDisplay(latex: string): string | null {
  try {
    return katex.renderToString("\\displaystyle " + readyForKatex(latex), {
      displayMode: false,
      throwOnError: true,
      macros: { ...macros },
      strict: "ignore",
      output: "html",
    });
  } catch {
    return null;
  }
}

/** The first piece of maths in a question's reading that KaTeX can't draw; null when everything typesets. A reading
 * with such a piece is never shown: it would come out as stripped LaTeX (`RenderedQuestion.untypesetMath`). */
export function untypesetMath(blocks: readonly { type: string; text: string | null }[]): string | null {
  for (const block of blocks) {
    const text = block.text ?? "";
    if (block.type === "formula") {
      if (text.trim() !== "" && typeset(text, true) === null) return text;
      continue;
    }
    if (block.type !== "text") continue;
    for (const match of text.matchAll(/\$\$([^$]+)\$\$|\$([^$\n]+)\$/g)) {
      const latex = match[1] ?? match[2] ?? "";
      if (typeset(latex) === null) return latex;
    }
  }
  return null;
}

export const MathView = memo(function MathView({
  latex,
  display = false,
  className,
}: {
  latex: string;
  display?: boolean;
  className?: string;
}) {
  const html = useMemo(() => typeset(latex, display), [latex, display]);
  const holder = useRef<HTMLSpanElement>(null);
  // A displayed formula wider than its column is set smaller until it fits (Mac report I10: a long line of a solution
  // was cut at the right edge, with nothing to show more was there), measured again when the column changes width.
  useLayoutEffect(() => {
    const element = holder.current;
    const column = element?.parentElement;
    if (!display || html === null || !element || !column) return;
    // The size goes on KaTeX's own block, never on the holder: the holder carries the step's class, whose font size is
    // animated as the lesson lights the step (`.lesson-lit .stage-step-latex`). Taking the size off the holder and
    // putting it back started that transition again on every measure, the step grew and shrank, the observer measured
    // again, and a formula wider than its step shook for as long as it was lit (Dinis, 2026-11-28).
    const sized = element.querySelector<HTMLElement>(".katex-display") ?? element;
    const fit = () => {
      sized.style.removeProperty("font-size");
      const formula = element.querySelector<HTMLElement>(".katex-display > .katex") ?? element;
      const scale = fitScale(formula.scrollWidth, column.clientWidth);
      if (scale < 1) sized.style.setProperty("font-size", `${scale}em`);
    };
    fit();
    const observer = new ResizeObserver(fit);
    observer.observe(column);
    return () => observer.disconnect();
  }, [display, html]);
  if (html === null) return <span className={className}>{latexToUnicode(latex)}</span>;
  return <span ref={holder} className={className} dangerouslySetInnerHTML={{ __html: html }} />;
});

/** The smallest share of its size a displayed formula is set at to fit its column; past that, it scrolls sideways. */
export const smallestFit = 0.72;

/** How much a formula `natural` wide is shrunk to fit `available`: 1 when it fits, never below `smallestFit`. */
export function fitScale(natural: number, available: number): number {
  if (natural <= 0 || available <= 0 || natural <= available + 0.5) return 1;
  return Math.max(smallestFit, available / natural);
}

/**
 * Text with inline maths between `$…$` or `\(…\)`, and programs kept line for line in their own block (the Mac's
 * `ProseAndCode`); everything else is plain text.
 */
export const MathText = memo(function MathText({ text, className }: { text: string; className?: string }) {
  const segments = useMemo(() => CodeText.segments(text), [text]);
  if (segments.some((segment) => segment.kind === "code"))
    return (
      <span className={`prose-and-code${className ? ` ${className}` : ""}`}>
        {segments.map((segment, index) =>
          segment.kind === "code" ? (
            <CodeBlockView key={index} block={segment.block} />
          ) : (
            <InlineMath key={index} text={segment.text} />
          ),
        )}
      </span>
    );
  return <InlineMath text={text} className={className} />;
});

const InlineMath = memo(function InlineMath({ text, className }: { text: string; className?: string }) {
  const pieces = useMemo(() => {
    const result: { math: boolean; value: string }[] = [];
    const pattern = /\$\$([^$]+)\$\$|\$([^$\n]+)\$|\\\((.+?)\\\)/g;
    let last = 0;
    for (const match of text.matchAll(pattern)) {
      if (match.index > last) result.push({ math: false, value: text.slice(last, match.index) });
      result.push({ math: true, value: match[1] ?? match[2] ?? match[3] ?? "" });
      last = match.index + match[0].length;
    }
    if (last < text.length) result.push({ math: false, value: text.slice(last) });
    return result;
  }, [text]);
  return (
    <span className={className}>
      {pieces.map((piece, index) =>
        piece.math ? <MathView key={index} latex={piece.value} /> : <span key={index}>{piece.value}</span>,
      )}
    </span>
  );
});

/**
 * A step's note (`NoteText`): a sentence with maths inside it ("f' < 0 em ]−∞, 0["), the maths typeset where it is
 * and the words left as text (`NoteMath.pieces`); a program in it kept line for line in its own block.
 */
export const NoteText = memo(function NoteText({ text, className }: { text: string; className?: string }) {
  const segments = useMemo(() => CodeText.segments(text), [text]);
  return (
    <span className={`prose-and-code${className ? ` ${className}` : ""}`}>
      {segments.map((segment, index) =>
        segment.kind === "code" ? (
          <CodeBlockView key={index} block={segment.block} />
        ) : (
          <NoteWords key={index} text={segment.text} />
        ),
      )}
    </span>
  );
});

const NoteWords = memo(function NoteWords({ text }: { text: string }) {
  // Maths pieces that follow each other with no words between are one formula: «H_3O^+» came as «H_3» and «O^+»,
  // each set apart, and a species could not be told as one.
  const pieces = useMemo(
    () =>
      NoteMath.pieces(text)
        .filter((piece) => piece.isMath || piece.text !== "")
        .reduce<ReturnType<typeof NoteMath.pieces>>((merged, piece) => {
          const last = merged[merged.length - 1];
          if (last && last.isMath && piece.isMath && !last.isLatex && !piece.isLatex)
            merged[merged.length - 1] = { ...last, text: last.text + piece.text };
          else merged.push(piece);
          return merged;
        }, []),
    [text],
  );
  if (!pieces.some((piece) => piece.isMath)) {
    // "$…$" maths as Unicode, never the marks themselves.
    const line = NoteMath.plainText(text);
    return <span>{/\|\^\{|_\{/.test(line) ? latexToUnicode(line) : readableOperators(line)}</span>;
  }
  return (
    <span>
      {pieces.map((piece, index) =>
        piece.isMath ? (
          // A chemical species in the sentence («H₃O⁺») upright, not in a variable's italics (`uprightSpecies`).
          <MathView key={index} latex={uprightSpecies(piece.isLatex ? piece.text : NoteMath.latex(piece.text))} />
        ) : (
          <span key={index}>{readableOperators(piece.text)}</span>
        ),
      )}
    </span>
  );
});
