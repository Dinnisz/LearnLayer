import { describe, expect, it } from "vitest";
import { StepArithmetic } from "./stepArithmetic";

describe("the sums a step writes out (live test 2026-11-23, FQA 2026 5.1)", () => {
  it("catches an answer 100 times too large", () => {
    const latex = String.raw`V_{\text{água}} = \frac{n(\mathrm{HO^-})}{[\mathrm{HO^-}]} = \frac{3{,}00 \times 10^{-2}}{3{,}162 \times 10^{-5}} \approx 9{,}5 \times 10^2\ \text{m}^3 \text{ ou } 9{,}5 \times 10^4\ \text{dm}^3`;
    expect(StepArithmetic.slip(latex)).not.toBeNull();
  });

  it("passes sums that hold, rounded as exams round", () => {
    for (const latex of [
      String.raw`\mathrm{pOH} = 14{,}00 - 9{,}50 = 4{,}50`,
      String.raw`[\mathrm{HO^-}] = 10^{-4{,}50} = 3{,}162 \times 10^{-5}\ \text{mol dm}^{-3}`,
      String.raw`n = 1{,}00 \times 10^{-2} \times 3{,}0 = 3{,}00 \times 10^{-2}\ \text{mol}`,
      String.raw`\frac{3{,}00 \times 10^{-2}}{3{,}162 \times 10^{-5}} \approx 9{,}5 \times 10^2\ \text{dm}^3`,
    ])
      expect(StepArithmetic.slip(latex), latex).toBeNull();
  });

  it("lets a change of unit through", () => {
    expect(
      StepArithmetic.slip(
        String.raw`\frac{3{,}00 \times 10^{-2}}{3{,}162 \times 10^{-5}} \approx 948\ \text{dm}^3 \text{ ou } 0{,}948\ \text{m}^3`,
      ),
    ).toBeNull();
    expect(StepArithmetic.slip(String.raw`\frac{0{,}25}{10^{6}} = 2{,}5 \times 10^{-5}\ \%`)).toBeNull();
  });

  it("leaves formulas with names alone", () => {
    expect(StepArithmetic.slip(String.raw`f'(x) = x e^{3-x} - x = x(e^{3-x} - 1)`)).toBeNull();
    expect(StepArithmetic.slip(String.raw`v = v_0 + a t = 22`)).toBeNull();
  });
});

describe("the step as the model wrote it, in an aligned block", () => {
  it("is read line by line", () => {
    const card = String.raw`\begin{aligned} n(\text{HO}^-) &= n(\text{H}_3\text{O}^+) = 3{,}00 \times 10^{-2} \text{ mol} \\[6pt] V_{\text{água}} &= \frac{n(\text{HO}^-)}{[\text{HO}^-]} = \frac{3{,}00 \times 10^{-2}}{3{,}162 \times 10^{-5}} \approx 9{,}5 \times 10^2 \text{ m}^3 \text{ ou } 9{,}5 \times 10^4 \text{ dm}^3 \end{aligned}`;
    expect(StepArithmetic.slip(card)).not.toBeNull();
    const right = String.raw`\begin{aligned} \text{pOH} &= 14{,}00 - \text{pH} = 14{,}00 - 9{,}50 = 4{,}50 \\[6pt] [\text{HO}^-] &= 10^{-\text{pOH}} = 10^{-4{,}50} = 3{,}162 \times 10^{-5} \text{ mol dm}^{-3} \end{aligned}`;
    expect(StepArithmetic.slip(right)).toBeNull();
  });
});

describe("right sums from saved answers, once flagged (2026-11-24)", () => {
  it("lets them through", () => {
    for (const latex of [
      // Letters that aren't units: a formula, not a number.
      String.raw`d = \frac{1}{2}\, a\, t^{2} = \frac{1}{2}\times 2{,}0\times 5{,}0^{2} = 25\ \text{m}`,
      String.raw`x=x^2\;\Rightarrow\; x(1-x)=0\;\Rightarrow\; x=0\ \text{ou}\ x=1`,
      String.raw`\begin{cases} -4A = 1 \\ -2A - 2B = 1 \end{cases}`,
      // Digits grouped by a thin space.
      String.raw`10 \times 9 \times 8 \times 7 \times 6 = 30\,240`,
      String.raw`1{,}05^{10}\approx 1{,}628\,894\,6`,
      // Rounded to the last digit written.
      String.raw`b=0{,}878-4{,}53\times0{,}194\approx-0{,}001`,
      String.raw`10^{0{,}5}\approx 3{,}16\approx 3`,
    ])
      expect(StepArithmetic.slip(latex), latex).toBeNull();
  });

  it("still finds a sum that is wrong", () => {
    expect(StepArithmetic.slip(String.raw`10 \times 9 \times 8 = 7\,200`)).not.toBeNull();
    expect(StepArithmetic.slip(String.raw`d = \frac{1}{2}\times 2{,}0\times 5{,}0^{2} = 50\ \text{m}`)).not.toBeNull();
  });
});

describe("thousands set apart by a thin space (MatA 2026 6, installed app 2026-11-24)", () => {
  it("are one number, so right counts pass and a wrong one is still found", () => {
    for (const step of [
      String.raw`N_{\text{possíveis}} = {}^{10}A_5 = 10 \times 9 \times 8 \times 7 \times 6 = 30\,240`,
      String.raw`N_{\text{favoráveis}} = 13 \times 2! \times {}^{8}A_3 = 13 \times 2 \times (8 \times 7 \times 6) = 8\,736`,
      String.raw`P = \frac{13 \times 2 \times 336}{30\,240} = \frac{13 \times 2}{10 \times 9} = \frac{26}{90} = \frac{13}{45}`,
      String.raw`1\,234\,567 + 1 = 1\,234\,568`,
    ])
      expect(StepArithmetic.slip(step), step).toBeNull();
    // A count off by more than the 5 % tolerance (a factor forgotten) is still a slip.
    expect(StepArithmetic.slip(String.raw`10 \times 9 \times 8 \times 7 \times 6 = 36\,240`)).not.toBeNull();
    expect(StepArithmetic.slip(String.raw`10 \times 9 \times 8 \times 7 = 30\,240`)).not.toBeNull();
  });
});
