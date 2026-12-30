// A report, not a check: how every question of a folder of PDFs is read. For each page, a picture with what a click on
// each question opens (its regions), and for each question its text, the text it goes with (a poem, an excerpt), what
// the picture says that the text doesn't, and whether clicks along it find it again. Free: nothing is sent anywhere.
//   AUDIT_PDFS=/folder/with/pdfs AUDIT_OUT=/folder/for/the/report npx vitest run scripts/transcription-audit.test.ts

import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { join } from "node:path";
import { it } from "vitest";
import { PDFQuestionReading } from "../core/anywhere/pdfQuestionRead";
import { isNotAQuestion } from "../core/anywhere/notAQuestion";
import { linesOf, type Rect } from "../core/pdf/page";
import { questionsOn } from "../core/problems/questionDetector";
import { QuestionPages } from "../core/problems/questionPages";
import { QuestionSessionRules } from "../core/problems/questionSession";
import { pdfPages } from "../core/testing/testPages";

const folder = process.env.AUDIT_PDFS ?? "";
const out = process.env.AUDIT_OUT ?? "";
const scale = Number(process.env.AUDIT_SCALE ?? "1.1");
const colours = ["#d00", "#06c", "#080", "#a0a", "#c60", "#088"];

it.runIf(folder !== "" && out !== "" && existsSync(folder))(
  "reads every question of the PDFs",
  async () => {
    const require = createRequire(import.meta.url);
    const { createCanvas } = require("@napi-rs/canvas") as typeof import("@napi-rs/canvas");
    const pdfjs = await import("pdfjs-dist/legacy/build/pdf.mjs");
    mkdirSync(out, { recursive: true });
    const report: unknown[] = [];
    for (const name of readdirSync(folder).filter((file) => /\.pdf$/i.test(file))) {
      const path = join(folder, name);
      const pages = await pdfPages(path);
      const task = pdfjs.getDocument({ data: new Uint8Array(readFileSync(path)), verbosity: 0 });
      const document = await task.promise;
      for (const page of pages) {
        const media = page.mediaBox;
        // The page as a window showing it at one point a unit, its lines as OCR would give them.
        const toScreen = (box: Rect) => ({
          x: box.x - media.x,
          y: media.height - (box.y - media.y) - box.height,
          width: box.width,
          height: box.height,
        });
        const lines = linesOf(page, 0, page.text.length)
          .filter((line) => line.bounds.width > 0 && line.text.trim() !== "")
          .map((line) => ({ text: line.text.trim(), rect: toScreen(line.bounds) }));
        const found = questionsOn(page);
        const drawn = await document.getPage(page.index + 1);
        const viewport = drawn.getViewport({ scale });
        const canvas = createCanvas(Math.ceil(viewport.width), Math.ceil(viewport.height));
        const context = canvas.getContext("2d");
        context.fillStyle = "#fff";
        context.fillRect(0, 0, canvas.width, canvas.height);
        await drawn.render({ canvasContext: context, viewport, canvas } as never).promise;
        found.forEach((question, order) => {
          const placement = { page, pageUnitsPerPoint: 1, tx: 0, ty: 0, residual: 0, anchors: 9 };
          const made = PDFQuestionReading.make(question, page, placement);
          const colour = colours[order % colours.length]!;
          context.strokeStyle = colour;
          context.fillStyle = colour;
          context.lineWidth = 1.5;
          context.font = "bold 11px Helvetica";
          for (const region of made?.regions ?? []) {
            const box = toScreen(region);
            const inset = order % 3;
            context.strokeRect(
              box.x * scale + inset,
              box.y * scale + inset,
              box.width * scale - 2 * inset,
              box.height * scale - 2 * inset,
            );
            context.fillText(question.label, (box.x + box.width) * scale + 2 + 14 * (order % 2), box.y * scale + 10);
          }
          const own = made ? toScreen(made.area) : null;
          // Clicks on each printed line of the question: which question they open.
          const inside = own
            ? lines.filter(
                (line) =>
                  line.rect.y + line.rect.height / 2 > own.y &&
                  line.rect.y + line.rect.height / 2 < own.y + own.height &&
                  line.rect.x + line.rect.width / 2 > own.x &&
                  line.rect.x + line.rect.width / 2 < own.x + own.width,
              )
            : [];
          const clicks = inside.map((line) => {
            const read = PDFQuestionReading.read(
              lines,
              { x: line.rect.x + Math.min(line.rect.width / 2, 60), y: line.rect.y + line.rect.height / 2 },
              pages,
            );
            return read?.exam.label ?? null;
          });
          const exam = made?.exam ?? question;
          const sent = QuestionPages.pages(exam, page);
          report.push({
            pdf: name,
            page: page.index + 1,
            label: question.label,
            group: question.groupLabels,
            read: made !== null,
            text: exam.text,
            groupText: exam.groupText === exam.text ? null : exam.groupText,
            support: QuestionSessionRules.supportPassage(made?.supportText, exam.groupText),
            refersToText: QuestionSessionRules.refersToText(exam.groupText),
            pages: sent.map((other) => other.index + 1),
            textAlone: QuestionPages.textSuffices(exam, sent),
            notAQuestion: isNotAQuestion(exam.text),
            missedClicks: clicks.filter((label) => label !== question.label),
            clicks: clicks.length,
          });
        });
        const file = `${name.replace(/\.pdf$/i, "")}-p${String(page.index + 1).padStart(2, "0")}.png`;
        writeFileSync(join(out, file), canvas.toBuffer("image/png"));
      }
      await task.destroy();
    }
    writeFileSync(join(out, "questions.json"), JSON.stringify(report, null, 1));
  },
  3_600_000,
);
