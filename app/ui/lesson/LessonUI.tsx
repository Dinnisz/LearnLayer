import { requested } from "@core/metaphors/intent";
import { metaphorSample, sampleNarration } from "../metaphors/sample";
import { prepareMetaphor } from "../metaphors/MetaphorStage";

import { ModelRouting } from "@core/ai/modelRouting";
// «Explica-me» on the stage (the Mac's QuestionSession+Lesson and LessonLayer, @ ref 2026-11-04): the mascot teaches
// the question from the written solution, beat by beat, with the voice; each beat lights its step of the solution and
// marks the question while it is said. With no lesson (no session, offline) the mascot walks the steps on screen
// instead, saying each while its data is underlined (the Mac's `readSteps`, `QuestionSession.mascotClicked`).

import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
  useSyncExternalStore,
} from "react";
import {
  MascotChaser,
  MascotCorners,
  MascotHome,
  MascotKinematics,
  type MascotCorner,
  type MascotPoint,
  type MascotPresence,
  type MascotTransient,
} from "@core/voice/mascotMotion";
import { EquationMorph } from "@core/explanation/equationMorph";
import type { LessonBeat, LessonShow } from "@core/lesson/mascotLesson";
import type { LessonRequest } from "@core/lesson/mascotLessonProvider";
import { VoiceDoubt } from "@core/lesson/voiceDoubt";
import { ChoiceCheck } from "@core/problems/choiceCheck";
import { circuitOf } from "@core/illustrations/circuit";
import { moleculeOf, moleculeParts } from "@core/illustrations/molecule";
import { solidOf } from "@core/illustrations/solid";
import { GenericSolidBuilder } from "@core/illustrations/solidBuilder";
import { Space3D } from "@core/illustrations/spaceSteps";
import { LessonFigurePicker, LessonFigureText } from "@core/lesson/lessonFigure";
import { LessonFigure2DText } from "@core/lesson/lessonFigure2D";
import { LessonGraphText } from "@core/lesson/lessonGraph";
import { circuitHighlightPlan, solidStepPlan } from "@core/illustrations/figureSteps";
import type { QuestionSession } from "@core/problems/questionSession";
import type { TutorLanguage } from "@core/problems/solutionRequest";
import { optionLinesOf, solutionWording, workContext } from "@core/voice/workContext";
import { lessonProvider } from "../ai/solver";
import { AnimatedMascot, mascotColors, stageMascotSize, storedMascotColor } from "../components/Mascot";
import { useT } from "../i18n";
import { prepareSpeech, speak, tutorLanguage, unlockAudio, voiceEnabled, warmEnglishVoice } from "../voice/speaker";
import { questionPlan } from "../voice/VoiceUI";
import { idleLessonState, LessonPlayer, type LessonState, type Narrate } from "./lessonPlayer";
import { GuideSpots } from "./guideSpot";
import { MascotBody } from "./mascotBody";
import { safeRect } from "../stage/safeArea";

export interface LessonContextValue {
  state: LessonState | null;
  player: LessonPlayer | null;
  /** «Explica-me», or stop the lesson that plays. */
  toggle(): void;
  /** Every show of the lesson so far that moves a figure or the graph (`movesAFigure`), oldest first. */
  held?: readonly LessonShow[];
}

export const LessonContext = createContext<LessonContextValue>({ state: null, player: null, toggle: () => {} });

/** A show that sets a value on a figure or the graph, or turns a 3D figure: what the mascot changed. */
export const movesAFigure = (show: LessonShow) =>
  ((show.on === "graph" || show.on === "figure") && /=/.test(show.label ?? "")) ||
  (show.on === "figure3d" && show.yaw != null && Number.isFinite(show.yaw));

/**
 * What the mascot has changed on the figures in this lesson: it stays until the mascot changes it again, and only when
 * the explanation ends or the mascot stops explaining do the figures go back to the exercise's values (Dinis,
 * 2026-11-27). Empty with no lesson.
 */
