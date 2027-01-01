// Port of the solve calls of LearnLayer/AI/OpenRouterClient.swift (`solution`, `streamedSolution`) and of
// LearnLayer/Settings/TutorLanguage.swift @ ref 2026-11-04. Which model, the escalation to the stronger one and
// the cache around these calls are the question session's (phase 3).

import { ModelError, type CompleteRequest, type ModelClient } from "../ai/modelClient";
import { decodeFromContent } from "../ai/replyDecoding";
import { ProblemPrompt } from "../prompts/problemPrompt";
import { decodeProblemSolution, type ProblemSolution } from "./problemSolution";

/** The tutor's language: Settings' choice, else European Portuguese unless the system's first language is English. */
export type TutorLanguage = "pt" | "en";

export const TutorLanguage = {
  settingKey: "appLanguage",
  /** `setting` is the stored Settings value ("", "en", "pt-PT"). */
  resolve(setting: string | null, preferred: readonly string[]): TutorLanguage {
    if (setting === "en") return "en";
    if (setting === "pt-PT") return "pt";
    const first = (preferred[0] ?? "pt-PT").toLowerCase();
    return first.startsWith("en") ? "en" : "pt";
  },
  /**
   * The language to answer `question` in. An explicit choice in Settings wins; when Settings follows the system, a
   * question written in Portuguese is answered in Portuguese and one in English in English, so a Portuguese exam
   * on an English Mac or PC isn't explained in English (Mac report I9).
   */
  forQuestion(setting: string | null, preferred: readonly string[], question: string | null): TutorLanguage {
    const chosen = TutorLanguage.resolve(setting, preferred);
    if (setting === "en" || setting === "pt-PT" || !question) return chosen;
    return TutorLanguage.written(TutorLanguage.ownText(question)) ?? chosen;
  },
  /**
   * The question as the exam wrote it, without the notes the app adds to a request in English («Only part 2(b) is
   * asked. The statement and the other parts are context…»). Those notes tipped a short Portuguese group to English:
   * the prompt asked for English while the stage, reading the question alone, expected Portuguese, so every answer
   * was sent to the stronger model as «language mismatch» and still came back in English (EDO, 2026-11-24).
   */
  ownText(request: string): string {
    const appNote =
      /\n\n(?:Only part \S+ is asked\.|For [^\n]+?: |Transcript of the recording, as given by the student:|Printed source, with the exam's line numbers:|Texto de apoio \(the source text|The student already has a solution and asks for another one\.)/u.exec(
        request,
      );
    return appNote ? request.slice(0, appNote.index) : request;
  },
  /** The language a question is written in, when its common words tell; null when they don't. */
  written(text: string): TutorLanguage | null {
    const words = text.toLowerCase().match(/[a-zà-ÿ]+/g) ?? [];
    let portuguese = 0;
    let english = 0;
    for (const word of words) {
      if (portugueseWords.has(word) || /(?:ção|ções|ões|ã|õ)/.test(word)) portuguese += 1;
      else if (englishWords.has(word)) english += 1;
    }
    if (portuguese + english < 3) return null;
    if (portuguese >= 2 * english) return "pt";
    if (english >= 2 * portuguese) return "en";
    return null;
  },
  /** Speech recognition and the voice. */
  locale(language: TutorLanguage): string {
    return language === "pt" ? "pt-PT" : "en-US";
  },
  /** How a prompt names it. */
  promptName(language: TutorLanguage): string {
    return language === "pt" ? "Portuguese (Portugal)" : "English";
  },
  /** The language a prompt name stands for: `promptName` read back. */
  fromPromptName(name: string): TutorLanguage {
    return name.toLowerCase().startsWith("portug") ? "pt" : "en";
  },
};

/**
 * The answer's language once more, as the last words of the request. The rule opens the system prompt, 21 000 characters
 * earlier, and the cheaper model lost it: two English equations were solved with «Isolar o termo em x» (live,
 * 2027-01-01), 14 such answers since 2026-11-26, 13 of them the same model's.
 */
export const answerLanguageReminder = (language: string) =>
  `\n\nWrite the whole answer in ${language}: every title, note, step, hint and the answer itself.`;

const portugueseWords = new Set(
  (
    "de do da dos das que um uma uns umas em no na nos nas ao aos à às o os as é são está estão com para por pelo " +
    "pela se qual quais seja sejam determine calcule indique apresente justifique escreva considere sabendo " +
    "valor função ponto reta recta plano velocidade aceleração tempo figura texto onde cada entre sobre como " +
    "mostre resposta opção opções afirmação verdadeira falsa seguinte"
  ).split(" "),
);
const englishWords = new Set(
  (
    "the of and to in is are was what which find show that this with for from its by an on be at as it its " +
    "calculate determine write explain each given value point line speed time figure text answer option " +
    "following true false how"
  ).split(" "),
);

/**
 * How long a solution asked without streaming may take. Nothing arrives until the whole answer is written, and
 * Sonnet thinking over a page image took longer than the 90 s of other calls.
 */
export const plainSolutionTimeout = 180;

export interface SolveOptions {
  groupText: string;
  labels: readonly string[];
  figureNote: string | null;
  images: readonly Uint8Array[];
  /** `TutorLanguage.promptName`. */
  language: string;
  /** The solver must transcribe the question from its picture (`QuestionTranscription.isRequested`). */
  transcribing: boolean;
  signal?: AbortSignal;
}

function request(options: SolveOptions): CompleteRequest {
  return {
    system: ProblemPrompt.system(options.language),
    user:
      ProblemPrompt.user(options.groupText, options.labels, options.figureNote, options.transcribing) +
      answerLanguageReminder(options.language),
    images: options.images,
    // Thinking (for models that require it), cards and checks all come out of this budget; a cut-off answer can't
    // be read at all.
    schemaName: "solution",
    schema: ProblemPrompt.schema,
    maxTokens: ProblemPrompt.maxTokens(options.labels),
    reasoningCap: ProblemPrompt.reasoningCap,
    signal: options.signal,
  };
}

/** A worked solution for a group of exam questions, asked whole. */
export async function solution(
  client: ModelClient,
  options: SolveOptions,
): Promise<{ solution: ProblemSolution; cost: number }> {
  const reply = await client.complete({ ...request(options), timeout: plainSolutionTimeout });
  return { solution: decodeFromContent(reply.content, decodeProblemSolution), cost: reply.cost };
}

/**
 * The same, streamed: `onContent` gets the reply so far as it arrives (see `PartialJSON`). A reply that ends
 * unreadable is a stream failure, so the caller can ask again without streaming.
 */
export async function streamedSolution(
  client: ModelClient,
  options: SolveOptions & { onContent: (content: string) => void; onThinking?: () => void },
): Promise<{ solution: ProblemSolution; cost: number; served: string | null; provider: string | null }> {
  const reply = await client.complete({
    ...request(options),
    onContent: options.onContent,
    onThinking: options.onThinking,
  });
  try {
    return {
      solution: decodeFromContent(reply.content, decodeProblemSolution),
      cost: reply.cost,
      served: reply.served ?? null,
      provider: reply.provider ?? null,
    };
  } catch {
    // Asking again is the second charge; a repaired card does not reach this catch.
    throw new ModelError({ kind: "stream", reason: "ended unreadable" });
  }
}
