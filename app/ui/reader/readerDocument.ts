// A PDF open in the reader: pdf.js for drawing, and each page's text as the pure `PageText` the question detector
// reads (the Windows stand-in for PDFKit's PDFDocument). The file never leaves the computer (CLAUDE.md, rule 12).

import "./engineGaps";
import * as pdfjs from "pdfjs-dist";
import workerUrl from "./pdfWorker?worker&url";
import type { PDFDocumentLoadingTask, PDFDocumentProxy, PDFPageProxy, RenderTask } from "pdfjs-dist";
import type { PageText, Rect } from "@core/pdf/page";
import { pageTextFromRuns } from "@core/pdf/pdfjsText";
import { pageTextItems } from "@core/pdf/mathFontGlyphs";
import { PageImage } from "@core/pdf/pageImage";
import { keepsColours, onPaper, pictureBoxes } from "@core/pdf/pagePhotos";
import { PageInk, type InkTheme } from "@core/pdf/pageInk";
import { footReach, withoutBlankBelow, withSquareFoot } from "@core/pdf/blankBelow";
import { questionsOn, type ExamQuestion } from "@core/problems/questionDetector";
import { QuestionFigure } from "@core/problems/questionFigure";

/** The drawing under way on each lifted crop's canvas (`renderRegion`). */
const regionRenders = new WeakMap<HTMLCanvasElement, { cancel(): void }>();

pdfjs.GlobalWorkerOptions.workerSrc = workerUrl;

export interface PageSize {
  /** The page's media box in PDF points. */
  mediaBox: Rect;
}

export class ReaderDocument {
  readonly pageCount: number;
  /** Each page's media box, known before any page is drawn so the layout never jumps. */
  readonly sizes: PageSize[];
  private readonly texts: (PageText | undefined)[];
  private readonly pending = new Map<number, Promise<PageText>>();
  private readonly proxies = new Map<number, Promise<PDFPageProxy>>();
  private destroyed = false;

  private constructor(
    private readonly task: PDFDocumentLoadingTask,
    private readonly document: PDFDocumentProxy,
    readonly name: string,
    sizes: PageSize[],
  ) {
    this.pageCount = document.numPages;
    this.sizes = sizes;
    this.texts = new Array<PageText | undefined>(this.pageCount);
  }

  /** Opens `data` (the bytes of a PDF). Throws when it isn't one. */
  static async open(data: ArrayBuffer, name: string): Promise<ReaderDocument> {
    const task = pdfjs.getDocument({
      data: new Uint8Array(data),
      worker: ReaderDocument.sharedWorker(),
      // The maths fonts are told apart by name (mathFontGlyphs).
      fontExtraProperties: true,
      // Scans (JBIG2) and photographs in JPEG 2000 need a decoder of their own: without it they were left blank (the
      // French exam's picture, ENEM 2024). The JavaScript ones: the app's CSP allows no WebAssembly.
      wasmUrl: new URL("/pdfjs/", window.location.href).href,
      useWasm: false,
    });
    const document = await task.promise;
    // Every page's size at once: one round trip to the worker each, all in flight together, not one after another
    // (an Alt-click on a 16-page exam waited on these before anything could be read).
    const sizes: PageSize[] = await Promise.all(
      Array.from({ length: document.numPages }, async (_, index) => {
        const page = await document.getPage(index + 1);
        const [x0 = 0, y0 = 0, x1 = 595, y1 = 842] = page.view;
        return { mediaBox: { x: x0, y: y0, width: x1 - x0, height: y1 - y0 } };
      }),
    );
    const opened = new ReaderDocument(task, document, name, sizes);
    // Read every page's text in the background, in order: a question at the top of a page needs the page before.
    void opened.readAll();
    return opened;
  }

  private static worker: pdfjs.PDFWorker | null = null;

  /**
   * One pdf.js worker for every document of the window, started early (`warm`): the first Alt-click on a PDF no
   * longer waits for the worker's script to load and start.
   */
  static sharedWorker(): pdfjs.PDFWorker {
    ReaderDocument.worker ??= new pdfjs.PDFWorker();
    return ReaderDocument.worker;
  }

  /** Starts the worker now, while nothing waits on it (the stage's window does this when it loads). */
  static warm(): void {
    void ReaderDocument.sharedWorker().promise.catch(() => {});
  }

  private page(index: number): Promise<PDFPageProxy> {
    let proxy = this.proxies.get(index);
    if (!proxy) {
      proxy = this.document.getPage(index + 1);
      this.proxies.set(index, proxy);
    }
    return proxy;
  }

  private async readAll(): Promise<void> {
    for (let index = 0; index < this.pageCount && !this.destroyed; index += 1) {
      try {
        await this.text(index);
      } catch {
        return;
      }
    }
  }

  /** The page's text, once read; null while it is still being read. */
  textIfRead(index: number): PageText | null {
    return this.texts[index] ?? null;
  }