export const useLessonHeld = (): readonly LessonShow[] => useContext(LessonContext).held ?? [];

/** Starts or stops the lesson (the «Explica-me» button and the mascot). */
export const useLessonToggle = () => useContext(LessonContext).toggle;

/** What the lesson on screen is showing now (null when none plays). */
export const useLessonState = () => useContext(LessonContext).state;

/** The marks the beat being said puts on the question. */
export function useLessonShows(): readonly LessonShow[] {
  return useLessonState()?.shows ?? [];
}

const noShows: readonly LessonShow[] = [];

/** About the time it takes to read a line: when no voice can say it, the words stay that long. */
const readingTime = (text: string) => Math.min(9_000, Math.max(1_800, Array.from(text).length * 55));

/** Says a lesson's lines, every one in the lesson's own language (never guessed again line by line). */
const narrateIn =
  (language: TutorLanguage): Narrate =>
  async (text, onLevel, signal, onProgress) => {
    await narrate(text, onLevel, signal, onProgress, language);
  };

const narrate = async (
  text: string,
  onLevel: (level: number) => void,
  signal: AbortSignal,
  onProgress?: (fraction: number, elapsed: number) => void,
  language?: TutorLanguage,
) => {
  // The voice began with its first word heard.
  let began: number | null = null;
  const result = await speak(text, {
    ...(language ? { language } : {}),
    onLevel,
    signal,
    onProgress: (through, length) => {
      const now = performance.now();
      began ??= now;
      onProgress?.(length > 0 ? through / length : 0, (now - began) / 1000);
    },
  });
  if (!result.silent || signal.aborted) return;
  await new Promise<void>((resolve) => {
    const timer = window.setTimeout(resolve, readingTime(text));
    signal.addEventListener("abort", () => {
      window.clearTimeout(timer);
      resolve();
    });
  });
};

/** The 3D figure on the stage as a lesson is told about it (`Figure3DSpec.lessonDescription`); null without one. */
function figureDescription(session: QuestionSession): string | null {
  const illustration = session.illustration;
  const molecule = illustration ? moleculeOf(illustration) : null;
  if (molecule) return LessonFigureText.molecule(molecule);
  const circuit = illustration ? circuitOf(illustration) : null;
  if (circuit) return LessonFigureText.circuit(circuit);
  const solid = illustration ? solidOf(illustration) : null;
  if (solid) {
    const built = GenericSolidBuilder.build(solid);
    return built ? LessonFigureText.solid(illustration?.title ?? "", GenericSolidBuilder.order(built)) : null;
  }
  const figure = session.solutionFigure;
  if (figure?.kind === "space") {
    const parts = Space3D.parts(figure.figure);
    return parts ? LessonFigureText.space(parts) : null;
  }
  return null;
}

/**
 * Which 3D figure a lesson's beat raises: the step's change to the figure first (the app's reading of the solution),
 * then a part the beat names, each once (`LessonFigurePicker`). Null without a figure.
 */
function figurePicker(session: QuestionSession) {
  const illustration = session.illustration;
  const circuit = illustration ? circuitOf(illustration) : null;
  const solid = illustration ? solidOf(illustration) : null;
  const figure = session.solutionFigure;
  const steps = (session.part?.cards ?? []).map((card) => ({
    formula: card.latex,
    words: `${card.title} ${card.note ?? ""}`,
  }));
  let plan: (string | null)[] = [];
  let parts: string[];
  const molecule = illustration ? moleculeOf(illustration) : null;
  if (molecule) parts = moleculeParts(molecule).map((part) => part.id);
  else if (circuit) {
    plan = circuitHighlightPlan(circuit, steps);
    parts = circuit.components.map((part) => part.id);
  } else if (solid) {
    plan = solidStepPlan(solid, steps);
    const built = GenericSolidBuilder.build(solid);
    parts = built ? GenericSolidBuilder.order(built) : [];
  } else if (figure?.kind === "space") parts = Space3D.parts(figure.figure) ?? [];
  else return null;
  const picker = new LessonFigurePicker(plan, new Set(parts));
  return (beat: LessonBeat, step: number | null) => picker.figure(beat, step);
}

