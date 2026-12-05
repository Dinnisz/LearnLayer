// The solution's columns: the work beside a right column (figure, formulas), or one column.

import type { CSSProperties } from "react";
import { ExplanationLayout } from "@core/problems/explanationLayout";
import { StageGeometry } from "./questionScale";

/**
 * The grid of the work and its right column for a body `width` wide, or undefined for one column. A figure takes the
 * column `ExplanationLayout` gives it; formulas alone get one from a 1000-point window.
 */
export function solutionGrid(
  width: number,
  hasFigure: boolean,
  hasFormulas: boolean,
  compactWindow: boolean,
): CSSProperties | undefined {
  if (width <= 0) return undefined;
  const margin = StageGeometry.edge(compactWindow);
  const windowWidth = width + 2 * margin;
  const columns = ExplanationLayout.make({
    windowWidth,
    margin,
    stackedWidth: width,
    hasFigure,
    compact: compactWindow,
  });
  if (columns.arrangement === "sideBySide" && columns.figureWidth !== null) {
    return {
      gridTemplateColumns: `${columns.textWidth}px ${columns.figureWidth}px`,
      columnGap: columns.gutter,
    };
  }
  if (!hasFigure && hasFormulas && windowWidth >= 1000) {
    const side = Math.min(440, 0.34 * windowWidth);
    const work = Math.min(720, width - side - 36);
    return { gridTemplateColumns: `${work}px ${side}px`, columnGap: 36, justifyContent: "space-between" };
  }
  return undefined;
}

/**
 * Where the formulas and the figure go: pinned in the stage's top-right corner beside a grid's right column, after the
 * work in one column. Pinned with no column, they took the whole body's width over the question (FQA 1.2 at 980 pt,
 * Codex round 3, P10).
 */
export function sidePlacement(grid: CSSProperties | undefined): "pinned" | "afterWork" {
  return grid ? "pinned" : "afterWork";
}
