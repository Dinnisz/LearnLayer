import { describe, expect, it, vi } from "vitest";
import { beginTurn, continueTurn, refuse } from "./turnDrag";

describe("turning a 3D figure by dragging", () => {
  it("the press keeps the pointer, starts no selection and clears one already there", () => {
    const event = { pointerId: 7, preventDefault: vi.fn() };
    const target = { setPointerCapture: vi.fn() };
    const selection = { rangeCount: 1, removeAllRanges: vi.fn() };
    beginTurn(event, target, selection);
    expect(event.preventDefault).toHaveBeenCalled();
    expect(target.setPointerCapture).toHaveBeenCalledWith(7);
    expect(selection.removeAllRanges).toHaveBeenCalled();
  });

  it("a pointer that cannot be captured does not break the drag", () => {
    const target = {
      setPointerCapture: () => {
        throw new Error("InvalidPointerId");
      },
    };
    expect(() => beginTurn({ pointerId: 1, preventDefault: () => {} }, target, null)).not.toThrow();
  });

  it("moving clears a selection the system made anyway; selectstart and dragstart never begin", () => {
    const event = { preventDefault: vi.fn() };
    const selection = { rangeCount: 1, removeAllRanges: vi.fn() };
    continueTurn(event, selection);
    expect(event.preventDefault).toHaveBeenCalled();
    expect(selection.removeAllRanges).toHaveBeenCalled();
    const empty = { rangeCount: 0, removeAllRanges: vi.fn() };
    continueTurn({ preventDefault: () => {} }, empty);
    expect(empty.removeAllRanges).not.toHaveBeenCalled();
    const start = { preventDefault: vi.fn() };
    refuse(start);
    expect(start.preventDefault).toHaveBeenCalled();
  });
});