/**
 * What the lesson is told about the question and what the student already read (`lessonRequest`); `doubt` is what
 * they asked aloud, null for «Explica-me».
 */
function lessonRequest(session: QuestionSession, doubt: string | null = null, ideaOnly = false): LessonRequest {
  const part = session.part;
  const question = session.question;
  const work = workContext({
    label: question.label,
    groupLabels: question.groupLabels,
    solution: session.solution,
    part,
    figureNote: session.figureNote,
  });
  const letters = part ? [...ChoiceCheck.options(part.label, question.groupText, session.partLabels)].sort() : [];
  const analogyEmphasis = questionPlan(session)?.emphasisAnalogy ?? "default";
  // The student is still solving: nothing of the solution leaves with the request, even when it is already made.
  if (ideaOnly)
    return {
      analogyEmphasis,
      doubt,
      ideaOnly,
      questionText: session.statementText,
      optionLines: {},
      optionLetters: [],
      subject: session.routeSubject,
      work: null,
      solutionTexts: [],
      picture: session.images[0] ?? null,
      language: tutorLanguage(session.statementText),
      needsStrongModel: false,
      correctOption: null,
    };
  return {
    analogyEmphasis,
    doubt,
    questionText: session.statementText,
    optionLines: optionLinesOf(question.text),
    optionLetters: letters,
    subject: session.routeSubject,
    work,
    solutionTexts: solutionWording(part),
    picture: session.images[0] ?? null,
    language: tutorLanguage(session.statementText),
    needsStrongModel: session.route === "strong",
    // The answer is written on screen: the lesson may reach it, so nothing is held back.
    correctOption: null,
    // The 3D figure beside the steps, part by part, so a beat can name what it shows.
    figure3D: figureDescription(session),
    // The app's 2D figure with sliders (gradient, Lagrange, Green, Stokes, Gauss…): a beat may move them or look at it.
    figure2D: LessonFigure2DText.describe(session.illustration ?? null),
    // The solution's curve, which only the mascot moves (`lessonGraph`).
    graph: session.hasGraph ? LessonGraphText.describe(session.sideGraph ?? null) : null,
  };
}

const reducedMotion = () => window.matchMedia("(prefers-reduced-motion: reduce)").matches;

