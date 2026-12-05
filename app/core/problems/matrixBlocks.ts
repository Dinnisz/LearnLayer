// A matrix or a column vector in a step's LaTeX, set aside before the step is read line by line. Its rows are parted
// by «\\» like the lines of an aligned chain, so «A(1;1;0) = (3−1; 1+1; 0) = (2; 2; 0)» was read as the line
// «0 = 3−1»: a right answer (x(t) = e^{2t}(1,1,0), live test 2026-11-25) went to the stronger model.

const environments = "pmatrix|bmatrix|Bmatrix|vmatrix|Vmatrix|matrix|smallmatrix|array";
/** The innermost matrix: no other `\begin` inside it. `array` carries its columns («{cc}») first. */
const innermost = new RegExp(
  String.raw`\\begin\{(${environments})\}(?:\{[^{}]*\})?((?:(?!\\begin\{)[\s\S])*?)\\end\{\1\}`,
  "u",
);

/** A matrix set aside: its entries, row by row. */
export type MatrixEntries = string[][];

/** The token a matrix leaves in the text: no number, no formula the checks would read («\mathbf{M_{3}}»). */
const token = (index: number) => String.raw`\mathbf{M_{${index}}}`;
const tokenPattern = /^\\mathbf\{M_\{(\d+)\}\}$/u;

export const MatrixBlocks = {
  /** `latex` with each matrix replaced by a token, and the entries of each (by the token's number). */
  setAside(latex: string): { text: string; matrices: MatrixEntries[] } {
    const matrices: MatrixEntries[] = [];
    let text = latex;
    for (let round = 0; round < 50; round += 1) {
      const found = innermost.exec(text);
      if (!found) break;
      const rows = found[2]!
        .split(/\\\\(?:\[[^\]]*\])?/u)
        .map((row) => row.split("&").map((entry) => entry.trim()))
        .filter((row) => row.some((entry) => entry !== ""));
      matrices.push(rows);
      text = text.slice(0, found.index) + ` ${token(matrices.length - 1)} ` + text.slice(found.index + found[0].length);
    }
    return { text, matrices };
  },

  /** The matrix a side is, when the side is only a matrix's token (no factor in front, nothing after). */
  matrixOf(side: string, matrices: readonly MatrixEntries[]): MatrixEntries | null {
    const text = side.replace(/\\left\s*[([|.]|\\right\s*[)\]|.]/gu, "").trim();
    const found = tokenPattern.exec(text);
    return found ? (matrices[Number(found[1])] ?? null) : null;
  },
};
