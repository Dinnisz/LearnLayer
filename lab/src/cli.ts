// The lab's commands. Everything a lesson is built from and checked with is the app's own code, imported from
// app/core at the commit checked out, so a run always measures the app as it is on that commit:
//   - the question's solution: ProblemPrompt (frozen once per set, `freeze`)
//   - the lesson: MascotLessonPrompt (system, user, schema), LessonRequests, MascotLessons.decode/sanitize
//   - the verdicts: LessonRequests.isGoodEnough (false = the app would ask Sonnet instead), CalcCheck
// Only the call itself is the lab's (client.ts), so a local server can stand in for OpenRouter.

import { execSync } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, writeFileSync, appendFileSync, readdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

import { AISettings } from "../../app/core/ai/modelRouting";
import { decodeFromContent } from "../../app/core/ai/replyDecoding";
import { ProblemPrompt } from "../../app/core/prompts/problemPrompt";
import { decodeProblemSolution, type ProblemSolution } from "../../app/core/problems/problemSolution";
import { TutorLanguage } from "../../app/core/problems/solutionRequest";
import { optionLinesOf, solutionWording, workContext } from "../../app/core/voice/workContext";
import { CalcCheck, MascotLessons, type MascotLesson } from "../../app/core/lesson/mascotLesson";
import { MascotLessonPrompt } from "../../app/core/lesson/mascotLessonPrompt";
import { LessonRequests, type LessonRequest } from "../../app/core/lesson/mascotLessonProvider";
import { complete, type Target } from "./client";

const lab = join(dirname(fileURLToPath(import.meta.url)), "..");
const repo = join(lab, "..");

interface Item {
  id: string;
  source: string;
  subject: string;
  label: string;
  text: string;
  expected: string;
  doubt: string;
}
interface QuestionSet {
  id: string;
  items: Item[];
}

const readJSON = <T>(path: string): T => JSON.parse(readFileSync(path, "utf8")) as T;
const set = (id: string) => readJSON<QuestionSet>(join(lab, "sets", `${id}.json`));
const solutionsPath = (id: string) => join(lab, "sets", `${id}.solutions.json`);

function flags(argv: string[]): Record<string, string> {
  const out: Record<string, string> = {};
  for (let index = 0; index < argv.length; index += 1) {
    const arg = argv[index]!;
    if (arg.startsWith("--")) {
      const next = argv[index + 1];
      if (next === undefined || next.startsWith("--")) out[arg.slice(2)] = "true";
      else {
        out[arg.slice(2)] = next;
        index += 1;
      }
    }
  }
  return out;
}

/** The app's model ids stand for whatever main says today. */
function targets(): Target[] {
  const list = readJSON<Target[]>(join(lab, "targets.json"));
  return list.map((target) => ({
    ...target,
    model: target.model
      .replace("$lessonModel", AISettings.lessonModel)
      .replace("$strongModel", AISettings.strongModel)
      .replace("$defaultModel", AISettings.defaultModel),
  }));
}

function stamp() {
  const git = (command: string) => {
    try {
      return execSync(command, { cwd: repo, stdio: ["ignore", "pipe", "ignore"] })
        .toString()
        .trim();
    } catch {
      return "unknown";
    }
  };
  return {
    date: new Date().toISOString(),
    commit: git("git rev-parse --short HEAD"),
    dirty: git("git status --porcelain -- app") !== "",
    appVersion: readJSON<{ version: string }>(join(repo, "app", "package.json")).version,
    lessonPromptVersion: MascotLessonPrompt.version,
    problemPromptVersion: ProblemPrompt.version,
  };
}

// MARK: freeze: the written solution each lesson teaches from, made once by the app's solver prompt.

async function freeze(options: Record<string, string>) {
  const questions = set(options["set"] ?? "core-v1");
  const solver: Target = {
    id: "solver",
    kind: "openrouter",
    model: options["solver"] ?? AISettings.strongModel,
    about: "the app's strong model",
    jsonSchema: false,
  };
  const path = solutionsPath(questions.id);
  const frozen: Record<string, unknown> = existsSync(path) ? readJSON(path) : {};
  const solutions = (frozen["solutions"] ?? {}) as Record<string, ProblemSolution>;
  let cost = 0;
  for (const item of questions.items) {
    if (solutions[item.id] && options["again"] !== "true") continue;
    const reply = await complete(solver, {
      system: ProblemPrompt.system(TutorLanguage.promptName("pt")),
      user: ProblemPrompt.user(item.text, [item.label], null),
      schemaName: "solution",
      schema: ProblemPrompt.schema,
      maxTokens: ProblemPrompt.maxTokens([item.label]),
      temperature: 0,
    });
    solutions[item.id] = decodeFromContent(reply.content, decodeProblemSolution);
    cost += reply.cost;
    console.log(`${item.id}: ${solutions[item.id]!.parts[0]?.answer.text} (expected ${item.expected})`);
  }
  writeFileSync(
    path,
    JSON.stringify({ ...stamp(), solver: solver.model, note: "Check each answer by hand before using the set.", solutions }, null, 2) + "\n",
  );
  console.log(`frozen to ${path}, $${cost.toFixed(4)}`);
}