/** Owns the lesson of one stage: started by «Explica-me», stopped by a second press, by Esc or by closing. */
export function useLessonControl(session: QuestionSession | null) {
  const [player, setPlayer] = useState<LessonPlayer | null>(null);
  const current = useRef<LessonPlayer | null>(null);
  const played = useSyncExternalStore(
    useCallback((listener: () => void) => player?.subscribe(listener) ?? (() => {}), [player]),
    () => player?.state ?? null,
  );
  // The mascot walking the steps: its voice, for the mascot and the pill.
  const [voice, setVoice] = useState({ speaking: false, level: 0 });
  const guiding = session?.isGuiding === true;
  const state: LessonState | null =
    played ?? (guiding ? { ...idleLessonState, playing: true, step: session.mascotFocusStep, ...voice } : null);

  const stop = useCallback(() => {
    current.current?.stop();
    current.current = null;
    setPlayer(null);
    session?.stopGuide();
  }, [session]);

  /** Each step on screen said while the mascot is on it and its data is underlined; a second press stops it. */
  const readSteps = useCallback(() => {
    if (!session) return;
    const language = tutorLanguage(session.statementText);
    const english = language === "en";
    if (english) warmEnglishVoice();
    const hasFigure = session.solution?.figure != null;
    // The plan says whether the student learns from figures: then each step starts at the figure.
    const pointer = questionPlan(session)?.pointer ?? false;
    session.mascotClicked(reducedMotion(), async (step, signal) => {
      const text = session.narratedStep(step, pointer, hasFigure, english);
      if (!text) return;
      setVoice({ speaking: true, level: 0 });
      await narrate(text, (level) => setVoice({ speaking: true, level }), signal, undefined, language);
      setVoice({ speaking: false, level: 0 });
    });
  }, [session]);

  /**
   * «Explica-me» (no `doubt`), or the student's spoken question answered as a lesson. With no lesson made, «Explica-me»
   * walks the steps on screen; a spoken question calls `noLesson` (the voice answers it instead).
   */
  const start = useCallback(
    (doubt: string | null = null, noLesson?: () => void, ideaOnly = false) => {
      if (!session || (!session.part && !ideaOnly)) return;
      stop();
      // On the click itself: the voice may play when the lesson's first line comes, seconds later.
      unlockAudio();
      const request = lessonRequest(session, doubt, ideaOnly);
      // Kokoro loads while the lesson is asked for, so its first English sentence does not wait (KokoroSpeech.warm).
      if (request.language === "en") warmEnglishVoice();
      const next = new LessonPlayer();
      const cards = ideaOnly ? [] : (session.part?.cards ?? []);
      next.morphStages = (from, to) => EquationMorph.stages(cards[from]?.latex ?? "", cards[to]?.latex ?? "");
      next.answerStep = cards.length > 0 ? cards.length - 1 : null;
      next.voiceIsOn = voiceEnabled();
      if (!ideaOnly) next.figureForBeat = figurePicker(session);
      if (!metaphorSample()) next.prepare = (text) => void prepareSpeech(text, request.language);
      current.current = next;
      setPlayer(next);
      void (async () => {
        try {
          const { MetaphorSelector } = await import("@core/metaphors/selection");
          request.metaphors = MetaphorSelector.candidates({
            question: request.questionText,
            work: request.work,
            area: ModelRouting.area(request.subject),
            subject: request.subject,
            doubt,
            emphasis: request.analogyEmphasis,
          });
        } catch {
          // A missing optional chunk must not prevent a spoken lesson.
          request.metaphors = [];
        }
        if (next.stopped || current.current !== next) return;
        // No 3D analogy fits: the voice answers, with one of its own.
        if (ideaOnly && !request.metaphors?.length) {
          current.current = null;
          setPlayer(null);
          noLesson?.();
          return;
        }
        const feed = lessonProvider().feed(request);
        if (request.metaphors?.length) {
          void prepareMetaphor();
          feed.onReview = (review) => {
            if (!next.stopped) void prepareMetaphor(review);
          };
        }
        while (feed.beats.length === 0 && !feed.isFinished && !next.stopped) await feed.changed();
        if (next.stopped) return;
        // No lesson could be made: the mascot walks the steps on screen instead.
        if (feed.beats.length === 0) {
          if (current.current === next) {
            current.current = null;
            setPlayer(null);
          }
          if (doubt === null) readSteps();
          else noLesson?.();
          return;
        }
        await next.play(feed, metaphorSample() ? sampleNarration : narrateIn(request.language));
        if (current.current === next) {
          current.current = null;
          setPlayer(null);
        }
      })();
    },
    [session, stop, readSteps],
  );

  useEffect(() => stop, [session, stop]);

  const toggle = useCallback(() => (current.current || session?.isGuiding ? stop() : start()), [start, stop, session]);

  /**
   * A question asked aloud while the written solution is on screen: answered as a lesson, with the solution's lines,
   * the question's words and the figure to point at (`VoiceDoubt`). False when there is no solution on screen to teach
   * from: the voice answers it as before, unless an analogy was asked for (`LessonIdea`). `noLesson` runs when no lesson could be made.
   */
  const explainDoubt = useCallback(
    (transcript: string, noLesson: () => void): boolean => {
      if (!session) return false;
      if (!session.part || session.mode !== "solution" || session.state.kind !== "ready") {
        // Still solving: an analogy asked for is shown in 3D as an idea; any other question is the voice's. A similar
        // question on screen is not the one the lesson would read.
        if (session.mode === "variant" || !requested(transcript)) return false;
        start(transcript.trim(), noLesson, true);
        return true;
      }
      const cards = session.part.cards ?? [];
      const steps = cards.length > 0 ? cards.map((card) => card.title) : (session.part.steps ?? []);
      start(VoiceDoubt.doubt(transcript, steps), noLesson);
      return true;
    },
    [session, start],
  );

  // The values the mascot set, kept beat after beat for as long as this lesson plays; none once it is over. Derived
  // as each beat arrives (React's state-from-the-previous-render pattern), so a figure never shows a stale value.
  const beatShows = played?.shows ?? null;
  const [held, setHeld] = useState<{
    player: LessonPlayer | null;
    beat: readonly LessonShow[] | null;
    shows: readonly LessonShow[];
  }>({ player: null, beat: null, shows: noShows });
  if (held.player !== player || held.beat !== beatShows) {
    const base = held.player === player ? held.shows : noShows;
    const moving = player ? (beatShows ?? []).filter(movesAFigure) : [];
    setHeld({ player, beat: beatShows, shows: !player ? noShows : moving.length > 0 ? [...base, ...moving] : base });
  }
  const heldShows = player && held.player === player ? held.shows : noShows;

  // «Explica-me» was pressed and the lesson is on its way: the mascot lights up at once, so the student sees it is
  // coming (Dinis, 2026-11-28: «ao clicar explica-me não dá para ver nada que indique que vai falar»).
  const waking = player !== null && !(played?.playing ?? false) && !player.stopped;
  return { player, state, start, stop, toggle, explainDoubt, held: heldShows, waking };
}

