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

describe("right steps from saved answers, once flagged (2026-11-24: 58 of 615 saved answers went to the stronger model)", () => {
  it("lets them through", () => {
    for (const step of [
      // \bigl( … \bigr) are brackets: the ODE answer of 2026-11-24.
      String.raw`\det(A-\lambda I)=-\lambda\cdot\bigl(-\lambda(1-\lambda)\bigr)=\lambda^{2}(1-\lambda)`,
      String.raw`\frac{(3n+4)(n+1)}{2}=\frac{\big(3(n+1)+1\big)(n+1)}{2}=\frac{3n^2+7n+4}{2}`,
      // A value put in for a name defined in another step.
      String.raw`C=500\,r\,\frac{r^{25}-1}{r-1}=500\,\frac{\left(1+\frac{j}{100}\right)\left[\left(1+\frac{j}{100}\right)^{25}-1\right]}{\frac{j}{100}}`,
      String.raw`A(x)=\pi\left(R^2-r^2\right)=\pi\left(x^2-x^4\right)`,
      String.raw`V = \frac{Q_0}{2C} = \frac{C V_0}{2C} = \frac{V_0}{2}`,
      // An approximation, an inequality, an arrow: not equalities.
      String.raw`(z^2+a^2)^{3/2}=z^3\left(1+\frac{a^2}{z^2}\right)^{3/2}\approx z^3\left(1+\frac{3a^2}{2z^2}\right)\approx z^3`,
      String.raw`0\le x\le 1:\quad R(x)=\sqrt{x}\ge r(x)=x^2`,
      String.raw`6=0110\to 10=1010\to 5=0101`,
      // Degrees, the imaginary unit, a function without brackets, logic.
      String.raw`R=\frac{2v_0^2\sin30^\circ\cos30^\circ}{g}=\frac{v_0^2\sin60^\circ}{g}=35.3`,
      String.raw`-\sqrt{3}+i^{37}=-\sqrt{3}+i=2e^{i\frac{5\pi}{6}}`,
      String.raw`f(t)=\frac14 H_{\pi}(t)\bigl(1-\cos(2t-2\pi)\bigr)=\frac14 H_{\pi}(t)\bigl(1-\cos 2t\bigr)`,
      String.raw`Q_0^+=\overline{Q_0}+\overline{Q_1\overline{Q_0}}=\overline{Q_0}+\overline{Q_1}+Q_0=1`,
      String.raw`\inf B = \inf A = -1 + \sqrt{2}`,
    ])
      expect(StepAlgebra.slip(step), step).toBeNull();
  });

  it("still finds the sign lost with \\bigl brackets", () => {
    expect(
      StepAlgebra.slip(String.raw`-\lambda\cdot\bigl(-\lambda(1-\lambda)\bigr)=-\lambda^{2}(1-\lambda)=0`),
    ).not.toBeNull();
  });
});
