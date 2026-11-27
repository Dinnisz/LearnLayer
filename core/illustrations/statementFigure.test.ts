import { describe, expect, it } from "vitest";
import {
  diskRadius,
  planeTilt,
  rotationExpansion,
  sphereRadius,
  statedField,
  statedSurface,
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

  it("reads fields written with i, j and k", () => {
    expect(statedField("Seja F(x, y, z) = x i + y j + z k.")).toEqual(["x", "y", "z"]);
    expect(statedField("F = −y î + x ĵ + 2 k\u0302 sobre S")).toEqual(["-y", "x", "2"]);
    expect(statedField("F(x,y,z) = yz i − xz j, e S")).toEqual(["y*z", "-x*z", "0"]);
    expect(statedField("Seja F = \\vec{i} + x^2 \\vec{k}.")).toEqual(["1", "0", "x^2"]);
    expect(statedField("F = x i + y j no plano")).toEqual(["x", "y"]);
    // The i of sin and of pi is not a unit vector.
    expect(statedField("F = sin(x) i + pi j")).toEqual(["sin(x)", "pi"]);
    expect(statedField("F = x i + y j + 2 i")).toBeNull();
  });

  it("reads the surfaces the surface figure draws", () => {
    expect(statedSurface("o paraboloide z = 4 − x² − y², z ≥ 0")).toEqual({
      surface: "paraboloid",
      c: 4,
      k: -1,
      bound: 0,
      closed: 0,
    });
    expect(statedSurface("o sólido limitado pelo paraboloide z = x² + y² e pelo plano z = 4")).toEqual({
      surface: "paraboloid",
      c: 0,
      k: 1,
      bound: 4,
      closed: 1,
    });
    expect(statedSurface("o hemisfério x² + y² + z² = 4, z ≥ 0")).toEqual({ surface: "hemisphere", r: 2, closed: 0 });
    expect(statedSurface("o cilindro x² + y² = 1, 0 ≤ z ≤ 3")).toEqual({
      surface: "cylinder",
      r: 1,
      z0: 0,
      h: 3,
      closed: 0,
    });
    expect(statedSurface("o cone z = √(x² + y²), 0 ≤ z ≤ 2")).toEqual({ surface: "cone", k: 1, h: 2, closed: 0 });
    expect(statedSurface("a fronteira do cubo [0, 1] × [0, 1] × [0, 1]")).toEqual({
      surface: "box",
      x0: 0,
      x1: 1,
      y0: 0,
      y1: 1,
      z0: 0,
      z1: 1,
    });
    expect(statedSurface("o cubo 0 ≤ x ≤ 2, 0 ≤ y ≤ 2, 0 ≤ z ≤ 2")).toMatchObject({ surface: "box", x1: 2, z1: 2 });
    expect(statedSurface("o triângulo do plano x + y + z = 1 no primeiro octante")).toEqual({
      surface: "triangle",
      a: 1,
      b: 1,
      c: 1,
      closed: 0,
    });
    expect(statedSurface("o tetraedro limitado por 2x + y + z = 2 e pelos planos coordenados")).toEqual({
      surface: "triangle",
      a: 1,
      b: 2,
      c: 2,
      closed: 1,
    });
    expect(statedSurface("a curva y = x²")).toBeNull();
  });

  it("Stokes, flux and Gauss on those surfaces are the surface figure, and it compiles", () => {
    const stokes =
      "Use o teorema de Stokes para calcular a circulação de F(x, y, z) = (z, x, y) ao longo da fronteira do " +
      "triângulo do plano x + y + z = 1 no primeiro octante.";
    expect(statementFigure(stokes)).toMatchObject({
      type: "surfaceFlux",
      params: { mode: "stokes", surface: "triangle" },
    });
    expect(compiles(stokes)).not.toBeNull();
    const paraboloid =
      "Seja F = −y i + x j + z k. Usa o teorema de Stokes para calcular ∬ rot F · n dS sobre o paraboloide " +
      "z = 4 − x² − y², z ≥ 0, orientado para cima.";
    expect(statementFigure(paraboloid)).toMatchObject({
      type: "surfaceFlux",
      params: { mode: "stokes", surface: "paraboloid", P: "-y", Q: "x", R: "z" },
    });
    expect(compiles(paraboloid)).not.toBeNull();
    const gauss =
      "Pelo teorema da divergência, calcula o fluxo de F(x, y, z) = (x², y², z²) para fora do cubo [0, 1] × [0, 1] × [0, 1].";
    expect(statementFigure(gauss)).toMatchObject({ type: "surfaceFlux", params: { mode: "gauss", surface: "box" } });
    expect(compiles(gauss)).not.toBeNull();
    const cylinder =
      "Calcula o fluxo de F = (x, y, 0) através do cilindro x² + y² = 1, 0 ≤ z ≤ 2, com normal exterior.";
    expect(statementFigure(cylinder)).toMatchObject({
      type: "surfaceFlux",
      params: { mode: "flux", surface: "cylinder" },
    });
    expect(compiles(cylinder)).not.toBeNull();
  });

  it("Green on a rectangle and on a triangle", () => {
    const rectangle = "Usa o teorema de Green para calcular ∮ (x y) dx + (x²) dy no retângulo [0, 2] × [0, 1].";
    expect(statementFigure(rectangle)).toEqual({
      type: "greenTheorem",
      params: { P: "x y", Q: "x^2", region: "rectangle", x0: 0, x1: 2, y0: 0, y1: 1, orientation: 1 },
    });
    expect(compiles(rectangle)).not.toBeNull();
    const bounds = "Pelo teorema de Green, F(x, y) = (−y, x) na região 0 ≤ x ≤ 3, 0 ≤ y ≤ 2.";
    expect(statementFigure(bounds)).toMatchObject({
      type: "greenTheorem",
      params: { region: "rectangle", x1: 3, y1: 2 },
    });
    const triangle =
      "Usa o teorema de Green com F(x, y) = (−y, x) no triângulo de vértices (0, 0), (1, 0) e (0, 1), percorrido no sentido horário.";
    expect(statementFigure(triangle)).toEqual({
      type: "greenTheorem",
      params: { P: "-y", Q: "x", region: "triangle", vertices: [0, 0, 1, 0, 0, 1], orientation: -1 },
    });
    expect(compiles(triangle)).not.toBeNull();
  });
});