const cornerKey = "mascotCorner";

/**
 * Where the sphere is, frame by frame: it follows its goal through two springs (MascotChaser), slowly on purpose, and
 * more slowly still on its way home, leaving a short trail. With Reduce Motion it is simply there.
 */
function useSphere(goal: () => MascotPoint, returning: boolean, still: boolean) {
  const latest = useRef({ goal, returning });
  useEffect(() => {
    latest.current = { goal, returning };
  });
  const chaser = useRef<MascotChaser | null>(null);
  const [scene, setScene] = useState<{ at: MascotPoint; trail: MascotChaser["trail"]; now: number } | null>(null);
  useEffect(() => {
    const body = new MascotChaser();
    chaser.current = body;
    let id = 0;
    const tick = () => {
      const now = performance.now() / 1000;
      const target = latest.current.goal();
      const here = body.position ?? target;
      const distance = Math.hypot(target.x - here.x, target.y - here.y);
      const at = body.advance(
        target,
        MascotKinematics.travelSmoothTime(distance, latest.current.returning),
        now,
        still,
      );
      const trail = [...body.trail];
      // Nothing to redraw once it rests where it is.
      setScene((last) =>
        last && last.trail.length === 0 && trail.length === 0 && Math.hypot(last.at.x - at.x, last.at.y - at.y) < 0.05
          ? last
          : { at, trail, now },
      );
      id = requestAnimationFrame(tick);
    };
    id = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(id);
  }, [still]);
  return { scene, chaser };
}

/**
 * The body's place at rest in its corner, inside the part of the stage clear of the Dock (`safeRect`): behind the Dock
 * only its edge showed over the Bin (prompt of 2026-11-24, point 3).
 */
function restPoint(corner: MascotCorner) {
  const clear = safeRect(window.innerWidth, window.innerHeight);
  const point = MascotHome.point(corner, { width: clear.width, height: clear.height }, stageMascotSize);
  return { x: point.x + clear.x, y: point.y + clear.y };
}

