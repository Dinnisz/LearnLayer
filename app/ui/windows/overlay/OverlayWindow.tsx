import { metaphorSample } from "../../metaphors/sample";
// Port of AnywhereController's stage (LearnLayer/Anywhere/AnywhereController.swift @ ref 2026-11-04): a borderless
// window over the monitor of an Alt-click, the app below dimmed and blurred by the system (acrylic), and the same
// stage as the reader's. Nothing shows before the click; a word near the cursor says «Reading…» only if reading
// takes a while, or «Couldn’t read this here.».

import { useCallback, useEffect, useRef, useState } from "react";
import { readClick, draftText, type ClickRead } from "@core/anywhere/clickReading";
import { greyImage, type LocatorLine } from "@core/anywhere/questionRegion";
import { screenQuestionFromUIA } from "@core/anywhere/uiaQuestion";
import { PDFQuestionReading, Placements } from "@core/anywhere/pdfQuestionRead";
import { refreshSafeInsets } from "../../stage/safeArea";
import {
  anywhereLogEntry,
  examQuestionFromScreen,
  partStrips,
  ScreenQuestions,
  type ScreenQuestion,
} from "@core/anywhere/screenQuestion";
import type { PageText, Rect } from "@core/pdf/page";
import { QuestionSession } from "@core/problems/questionSession";
import { QuestionPages } from "@core/problems/questionPages";
import { bitmapOf, regionJPEG, type WindowPicture } from "../../ai/pictures";
import { fittedPicture } from "@core/anywhere/pictureFit";
import { transcriptionRequests } from "../../ai/solver";
import { usePlatformName, useT } from "../../i18n";
import {
  anywherePDF,
  anywherePicture,
  closeOverlay,
  dataFiles,
  onAnywhere,
  setOverlayInteractive,
  type NativeCapture,
  type NativeClickRead,
  type PixelRect,
} from "../../native";
import { ReaderDocument } from "../../reader/readerDocument";
import { bodySize } from "../../stage/questionScale";
import { sessionServices, Stage, type StageSource } from "../../stage/Stage";
import { PassageStage, type PassageSource } from "../../stage/PassageStage";
import { normalizeText } from "@core/problems/textNormalizer";
import { CaptureArea, questionFromArea, type FrozenScreen } from "./CaptureArea";
import { codeQuestion, demoClick } from "./demo";
import { sampleQuestion } from "../../onboarding/OnboardingCard";

interface Notice {
  key: string;
  /** Where, in the overlay's CSS pixels. */
  at: { x: number; y: number };
}

/** Points, from physical pixels: what the locator and the stage work in. */
const points = (rect: PixelRect, scale: number): Rect => ({
  x: rect.x / scale,
  y: rect.y / scale,
  width: rect.width / scale,
  height: rect.height / scale,
});

/** The PDF last opened behind a window, kept so the next click on it reads nothing again. */
let lastPDF: { path: string; document: ReaderDocument; pages: PageText[] } | null = null;

async function pdfPages(read: NativeClickRead, bytes: (id: number) => Promise<ArrayBuffer>) {
  if (!read.pdfPath) return null;
  if (lastPDF?.path === read.pdfPath) return lastPDF;
  try {
    const name = read.pdfPath.split(/[\\/]/u).pop() ?? "document.pdf";
    const document = await ReaderDocument.open(await bytes(read.id), name);
    // A book is not read whole for one click: the first 60 pages are where a test's questions are.
    const count = Math.min(document.pageCount, 60);
    const pages = await Promise.all(Array.from({ length: count }, (_, index) => document.text(index)));
    lastPDF?.document.destroy();
    lastPDF = { path: read.pdfPath, document, pages };
    return lastPDF;
  } catch {
    return null;
  }
}

async function appendLog(found: ScreenQuestion | null, appName: string) {
  try {
    const before = (await dataFiles.read("anywhere-log.jsonl")) ?? "";
    // Only counts and app names; the last 2000 clicks.
    const lines = (before + anywhereLogEntry(found, appName)).split("\n").filter((line) => line !== "");
    await dataFiles.write("anywhere-log.jsonl", lines.slice(-2000).join("\n") + "\n");
  } catch {
    // The log is for counting, never in the way.
  }
}

/** Everything a click's reading needs from outside: the native side, or the demo's stand-ins in a browser. */
interface ClickSources {
  picture(read: NativeClickRead): Promise<WindowPicture | null>;
  pdf(id: number): Promise<ArrayBuffer>;
}

