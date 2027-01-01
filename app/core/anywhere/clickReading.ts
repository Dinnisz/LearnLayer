// Port of the decisions in AnywhereController.optionClick and .opened (LearnLayer/Anywhere/AnywhereController.swift
// @ ref 2026-11-04): from what was read at an Alt-click (the PDF behind the window, UI Automation's text, a picture of
// the window and its OCR lines), which question opens and how it is shown. Pure: the native side reads, the interface
// draws.

import { Rects, type PageText, type Rect } from "../pdf/page";
import { endsAnnouncingFormula, isNotAQuestion } from "./notAQuestion";
import { repairedDraft } from "./localRepair";
import { transcribeLines, type LayoutLine } from "./localTranscriber";
import { looksFlattened } from "../problems/flattenedMath";
import { TextLayerMath, transcriptionLooksGarbled } from "../problems/textChecks";
import { normalizeText, unsafeCharacters } from "../problems/textNormalizer";
import { PDFQuestionReading, type PDFQuestionRead } from "./pdfQuestionRead";
import { characterCount } from "./questionBand";
import { intersects, QuestionLocator, type GreyImage, type LocatorLine, type QuestionRegion } from "./questionRegion";
import { clickedPartLetter, ScreenQuestions, type ScreenQuestion } from "./screenQuestion";

/** What the native side read at the click, in points (physical pixels divided by the monitor's scale). */
export interface ClickRead {
  point: { x: number; y: number };
  appName: string;
  /** UI Automation's question under the point, when the app exposes one. */
  found: ScreenQuestion | null;
  /** A picture of the window under the point, when it could be taken. */
  window: { frame: Rect; image: GreyImage; lines: LocatorLine[] } | null;
  /** The PDF the window shows, opened locally: its pages' text. */
  pdf: { pages: readonly PageText[] } | null;
}

export type ClickOutcome =
  /** Read from the PDF itself: opened as the reader opens it, from the page. */
  | { kind: "pdf"; read: PDFQuestionRead; found: ScreenQuestion }
  /**
   * Read from the screen: the question's text (UI Automation's, cut to the region, or the OCR's) and, when its text
   * isn't enough, the region's picture for the model; the picture is what the stage shows until a typeset reading
   * comes (`transcribes`).
   */
  | {
      kind: "screen";
      found: ScreenQuestion;
      region: QuestionRegion | null;
      /** The region's picture goes to the model. */
      sendsPicture: boolean;
      /** The model transcribes the picture, and the stage shows that reading typeset. */
      transcribes: boolean;
      isPicture: boolean;
    }
  /**
   * `notQuestion`: something was read there, an instruction or a reference, but no question. `partial`: a question
   * cut off before the formula it announces.
   */
  | { kind: "nothing"; notQuestion?: boolean; partial?: boolean };

/** Text the model must read from the picture rather than be shown as it is (`AnywhereController.textNeedsPicture`
 * @ 5701363): garbled, flattened maths, a text layer's debris, or a character plain text can't stand for. */
export function textNeedsPicture(text: string): boolean {
  const composed = text.normalize("NFC");
  return (
    transcriptionLooksGarbled(text) ||
    looksFlattened(composed) ||
    TextLayerMath.looksGarbled(composed) ||
    unsafeCharacters(composed).length > 0
  );
}

/** Text with formulas run into stray symbols is not shown as it is: the model reads the picture. */
export function isGarbled(text: string): boolean {
  return transcriptionLooksGarbled(text) || looksFlattened(text) || unsafeCharacters(text.normalize("NFC")).length > 0;
}

/**
 * The window's lines inside the page it shows: a browser's tabs and address bar sit above where UI Automation says the
 * page starts. A tab titled «(20) 910pes – Twitch» was read as question «(20)», and every Alt-click on a study guide in
 * Brave showed the top of the window (Dinis, 2026-11-25). Lines are in window points; `page` in global points.
 */
export function contentLines<T extends { rect: Rect }>(lines: readonly T[], window: Rect, page: Rect | null): T[] {
  if (!page) return [...lines];
  const top = page.y - window.y;
  // Only a strip at the top: a page frame lower down is the clicked text's own box, not where the page starts.
  if (top <= 8 || top > 0.3 * window.height) return [...lines];
  return lines.filter((line) => line.rect.y + line.rect.height / 2 >= top);
}

/**
 * Where UI Automation found the question, when that is the question: a frame of most of the window for a line or two
 * of text is the whole page's (Brave gave the document's box for one list item), and taking it as the question's
 * stretched the crop to the window's top.
 */
export function knownFrame(found: ScreenQuestion | null, window: Rect): Rect | null {
  if (!found) return null;
  const tall = found.frame.height > 0.5 * window.height;
  return tall && characterCount(found.text) < 600 ? null : found.frame;
}

/** Whether `text` has the first words of the region's text, where the shared statement comes first. */
function holdsStatement(text: string, region: QuestionRegion): boolean {
  const letters = (value: string) => value.toLowerCase().replace(/[^\p{L}]+/gu, "");
  const start = letters(region.text).slice(0, 24);
  return start.length < 12 || letters(text).includes(start);
}