/** Where the body waits beside the open solution (QuestionOverlay.mascotRestSpot); null when none is on the stage. */
function besideExplanation() {
  const panel = document.querySelector<HTMLElement>(".stage-solution");
  if (!panel) return null;
  const box = panel.getBoundingClientRect();
  // The explanation ends where its widest part does: the steps, the formulas, the figure.
  let right = box.left;
  for (const part of panel.querySelectorAll<HTMLElement>(":scope > .stage-solution-body > *, :scope > .stage-answer"))
    right = Math.max(right, part.getBoundingClientRect().right);
  const clear = safeRect(window.innerWidth, window.innerHeight);
  const size = { width: clear.x + clear.width, height: clear.y + clear.height };
  return MascotHome.beside({ left: box.left, top: box.top, right }, size.width - 28, size, stageMascotSize);
}

/**
 * The tutor on the stage (VoiceMascotExerciseOverlay), and what the beat being said brings: its calculation and the
 * closing (it never stops to quiz the student: Dinis, 2026-12-07). The sphere rests in its corner and breathes; a click stops an explanation under way, else talks to the
 * tutor (`onTap`). It travels beside the step's datum while it walks the steps, and just above the voice's mark while
 * that is said. With the mascot off in Settings, only what the lesson brings is shown.
 */
