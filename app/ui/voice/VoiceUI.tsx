// Talking to the tutor on the stage (the Mac's VoiceTutorSession @ ref 2026-11-04): hold the talk key (or the
// microphone button), speak, let go. What was said is transcribed and the tutor's answer is spoken, in the voice the
// student chose, with its marks lit on the words they stand before. The recorded openers ("Vamos ao ponto 2.") are no
// longer played (Dinis, 2026-12-19): they were recorded in the old voice (Joana) and started every answer in a voice
// that was not the student's. The model's own opening is said first instead, in the chosen voice.

import { createContext, useCallback, useContext, useEffect, useRef, useState } from "react";
import { TutorLanguage } from "@core/problems/solutionRequest";
import type { QuestionSession } from "@core/problems/questionSession";
import { ChangeLines } from "@core/problems/solutionChange";
import { SpeechToText } from "@core/voice/speechToText";
import { SpeechCheck } from "@core/onboarding/speechCheck";
import { VoiceLocale } from "@core/voice/speechPlan";
import { combineDirectives, pointingDirective, stepDetail, StepRequests } from "@core/voice/voiceTutorOpener";
import { ConceptSlug, type MemoryStore } from "@core/memory/memory";
import { memoryStore } from "../memory/memory";
import { VoiceTutorPrompt, VoiceTutorRouting } from "@core/voice/voiceTutorPrompt";
import { VoiceTutorReplies, type DrawingCommand, type VoiceTutorReply } from "@core/voice/voiceTutorReply";
import { VoiceFormula } from "@core/voice/voiceFormula";
import { VoiceTutorGuard } from "@core/voice/voiceTutorGuard";
import { voiceSend, voiceTurn } from "@core/voice/voiceTurn";
import { workContext } from "@core/voice/workContext";
import { settledWithin, VoiceDeadlines, withDeadline } from "@core/voice/voiceDeadline";
import { modelClient, usesMock } from "../ai/solver";
import { publishIsland } from "../island";
import { dataFiles, onTalkKey } from "../native";
import { Recorder } from "./recorder";
import { speak, tutorLanguage } from "./speaker";

export type VoicePhase = "idle" | "listening" | "thinking" | "speaking";

export interface VoiceState {
  phase: VoicePhase;
  /** What the student said, once transcribed. */
  heard: string | null;
  /** The marks lit now, on the words being said. */
  lit: DrawingCommand[];
  /** The formula the answer is drawn on (`VoiceFormula.presentedFormula`), shown once its first mark lights. */
  formula: string | null;
  /** What the answer says, markers removed: the words before a mark tell whether it means the figure. */
  spoken: string | null;
  /** A one-time note ("the paid voice isn't available…"), a catalog key. */
  notice: string | null;
  /** The answer as text, shown while it would be said when no voice here can say it. */
  shown: string | null;
  level: number;
}

const idle: VoiceState = {
  phase: "idle",
  heard: null,
  lit: [],
  formula: null,
  spoken: null,
  notice: null,
  shown: null,
  level: 0,
};

export const VoiceContext = createContext<VoiceState>(idle);
export const useVoiceState = () => useContext(VoiceContext);

/** The Mac's mock reply: one sentence and a circle on "a", for working without the API. */
const mockReply = '{"opening":null,"drawing":[{"op":"circle","term":"a"}],"spoken":"A letra [[0]]a é o coeficiente."}';

/** Seconds the talk key must be held for a turn with nothing heard to be told so (a tap is let go quietly). */
const heldToSpeak = 0.8;

let memory: MemoryStore | null = null;
void memoryStore().then((store) => (memory = store));

/** The plan for this question, read from memory (`QuestionSession.plan`); null until the memory has loaded. */
export function questionPlan(session: QuestionSession) {
  return (
    memory?.plan({
      question: session.question.groupText,
      kind: "exercise",
      area: ConceptSlug.area(session.routeSubject ?? ""),
      concept: ConceptSlug.make(session.question.groupText),
      utterance: session.question.groupText,
      usesVoice: true,
    }) ?? null
  );
}

