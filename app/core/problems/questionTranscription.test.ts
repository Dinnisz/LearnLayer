import { describe, expect, it } from "vitest";
import { Transcriptions, type TranscriptionBlock } from "./questionTranscription";

const block = (type: string, text: string | null): TranscriptionBlock =>
  ({ type, text, box: null, caption: null }) as TranscriptionBlock;
const shown = (blocks: TranscriptionBlock[], label: string) =>
  Transcriptions.onlyPart({ blocks }, label).blocks.map((each) => each.text ?? each.type);

describe("the clicked part alone on the stage (Dinis, 2026-12-31)", () => {
  const circuit = [
    block("text", "Problema 5"),
    block("text", "Considere o circuito da figura."),
    block("text", "a) Indique o número de nós."),
    block("text", "b) Determine a resistência de Thévenin."),
    block("text", "c) Determine a tensão."),
    block("formula", "V_{ab}"),
    block("text", "d) Desenhe o circuito equivalente."),
    block("figure", null),
    block("formula", "V_S = 4\\ \\text{V}"),
  ];

  it("keeps the statement, the figure and the data under it", () => {
    const statement = ["Problema 5", "Considere o circuito da figura."];
    const data = ["figure", "V_S = 4\\ \\text{V}"];
    expect(shown(circuit, "b)")).toEqual([...statement, "b) Determine a resistência de Thévenin.", ...data]);
    expect(shown(circuit, "(c)")).toEqual([...statement, "c) Determine a tensão.", "V_{ab}", ...data]);
  });

  it("tells apart parts read in one block, one a line, and keeps a note under the last", () => {
    const blocks = [block("text", "3. Seja f.\na) Calcule f(2).\nb) Calcule f(3)."), block("text", "Use g = 10 m/s².")];
    expect(shown(blocks, "a)")).toEqual(["3. Seja f.", "a) Calcule f(2).", "Use g = 10 m/s²."]);
  });

  it("shows everything when the parts can't be told apart or the whole question was clicked", () => {
    expect(shown(circuit, "Q")).toHaveLength(circuit.length);
    expect(shown(circuit, "e)")).toHaveLength(circuit.length);
    const run = [block("text", "a) Um. b) Dois. c) Três."), block("text", "d) Quatro.")];
    expect(shown(run, "a)")).toHaveLength(2);
  });
});