export function LessonOverlay({
  state,
  onTap,
  voice = null,
  presence,
  transient = null,
  showsMascot = true,
  restsBeside = false,
  waking = false,
}: {
  /** «Explica-me» was pressed and the lesson is being made: the sphere lights up and thinks. */
  waking?: boolean;
  /** The lesson playing (its state is `state`). */
  player?: LessonPlayer | null;
  state: LessonState | null;
  onTap(): void;
  /** The voice tutor's turn: the sphere listens, and speaks with its level. */
  voice?: { phase: string; level: number } | null;
  /** What the sphere is doing (listening, thinking, speaking); from the lesson alone when not given. */
  presence?: MascotPresence;
  /** A short reaction: a hint, a right answer, a wrong one. */
  transient?: MascotTransient | null;
  showsMascot?: boolean;
  /** Between its stops while it explains the open solution: it waits beside the explanation, not in its corner. */
  restsBeside?: boolean;
}) {
  const t = useT();
  // While it walks the steps, the sphere waits beside the step's datum (MascotGuide.spot).
  const spot = useSyncExternalStore(GuideSpots.subscribe, GuideSpots.get);
  const voiceSpeaks = voice?.phase === "speaking";
  const speaking = voiceSpeaks || (state?.speaking ?? false);
  const level = voiceSpeaks ? voice.level : (state?.level ?? 0);
  const listening = voice?.phase === "listening";
  const label = state?.playing ? t("Stop Explaining") : t("Talk to the Tutor");
  // Drag the sphere to move its corner (VoiceMascotExerciseOverlay's drag, MascotController.snapCorner); kept.
  const [corner, setCorner] = useState<MascotCorner>(() => {
    try {
      return MascotCorners.parse(localStorage.getItem(cornerKey));
    } catch {
      return "bottomTrailing";
    }
  });
  const [drag, setDrag] = useState<{ x: number; y: number; dx: number; dy: number; moved: boolean } | null>(null);
  // When a drag last ended: the click that follows it is not a tap.
  const droppedAt = useRef(0);
  const still = useMemo(() => {
    try {
      return window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    } catch {
      return false;
    }
  }, []);
  const half = stageMascotSize / 2;
  const { scene, chaser } = useSphere(
    () => spot ?? (restsBeside ? besideExplanation() : null) ?? restPoint(corner),
    spot === null,
    still,
  );
  // Where it rests, for a figure's sphere to set off from (MascotController.restingCenter); hidden while a figure's
  // sphere is this body out on its trip (figureHoldsBody).
  useEffect(() => {
    if (!showsMascot) return;
    const update = () => MascotBody.setResting(restPoint(corner));
    update();
    window.addEventListener("resize", update);
    return () => {
      window.removeEventListener("resize", update);
      MascotBody.setResting(null);
    };
  }, [corner, showsMascot]);
  const held = useSyncExternalStore(MascotBody.subscribe, MascotBody.held);
  const offset = drag?.moved ? { x: drag.dx, y: drag.dy } : { x: 0, y: 0 };
  const placed = scene
    ? { left: scene.at.x - half + offset.x, top: scene.at.y - half + offset.y }
    : { visibility: "hidden" as const };
  return (
    <aside
      className={`lesson-overlay corner-${corner}`}
      aria-live="polite"
      // The trail and the glow round the sphere are in the colour the student chose for it, never the accent blue.
      style={{ "--mascot-colour": mascotColors[storedMascotColor()][0] } as React.CSSProperties}
    >
      {showsMascot ? (
        <span className="lesson-mascot-room" style={{ width: stageMascotSize, height: stageMascotSize }} />
      ) : null}
      {showsMascot
        ? scene?.trail.map((sample) => {
            // A soft trail of the places the body has just been, fading away.
            const life = 1 - (scene.now - sample.time) / MascotChaser.trailLength;
            if (life <= 0) return null;
            const radius = half * (0.3 + 0.45 * life);
            return (
              <span
                key={sample.time}
                className="lesson-mascot-trail"
                style={{
                  left: sample.point.x - radius,
                  top: sample.point.y - radius,
                  width: radius * 2,
                  height: radius * 2,
                  opacity: 0.2 * life * life,
                }}
              />
            );
          })
        : null}
      {showsMascot ? (
        <button
          type="button"
          className={`lesson-mascot${waking ? " waking" : ""}${speaking ? " speaking" : ""}${spot ? " beside" : ""}${listening ? " listening" : ""}${drag?.moved ? " dragging" : ""}${held ? " held" : ""}`}
          style={placed}
          onPointerDown={(event) => {
            if (spot || event.button !== 0) return;
            event.currentTarget.setPointerCapture(event.pointerId);
            setDrag({ x: event.clientX, y: event.clientY, dx: 0, dy: 0, moved: false });
          }}
          onPointerMove={(event) => {
            if (!drag) return;
            const dx = event.clientX - drag.x;
            const dy = event.clientY - drag.y;
            setDrag({ ...drag, dx, dy, moved: drag.moved || Math.hypot(dx, dy) >= 4 });
          }}
          onPointerUp={(event) => {
            if (!drag) return;
            if (drag.moved) {
              const next = MascotCorners.nearest(
                { width: window.innerWidth, height: window.innerHeight },
                { x: event.clientX, y: event.clientY },
              );
              setCorner(next);
              // It goes on from where it was dropped to its new corner.
              chaser.current?.shift(drag.dx, drag.dy);
              droppedAt.current = performance.now();
              try {
                localStorage.setItem(cornerKey, next);
              } catch {
                // Kept for this stage only.
              }
            }
            setDrag(null);
          }}
          onPointerCancel={() => setDrag(null)}
          onClick={() => {
            if (performance.now() - droppedAt.current > 300) onTap();
          }}
          aria-label={label}
          title={label}
        >
          {/* Listening for the student's question: a brief word over the sphere. */}
          {listening ? <span className="lesson-tell">{t("Tell me")}</span> : null}
          <AnimatedMascot
            size={stageMascotSize}
            // Room for the sphere and its ring as they grow with the voice (WebKit cut them at the box).
            bleed={stageMascotSize}
            level={level}
            speaking={speaking}
            presence={presence}
            pointing={spot !== null}
            transient={transient}
          />
        </button>
      ) : null}
      {state?.calc ? <div className="lesson-calc">{state.calc}</div> : null}
      {state?.closing ? <p className="lesson-closing">{state.closing.say}</p> : null}
    </aside>
  );
}