// MARK: run: one lesson per item and mode, for each target.

function lessonRequest(item: Item, solution: ProblemSolution, doubt: string | null): LessonRequest {
  const part = solution.parts[0] ?? null;
  const options = optionLinesOf(item.text);
  return {
    doubt,
    questionText: item.text,
    optionLines: options,
    optionLetters: Object.keys(options).sort(),
    subject: item.subject,
    work: workContext({ label: item.label, groupLabels: [], solution, part, figureNote: null }),
    solutionTexts: solutionWording(part),
    language: "pt",
    needsStrongModel: false,
    correctOption: null,
  };
}

const brazilian =
  /\b(você|vocês|tela|ônibus|trem|registro|fato|equação|seção|estou fazendo|está fazendo|vamos fazendo|a gente)\b/giu;

/** What the app's own guards say about a reply, plus a few counts the lab adds. */
function verdict(request: LessonRequest, content: string) {
  let lesson: MascotLesson;
  try {
    lesson = MascotLessons.decode(content);
  } catch (error) {
    return { decoded: false, error: String(error) };
  }
  const kept = LessonRequests.sanitize(request, lesson);
  const shows = lesson.beats.flatMap((beat) => beat.show);
  const quotes = shows.map((show) => show.quote).filter((quote): quote is string => !!quote);
  const steps = LessonRequests.stepCount(request);
  const lit = new Set(kept.beats.flatMap((beat) => beat.show.map((show) => show.step).filter((step) => step != null)));
  const spoken = [...kept.beats.map((beat) => beat.say), kept.summary?.say ?? ""].join(" ");
  return {
    decoded: true,
    beatsRaw: lesson.beats.length,
    beatsKept: kept.beats.length,
    /** False: in the app this lesson would be thrown away and asked of Sonnet (cost and time). */
    accepted: LessonRequests.isGoodEnough(request, kept.beats),
    steps,
    stepsLit: [...lit].filter((step) => (step as number) <= steps).length,
    analogy: kept.beats.some((beat) => beat.kind === "analogy"),
    checks: kept.beats.filter((beat) => beat.check).length,
    calcLines: lesson.beats.filter((beat) => beat.calc?.line).length,
    calcWrong: lesson.beats.filter((beat) => beat.calc?.line && !CalcCheck.isSound(beat.calc.line)).length,
    quotes: quotes.length,
    quotesMissing: quotes.filter((quote) => !request.questionText.includes(quote)).length,
    brazilian: [...spoken.matchAll(brazilian)].map((match) => match[0]),
    words: spoken.split(/\s+/u).filter(Boolean).length,
    script: kept,
  };
}

async function run(options: Record<string, string>) {
  const questions = set(options["set"] ?? "core-v1");
  const frozen = readJSON<{ solutions: Record<string, ProblemSolution> }>(solutionsPath(questions.id));
  const wanted = (options["target"] ?? "").split(",").filter(Boolean);
  const chosen = targets().filter((target) => wanted.includes(target.id));
  if (chosen.length === 0) throw new Error(`--target one of: ${targets().map((target) => target.id).join(", ")}`);
  const modes = (options["modes"] ?? "explain,doubt").split(",");
  const repeat = Number(options["repeat"] ?? "1");
  const context = stamp();
  mkdirSync(join(lab, "results"), { recursive: true });
  for (const target of chosen) {
    const file = join(lab, "results", `${context.date.slice(0, 10)}_${questions.id}_${target.id}.jsonl`);
    for (const item of questions.items) {
      for (const mode of modes) {
        for (let attempt = 0; attempt < repeat; attempt += 1) {
          const request = lessonRequest(item, frozen.solutions[item.id]!, mode === "doubt" ? item.doubt : null);
          const record: Record<string, unknown> = { ...context, set: questions.id, target, item: item.id, mode, attempt };
          try {
            const reply = await complete(target, {
              system: MascotLessonPrompt.system(request.language),
              user: LessonRequests.userText(request),
              schemaName: "lesson",
              schema: MascotLessonPrompt.schema,
              maxTokens: MascotLessonPrompt.maxTokens,
            });
            const { content, ...timing } = reply;
            Object.assign(record, { timing, raw: content, verdict: verdict(request, content) });
          } catch (error) {
            Object.assign(record, { failed: String(error) });
          }
          appendFileSync(file, JSON.stringify(record) + "\n");
          const v = record["verdict"] as Record<string, unknown> | undefined;
          const t = record["timing"] as Record<string, number> | undefined;
          console.log(
            `${target.id} ${item.id} ${mode}: ` +
              (record["failed"]
                ? `FAILED ${String(record["failed"]).slice(0, 120)}`
                : `${v?.["decoded"] ? `${String(v["beatsKept"])} beats, accepted ${String(v["accepted"])}` : "unreadable"}, ` +
                  `${t?.["seconds"]?.toFixed(1)} s (1st ${t?.["firstToken"]?.toFixed(1) ?? "-"} s), $${t?.["cost"]?.toFixed(5)}`),
          );
        }
      }
    }
    console.log(`→ ${file}`);
  }
}

