import { describe, expect, it } from "vitest";
import { roomyMatrices, typeset } from "./Math";

describe("a matrix's fractions (prompt of 2026-11-24, point 4)", () => {
  it("are set at full size, the rows a little apart", () => {
    const matrix = String.raw`\begin{pmatrix} \frac{1}{s} & 0 \\ 0 & \frac{1}{s^2(s-1)} \end{pmatrix}`;
    expect(roomyMatrices(matrix)).toBe(
      String.raw`\begin{pmatrix} \dfrac{1}{s} & 0 \\[4pt] 0 & \dfrac{1}{s^2(s-1)} \end{pmatrix}`,
    );
    expect(typeset(matrix, true)).not.toBeNull();
  });

  it("leaves fractions outside a matrix and rows already spaced alone", () => {
    expect(roomyMatrices(String.raw`\frac{1}{2}`)).toBe(String.raw`\frac{1}{2}`);
    const spaced = String.raw`\begin{bmatrix} 1 \\[6pt] 2 \end{bmatrix}`;
    expect(roomyMatrices(spaced)).toBe(spaced);
  });
});

describe("an arrow in a formula (live test 2026-11-24)", () => {
  it("is kept with what follows it", async () => {
    const { arrowsKeepNext } = await import("./Math");
    const latex = String.raw`C(j) = 15000\;\Rightarrow\; j \approx 1{,}375`;
    expect(arrowsKeepNext(latex)).toContain(String.raw`\Rightarrow\nobreak`);
    expect(typeset(latex)).not.toBeNull();
  });
});

describe("column vectors with a negative entry (CDI3 1(b), live test 2026-11-24)", () => {
  it("are typeset, their rows' spacing never read as an interval", async () => {
    const { typesetError } = await import("./Math");
    const latex = String.raw`\vec{x}(t)=a\begin{pmatrix}1\\0\\0\end{pmatrix}+b\begin{pmatrix}t\\1\\-1\end{pmatrix}+c\,e^{t}\begin{pmatrix}1\\0\\-1\end{pmatrix}`;
    expect(typesetError(latex)).toBeNull();
  });
});
