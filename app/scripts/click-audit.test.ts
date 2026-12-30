// A report, not a check: a click on every question of a paper, as the app reads it (the PDF first, then a picture of
// the window). `CLICK_LABELS` is the pattern a question's label has in that paper; what lies between two labels of a
// column is what a click should open. Each page is drawn with the click (dot), what should open (green) and what does
// (red). Free: nothing is sent anywhere; the window's lines are the PDF's own, so an OCR's mistakes are not in it.
//   CLICK_PDF=/paper.pdf CLICK_LABELS='^QUESTÃO \d+' CLICK_OUT=/folder npx vitest run scripts/click-audit.test.ts

import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { basename, join } from "node:path";
import { it } from "vitest";
import { readClick } from "../core/anywhere/clickReading";
import { greyImage } from "../core/anywhere/questionRegion";
import { linesOf, type Rect } from "../core/pdf/page";
import { pdfPages } from "../core/testing/testPages";

const path = process.env.CLICK_PDF ?? "";
const out = process.env.CLICK_OUT ?? "";
const labels = new RegExp(process.env.CLICK_LABELS ?? "^\\d{1,2}[.)]\\s", "u");
/** Labels are only looked for below this many points from the top (a page's header). */
const top = Number(process.env.CLICK_TOP ?? "0");
/** Labels start left of this, or of this past the middle of a page of two columns. */
const indent = Number(process.env.CLICK_INDENT ?? "1000");
const columns = process.env.CLICK_COLUMNS === "2";
/** Labels run 1, 2, 3… and start again at 1 in a new section: other numbers of the page are not labels. */
const sequence = process.env.CLICK_SEQUENCE === "1";
let last = 0;
/** The foot of the page (page number, copyright line), in points: never a question's, and never clicked. */
const bottom = Number(process.env.CLICK_BOTTOM ?? "40");
const scale = 1.5;

