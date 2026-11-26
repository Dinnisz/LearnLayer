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
];
export function CalculusDemo() {
  return (
    <main className="stage" style={{ overflow: "auto", display: "block", padding: 32 }}>
      <div style={{ maxWidth: 760, margin: "0 auto" }}>
        <h1>LearnLayer · Exercícios de verificação</h1>
        <p>Enunciados e respostas fixos para verificar as figuras da app sem pedidos ao modelo.</p>
        {exercises.map(({ question, answer, figure }) => {
          const solid = solidOf({ premade: figure });
          const scene = new PremadeFigures(figure).compile("Explorar a figura", "Portuguese (Portugal)");
          return (
            <section key={question} style={{ marginBottom: 40 }}>
              <h2>{question}</h2>
              <p>{answer}</p>
              {solid && <SolidView solid={solid} height={400} />}
              {scene && <IllustrationView scene={scene} maxHeight={420} />}
            </section>
          );
        })}
      </div>
    </main>
  );
}