  /** The page's text (and so that of every page before it, which a question at its top may continue). */
  text(index: number): Promise<PageText> {
    const read = this.texts[index];
    if (read) return Promise.resolve(read);
    let pending = this.pending.get(index);
    if (!pending) {
      pending = (async () => {
        if (index > 0) await this.text(index - 1);
        const page = await this.page(index);
        const text = pageTextFromRuns(await pageTextItems(page), {
          index,
          mediaBox: this.sizes[index]!.mediaBox,
          page: (other) => this.texts[other] ?? null,
          pageCount: () => this.pageCount,
        });
        this.texts[index] = text;
        return text;
      })();
      this.pending.set(index, pending);
    }
    return pending;
  }

  /** The questions printed on a page, once its text (and the text before it) is read. */
  async questions(index: number): Promise<ExamQuestion[]> {
    return questionsOn(await this.text(index));
  }

  /** Draws the page into `canvas` at `scale` CSS pixels per point and `pixelRatio` device pixels per CSS pixel. */
  async render(index: number, canvas: HTMLCanvasElement, scale: number, pixelRatio: number): Promise<RenderTask> {
    const page = await this.page(index);
    const viewport = page.getViewport({ scale: scale * pixelRatio });
    canvas.width = Math.floor(viewport.width);
    canvas.height = Math.floor(viewport.height);
    // A hidden window gets no animation frames, which pdf.js waits for between steps; the print intent does not.
    return page.render({ canvas, viewport, intent: hiddenIntent() });
  }

  /**
   * Lays the page's text over it in `container`, invisible but selectable (pdf.js's text layer, the PDFKit selection of
   * the Mac), `scale` CSS pixels per point. The returned cancel stops a layer still being laid.
   */
  async textLayer(index: number, container: HTMLDivElement, scale: number): Promise<{ cancel: () => void }> {
    const page = await this.page(index);
    const viewport = page.getViewport({ scale });
    container.replaceChildren();
    container.style.setProperty("--total-scale-factor", String(scale));
    container.style.setProperty("--scale-round-x", "1px");
    container.style.setProperty("--scale-round-y", "1px");
    const layer = new pdfjs.TextLayer({ textContentSource: page.streamTextContent(), container, viewport });
    void layer.render().catch(() => {});
    return { cancel: () => layer.cancel() };
  }

  /**
   * Draws `region` (PDF points) of a page into `canvas`, `scale` CSS pixels per point, on a transparent ground: the
   * question lifted off the page onto the stage. With `ink`, the page's colours are mapped onto the stage's (`PageInk`):
   * dark ink white, colours their palette hue, paper nothing.
   */
  async renderRegion(
    index: number,
    canvas: HTMLCanvasElement,
    region: Rect,
    scale: number,
    pixelRatio: number,
    ink: InkTheme | null = null,
  ): Promise<void> {
    const page = await this.page(index);
    const media = this.sizes[index]!.mediaBox;
    const pixels = scale * pixelRatio;
    const viewport = page.getViewport({ scale: pixels });
    // A canvas redrawn at a new scale stops its earlier drawing first: two on one canvas mix their sizes.
    regionRenders.get(canvas)?.cancel();
    canvas.width = Math.max(1, Math.ceil(region.width * pixels));
    canvas.height = Math.max(1, Math.ceil(region.height * pixels));
    const context = canvas.getContext("2d");
    if (!context) return;
    const offsetX = (region.x - media.x) * pixels;
    const offsetY = (media.y + media.height - (region.y + region.height)) * pixels;
    // pdf.js notes where the pictures are only while the page has none noted, and these are the crop's own places.
    if (ink) page.imageCoordinates = null;
    const task = page.render({
      canvas,
      canvasContext: context,
      viewport,
      intent: "print",
      background: "rgba(0,0,0,0)",
      transform: [1, 0, 0, 1, -offsetX, -offsetY],
      recordImages: ink !== null,
    });
    regionRenders.set(canvas, task);
    try {
      await task.promise;
    } catch (error) {
      if ((error as { name?: string } | null)?.name === "RenderingCancelledException") return;
      throw error;
    } finally {
      if (regionRenders.get(canvas) === task) regionRenders.delete(canvas);
    }
    if (!ink) return;
    const image = context.getImageData(0, 0, canvas.width, canvas.height);
    // Photographs and maps keep their own colours (`pagePhotos`).
    const photos = pictureBoxes(task.imageCoordinates as ArrayLike<number> | null, canvas.width, canvas.height)
      .map((box) => ({ box, pixels: context.getImageData(box.x, box.y, box.width, box.height) }))
      .filter(({ pixels }) => keepsColours(pixels.data));
    PageInk.recolour(image.data, ink);
    context.putImageData(image, 0, 0);
    for (const { box, pixels } of photos) {
      onPaper(pixels.data);
      context.putImageData(pixels, box.x, box.y);
    }
  }