it.runIf(path !== "" && out !== "" && existsSync(path))(
  "clicks every question of the paper",
  async () => {
    const require = createRequire(import.meta.url);
    const { createCanvas } = require("@napi-rs/canvas") as typeof import("@napi-rs/canvas");
    const pdfjs = await import("pdfjs-dist/legacy/build/pdf.mjs");
    mkdirSync(out, { recursive: true });
    const pages = await pdfPages(path);
    const document = await pdfjs.getDocument({ data: new Uint8Array(readFileSync(path)), verbosity: 0 }).promise;
    const name = basename(path).replace(/\.pdf$/i, "");
    const report: unknown[] = [];
    for (const page of pages) {
      const media = page.mediaBox;
      const toScreen = (box: Rect): Rect => ({
        x: box.x - media.x,
        y: media.height - (box.y - media.y) - box.height,
        width: box.width,
        height: box.height,
      });
      const lines = linesOf(page, 0, page.text.length)
        .filter((line) => line.bounds.width > 0 && line.text.trim() !== "")
        .map((line) => ({ text: line.text.trim(), rect: toScreen(line.bounds) }));
      const middle = media.width / 2;
      const right = (line: { rect: Rect }) => columns && line.rect.x > middle - 12;
      const found = lines.filter(
        (line) => labels.test(line.text) && line.rect.y > top && line.rect.x - (right(line) ? middle : 0) < indent,
      );
      const starts = found
        .sort((a, b) => Number(right(a)) - Number(right(b)) || a.rect.y - b.rect.y)
        .filter((line) => {
          if (!sequence) return true;
          const number = Number(/\d+/.exec(line.text)?.[0]);
          if (!(number > last && number <= last + 4) && !(number === 1 && last >= 20)) return false;
          last = number;
          return true;
        });
      if (starts.length === 0) continue;
      const viewport = (await document.getPage(page.index + 1)).getViewport({ scale });
      const canvas = createCanvas(Math.ceil(viewport.width), Math.ceil(viewport.height));
      const context = canvas.getContext("2d");
      context.fillStyle = "#fff";
      context.fillRect(0, 0, canvas.width, canvas.height);
      await (await document.getPage(page.index + 1)).render({ canvasContext: context, viewport, canvas } as never)
        .promise;
      const rgba = context.getImageData(0, 0, canvas.width, canvas.height).data;
      const bgra = new Uint8Array(rgba.length);
      for (let index = 0; index < rgba.length; index += 4) {
        bgra[index] = rgba[index + 2]!;
        bgra[index + 1] = rgba[index + 1]!;
        bgra[index + 2] = rgba[index]!;
        bgra[index + 3] = 255;
      }
      const frame = { x: 0, y: 0, width: media.width, height: media.height };
      const image = greyImage(bgra, canvas.width, canvas.height, frame.width, frame.height);
      for (const start of starts) {
        const end = Math.min(
          media.height - bottom,
          ...starts
            .filter((other) => right(other) === right(start) && other.rect.y > start.rect.y + 2)
            .map((other) => other.rect.y),
        );
        const own = lines.filter(
          (line) =>
            right(line) === right(start) && line.rect.y >= start.rect.y - 2 && line.rect.y + line.rect.height / 2 < end,
        );
        if (own.length === 0) own.push(start);
        const target =
          own
            .filter((line) => line.rect.y > start.rect.y + 2 && line.text.length > 12)
            .sort((a, b) => a.rect.y - b.rect.y)[0] ?? start;
        const point = {
          x: target.rect.x + Math.min(target.rect.width / 2, 60),
          y: target.rect.y + target.rect.height / 2,
        };
        const began = performance.now();
        const outcome = readClick({
          point,
          appName: "Preview",
          found: null,
          window: { frame, image, lines },
          pdf: { pages },
        });
        const time = Math.round(performance.now() - began);
        const boxes =
          outcome.kind === "pdf"
            ? outcome.read.regions.map(toScreen)
            : outcome.kind === "screen" && outcome.region
              ? [outcome.region.frame]
              : [];
        const within = (line: { rect: Rect }) =>
          boxes.some(
            (box) =>
              line.rect.x + line.rect.width / 2 > box.x &&
              line.rect.x + line.rect.width / 2 < box.x + box.width &&
              line.rect.y + line.rect.height / 2 > box.y &&
              line.rect.y + line.rect.height / 2 < box.y + box.height,
          );
        const opened = lines.filter(within);
        report.push({
          pdf: name,
          page: page.index + 1,
          label: start.text.slice(0, 30),
          kind: outcome.kind,
          opened:
            outcome.kind === "pdf"
              ? outcome.read.exam.label
              : (outcome.kind === "screen" && outcome.region?.label) || null,
          lines: own.length,
          has: own.filter(within).length,
          extra: opened.filter((line) => !own.includes(line)).length,
          missing: own.filter((line) => !within(line)).map((line) => line.text.slice(0, 60)),
          text: outcome.kind === "nothing" ? "" : outcome.found.text,
          time,
        });
        context.lineWidth = 3;
        context.strokeStyle = "#0a0";
        const left = Math.min(...own.map((line) => line.rect.x)) - 6;
        const far = Math.max(...own.map((line) => line.rect.x + line.rect.width)) + 6;
        const foot = Math.max(...own.map((line) => line.rect.y + line.rect.height));
        context.strokeRect(
          left * scale,
          (start.rect.y - 3) * scale,
          (far - left) * scale,
          (foot - start.rect.y + 6) * scale,
        );
        context.strokeStyle = "#e00";
        context.lineWidth = 1.5;
        for (const box of boxes)
          context.strokeRect(box.x * scale, box.y * scale, box.width * scale, box.height * scale);
        context.fillStyle = "#e00";
        context.beginPath();
        context.arc(point.x * scale, point.y * scale, 5, 0, 7);
        context.fill();
      }
      writeFileSync(join(out, `${name}-c${String(page.index + 1).padStart(2, "0")}.png`), canvas.toBuffer("image/png"));
    }
    writeFileSync(join(out, `${name}.json`), JSON.stringify(report, null, 1));
  },
  600_000,
);
