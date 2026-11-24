// A region of a PDF page in grey, rendered with pdf.js's Node build and the canvas it ships with (as
// scripts/render-page.mjs does): what the stage renders in the app to tell a figure from text. Nothing is sent anywhere.

import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import type { GreyImage } from "../anywhere/questionRegion";
import type { Rect } from "../pdf/page";

/** `region` in PDF points (y up from the media box's bottom), rendered at `scale` pixels per point, row 0 at its top. */
export async function greyRegionOfPdf(
  path: string,
  pageIndex: number,
  region: Rect,
  scale: number,
): Promise<GreyImage> {
  const pdfjs = await import("pdfjs-dist/legacy/build/pdf.mjs");
  const require = createRequire(import.meta.url);
  const { createCanvas } = require("@napi-rs/canvas") as {
    createCanvas(
      width: number,
      height: number,
    ): {
      width: number;
      height: number;
      getContext(kind: "2d"): {
        fillStyle: string;
        fillRect(x: number, y: number, width: number, height: number): void;
        getImageData(x: number, y: number, width: number, height: number): { data: Uint8ClampedArray };
      };
    };
  };
  const task = pdfjs.getDocument({ data: new Uint8Array(readFileSync(path)), verbosity: 0 });
  const document = await task.promise;
  try {
    const page = await document.getPage(pageIndex + 1);
    const [, y0 = 0, , y1 = 842] = page.view;
    const width = Math.max(1, Math.ceil(region.width * scale));
    const height = Math.max(1, Math.ceil(region.height * scale));
    const canvas = createCanvas(width, height);
    const context = canvas.getContext("2d");
    context.fillStyle = "#fff";
    context.fillRect(0, 0, width, height);
    // The region's top-left corner at the canvas origin: pdf.js's viewport has y down from the page's top.
    const viewport = page.getViewport({
      scale,
      offsetX: -region.x * scale,
      offsetY: -(y1 - y0 - (region.y - y0) - region.height) * scale,
    });
    await page.render({ canvasContext: context, viewport, canvas } as never).promise;
    const { data } = context.getImageData(0, 0, width, height);
    const pixels = new Uint8Array(width * height);
    for (let at = 0; at < pixels.length; at++) {
      pixels[at] = Math.round(0.299 * data[at * 4]! + 0.587 * data[at * 4 + 1]! + 0.114 * data[at * 4 + 2]!);
    }
    return { width, height, pixels };
  } finally {
    await task.destroy();
  }
}
