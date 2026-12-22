// A question the student asks the mascot aloud (the talk key, or a click on the sphere), while the written solution
// is on screen, is answered as a lesson (Dinis, 2026-12-07): the same beats as «Explica-me», so the answer points at
// the solution's lines and the exact part of each, the question's words, the figure's labels and parts, the 3D figure
// turned and the graph, instead of a voice reply that only saw the question's text.

import { StepRequests } from "../voice/voiceTutorOpener";

export const VoiceDoubt = {
  /**
   * An analogy asked for before the written solution is open: the idea is shown, and the answer stays the student's to
   * find. The lesson's message says so after their words, as it does for a step they name.
   */
  idea(transcript: string): string {
    return (
      transcript.trim() +
      "\n(The student has NOT opened the solution and is still trying alone. Teach only the idea the question turns on, " +
      "with the analogy: three to six beats, no step, no calc. Never say, compute, point at or hint at the answer, an " +
      "intermediate result or the right option; the last shot closes on what the picture shows, not on the result, and " +
      "the summary names the idea to use.)"
    );
  },

  /**
   * What the lesson is told the student asked: their words, and when they name a step («explica o passo 3 melhor»),
   * which line of the written solution that is, so the lesson points at it. `steps` are the solution's lines, in order.
   */
  doubt(transcript: string, steps: readonly string[]): string {
    const words = transcript.trim();
    const request = StepRequests.parse(words);
    const index = request ? StepRequests.index(request, steps.length) : null;
    if (index === null) return words;
    const title = (steps[index] ?? "").trim();
    return `${words}\n(They mean Step ${index + 1} of the written solution${title === "" ? "" : `: "${title}"`}. Point at it.)`;
  },
};