/** One spoken turn about the open question: the system prompt, the message and the model, as the Mac asks them. */
async function reply(session: QuestionSession, transcript: string, signal: AbortSignal): Promise<VoiceTutorReply> {
  const part = session.part;
  const step = StepRequests.parse(transcript);
  const cards = part?.cards ?? [];
  const lines = cards.length > 0 ? cards.map((card) => card.title) : (part?.steps ?? []);
  const index = step ? StepRequests.index(step, lines.length) : null;
  // "Explica o ponto 1": the mascot, the underlines and the figure go to that step alone.
  session.stopGuide();
  if (index !== null) session.focusStepForVoice(index);
  if (usesMock()) return VoiceTutorReplies.decode(mockReply);
  const language = tutorLanguage(session.statementText);
  // The step asked about, and how the plan read from memory wants the explanation to point (`voiceDirective`).
  const hasFigure = session.solution?.figure != null;
  const plan = questionPlan(session);
  const directive = combineDirectives([
    index !== null ? stepDetail(index + 1, lines.length, lines[index]!, hasFigure) : null,
    pointingDirective(plan?.pointer ?? false, hasFigure, language.startsWith("en")),
  ]);
  const work = session.solution
    ? workContext({
        label: session.question.label,
        groupLabels: session.question.groupLabels,
        solution: session.solution,
        part,
        figureNote: session.figureNote,
      })
    : null;
  const user = VoiceTutorPrompt.user({
    transcript,
    question: session.statementText,
    page: "",
    subject: session.routeSubject,
    questionLabel: session.question.label,
    workContext: work,
    focus: { kind: "openItem" },
    directive,
  });
  const system = VoiceTutorPrompt.system(VoiceLocale.promptLanguage(TutorLanguage.locale(language)));
  const client = modelClient({ model: VoiceTutorRouting.modelID(session.route === "strong") });
  const answer = await voiceTurn(user, voiceSend(client, system, signal), language);
  // Checked against what is on screen (`VoiceTutorProvider.completed`): a curve of a function the steps never use is
  // not drawn; what looks invented is logged, never shown.
  const sources = [session.statementText, work ?? "", transcript].join("\n");
  const issues = VoiceTutorGuard.issues(answer.spoken, sources);
  if (issues.length > 0) console.info(`voice reply issues: ${issues.join("; ")}`);
  // Then, as the Mac's `completed`: unlit marks out, the formula that holds the symbol, and "fórmula" underlining it.
  const kept = VoiceTutorReplies.droppingUnlitMarks(VoiceTutorGuard.droppingUnusedPlots(answer, sources));
  const context = VoiceFormula.holdingTheSymbol(kept, session.statementText, "");
  return VoiceFormula.namingTheFormula(kept, `${transcript}\n${session.statementText}`, context);
}

/**
 * Owns the voice of one stage: listening while the key is held, then the answer with its marks. `explainDoubt`, when
 * given, may take what was said and answer it as a lesson (true): with the written solution on screen the mascot then
 * points at its lines, the question and the figure; else (false) the voice answers it here. Words that ask to change
 * the written solution («resolve sem derivadas», «faz o passo 3 de outra maneira») change it instead (`requestChange`);
 * `onChanging` runs as that starts, for the stage to stop what was explaining the solution about to go.
 */
