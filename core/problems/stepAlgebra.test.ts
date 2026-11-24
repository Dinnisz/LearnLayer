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

  it("does not read a function applied to an argument as a product (CDI3 2(a), live test 2026-11-24)", () => {
    // g is the function of an earlier step, H_π Heaviside's: «g(t − π)» is not g·(t − π).
    expect(
      StepAlgebra.slip(
        String.raw`f(t)=H_{\pi}(t)\,g(t-\pi)=H_{\pi}(t)\,\frac{1-\cos(2t-2\pi)}{4}=H_{\pi}(t)\,\frac{1-\cos(2t)}{4}`,
      ),
    ).toBeNull();
    // A letter also written alone is a variable: its product is still checked, and a slip still found.
    expect(StepAlgebra.slip(String.raw`2x(x+1) = 2x^2 + 2x = 2x^2 + x`)).not.toBeNull();
    expect(StepAlgebra.slip(String.raw`2x(x+1) = 2x^2 + 2x = 2x(x + 1)`)).toBeNull();
    // Sides in different names substitute a definition: z = e^{iθ} from the step before (MatA 2026 10, live test).
    expect(
      StepAlgebra.slip(String.raw`z^2 = \left(e^{i\theta}\right)^2 = e^{i(2\theta)} \implies |z^2| = |z|^2 = 1^2 = 1`),
    ).toBeNull();
    // A wrong sign beside a function is still found where the function isn't.
    expect(StepAlgebra.slip(String.raw`g(t) = (t+1)^2 = t^2 + 2t + 1 = t^2 + 1`)).not.toBeNull();
  });
});
