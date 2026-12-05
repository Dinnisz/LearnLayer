import { describe, expect, it } from "vitest";
import { PassageFit } from "./passageFit";

describe("the source's size in its column (Mac report D, point 2.6)", () => {
  it("keeps 15 px when the longest line fits", () => {
    expect(PassageFit.size(400, 500)).toEqual({ size: 15, wraps: false });
  });

  it("sets it smaller so each line of the exam stays one line", () => {
    expect(PassageFit.size(600, 520)).toEqual({ size: 13, wraps: false });
  });

  it("never goes under 12 px; under that the lines wrap", () => {
    expect(PassageFit.size(900, 400)).toEqual({ size: 12, wraps: true });
  });
});