export function readClick(read: ClickRead): ClickOutcome {
  let found = read.found;
  let region: QuestionRegion | null = null;
  let sendsPicture = false;
  let hasFigure = false;
  if (read.window) {
    const wantsFigure = (found?.hasImage ?? false) || ScreenQuestions.mentionsFigure(found?.text ?? "");
    // A PDF in the window: the question comes from the file itself, found from where the click fell.
    if (read.pdf) {
      const fromPDF = PDFQuestionReading.read(
        read.window.lines.map((line) => ({
          text: line.text,
          rect: { ...line.rect, x: line.rect.x + read.window!.frame.x, y: line.rect.y + read.window!.frame.y },
        })),
        read.point,
        read.pdf.pages,
      );
      if (fromPDF && isNotAQuestion(fromPDF.exam.text)) return { kind: "nothing", notQuestion: true };
      if (fromPDF) {
        return {
          kind: "pdf",
          read: fromPDF,
          found: ScreenQuestions.make({
            text: fromPDF.exam.text,
            frame: fromPDF.screenFrame,
            appName: read.appName,
            hasImage: false,
            method: "pdf",
          }),
        };
      }
    }
    region = QuestionLocator.locate({
      image: read.window.image,
      window: read.window.frame,
      point: read.point,
      lines: contentLines(read.window.lines, read.window.frame, found?.frame ?? null),
      known: knownFrame(found, read.window.frame),
      wantsFigure,
    });
    // Windows: text that came out garbled (formulas a web page draws, one symbol a line) and no region found (a page
    // whose headings the locator doesn't know): the picture where UI Automation says the text is, for the model to
    // read, rather than stray symbols on the stage.
    if (!region && found && isGarbled(found.text)) region = regionAround(found.frame, read.window);
    if (found?.method === "page") {
      // A web page gives the question's own words, exponents and fractions: they are the question, and the picture is
      // only for a drawing, or for maths a line of text cannot hold.
      const page = pageRegion(found, region, read.window);
      region = page.region;
      hasFigure = page.hasFigure;
      found = { ...found, method: region ? "page+region" : "page", hasImage: found.hasImage || hasFigure };
      sendsPicture = region !== null && (hasFigure || needsTypesetting(found.text));
    } else if (region) {
      hasFigure = region.hasFigure;
      if (found) {
        let trimmed = ScreenQuestions.trimmed(found, region);
        // The app's own block is the question alone: the worksheet's data goes with it.
        if (region.given && !trimmed.text.includes(region.given))
          trimmed = { ...trimmed, text: region.given + "\n" + trimmed.text };
        found = trimmed;
        // A figure, or text the app didn't expose (options drawn apart, a formula as a picture): the region too.
        const missesText =
          characterCount(region.text) > 80 && characterCount(trimmed.text) < characterCount(region.text) / 2;
        // The statement the item shares with its siblings («2. Seja f…» above 2.2) stands only in the region.
        const missesStatement = region.crops.length > 1 && !holdsStatement(trimmed.text, region);
        // The window shows a PDF whose own text has no such line: a scanned page. What the app exposes was itself
        // read from the picture (Preview's Live Text gave «]−∞, 3[» as «1-o0, 3l»), so the picture is read instead.
        const isScanned = read.pdf !== null;
        if (region.hasFigure || wantsFigure || missesText || missesStatement || isScanned || isGarbled(trimmed.text))
          sendsPicture = true;
      } else if (characterCount(region.text) >= 12) {
        // Nothing readable through UI Automation: the region's text, and its picture to check that text against.
        found = ScreenQuestions.make({
          text: region.text,
          frame: region.frame,
          appName: read.appName,
          hasImage: region.hasFigure,
          method: "region",
        });
        sendsPicture = true;
      }
    }
  }
  if (!found) return { kind: "nothing" };
  if (region) found = { ...found, clickedPart: clickedPartLetter(region.lines, read.point) };
  if (isNotAQuestion(found.text)) return { kind: "nothing", notQuestion: true };
  // Half a question, cut before the formula it announces: never solved as it is (review of 2026-11-23, C3: the model
  // «assumed the usual scheme» and gave 1,483 % for 1,375 %).
  // A formula drawn as a picture under the words is ink the crop holds (a «figure»): the model sees it there.
  if (endsAnnouncingFormula(found.text) && !(region?.hasFigure ?? false)) return { kind: "nothing", partial: true };
  // The model reads the picture (a figure, or text it cannot trust), and its transcription is what is shown.
  const transcribes = sendsPicture && region !== null;
  return { kind: "screen", found, region, sendsPicture, transcribes, isPicture: hasFigure && sendsPicture };
}

