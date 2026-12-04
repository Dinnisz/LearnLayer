import { statementFigure } from "@core/illustrations/statementFigure";
import { useState } from "react";
import { RewardDemo } from "./RewardDemo";
import { moleculeOf } from "@core/illustrations/molecule";
import { MoleculeView } from "../../figures/MoleculeView";
import { solidOf } from "@core/illustrations/solid";
import { SolidView } from "../../figures/SolidView";
// Deterministic worked exercises, using the production renderers, without model requests.
import { PremadeFigures, type PremadeFigure } from "@core/illustrations/premadeFigure";
import { IllustrationView } from "../../figures/IllustrationView";
export const exercises: { question: string; answer: string; figure: PremadeFigure }[] = [
  {
    question: "Calcula a derivada direcional de f(x,y)=x²+3y² em (1,1), na direção (1,0).",
    answer: "∇f(1,1)=(2,6); Dᵤf=2.",
    figure: { type: "gradientDirectional", params: { f: "x^2+3*y^2", x: 1, y: 1, angle: 0 } },
  },
  {
    question: "Determina os extremos de f(x,y)=x+y sujeitos a x²+y²=2.",
    answer: "Máximo em (1,1), f=2, λ=1/2. Mínimo em (−1,−1), f=−2.",
    figure: { type: "lagrange", params: { f: "x+y", g: "x^2+y^2", c: 2, x: 1, y: 1 } },
  },
  {
    question: "Estuda o ponto (0,0) da superfície z=x²−y² e escreve o plano tangente.",
    answer: "H=diag(2,−2); det H=−4. Ponto de sela. Plano tangente: z=0.",
    figure: {
      type: "solid3d",
      params: { kind: "surface", z: "x^2-y^2", x: [-2, 2], y: [-2, 2], analysis: true, atX: 0, atY: 0 },
    },
  },
  {
    question: "Usa Green para calcular ∮ (−y dx+x dy) no círculo unitário, no sentido positivo.",
    answer: "rot F=2; circulação=2π. Divergência=0.",
    figure: { type: "greenTheorem", params: { P: "-y", Q: "x", radius: 1 } },
  },
  {
    question: "Verifica Stokes para F=(−y,x,0) sobre o disco x²+y²≤1 no plano z=x/2.",
    answer: "Normal para cima: rot F=(0,0,2); os dois integrais valem 2π.",
    figure: { type: "stokesTheorem", params: { rotation: 1, expansion: 0, radius: 1, tilt: 0.5 } },
  },
  {
    question: "Calcula o fluxo exterior de F=(x,y,z) na esfera unitária, usando Gauss.",
    answer: "div F=3; fluxo=3×4π/3=4π.",
    figure: { type: "gaussTheorem", params: { rotation: 0, expansion: 1, radius: 1 } },
  },
  {
    question: "Calcula ∬_D (x²+y²) dA, com D o disco x²+y²≤4, mudando para coordenadas polares.",
    answer: "x=r cos θ, y=r sin θ, |J|=r; ∫₀^{2π}∫₀² r²·r dr dθ = 8π.",
    figure: { type: "jacobianMap", params: { map: "polar", u0: 1.5, v0: 0.6, du: 0.5, dv: 0.4 } },
  },
  {
    question: "Para F(x,y,z)=(yz, xz, xy), calcula div F e rot F no ponto (1,1,1).",
    answer: "div F=0; rot F=(0,0,0): o campo é conservativo, F=∇(xyz).",
    figure: { type: "vectorField3D", params: { field: "product", x: 1, y: 1, z: 1 } },
  },
  {
    question:
      "Seja F = −y i + x j + z k. Usa o teorema de Stokes para calcular ∬ rot F · n dS sobre o paraboloide z = 4 − x² − y², z ≥ 0, orientado para cima.",
    answer: "circulação = 8π ≈ 25,13: a fronteira é a circunferência x² + y² = 4 no plano z = 0.",
    figure: statementFigure(
      "Seja F = −y i + x j + z k. Usa o teorema de Stokes para calcular ∬ rot F · n dS sobre o paraboloide z = 4 − x² − y², z ≥ 0, orientado para cima.",
    )!,
  },
  {
    question:
      "Pelo teorema da divergência, calcula o fluxo de F(x, y, z) = (x², y², z²) para fora do cubo [0, 1] × [0, 1] × [0, 1].",
    answer: "fluxo = 3: div F = 2x + 2y + 2z, e o seu integral no cubo é 3.",
    figure: statementFigure(
      "Pelo teorema da divergência, calcula o fluxo de F(x, y, z) = (x², y², z²) para fora do cubo [0, 1] × [0, 1] × [0, 1].",
    )!,
  },
  {
    question:
      "Usa o teorema de Green com F(x, y) = (−y, x) no triângulo de vértices (0, 0), (1, 0) e (0, 1), no sentido positivo.",
    answer: "circulação = 1: ∬ (1 + 1) dA = 2 · ½.",
    figure: statementFigure(
      "Usa o teorema de Green com F(x, y) = (−y, x) no triângulo de vértices (0, 0), (1, 0) e (0, 1), no sentido positivo.",
    )!,
  },
  {
    question: "Qual é a geometria molecular da água e o ângulo H–O–H?",
    answer: "Geometria angular, ângulo de referência 104,5°. Os dois pares não ligantes comprimem o ângulo.",
    figure: { type: "molecule3d", params: { formula: "H2O", angle: 104.5 } },
  },
];
export function CalculusDemo() {
  const [selected, setSelected] = useState(() =>
    Math.max(0, Math.min(exercises.length, Number(new URLSearchParams(location.search).get("exercise")) || 0)),
  );
  const titles = [
    "Gradiente e derivada direcional",
    "Lagrange",
    "Plano tangente e fatias",
    "Green",
    "Stokes",
    "Gauss",
    "Jacobiano (polares)",
    "Campo vetorial 3D",
    "Stokes no paraboloide",
    "Gauss no cubo",
    "Green no triângulo",
    "Moléculas 3D",
    "Blue e recompensas",
  ];
  return (
    <main className="stage" style={{ overflow: "auto", display: "block", padding: 32 }}>
      <div style={{ maxWidth: 760, margin: "0 auto" }}>
        <h1>LearnLayer · Exercícios de verificação</h1>
        <p>Enunciados e respostas fixos para verificar as figuras da app sem pedidos ao modelo.</p>
        <label>
          Exercício{" "}
          <select aria-label="Exercício" value={selected} onChange={(e) => setSelected(Number(e.target.value))}>
            {titles.map((title, i) => (
              <option value={i} key={title}>
                {i + 1}. {title}
              </option>
            ))}
          </select>
        </label>
        {selected === exercises.length && <RewardDemo />}
        {exercises
          .filter((_, i) => i === selected)
          .map(({ question, answer, figure }) => {
            const molecule = moleculeOf({ premade: figure });
            const solid = solidOf({ premade: figure });
            const scene = new PremadeFigures(figure).compile("Explorar a figura", "Portuguese (Portugal)");
            return (
              <section key={question} style={{ marginBottom: 40 }}>
                <h2>{question}</h2>
                <p>{answer}</p>
                {molecule && <MoleculeView spec={molecule} height={400} />}
                {solid && <SolidView solid={solid} height={400} />}
                {scene && <IllustrationView scene={scene} maxHeight={420} />}
              </section>
            );
          })}
      </div>
    </main>
  );
}