  /** A page region in grey, one byte per pixel, row 0 at the top; transparent is the white of the paper. */
  async greyRegion(
    index: number,
    region: Rect,
    scale: number,
  ): Promise<{ width: number; height: number; pixels: Uint8Array } | null> {
    const canvas = window.document.createElement("canvas");
    await this.renderRegion(index, canvas, region, scale, 1);
    const context = canvas.getContext("2d");
    if (!context || canvas.width === 0 || canvas.height === 0) return null;
    const { data } = context.getImageData(0, 0, canvas.width, canvas.height);
    const pixels = new Uint8Array(canvas.width * canvas.height);
    for (let at = 0; at < pixels.length; at++) {
      const alpha = data[at * 4 + 3]! / 255;
      const grey = 0.299 * data[at * 4]! + 0.587 * data[at * 4 + 1]! + 0.114 * data[at * 4 + 2]!;
      pixels[at] = Math.round(grey * alpha + 255 * (1 - alpha));
    }
    return { width: canvas.width, height: canvas.height, pixels };
  }

  /**
   * A question's area without the blank paper under its last ink (`withoutBlankBelow`): what the text layer can't
   * tell, a figure's drawing, the page drawn says. As it was when the page can't be drawn.
   */
  async withoutBlankBelow(index: number, area: Rect): Promise<Rect> {
    const scale = 1;
    // Drawn a little further down too, at twice the size: hairlines are seen (`withSquareFoot`).
    const reach = Math.max(0, Math.min(footReach, area.y - this.sizes[index]!.mediaBox.y));
    try {
      const longer = { ...area, y: area.y - reach, height: area.height + reach };
      const wider = await this.greyRegion(index, longer, 2);
      const squared = wider ? withSquareFoot(area, wider, 2) : area;
      const grey = await this.greyRegion(index, squared, scale);
      return grey ? withoutBlankBelow(squared, grey, scale) : squared;
    } catch {
      return area;
    }
  }

  /**
   * A question's area stretched over a picture beside its lines (`QuestionFigure.withInkBeside`): a formula pasted
   * right of «Resolve a equação». As it was when the page can't be drawn.
   */
  async withInkBeside(index: number, area: Rect): Promise<Rect> {
    const media = this.sizes[index]!.mediaBox;
    const strip = { x: area.x, y: area.y, width: media.x + media.width - 18 - area.x, height: area.height };
    if (strip.width <= area.width + 8) return area;
    try {
      const [grey, page] = await Promise.all([this.greyRegion(index, strip, 1), this.text(index)]);
      return grey ? QuestionFigure.withInkBeside(area, strip, grey, page, 1) : area;
    } catch {
      return area;
    }
  }

  /** A JPEG (base64, no prefix) of part of a page, as `PageImage.jpeg` makes it: page-wide, at most `maxPixels` on a side. */
  async jpeg(index: number, rect: Rect, maxPixels = 1600): Promise<string | null> {
    const crop = PageImage.crop(rect, this.sizes[index]!.mediaBox, maxPixels);
    if (!crop || crop.width < 1 || crop.height < 1) return null;
    const page = await this.page(index);
    const media = this.sizes[index]!.mediaBox;
    const viewport = page.getViewport({ scale: crop.scale });
    const canvas = document.createElement("canvas");
    canvas.width = crop.width;
    canvas.height = crop.height;
    const context = canvas.getContext("2d");
    if (!context) return null;
    context.fillStyle = "#fff";
    context.fillRect(0, 0, canvas.width, canvas.height);
    // Shift the page so the crop's top-left corner is the canvas's: the page's top is y = media.maxY.
    const offsetX = (crop.region.x - media.x) * crop.scale;
    const offsetY = (media.y + media.height - (crop.region.y + crop.region.height)) * crop.scale;
    await page.render({
      canvas,
      canvasContext: context,
      viewport,
      intent: "print",
      transform: [1, 0, 0, 1, -offsetX, -offsetY],
    }).promise;
    return canvas.toDataURL("image/jpeg", PageImage.quality).replace(/^data:image\/jpeg;base64,/, "");
  }

  destroy(): void {
    this.destroyed = true;
    void this.task.destroy();
  }
}

const hiddenIntent = () => (window.document.visibilityState === "hidden" ? "print" : "display");

/** Where a PDF point is on the drawn page (CSS pixels from the page's top-left), and back. */
export const PageGeometry = {
  toScreen(point: { x: number; y: number }, mediaBox: Rect, scale: number): { x: number; y: number } {
    return { x: (point.x - mediaBox.x) * scale, y: (mediaBox.y + mediaBox.height - point.y) * scale };
  },

  toPage(point: { x: number; y: number }, mediaBox: Rect, scale: number): { x: number; y: number } {
    return { x: mediaBox.x + point.x / scale, y: mediaBox.y + mediaBox.height - point.y / scale };
  },

  /** A PDF rectangle (y up) as a CSS box on the drawn page. */
  rectToScreen(
    rect: Rect,
    mediaBox: Rect,
    scale: number,
  ): { left: number; top: number; width: number; height: number } {
    return {
      left: (rect.x - mediaBox.x) * scale,
      top: (mediaBox.y + mediaBox.height - (rect.y + rect.height)) * scale,
      width: rect.width * scale,
      height: rect.height * scale,
    };
  },
};