// MARK: judge: a blind grade of each lesson, the model's name hidden.

const judgeSystem = `You grade a spoken lesson that a study mascot gives a Portuguese secondary-school student about one exam question. The student already sees the written solution; the mascot walks them through it (or answers their doubt) aloud. You do not know which system wrote the lesson. Be strict and consistent; a 5 is rare.

Score each criterion from 1 to 5:
- correct: every statement and number is mathematically/scientifically right and consistent with the expected answer.
- faithful: it teaches the written solution on screen (or, with a doubt, answers exactly that doubt) without skipping or inventing steps.
- pedagogy: it explains WHY, not just what; builds understanding step by step; uses a good everyday picture or limit case; asks the student to think (a check) at a sensible moment; anticipates the typical mistake. Reading the steps aloud scores 2 at most.
- language: natural European Portuguese (pt-PT) as spoken in Portugal; any Brazilian form ("você", "tela", gerund "fazendo", "equação" spelt the Brazilian way is fine only if pt-PT spelling) or English lowers it.
- clarity: short, speakable sentences a 17-year-old follows on first hearing; no Markdown or LaTeX read aloud.
Then "overall" from 1 to 10: how much this lesson would help this student, all things weighed. Reply with JSON only:
{"correct":n,"faithful":n,"pedagogy":n,"language":n,"clarity":n,"overall":n,"worst":"its biggest flaw, at most 25 words"}`;

function spoken(script: MascotLesson): string {
  const lines: string[] = [];
  for (const [index, beat] of script.beats.entries()) {
    lines.push(`${index + 1}. [${beat.kind}] ${beat.say}`);
    if (beat.calc?.line) lines.push(`   (on screen: ${beat.calc.line})`);
    if (beat.check) lines.push(`   (asks: ${beat.check.ask} — options: ${beat.check.options.join(" / ")})`);
  }
  if (script.summary) lines.push(`Closing: ${script.summary.say}`);
  return lines.join("\n");
}

async function judge(options: Record<string, string>) {
  const files = (options["results"] ?? "").split(",").filter(Boolean);
  const judgeTarget: Target = {
    id: "judge",
    kind: "openrouter",
    model: options["judge"] ?? AISettings.strongModel,
    about: "judge",
    jsonSchema: false,
  };
  const questions = new Map<string, Item>();
  for (const name of readdirSync(join(lab, "sets")).filter((file) => !file.includes(".solutions."))) {
    for (const item of readJSON<QuestionSet>(join(lab, "sets", name)).items) questions.set(item.id, item);
  }
  let cost = 0;
  for (const file of files) {
    const path = file.includes("/") ? file : join(lab, "results", file);
    const records = readFileSync(path, "utf8").trim().split("\n").map((line) => JSON.parse(line) as Record<string, any>);
    const solutions = new Map<string, Record<string, ProblemSolution>>();
    for (const record of records) {
      if (record["judge"] || !record["verdict"]?.decoded) continue;
      const item = questions.get(record["item"])!;
      if (!solutions.has(record["set"])) solutions.set(record["set"], readJSON<any>(solutionsPath(record["set"])).solutions);
      const solution = solutions.get(record["set"])![item.id]!;
      const request = lessonRequest(item, solution, record["mode"] === "doubt" ? item.doubt : null);
      const user =
        `QUESTION:\n${item.text}\n\nEXPECTED ANSWER: ${item.expected}\n\nWRITTEN SOLUTION ON SCREEN:\n${request.work}\n\n` +
        (request.doubt ? `THE STUDENT'S DOUBT: ${request.doubt}\n\n` : "THE STUDENT PRESSED «Explica-me» (walk me through it).\n\n") +
        `THE LESSON (beats in order):\n${spoken(record["verdict"].script)}`;
      const reply = await complete(judgeTarget, {
        system: judgeSystem,
        user,
        schemaName: "grade",
        schema: {},
        maxTokens: 2000,
        temperature: 0,
      });
      cost += reply.cost;
      try {
        record["judge"] = { model: judgeTarget.model, ...decodeFromContent(reply.content, (json) => json as object) };
      } catch {
        console.log(`unreadable grade for ${record["item"]} ${record["mode"]}: ${reply.content.slice(0, 200)}`);
        continue;
      }
      console.log(`${record["target"].id} ${record["item"]} ${record["mode"]}: ${JSON.stringify(record["judge"])}`);
    }
    writeFileSync(path, records.map((record) => JSON.stringify(record)).join("\n") + "\n");
  }
  console.log(`judge $${cost.toFixed(4)}`);
}

