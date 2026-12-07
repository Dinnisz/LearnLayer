// A programming exercise with the program as the protagonist (2026-12-07, the Java quiz of «See it explain · Code»):
// the steps and the answer in words and code (never code in the maths' serif), and the program in the right column
// with the lines the answer is about marked in the one blue and the fix written under the line it replaces.

import { memo, useEffect, useMemo, useRef } from "react";
import { CodeExercise, type CodeRun, type Program } from "@core/code/codeExercise";
import { CodeTheme } from "@core/code/codeText";
import { codeTokens, type CodeLanguage } from "@core/code/codeTokenizer";
import type { Part } from "@core/problems/problemSolution";
import type { QuestionSession } from "@core/problems/questionSession";

/** The program in the session's statement, or null when it is no programming exercise. */
export function useProgram(session: QuestionSession | null): Program | null {
  const statement = session?.statementText ?? "";
  return useMemo(() => (statement === "" ? null : CodeExercise.program(statement)), [statement]);
}

const tokenLanguage = (language: CodeLanguage): CodeLanguage => (language === "plain" ? "generic" : language);

/** Code coloured as the editor colours it (VS Code Dark+: the stage is always dark). */
export const CodeTokens = memo(function CodeTokens({ code, language }: { code: string; language: CodeLanguage }) {
  const tokens = useMemo(() => codeTokens(code, tokenLanguage(language)), [code, language]);
  return (
    <>
      {tokens.map((token, index) => (
        <span key={index} style={{ color: CodeTheme.hex(token.kind, true) }}>
          {token.text}
        </span>
      ))}
    </>
  );
});

/** One line of words with code in it: the code in the editor's type and colours, on a dark chip. */
export function CodeRunsLine({ runs, language }: { runs: readonly CodeRun[]; language: CodeLanguage }) {
  return (
    <span className="code-runs">
      {runs.map((run, index) =>
        run.code ? (
          <code key={index} className="code-inline">
            <CodeTokens code={run.text} language={language} />
          </code>
        ) : (
          <span key={index}>
            {run.text.split(/([↛→⇒⇏←≠])/u).map((piece, at) =>
              at % 2 === 1 ? (
                // The arrow drawn, at the size of the words around it: the fonts' «↛» came out a dot (live test).
                <Arrow key={at} symbol={piece!} />
              ) : (
                piece
              ),
            )}
          </span>
        ),
      )}
    </span>
  );
}

/** «→» and «↛» drawn as lines, every other arrow as its character; read aloud as the character. */
function Arrow({ symbol }: { symbol: string }) {
  if (symbol !== "→" && symbol !== "↛") return <span className="code-arrow">{symbol}</span>;
  return (
    <svg className="code-arrow-drawn" viewBox="0 0 28 16" role="img" aria-label={symbol}>
      <path d="M3 8 H24 M18 3 L24 8 L18 13" />
      {symbol === "↛" && <path d="M16 1.5 L10 14.5" />}
    </svg>
  );
}

/**
 * A step's text-only LaTeX as words and code, a line each; null when the LaTeX is maths (the step then typesets it).
 * A line that is only a statement is drawn as the editor draws it, on its own.
 */
export function stepCodeLines(latex: string, program: Program | null): CodeRun[][] | null {
  if (!program || latex.trim() === "") return null;
  const runs = CodeExercise.runs(latex, program.language);
  return runs ? CodeExercise.lines(runs) : null;
}

export function CodeLines({
  lines,
  language,
  className,
}: {
  lines: readonly CodeRun[][];
  language: CodeLanguage;
  className?: string;
}) {
  return (
    <div className={`code-lines${className ? ` ${className}` : ""}`}>
      {lines.map((line, index) =>
        line.length === 1 && line[0]!.code ? (
          <pre key={index} className="code-line-block">
            <code>
              <CodeTokens code={line[0]!.text} language={language} />
            </code>
          </pre>
        ) : (
          <div key={index} className="code-lines-line">
            <CodeRunsLine runs={line} language={language} />
          </div>
        ),
      )}
    </div>
  );
}

/** The answer's lines in words and code, when its LaTeX is only that; null otherwise. */
export function answerCodeLines(part: Part, program: Program | null): CodeRun[][] | null {
  const latex = part.answerLatex;
  return latex ? stepCodeLines(latex, program) : null;
}

/** The lines the answer is about: those it names («Line 9»), else those its fixes change. */
function answeredLines(part: Part, program: Program): number[] {
  const firstSentence = part.answer.text.split(/(?<=\.)\s/)[0] ?? "";
  return CodeExercise.namedLines(program, `${part.answerLatex ?? ""} ${firstSentence}`);
}

/**
 * The program in the right column, numbered as printed: the lines the answer is about with the blue bar, the line
 * the open step quotes lit, and a fix written under the line it replaces (that one struck out and dimmed).
 */
export function ProgramColumn({
  program,
  part,
  quotes,
}: {
  program: Program;
  part: Part;
  /** The quotes of the step in focus, found in the statement. */
  quotes: readonly string[];
}) {
  const marked = useMemo(() => answeredLines(part, program), [part, program]);
  const fixes = useMemo(() => {
    const sources = [part.answerLatex ?? "", part.answer.text, ...(part.cards ?? []).map((card) => card.latex)];
    return CodeExercise.fixes(program, marked, sources);
  }, [part, program, marked]);
  const answered = useMemo(() => new Set(marked.length > 0 ? marked : fixes.map((fix) => fix.index)), [marked, fixes]);
  const lit = useMemo(
    () => new Set(quotes.flatMap((quote) => CodeExercise.linesOf(program, quote))),
    [quotes, program],
  );
  const fixed = new Map(fixes.map((fix) => [fix.index, fix.fixed]));
  const holder = useRef<HTMLDivElement>(null);
  // The line the answer is about in view, in a program longer than the column.
  const first = Math.min(...answered, ...lit);
  useEffect(() => {
    if (!Number.isFinite(first)) return;
    holder.current
      ?.querySelector<HTMLElement>(`[data-line="${first}"]`)
      ?.scrollIntoView({ block: "nearest", behavior: "smooth" });
  }, [first]);
  const gutter = String(program.lines[program.lines.length - 1]?.number ?? 1).length;
  return (
    <div ref={holder} className="program-column" style={{ ["--gutter" as string]: `${gutter + 1}ch` }}>
      <pre className="program">
        {program.lines.map((line, index) => {
          const fix = fixed.get(index);
          const classes = [
            "program-line",
            answered.has(index) ? "answered" : "",
            lit.has(index) ? "lit" : "",
            fix !== undefined ? "replaced" : "",
          ].filter((name) => name !== "");
          const indent = /^\s*/.exec(line.text)![0];
          return (
            <div key={index} className="program-pair">
              <div className={classes.join(" ")} data-line={index}>
                <span className="program-number">{program.numbered ? line.number : index + 1}</span>
                <code>
                  {indent}
                  <CodeTokens code={line.text.slice(indent.length)} language={program.language} />
                </code>
              </div>
              {fix !== undefined && (
                <div className="program-line fix" aria-label={`${line.number}: ${fix}`}>
                  <span className="program-number">{program.numbered ? line.number : index + 1}</span>
                  <code>
                    <CodeTokens code={indent + fix} language={program.language} />
                  </code>
                </div>
              )}
            </div>
          );
        })}
      </pre>
    </div>
  );
}
