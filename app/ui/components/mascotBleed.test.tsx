// @vitest-environment jsdom
// Speaking, the sphere and its ring grow past the mascot's box. Drawn only as SVG overflow, WebKit cut them off at the
// box's edges (Dinis, 2026-12-15): on the stage the drawing's own box takes in that room, the layout keeping its size.

import { render } from "@testing-library/react";
import { beforeEach, expect, test, vi } from "vitest";
import { AnimatedMascot, viewBoxWithBleed } from "./Mascot";

beforeEach(() => {
  vi.stubGlobal("matchMedia", () => ({ matches: true, addEventListener() {}, removeEventListener() {} }));
});

test("the room round the box is in the drawing's own box, the same 100 units in the middle", () => {
  expect(viewBoxWithBleed(70, 0)).toBe("0 0 100 100");
  expect(viewBoxWithBleed(70, 70)).toBe("-100 -100 300 300");
});

test("with room, the drawing is larger but the box keeps its size and lets clicks through to it", () => {
  const { container } = render(<AnimatedMascot size={70} bleed={70} level={1} speaking />);
  const box = container.querySelector<HTMLElement>(".mascot-alive")!;
  const svg = container.querySelector<SVGSVGElement>("svg")!;
  expect(box.style.width).toBe("70px");
  expect(svg.getAttribute("width")).toBe("210");
  expect(svg.style.margin).toBe("-70px");
  expect(svg.style.pointerEvents).toBe("none");
});

test("without room it is drawn as before", () => {
  const { container } = render(<AnimatedMascot size={56} level={0} speaking={false} />);
  const svg = container.querySelector<SVGSVGElement>("svg")!;
  expect(svg.getAttribute("viewBox")).toBe("0 0 100 100");
  expect(svg.getAttribute("width")).toBe("56");
  expect(svg.getAttribute("style")).toBeNull();
});