const nativeSources: ClickSources = {
  async picture(read) {
    if (!read.window) return null;
    try {
      return { width: read.window.pixelWidth, height: read.window.pixelHeight, bgra: await anywherePicture(read.id) };
    } catch {
      return null;
    }
  },
  pdf: anywherePDF,
};

/** What the stage over the other app shows: a question, or a selected passage. */
type OverlaySource = StageSource | PassageSource;

/** What a click opens: the stage's source, or nothing (with the app's name for the log). */
async function sourceFor(
  read: NativeClickRead,
  sources: ClickSources,
): Promise<OverlaySource | "notQuestion" | "partial" | null> {
  const started = performance.now();
  const scale = read.scale || 1;
  const point = { x: read.point.x / scale, y: read.point.y / scale };
  // Global points to this window's own (the stage covers the clicked monitor): where the question flies from.
  const onStage = (rect: Rect) => ({
    left: rect.x - read.monitor.x / scale,
    top: rect.y - read.monitor.y / scale,
    width: rect.width,
    height: rect.height,
  });
  if (read.refused) return null;
  // Alt-click on selected text explains that text.
  if (read.selection) {
    const selected = ScreenQuestions.make({
      text: read.selection.text,
      frame: points(read.selection.frame, scale),
      appName: read.appName,
      hasImage: false,
      method: "selection",
    });
    void appendLog(selected, read.appName);
    // A passage of its own (SelectionSession on the Mac): explain it, what it asks, or a hint.
    return { kind: "passage", text: normalizeText(read.selection.text), context: "" };
  }
  const uia = read.found;
  const found = uia
    ? screenQuestionFromUIA(
        {
          longText: uia.longText ? { ...uia.longText, frame: points(uia.longText.frame, scale) } : null,
          block: uia.block
            ? {
                index: uia.block.index,
                nodes: uia.block.nodes.map((node) => ({ ...node, frame: points(node.frame, scale) })),
              }
            : null,
          page: uia.page
            ? { pieces: uia.page.pieces.map((piece) => ({ ...piece, frame: points(piece.frame, scale) })) }
            : null,
          focus: uia.focus,
        },
        read.appName,
        point,
      )
    : null;
  // The window's picture and the PDF behind it are fetched at once: neither needs the other.
  const pictureAndPDF = await Promise.all([
    sources.picture(read).then((value) => ({ value, at: performance.now() })),
    pdfPages(read, sources.pdf).then((value) => ({ value, at: performance.now() })),
  ]);
  const pdf = pictureAndPDF[1].value;
  const frame = read.window ? points(read.window, scale) : null;
  // A picture taller than the window's frame (Preview in full screen keeps its hidden toolbar on top): cut to the
  // frame, with its lines, so they stand where the screen shows them (`fittedPicture`).
  const fitted =
    pictureAndPDF[0].value && frame
      ? fittedPicture(pictureAndPDF[0].value, read.lines, frame.width, frame.height)
      : { picture: pictureAndPDF[0].value, lines: read.lines };
  const picture = fitted.picture;
  const clickRead: ClickRead = {
    point,
    appName: read.appName,
    found,
    window:
      picture && frame
        ? {
            frame,
            image: greyImage(picture.bgra, picture.width, picture.height, frame.width, frame.height),
            lines: fitted.lines.map((line): LocatorLine => ({
              text: line.text,
              rect: points(line.rect, picture.width / frame.width),
            })),
          }
        : null,
    pdf: pdf ? { pages: pdf.pages } : null,
  };
  const outcome = readClick(clickRead);
  const decided = performance.now();
  // Development builds: what was read and decided, to see why a click opened what it did. Never in a release build.
  if (import.meta.env.DEV) {
    void dataFiles.write(
      "anywhere-debug.json",
      JSON.stringify(
        {
          point,
          scale,
          // The picture's pixels beside the window's frame: a picture with margins the frame hasn't (a shadow) puts
          // every line read in it off where it is on screen (Mac report 2026-11-23, A1).
          picture: picture ? { width: picture.width, height: picture.height } : null,
          app: read.appName,
          found: found ? { method: found.method, frame: found.frame, text: found.text.slice(0, 300) } : null,
          window: clickRead.window ? { frame: clickRead.window.frame, lines: clickRead.window.lines } : null,
          pdf: Boolean(clickRead.pdf),
          // Milliseconds from the reading's arrival here: the picture, the PDF (fetched together) and the decision.
          timings: {
            picture: Math.round(pictureAndPDF[0].at - started),
            pdf: Math.round(pictureAndPDF[1].at - started),
            decided: Math.round(decided - started),
          },
          outcome:
            outcome.kind === "screen"
              ? { kind: outcome.kind, region: outcome.region?.frame ?? null, sendsPicture: outcome.sendsPicture }
              : outcome.kind === "pdf" && clickRead.window
                ? {
                    kind: outcome.kind,
                    label: outcome.read.exam.label,
                    // The click on the page and the lines on both sides of it (`clickReport`, review A1).
                    click: PDFQuestionReading.clickReport(
                      clickRead.window.lines.map((line) => ({
                        text: line.text,
                        rect: {
                          ...line.rect,
                          x: line.rect.x + clickRead.window!.frame.x,
                          y: line.rect.y + clickRead.window!.frame.y,
                        },
                      })),
                      point,
                      outcome.read.placement,
                    ),
                  }
                : { kind: outcome.kind },
        },
        null,
        2,
      ),
    );
  }
  void appendLog(outcome.kind === "nothing" ? null : outcome.found, read.appName);
  // An instruction or a reference read where the click fell: said so, and nothing is sent (Mac report 2026-11-23, A4).
  if (outcome.kind === "nothing") return outcome.notQuestion ? "notQuestion" : outcome.partial ? "partial" : null;
  if (outcome.kind === "pdf" && pdf) {
    // Down to its last ink: a figure's drawing, which the text layer doesn't see, ends above the blank under it. Out to
    // a formula pasted as a picture beside its words (overnight test of 2026-12-12).
    const below = await pdf.document.withoutBlankBelow(outcome.read.page.index, outcome.read.exam.bounds);
    const bounds = await pdf.document.withInkBeside(outcome.read.page.index, below);
    const question = { ...outcome.read.exam, bounds };
    return {
      kind: "pdf",
      document: pdf.document,
      opened: {
        question,
        pageIndex: outcome.read.page.index,
        // The part's own box on the screen, as the reader gives it: the lifted crops fly from there.
        frame: onStage(Placements.toScreen(outcome.read.placement, question.bounds)),
      },
    };
  }
  if (outcome.kind !== "screen") return null;
  const region = outcome.region;
  let jpeg: Uint8Array | null = null;
  if (region && picture && frame) {
    const bitmap = await bitmapOf(picture);
    jpeg = await regionJPEG(bitmap, region.crops, picture.width / frame.width);
    bitmap.close();
  }
  const images = outcome.sendsPicture && jpeg ? [jpeg] : [];
  if (outcome.transcribes && images.length > 0) await transcriptionRequests.request(images);
  const question = examQuestionFromScreen(outcome.found);
  const shown = region?.displayFrame ?? region?.frame ?? null;
  return {
    kind: "picture",
    question,
    picture:
      jpeg && shown
        ? {
            url: URL.createObjectURL(new Blob([jpeg as BlobPart], { type: "image/jpeg" })),
            width: shown.width,
            height: shown.height,
          }
        : null,
    body: bodySize(region?.lines ?? []),
    figureBoxes: region?.figureBoxes ?? [],
    // Not over a figure: it stands beside the parts and would be cut with them.
    strips:
      region && region.crops.length === 1 && !region.hasFigure
        ? partStrips(region.lines, region.frame, question.label)
        : null,
    from: region ? onStage(region.frame) : null,
    // A web page's own words are exact: they are the draft, not the computer's reading of the picture.
    draft: !outcome.transcribes
      ? null
      : outcome.found.method.startsWith("page")
        ? outcome.found.text
        : draftText(region?.text ?? "", region?.lines ?? [], outcome.found.text),
    transcribes: outcome.transcribes && images.length > 0,
    ocrText: region?.text ?? "",
    session: () =>
      new QuestionSession(
        {
          question,
          images,
          isPicture: outcome.isPicture && images.length > 0,
          // A figure is ink in the region that is not text, or one its words name: a picture sent only to read garbled
          // maths goes to the maths model (Dinis, 2026-11-24).
          hasFigure: images.length > 0 && ((region?.hasFigure ?? false) || QuestionPages.namesFigure(question, [])),
        },
        sessionServices(),
      ),
  };
}

