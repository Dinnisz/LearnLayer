import { describe, expect, it } from "vitest";
import { compareLists, expectedItems, inRadians, typedItems } from "./answerList";

describe("a list answer", () => {
  it("splits the expected values outside brackets", () => {
    expect(expectedItems("pi/6, 5*pi/6")).toEqual(["pi/6", "5*pi/6"]);
    expect(expectedItems("f(1, 2)")).toEqual(["f(1, 2)"]);
    expect(expectedItems("-1 or 2")).toEqual(["-1", "2"]);
    expect(expectedItems("{1; 3}")).toEqual(["1", "3"]);
  });

  it("reads a typed comma between digits as a decimal comma unless the count says otherwise", () => {
    expect(typedItems("0,5; 1,5", 2)).toEqual(["0,5", "1,5"]);
    expect(typedItems("0,5, 1,5", 2)).toEqual(["0,5", "1,5"]);
    expect(typedItems("pi/6,5pi/6", 2)).toEqual(["pi/6", "5pi/6"]);
    expect(typedItems("x = -1 ou x = 2", 2)).toEqual(["x = -1", "x = 2"]);
    expect(typedItems("S = {1, 3}", 2)).toEqual(["1", "3"]);
  });

  it("reads degrees as radians", () => {
    expect(inRadians("30°")).toBe("(30)*pi/180");
    expect(inRadians("150 º")).toBe("(150)*pi/180");
    expect(inRadians("pi/6")).toBeNull();
  });

  it("compares as sets", () => {
    const same = (a: number, b: number) => a === b;
    expect(compareLists([2, 1], [1, 2], same)).toBe("matches");
    expect(compareLists([1], [1, 2], same)).toBe("partial");
    expect(compareLists([1, 3], [1, 2], same)).toBe("differs");
    expect(compareLists([1, 1], [1, 2], same)).toBe("differs");
  });
});