// MARK: report: one table, the newest file per target and set.

function median(values: number[]): number | null {
  if (values.length === 0) return null;
  const sorted = [...values].sort((a, b) => a - b);
  const middle = Math.floor(sorted.length / 2);
  return sorted.length % 2 ? sorted[middle]! : (sorted[middle - 1]! + sorted[middle]!) / 2;
}
const mean = (values: number[]) => (values.length ? values.reduce((a, b) => a + b, 0) / values.length : null);
const fixed = (value: number | null, digits = 1) => (value === null ? "–" : value.toFixed(digits));

function report(options: Record<string, string>) {
  const files = (options["results"] ?? "").split(",").filter(Boolean);
  const rows: string[] = [];
  rows.push(
    "| Alvo | Lições | Legíveis | Aceites pela app | Beats | Analogia | Contas erradas | Citações inventadas | pt-BR | Juiz /10 | Pedagogia /5 | Correção /5 | pt-PT /5 | 1.ª palavra (mediana) | Total (mediana) | tok/s | $ por lição | $ por 1000 |",
  );
  rows.push("|" + "---|".repeat(18));
  for (const file of files) {
    const path = file.includes("/") ? file : join(lab, "results", file);
    const records = readFileSync(path, "utf8").trim().split("\n").map((line) => JSON.parse(line) as Record<string, any>);
    const ok = records.filter((record) => record["verdict"]?.decoded);
    const judged = ok.filter((record) => record["judge"]);
    const timings = records.filter((record) => record["timing"]).map((record) => record["timing"]);
    const costs = timings.map((timing: any) => timing.cost as number);
    const speed = timings
      .filter((timing: any) => timing.completionTokens && timing.firstToken !== null)
      .map((timing: any) => timing.completionTokens / Math.max(0.01, timing.seconds - timing.firstToken));
    const id = records[0]?.["target"]?.id ?? file;
    const count = (predicate: (record: any) => boolean) => `${records.filter(predicate).length}/${records.length}`;
    rows.push(
      [
        id,
        records.length,
        count((record) => record["verdict"]?.decoded),
        count((record) => record["verdict"]?.accepted),
        fixed(mean(ok.map((record) => record["verdict"].beatsKept))),
        count((record) => record["verdict"]?.analogy),
        ok.reduce((sum, record) => sum + record["verdict"].calcWrong, 0),
        ok.reduce((sum, record) => sum + record["verdict"].quotesMissing, 0),
        ok.reduce((sum, record) => sum + record["verdict"].brazilian.length, 0),
        fixed(mean(judged.map((record) => record["judge"].overall))),
        fixed(mean(judged.map((record) => record["judge"].pedagogy))),
        fixed(mean(judged.map((record) => record["judge"].correct))),
        fixed(mean(judged.map((record) => record["judge"].language))),
        `${fixed(median(timings.map((timing: any) => timing.firstToken).filter((value: any) => value !== null)))} s`,
        `${fixed(median(timings.map((timing: any) => timing.seconds)))} s`,
        fixed(median(speed), 0),
        fixed(mean(costs), 5),
        fixed((mean(costs) ?? 0) * 1000, 2),
      ].join(" | ").replace(/^/, "| ") + " |",
    );
  }
  const text = rows.join("\n");
  console.log(text);
  if (options["out"]) writeFileSync(join(lab, options["out"]), text + "\n");
}

export async function main(argv: string[]) {
  const [command, ...rest] = argv;
  const options = flags(rest);
  if (command === "freeze") return freeze(options);
  if (command === "run") return run(options);
  if (command === "judge") return judge(options);
  if (command === "report") return report(options);
  console.log("node lab/run.mjs freeze|run|judge|report  (see lab/README.md)");
}