// The stage's window loads once, hidden, at launch: the PDF worker starts then, not on the first Alt-click.
ReaderDocument.warm();

export function OverlayWindow() {
  const t = useT();
  const [notice, setNotice] = useState<Notice | null>(null);
  const [source, setSource] = useState<OverlaySource | null>(null);
  // A picture's address is let go once its stage closes or another one opens: each Alt-click kept its JPEG for as
  // long as the app ran (Mac report 2026-11-23, P10: 128 MB after half an hour, 32 MB at rest).
  // The edges the stage keeps clear (the Dock on a Mac), read each time a stage opens, as it may be on another screen
  // or the Dock may have moved, and when the window changes size (`refreshSafeInsets`).
  useEffect(() => {
    if (!source) return;
    void refreshSafeInsets();
    const again = () => void refreshSafeInsets();
    window.addEventListener("resize", again);
    return () => window.removeEventListener("resize", again);
  }, [source]);
  useEffect(() => {
    const url = source?.kind === "picture" ? source.picture?.url : undefined;
    return () => {
      if (url) URL.revokeObjectURL(url);
    };
  }, [source]);
  const [frozen, setFrozen] = useState<FrozenScreen | null>(null);
  const latest = useRef(0);
  const monitor = useRef<{ rect: PixelRect; scale: number } | null>(null);
  const noticeTimer = useRef<number | null>(null);

  const local = useCallback((point: { x: number; y: number }) => {
    const shown = monitor.current;
    if (!shown) return point;
    return { x: (point.x - shown.rect.x) / shown.scale, y: (point.y - shown.rect.y) / shown.scale };
  }, []);

  const hide = useCallback(() => {
    setSource(null);
    setNotice(null);
    setFrozen((shown) => {
      if (shown) URL.revokeObjectURL(shown.url);
      return null;
    });
    void closeOverlay();
  }, []);

  const say = useCallback((key: string, at: { x: number; y: number }, seconds: number | null) => {
    if (noticeTimer.current !== null) window.clearTimeout(noticeTimer.current);
    setNotice({ key, at });
    void setOverlayInteractive(false);
    noticeTimer.current =
      seconds === null
        ? null
        : window.setTimeout(() => {
            setNotice(null);
            setSource((open) => {
              if (!open) void closeOverlay();
              return open;
            });
          }, seconds * 1000);
  }, []);

  const open = useCallback(
    async (read: NativeClickRead, sources: ClickSources) => {
      latest.current = read.id;
      monitor.current = { rect: read.monitor, scale: read.scale || 1 };
      // "Explain selected text" with nothing selected: the word, and nothing opens.
      if (read.notice) {
        say(read.notice, local(read.point), 2);
        return;
      }
      const made = await sourceFor(read, sources);
      // A second click meanwhile: only the latest one's reading is opened.
      if (read.id !== latest.current) return;
      if (noticeTimer.current !== null) window.clearTimeout(noticeTimer.current);
      if (!made || made === "notQuestion" || made === "partial") {
        const notice =
          made === "notQuestion"
            ? "There’s no question here. Click on the question itself."
            : made === "partial"
              ? "Only part of this question is in view. Scroll so all of it shows, then click again."
              : "Couldn’t read this here.";
        say(notice, local(read.point), made ? 3 : 2);
        return;
      }
      setNotice(null);
      void setOverlayInteractive(true);
      setSource(made);
    },
    [local, say],
  );

  /** "Capture an area": the frozen monitor, shown for the student to drag the question's rectangle on. */
  const freeze = useCallback(async (capture: NativeCapture, given?: Uint8Array) => {
    monitor.current = { rect: capture.monitor, scale: capture.scale || 1 };
    setSource(null);
    setNotice(null);
    const bgra = given ?? (await anywherePicture(capture.id).catch(() => null));
    if (!bgra) return void closeOverlay();
    const bitmap = await bitmapOf({ width: capture.pixelWidth, height: capture.pixelHeight, bgra });
    const canvas = document.createElement("canvas");
    canvas.width = bitmap.width;
    canvas.height = bitmap.height;
    canvas.getContext("2d")?.drawImage(bitmap, 0, 0);
    const blob = await new Promise<Blob | null>((resolve) => canvas.toBlob(resolve, "image/jpeg", 0.92));
    if (!blob) return void closeOverlay();
    setFrozen({ capture, url: URL.createObjectURL(blob), bitmap });
  }, []);

  const pick = useCallback(
    async (pixels: Rect, area: Rect) => {
      const shown = frozen;
      if (!shown) return;
      const made = await questionFromArea(shown, pixels, area).catch(() => null);
      URL.revokeObjectURL(shown.url);
      setFrozen(null);
      if (!made) {
        say("Couldn’t read this here.", { x: area.x, y: area.y }, 2);
        return;
      }
      void setOverlayInteractive(true);
      setSource(made);
    },
    [frozen, say],
  );

  useEffect(() => {
    // In a browser, `?demo=anywhere` opens a made-up click on a made-up window (no native side, no cost).
    // `?demo=capture`: the same made-up window, frozen for a rectangle to be dragged on it.
    const demoKind = new URLSearchParams(window.location.search).get("demo");
    if (demoKind === "capture") {
      void demoClick().then(({ picture }) =>
        freeze(
          {
            id: 0,
            monitor: { x: 0, y: 0, width: picture.width, height: picture.height },
            scale: 1,
            pixelWidth: picture.width,
            pixelHeight: picture.height,
          },
          picture.bgra,
        ),
      );
      return;
    }
    // `?demo=selection`: an Alt-click on a selected passage in a made-up browser window.
    if (demoKind === "selection") {
      // After this render, as a real reading arrives.
      void Promise.resolve().then(() =>
        open(
          {
            id: 1,
            point: { x: 300, y: 180 },
            monitor: { x: 0, y: 0, width: 1280, height: 800 },
            scale: 1,
            appName: "msedge.exe",
            refused: null,
            found: null,
            selection: {
              text: "«Ó mar salgado, quanto do teu sal / São lágrimas de Portugal!» Explica o sentido destes versos.",
              frame: { x: 120, y: 160, width: 520, height: 48 },
            },
            window: null,
            lines: [],
            pdfPath: null,
          },
          { picture: async () => null, pdf: async () => new ArrayBuffer(0) },
        ),
      );
      return;
    }
    // `?demo=sample`: an Alt-click on the onboarding's sample question, read as text from a browser page: the
    // question typeset, and with mocks its sample solution (the data each step uses, underlined in the question).
    // `?demo=code`: the same, on the Java quiz of the «See it explain · Code» video (mocks: its saved solution).
    if (demoKind === "sample" || demoKind === "code") {
      void Promise.resolve().then(() =>
        open(
          {
            id: 1,
            point: { x: 260, y: 170 },
            monitor: { x: 0, y: 0, width: 1280, height: 800 },
            scale: 1,
            appName: "msedge.exe",
            refused: null,
            found: {
              longText: null,
              block: {
                index: 0,
                nodes: [
                  {
                    text: metaphorSample()?.question ?? (demoKind === "code" ? codeQuestion : sampleQuestion),
                    frame: { x: 120, y: 160, width: 560, height: demoKind === "code" ? 320 : 22 },
                    kind: "text",
                    hasImage: false,
                  },
                ],
              },
              focus: "",
            },
            selection: null,
            window: null,
            lines: [],
            pdfPath: null,
          },
          { picture: async () => null, pdf: async () => new ArrayBuffer(0) },
        ),
      );
      return;
    }
    // `?demo=typeset`: the same click, solved by a mock that reads the question back (typeset, with a focus on
    // each step), as a model's transcription would.
    const demo = demoKind === "anywhere" || demoKind === "typeset";
    if (demo) {
      void demoClick().then(({ read, picture }) =>
        open(read, { picture: async () => picture, pdf: async () => new ArrayBuffer(0) }),
      );
      return;
    }
    let reading = 0;
    const stop = onAnywhere({
      click(point, scale, rect) {
        monitor.current = { rect, scale };
        setSource(null);
        const clicked = (reading += 1);
        // «Reading…» only if it takes a while (a browser building its accessibility tree).
        window.setTimeout(() => {
          if (clicked === reading && latest.current < clicked) say("Reading…", local(point), null);
        }, 350);
      },
      read: (read) => void open(read, nativeSources),
      escape() {
        window.dispatchEvent(new KeyboardEvent("keydown", { key: "Escape", bubbles: true }));
      },
      capture: (capture) => void freeze(capture),
    });
    return () => void stop.then((unlisten) => unlisten());
  }, [open, say, local, freeze]);

  // Esc with only a word showing: close (the capture handles its own Esc).
  useEffect(() => {
    if (source || frozen) return;
    const onKey = (event: KeyboardEvent) => event.key === "Escape" && hide();
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [source, frozen, hide]);

  const mac = usePlatformName() === "macos";
  return (
    <div className={`overlay${mac ? " overlay-mac" : ""}${source ? " overlay-open" : ""}`}>
      {source?.kind === "passage" ? (
        <PassageStage source={source} close={hide} />
      ) : source ? (
        <Stage source={source} close={hide} />
      ) : null}
      {frozen && !source ? (
        <CaptureArea frozen={frozen} onPick={(pixels, area) => void pick(pixels, area)} onCancel={hide} />
      ) : null}
      {notice ? (
        <div className="overlay-notice" role="status" style={{ left: notice.at.x + 40, top: notice.at.y - 18 }}>
          {t(notice.key)}
        </div>
      ) : null}
    </div>
  );
}