/** Maths a line of plain text holds only awkwardly, though exact: a sum, an integral, a matrix, a long exponent. */
const needsTypesetting = (text: string) => /[∑∏∫∮]|[_^]\(|\([^()]*; [^()]*\)/u.test(text);

/**
 * The picture of a question a web page gave as text: the area found on the picture when it holds the same question, else
 * the page's own place for it. A drawing in it is an image the page names, or ink well over a line's height that stands
 * where the page has no text: a table's rules, an exponent or a round button the computer could not read are not one.
 */
export function pageRegion(
  found: ScreenQuestion,
  region: QuestionRegion | null,
  window: { frame: Rect; lines: readonly LocatorLine[] },
): { region: QuestionRegion | null; hasFigure: boolean } {
  const texts = found.textFrames ?? [found.frame];
  // Ink around the page's own words is the card or the table they stand in; a drawing holds at most short labels.
  const holdsText = (box: Rect) =>
    texts.some((text) => {
      const both = Rects.intersection(box, text);
      return both !== null && both.height > 0.5 * text.height && both.width > 0.5 * text.width;
    });
  // A figure's place is a share of the picture, which is the region's (one crop) or its crops stacked.
  const drawn =
    region !== null &&
    region.crops.length === 1 &&
    region.figureBoxes.some((share) => {
      const box = {
        x: region.frame.x + share.x * region.frame.width,
        y: region.frame.y + share.y * region.frame.height,
        width: share.width * region.frame.width,
        height: share.height * region.frame.height,
      };
      return box.width >= 60 && box.height >= 45 && !holdsText(box);
    });
  // A drawing inside a card is one piece of ink with its border: the words name the figure then.
  const named = (region?.hasFigure ?? false) && ScreenQuestions.mentionsFigure(found.text);
  const hasFigure = found.hasImage || drawn || named;
  const beyond = (line: LayoutLine) => {
    const middle = line.rect.y + line.rect.height / 2;
    return middle < found.frame.y - 4 || middle > found.frame.y + found.frame.height + 4;
  };
  const holds =
    region !== null &&
    region.frame.y <= found.frame.y + 8 &&
    region.frame.y + region.frame.height >= Math.min(found.frame.y + found.frame.height, maxYOf(window.frame)) - 8 &&
    // A figure's own words («12 cm», an axis) stand outside the page's text; without one, such a line is a neighbour's.
    (drawn || named || !region.lines.some(beyond));
  return { region: holds ? region : regionAround(found.frame, window), hasFigure };
}

const maxYOf = (rect: Rect) => rect.y + rect.height;

/** The window's part under `frame` (global points), padded a little, as a region; null for nothing or the whole window. */
export function regionAround(
  frame: Rect,
  window: { frame: Rect; lines: readonly LocatorLine[] },
): QuestionRegion | null {
  const bounds = { x: 0, y: 0, width: window.frame.width, height: window.frame.height };
  const padded = {
    x: frame.x - window.frame.x - 8,
    y: frame.y - window.frame.y - 8,
    width: frame.width + 16,
    height: frame.height + 16,
  };
  const local = Rects.intersection(padded, bounds);
  if (!local || local.width < 12 || local.height < 12) return null;
  // The whole window says nothing about where the question is.
  if (local.width * local.height > 0.8 * bounds.width * bounds.height) return null;
  const inside = window.lines.filter((line) => intersects(line.rect, local));
  return {
    frame: { ...local, x: local.x + window.frame.x, y: local.y + window.frame.y },
    label: null,
    part: null,
    displayFrame: null,
    hasFigure: false,
    cut: false,
    text: inside.map((line) => line.text).join("\n"),
    crops: [local],
    figureBoxes: [],
    lines: inside.map((line) => ({
      text: line.text,
      rect: { ...line.rect, x: line.rect.x + window.frame.x, y: line.rect.y + window.frame.y },
    })),
  };
}

/**
 * What the stage shows while the model reads the picture: the computer's own reading, when it is readable, with the
 * units and small formulas it garbles repaired by rule (`Repair`, the Mac's LocalTranscriptionRepair).
 */
export function draftText(ocrText: string, lines: readonly LayoutLine[] = [], screenText = ""): string | null {
  const text = ocrText.trim();
  // Never when the window's own text is a garbled formula either: the computer reads the same formula from the picture
  // no better, only plausibly wrong («(2 - 1)(3 - 1)'» for (2−λ)(3−λ)², «tr (A')») (@ 5701363).
  if (text === "" || textNeedsPicture(text) || textNeedsPicture(screenText)) return null;
  // With the lines' places, the layout is rebuilt as the Mac's LocalTranscriber does: wrapped lines joined into
  // paragraphs, each option of a multiple choice on its own line.
  const blocks = transcribeLines(lines);
  return blocks.length > 0 ? blocks.map((block) => block.text).join("\n") : repairedDraft(text);
}

/** The text as the stage shows it when nothing is to be read from a picture: normalised, never garbled. */
export function plainStatement(found: ScreenQuestion): string | null {
  const text = normalizeText(found.text).trim();
  return text === "" || isGarbled(text) ? null : text;
}
