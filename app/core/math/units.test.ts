import { describe, expect, it } from "vitest";
import { decimalQuantities, isUnitWord, uprightOptionLetter, uprightSpecies, uprightUnits } from "./units";

describe("units", () => {
  it("knows units with and without a prefix", () => {
    for (const unit of ["m", "kg", "km", "µs", "kΩ", "mol", "°C", "Hz", "kWh"])
      expect(isUnitWord(unit), unit).toBe(true);
    for (const name of ["x", "t", "v", "n", "sen", "ab"]) expect(isUnitWord(name), name).toBe(false);
  });

  it("sets a unit after a number upright (Mac report P5)", () => {
    expect(uprightUnits("9 J")).toBe(String.raw`9 \mathrm{J}`);
    expect(uprightUnits(String.raw`v = 3\,m/s`)).toBe(String.raw`v = 3\,\mathrm{m}/\mathrm{s}`);
    expect(uprightUnits(String.raw`a = 2\ m/s^2`)).toBe(String.raw`a = 2\ \mathrm{m}/\mathrm{s}^2`);
    expect(uprightUnits(String.raw`p = 1{,}2 \times 10^{3}\,kg \cdot m/s`)).toBe(
      String.raw`p = 1{,}2 \times 10^{3}\,\mathrm{kg} \cdot \mathrm{m}/\mathrm{s}`,
    );
    expect(uprightUnits(String.raw`R = 3\,k\Omega`)).toBe(String.raw`R = 3\,k\Omega`);
    expect(uprightUnits(String.raw`R = 3\,\Omega`)).toBe(String.raw`R = 3\,\mathrm{\Omega}`);
    expect(uprightUnits(String.raw`t = 4\,\mus`)).toBe(String.raw`t = 4\,\mathrm{\mu s}`);
  });

  it("leaves names and text alone", () => {
    for (const latex of [
      "2 x",
      "3 g t",
      String.raw`9\,\text{J}`,
      String.raw`9\,\mathrm{J}`,
      String.raw`2 \sin x`,
      String.raw`\frac{1}{2} m v^2`,
      "x = 2 n + 1",
    ])
      expect(uprightUnits(latex), latex).toBe(latex);
  });
});

describe("an option's letter heading an answer", () => {
  it("is set upright", () => {
    expect(uprightOptionLetter(String.raw`(B)\ 2{,}5 \times 10^{-5}\%`)).toBe(
      String.raw`\mathrm{(B)}\ 2{,}5 \times 10^{-5}\%`,
    );
    expect(uprightOptionLetter("(x+1)^2")).toBe("(x+1)^2");
  });
});

describe("a chemical species in a note", () => {
  it("is set upright", () => {
    expect(uprightSpecies("H_3O^+")).toBe(String.raw`\mathrm{H_3O^+}`);
    expect(uprightSpecies("OH^-")).toBe(String.raw`\mathrm{OH^-}`);
    expect(uprightSpecies("CO_2 + H_2O")).toBe(String.raw`\mathrm{CO_2} + \mathrm{H_2O}`);
    expect(uprightSpecies("Na^+")).toBe(String.raw`\mathrm{Na^+}`);
  });

  it("leaves quantities, segments and commands alone", () => {
    for (const latex of ["V_1", "AB", "x^2", String.raw`\Delta t`, "n(HO)", "F_g"])
      expect(uprightSpecies(latex), latex).toBe(latex);
  });
});

describe("a decimal quantity (Mac report 2026-11-23, B12)", () => {
  it("keeps its decimal comma tight and its unit apart", () => {
    expect(decimalQuantities("V = 3,0dm^3")).toBe(String.raw`V = 3{,}0\,dm^3`);
    expect(decimalQuantities(String.raw`2,5 \times 10^{-5}`)).toBe(String.raw`2{,}5 \times 10^{-5}`);
    expect(decimalQuantities(String.raw`1,2\,\mathrm{kg}`)).toBe(String.raw`1{,}2\,\mathrm{kg}`);
  });

  it("leaves intervals, pairs and names alone", () => {
    for (const latex of ["]0,3[", "(1,2)", "f(1,2)", "2ab", "3x", String.raw`x \in ]0,5[`, "2,5", String.raw`\{1,2\}`])
      expect(decimalQuantities(latex), latex).toBe(latex);
  });
});