export function useVoiceTutor(
  session: QuestionSession | null,
  explainDoubt?: (transcript: string, noLesson: () => void) => boolean,
  onChanging?: () => void,
) {
  const [state, setState] = useState<VoiceState>(idle);
  const recorder = useRef<Recorder | null>(null);
  /** Whether a voice was heard in this turn's recording (only its loudness is read). */
  const speech = useRef(new SpeechCheck());
  const turn = useRef<AbortController | null>(null);
  const levels = useRef<number[]>([]);
  /** Lets go of the talk key for the student when its release never came (`VoiceDeadlines.listeningMs`). */
  const listeningLimit = useRef<number | undefined>(undefined);
  const endTurn = useRef<() => void>(() => {});

  const update = useCallback((change: Partial<VoiceState>) => {
    if (change.level !== undefined) levels.current = [...levels.current.slice(-4), change.level];
    setState((current) => ({ ...current, ...change }));
  }, []);

  // The pill shows what the voice is doing. Published from here, not from inside the state's update: an update made as
  // the stage closes (Esc) is dropped with the stage, and the pill then stayed on «listening» for good (Dinis,
  // 2026-12-14).
  const listeningNow = state.phase === "listening";
  const speakingNow = state.phase === "speaking";
  useEffect(() => {
    void publishIsland({ listening: listeningNow, speaking: speakingNow, levels: levels.current });
  }, [listeningNow, speakingNow, state.level]);
  useEffect(() => () => void publishIsland({ listening: false, speaking: false, levels: [] }), []);

  /** Ends the turn under way at once: the microphone, the request, the voice. Never waits for any of them. */
  const stop = useCallback(() => {
    turn.current?.abort();
    turn.current = null;
    void recorder.current?.stop().catch(() => null);
    recorder.current = null;
    window.clearTimeout(listeningLimit.current);
    update({ ...idle });
  }, [update]);

  /** The key is held: listen (anything still being said stops). */
  const begin = useCallback(async () => {
    if (!session || recorder.current) return;
    turn.current?.abort();
    const next = new Recorder();
    recorder.current = next;
    const check = new SpeechCheck();
    speech.current = check;
    update({ ...idle, phase: "listening" });
    window.clearTimeout(listeningLimit.current);
    listeningLimit.current = window.setTimeout(() => {
      if (recorder.current === next) endTurn.current();
    }, VoiceDeadlines.listeningMs);
    const heard = (level: number, seconds: number) => {
      check.add(level, seconds, true);
      update({ level });
    };
    if (!(await next.start(heard))) {
      // Working without the API (mocks), a turn goes on with no microphone: the mock hears «Explica-me».
      if (usesMock()) return;
      recorder.current = null;
      window.clearTimeout(listeningLimit.current);
      update({
        ...idle,
        notice:
          next.failure === "asleep"
            ? "Click the mascot once, then hold the keys again."
            : "LearnLayer needs the microphone. Allow it in System Settings › Privacy & Security › Microphone.",
      });
    }
  }, [session, update]);

  /** The voice's own answer to what was said, spoken with its marks, its opening first and in the same voice. */
  const respond = useCallback(
    async (transcript: string, controller: AbortController) => {
      if (!session) return;
      const language = tutorLanguage(session.statementText);
      try {
        const answer = await withDeadline(
          "reply",
          VoiceDeadlines.replyMs,
          (signal) => reply(session, transcript, signal),
          controller.signal,
        );
        if (controller.signal.aborted) return;
        // The model's opening is said first, in the same voice as the rest.
        const ready = VoiceTutorReplies.droppingUnlitMarks(VoiceTutorReplies.speakingTheOpening(answer));
        // The formula that holds the symbol explained, from the question, when the answer writes none.
        const question = session.statementText;
        const context = VoiceFormula.holdingTheSymbol(ready, question, "");
        update({
          phase: "speaking",
          formula: VoiceFormula.presentedFormula(ready.drawing, question, ready.spoken, context),
          spoken: ready.spoken,
        });
        // A voice that never ends its line (its output gone, a system voice that never says «done») ends the turn.
        const saying = new AbortController();
        const onTurnStop = () => saying.abort();
        controller.signal.addEventListener("abort", onTurnStop, { once: true });
        const limit = window.setTimeout(() => saying.abort(), VoiceDeadlines.speakingMs(ready.spoken.length));
        const result = await speak(ready.spoken, {
          language,
          signal: saying.signal,
          onLevel: (level) => update({ level }),
          onProgress: (through) => {
            const lit = VoiceTutorReplies.lit(ready, through).map((index) => ready.drawing[index]!);
            update({ lit });
          },
        }).finally(() => {
          window.clearTimeout(limit);
          controller.signal.removeEventListener("abort", onTurnStop);
        });
        if (controller.signal.aborted) return;
        if (result.silent) {
          // No voice here for the language: the answer is read, for as long as it takes to read it.
          update({ shown: ready.spoken });
          await new Promise((resolve) =>
            setTimeout(resolve, Math.min(20_000, Math.max(3_000, ready.spoken.length * 60))),
          );
          if (controller.signal.aborted) return;
        }
        update({ ...idle, notice: result.notice });
      } catch {
        if (!controller.signal.aborted) update({ ...idle, notice: "Couldn’t reach LearnLayer. Try again." });
      } finally {
        if (turn.current === controller) turn.current = null;
      }
    },
    [session, update],
  );

  /** What was said answered by the voice, when no lesson could be made of it. */
  const ask = useCallback(
    async (transcript: string) => {
      turn.current?.abort();
      const controller = new AbortController();
      turn.current = controller;
      update({ phase: "thinking", heard: transcript, level: 0 });
      await respond(transcript, controller);
    },
    [respond, update],
  );

  /** A line of the app's own (not the model's), said in the tutor's voice, or shown when no voice can say it. */
  const say = useCallback(
    async (line: string, language: TutorLanguage, signal: AbortSignal) => {
      const saying = new AbortController();
      const onTurnStop = () => saying.abort();
      signal.addEventListener("abort", onTurnStop, { once: true });
      const limit = window.setTimeout(() => saying.abort(), VoiceDeadlines.speakingMs(line.length));
      try {
        const result = await speak(line, { language, signal: saying.signal, onLevel: (level) => update({ level }) });
        if (signal.aborted || !result.silent) return;
        update({ shown: line });
        await new Promise((resolve) => setTimeout(resolve, Math.max(3_000, line.length * 60)));
      } finally {
        window.clearTimeout(limit);
        signal.removeEventListener("abort", onTurnStop);
      }
    },
    [update],
  );

  /** The solution changed as the words ask; false when they ask for no change, and are answered as before. */
  const change = useCallback(
    async (transcript: string, language: TutorLanguage, controller: AbortController): Promise<boolean> => {
      if (!session) return false;
      const { signal } = controller;
      let starting: Promise<void> = Promise.resolve();
      const outcome = await session.requestChange(transcript, {
        signal,
        onPlan: (plan) => {
          onChanging?.();
          const line = ChangeLines.starting(plan, language);
          if (!line) return;
          update({ phase: "speaking" });
          starting = say(line, language, signal)
            .catch(() => {})
            .then(() => {
              if (!signal.aborted) update({ phase: "thinking", level: 0, shown: null });
            });
        },
      });
      if (outcome.kind === "none") return false;
      await starting;
      if (signal.aborted) return true;
      // A step written with more detail is then explained, as asking about it always was.
      if (outcome.kind === "changed" && outcome.detail && explainDoubt) return false;
      const line = ChangeLines.ending(outcome, language);
      if (line) {
        update({ phase: "speaking", shown: null });
        await say(line, language, signal).catch(() => {});
      }
      if (!signal.aborted)
        update({ ...idle, notice: outcome.kind === "failed" ? "Couldn’t reach LearnLayer. Try again." : null });
      if (turn.current === controller) turn.current = null;
      return true;
    },
    [session, say, update, onChanging, explainDoubt],
  );

  /** The key is let go: what was said is sent at once. */
  const end = useCallback(async () => {
    const released = performance.now();
    const listening = recorder.current;
    recorder.current = null;
    window.clearTimeout(listeningLimit.current);
    if (!session || !listening) return;
    // The microphone's recording is in at once; one that never comes ends the turn instead of leaving it «listening».
    const wav = await settledWithin(listening.stop(), VoiceDeadlines.recordingMs, null);
    // Development builds: from the key's release to the recording leaving for its transcription (CLAUDE.md, phase 5:
    // under 300 ms). Never in a release build.
    if (import.meta.env.DEV && wav) {
      void dataFiles.write(
        "voice-debug.json",
        JSON.stringify({ at: new Date().toISOString(), releaseToSendMs: Math.round(performance.now() - released) }),
      );
    }
    // Nothing said (a click on the mascot and another, or the key tapped in silence): back to rest at once, without
    // «thinking» and without paying for a transcription of silence.
    if (!usesMock() && !SpeechToText.worthSending(wav, speech.current.heard)) {
      // Held long enough to have spoken: say so, rather than going back to rest as if nothing had been pressed
      // (Dinis, 2026-12-15: the keys held, a question said, and nothing at all).
      const heldSeconds = (released - listening.startedAtMs) / 1000;
      update({
        ...idle,
        notice: heldSeconds >= heldToSpeak ? "I didn’t hear you. Hold the keys while you speak." : null,
      });
      return;
    }
    const controller = new AbortController();
    turn.current = controller;
    update({ phase: "thinking", level: 0 });
    const language = tutorLanguage(session.statementText);
    try {
      const transcript = usesMock()
        ? "Explica-me"
        : await withDeadline(
            "transcription",
            VoiceDeadlines.transcriptionMs,
            (signal) => SpeechToText.transcribe(modelClient({ model: SpeechToText.model }), wav!, language, signal),
            controller.signal,
          );
      if (controller.signal.aborted) return;
      if (transcript === "") {
        update({ ...idle });
        return;
      }
      update({ heard: transcript });
      if (await change(transcript, language, controller)) return;
      if (controller.signal.aborted) return;
      // With the written solution on screen, the question is answered as a lesson, which has all of it to point at.
      if (explainDoubt?.(transcript, () => void ask(transcript))) {
        if (!controller.signal.aborted) update({ ...idle });
        return;
      }
      await respond(transcript, controller);
    } catch {
      if (!controller.signal.aborted) update({ ...idle, notice: "Couldn’t reach LearnLayer. Try again." });
    }
  }, [session, update, change, explainDoubt, ask, respond]);
  useEffect(() => {
    endTurn.current = () => void end();
  }, [end]);

  // The talk key, wherever the student is, while this stage is open.
  useEffect(() => {
    const stopListening = onTalkKey((held) => {
      // Development builds: each press and release of the talk key, with what the tutor had then, to see why one did
      // nothing (live test, 2026-11-19). Never in a release build.
      if (import.meta.env.DEV) {
        const line = JSON.stringify({
          at: new Date().toISOString(),
          held,
          window: window.location.pathname,
          session: session !== null,
          recording: recorder.current !== null,
        });
        void dataFiles
          .read("talk-debug.jsonl")
          .then((before) => dataFiles.write("talk-debug.jsonl", (before ?? "") + line + "\n"))
          .catch(() => {});
      }
      void (held ? begin() : end());
    });
    return () => void stopListening.then((unlisten) => unlisten());
  }, [begin, end, session]);

  useEffect(() => stop, [session, stop]);

  return { state, begin, end, stop };
}
