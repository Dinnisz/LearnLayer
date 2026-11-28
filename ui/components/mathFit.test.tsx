// @vitest-environment jsdom
// A displayed formula wider than its column is made smaller on KaTeX's own block, never on the holder that carries the
// step's class: the lit step animates that class's font size, and resizing the holder restarted the animation on every
// measure, so a wide formula shook for as long as its step was lit (Dinis, 2026-11-28).

import { render } from "@testing-library/react";
import { afterEach, beforeEach, expect, test, vi } from "vitest";
import { MathView } from "./Math";

let observed: (() => void)[] = [];
beforeEach(() => {
  observed = [];
  vi.stubGlobal(
    "ResizeObserver",
    class {
      constructor(callback: () => void) {
        observed.push(callback);
      }
      observe() {}
      disconnect() {}
    },
  );
  // The formula is 500 wide in a 400-wide column.
  vi.spyOn(HTMLElement.prototype, "scrollWidth", "get").mockReturnValue(500);
  vi.spyOn(HTMLElement.prototype, "clientWidth", "get").mockReturnValue(400);
});
afterEach(() => vi.unstubAllGlobals());

test("a wide formula is set smaller on KaTeX's block, its holder left alone", () => {
  const { container } = render(
    <div>
      <MathView
        latex={String.raw`\begin{pmatrix} -1 & 1 \\ 0 & 0 \end{pmatrix}`}
        display
        className="stage-step-latex"
      />
    </div>,
  );
  const holder = container.querySelector<HTMLElement>(".stage-step-latex")!;
  const block = holder.querySelector<HTMLElement>(".katex-display")!;
  expect(block.style.fontSize).toBe("0.8em");
  expect(holder.style.fontSize).toBe("");
  // Measured again as the column changes (the step growing as it lights): the holder is still never touched.
  for (const callback of observed) callback();
  expect(block.style.fontSize).toBe("0.8em");
  expect(holder.getAttribute("style")).toBeNull();
});
