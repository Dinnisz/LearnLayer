import { describe, expect, it } from "vitest";
import {
  diskRadius,
  planeTilt,
  rotationExpansion,
  sphereRadius,
  statedField,
  statementFigure,
} from "./statementFigure";
import { PremadeFigures } from "./premadeFigure";

const compiles = (text: string) => {
  const figure = statementFigure(text);
  return figure ? new PremadeFigures(figure).compile("", "Portuguese (Portugal)") : null;
};

describe("the app's figure read from a vector-calculus statement", () => {
  it("5.2 (Stokes on the unit disk in z = 0) is the 3D Stokes figure, not a flat circle", () => {
    const text =
      "5.2. Seja F(x, y, z) = (−3y + x, 3x + y, z) e S o disco x² + y² ≤ 1 no plano z = 0, com normal (0, 0, 1). " +
      "Calcula o fluxo do rotacional de F através de S.";
    expect(statementFigure(text)).toEqual({
      type: "stokesTheorem",
      params: { rotation: 3, expansion: 1, radius: 1, tilt: 0, orientation: 1 },
    });
    expect(compiles(text)).not.toBeNull();
  });

  it("reads the field, the disk, the sphere and the plane", () => {
    expect(statedField("Seja F(x,y,z) = (yz, xz, xy).")).toEqual(["y*z", "x*z", "x*y"]);
    expect(statedField("F = (−y; x; 0)")).toEqual(["-y", "x", "0"]);
    expect(diskRadius("o disco x² + y² ≤ 4")).toBe(2);
    expect(diskRadius("a esfera x² + y² + z² = 4")).toBeNull();
    expect(sphereRadius("a esfera x² + y² + z² = 4")).toBe(2);
    expect(planeTilt("no plano z = x/2, com")).toBeCloseTo(0.5);
    expect(planeTilt("no plano z = 0.")).toBe(0);
    expect(planeTilt("no plano z = 3.")).toBeNull();
    expect(rotationExpansion(["-y", "x", "0"])).toEqual({ a: 1, b: 0 });
    expect(rotationExpansion(["x^2", "y", "z"])).toBeNull();
  });

  it("the flux through a sphere is the Gauss figure; a downward normal turns Stokes round", () => {
    expect(statementFigure("Calcula o fluxo de F(x, y, z) = (x, y, z) para fora da esfera x² + y² + z² = 4.")).toEqual({
      type: "gaussTheorem",
      params: { rotation: 0, expansion: 1, radius: 2 },
    });
    const down = statementFigure(
      "Usa o teorema de Stokes com F(x,y,z) = (−y, x, 0) e S o disco x²+y² ≤ 1 no plano z = 0, com normal (0, 0, −1).",
    );
    expect(down?.params.orientation).toBe(-1);
  });

  it("another field of space gets the 3D field with its point", () => {
    const figure = statementFigure(
      "Considera o campo vetorial F(x, y, z) = (yz, xz, xy). Calcula div F no ponto (1, 1, 1).",
    );
    expect(figure?.type).toBe("vectorField3D");
    expect(figure?.params).toMatchObject({ x: 1, y: 1, z: 1 });
    expect(
      compiles("Calcula o rotacional de F(x, y, z) = (x², yz, −z) e verifica Stokes no paraboloide z = 4 − x² − y²."),
    ).not.toBeNull();
  });

  it("Green on a circle, from the field or from the line integral", () => {
    expect(statementFigure("Usa Green para F(x, y) = (−y, x) na circunferência x² + y² = 4.")?.type).toBe(
      "greenTheorem",
    );
    const written = statementFigure("Calcula ∮C (x − y³) dx + (x³ + y) dy, em que C é a circunferência x² + y² = 1.");
    expect(written).toEqual({
      type: "greenTheorem",
      params: { P: "x - y^3", Q: "x^3 + y", radius: 1, orientation: 1 },
    });
    expect(compiles("Calcula ∮C (x − y³) dx + (x³ + y) dy, em que C é a circunferência x² + y² = 1.")).not.toBeNull();
  });

  it("a change of variables in a double integral is the Jacobian figure", () => {
    expect(
      statementFigure("Calcula ∬_D (x² + y²) dA, com D o disco x² + y² ≤ 4, usando coordenadas polares.")?.params,
    ).toMatchObject({
      map: "polar",
    });
    const linear = statementFigure("Calcula o jacobiano da transformação x = u + v, y = u − v.");
    expect(linear).toMatchObject({ type: "jacobianMap", params: { x: "u + v", y: "u - v" } });
    expect(compiles("Calcula o jacobiano da transformação x = u + v, y = u − v.")).not.toBeNull();
  });

  it("leaves statements without such a figure alone", () => {
    for (const text of [
      "Resolve o sistema pelo método de Gauss.",
      "Calcula o volume do sólido limitado por z = 4 − x² − y² e z = 0.",
      "Representa a curva r = 1 + cos θ em coordenadas polares.",
      "Calcula f(2).",
    ])
      expect(statementFigure(text), text).toBeNull();
  });
});
