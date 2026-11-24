import { describe, expect, it } from "vitest";
import { StepAlgebra } from "./stepAlgebra";

describe("the algebra a step writes out (live test 2026-11-24)", () => {
  it("finds a sign lost in a chain", () => {
    const step = String.raw`\det(A-\lambda I) = \det\begin{pmatrix}-\lambda & 0 & -1 \\ 0 & -\lambda & 0 \\ 0 & 1 & 1-\lambda\end{pmatrix} = -\lambda\cdot[-\lambda(1-\lambda)] = -\lambda^2(1-\lambda) = 0`;
    expect(StepAlgebra.slip(step)).not.toBeNull();
    expect(StepAlgebra.slip(String.raw`(x+1)^2 = x^2 + 2x + 1 = x^2 + 1`)).not.toBeNull();
  });

  it("lets right steps through", () => {
    for (const step of [
      String.raw`-\lambda\cdot[-\lambda(1-\lambda)] = \lambda^2(1-\lambda) = 0`,
      String.raw`(x+1)^2 = x^2 + 2x + 1`,
      String.raw`f(x) = x^2 + 1 = (x+1)^2 - 2x`,
      String.raw`f'(x) = 3x^2 - 2 = 0`,
      String.raw`\frac{x^2-9}{x-3} = \frac{(x-3)(x+3)}{x-3} = x + 3`,
      String.raw`2x + 1 = 5 = 4 + 1`,
      String.raw`\lim_{x \to 3} \frac{e^{x-3}-1}{x-3} = 1`,
      String.raw`e^{3-x}(x+1) - e^{3-x} - x = x e^{3-x} - x = x(e^{3-x} - 1)`,
      String.raw`\sin^2 x + \cos^2 x = 1`,
      String.raw`f'(x) = 0 \iff x = 0 \vee e^{3-x} = 1 \iff x = 0 \vee x = 3`,
      String.raw`\lambda_1 = \lambda_2 = 0`,
    ])
      expect(StepAlgebra.slip(step), step).toBeNull();
  });
});
