// The figure of a transcribed question is cut whole (ICSE circuit, live test 2026-12-30).

import { describe, expect, it } from "vitest";
import { Transcriptions, type QuestionTranscription } from "./questionTranscription";

const reading = (...boxes: (number[] | null)[]) =>
  ({
    blocks: [
      { type: "text", text: "Considere o circuito da figura.", box: null, caption: null },
      ...boxes.map((box) => ({ type: "figure", text: null, box, caption: null })),
    ],
  }) as unknown as QuestionTranscription;

describe("the box of a transcribed figure", () => {
  const ink = { x: 0.2, y: 0.5, width: 0.6, height: 0.4 };

  it("grows to the whole figure when the model's box cuts it", () => {
    const box = Transcriptions.figureRect(reading([0.35, 0.5, 0.45, 0.25]), 1, [ink])!;
    expect(box.x).toBeCloseTo(0.2);
    expect(box.y + box.height).toBeCloseTo(0.9);
    expect(box.width).toBeCloseTo(0.6);
  });

  it("stays as the model gave it away from the ink found, or when two figures share it", () => {
    expect(Transcriptions.figureRect(reading([0, 0, 0.1, 0.2]), 1, [ink])).toMatchObject({ x: 0, width: 0.1 });
    const pair = reading([0.2, 0.5, 0.25, 0.4], [0.55, 0.5, 0.25, 0.4]);
    expect(Transcriptions.figureRect(pair, 1, [ink])).toMatchObject({ x: 0.2, width: 0.25 });
    expect(Transcriptions.figureRect(pair, 2, [ink])).toMatchObject({ x: 0.55, width: 0.25 });
  });

  it("without a box is the figure found in its turn", () => {
    const second = { x: 0, y: 0, width: 0.1, height: 0.1 };
    expect(Transcriptions.figureRect(reading(null, null), 2, [ink, second])).toEqual(second);
    expect(Transcriptions.figureRect(reading(null), 1, [])).toBeNull();
  });
});
