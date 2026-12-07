import { describe, expect, it } from "vitest";
import { CodeExercise } from "./codeExercise";
import { latexToUnicode, normalized } from "../math/latexText";

// The Java quiz of the «See it explain · Code» video, as the PDF's text gives it: numbers, no indentation.
const statement = [
  "1. [10 points]",
  "Consider the program below.",
  "1 public class Grades {",
  "2 public static void main(String[] args) {",
  "3 int[] scores = {72, 88, 94};",
  "4 int total = 0;",
  "5 for (int i = 0; i < scores.length; i++) {",
  "6 total += scores[i];",
  "7 }",
  "8 double avg = total / scores.length;",
  "9 String label = avg;",
  '10 System.out.println("Average: " + label);',
  "11 }",
  "12 }",
  "Which line does not compile? Explain the error and show how to fix it.",
].join("\n");

describe("CodeExercise.program", () => {
  it("finds the numbered program and indents it by its braces", () => {
    const program = CodeExercise.program(statement)!;
    expect(program.numbered).toBe(true);
    expect(program.language).toBe("java");
    expect(program.lines).toHaveLength(12);
    expect(program.lines[8]).toEqual({ number: 9, text: "        String label = avg;" });
    expect(program.lines[6]!.text).toBe("        }");
    expect(program.lines[11]!.text).toBe("}");
  });

  it("takes a fenced block when the lines carry no numbers", () => {
    const program = CodeExercise.program(
      "What does it print?\n```python\ndef f(x):\n    return x * 2\nprint(f(3))\n```",
    )!;
    expect(program.numbered).toBe(false);
    expect(program.lines.map((line) => line.text)).toEqual(["def f(x):", "    return x * 2", "print(f(3))"]);
  });

  it("has no program in a maths question", () => {
    expect(CodeExercise.program("1. Calcule f(2).\n2. Resolva x^2 = 4.")).toBeNull();
  });
});

describe("CodeExercise lines and fixes", () => {
  const program = CodeExercise.program(statement)!;

  it("finds the line a quote is on and the lines a text names", () => {
    expect(CodeExercise.linesOf(program, "String label = avg;")).toEqual([8]);
    expect(CodeExercise.namedLines(program, "\\text{Line 9: } \\text{double}")).toEqual([8]);
    expect(CodeExercise.namedLines(program, "as linhas 8 e 9")).toEqual([7, 8]);
  });

  it("finds the fix the answer gives for the line", () => {
    const answerLatex =
      "\\text{Line 9: } \\text{double} \\not\\to \\text{String}; \\quad \\text{fix: } \\text{String label = String.valueOf(avg);}";
    expect(CodeExercise.fixes(program, [8], [answerLatex])).toEqual([
      { index: 8, fixed: "String label = String.valueOf(avg);" },
    ]);
    expect(
      CodeExercise.fixes(program, [8], ['Convert it, e.g. `String label = Double.toString(avg);` or `"" + avg`.']),
    ).toEqual([{ index: 8, fixed: "String label = Double.toString(avg);" }]);
  });
});

describe("CodeExercise.runs", () => {
  it("reads words, code and a crossed-out arrow, never a negation sign", () => {
    expect(CodeExercise.runs("\\text{double} \\not\\to \\text{String}", "java")).toEqual([
      { code: true, text: "double" },
      { code: false, text: " ↛ " },
      { code: true, text: "String" },
    ]);
  });

  it("splits an answer into a line of words and a line with the fix", () => {
    const runs = CodeExercise.runs(
      "\\text{Line 9: } \\text{double} \\not\\to \\text{String}; \\quad \\text{fix: } \\text{String label = String.valueOf(avg);}",
      "java",
    )!;
    expect(CodeExercise.lines(runs)).toEqual([
      [
        { code: false, text: "Line 9: " },
        { code: true, text: "double" },
        { code: false, text: " ↛ " },
        { code: true, text: "String" },
      ],
      [
        { code: false, text: "Fix: " },
        { code: true, text: "String label = String.valueOf(avg);" },
      ],
    ]);
  });

  it("keeps a sentence as words and leaves real maths to the typesetter", () => {
    expect(CodeExercise.runs("\\text{avg : double}", "java")).toEqual([{ code: false, text: "avg : double" }]);
    expect(CodeExercise.runs("\\frac{254}{3} = 84", "java")).toBeNull();
  });
});

describe("\\not before an arrow", () => {
  it("is a crossed-out arrow, typeset and written out", () => {
    expect(normalized("\\text{double} \\not\\to \\text{String}")).toContain("\\nrightarrow");
    expect(latexToUnicode("a \\not\\to b")).toContain("↛");
    expect(normalized("\\not p")).toContain("\\neg");
  });
});

describe("CodeExercise.runs on several lines", () => {
  it("reads an aligned list of fixes as one line each", () => {
    const latex =
      "\\begin{aligned} &\\texttt{String label = Double.toString(avg);} \\\\ &\\text{or } \\texttt{String label = String.valueOf(avg);} \\end{aligned}";
    expect(CodeExercise.lines(CodeExercise.runs(latex, "java")!)).toEqual([
      [{ code: true, text: "String label = Double.toString(avg);" }],
      [
        { code: false, text: "Or " },
        { code: true, text: "String label = String.valueOf(avg);" },
      ],
    ]);
  });
});
