// Words of a sentence written inside LaTeX («A função f não é contínua em x = 3» as one formula), set upright in
// \text{…}: KaTeX draws them as a product of italic letters otherwise (Mac report B, the answer «função» in italics).
// Only a run that is plainly prose changes: it has a word of four letters or more, or an accented one, and none of its
// words is a single letter (those are the maths: «f», «x»). Function names (sin, lim, ln…) are never prose.

const mathNames = new Set(
  (
    "sin cos tan cot sec csc sen tg cotg arcsin arccos arctan arcsen arctg sinh cosh tanh log ln lg exp lim liminf " +
    "limsup max min sup inf det dim ker deg gcd lcm mdc mmc arg mod Re Im tr rank sgn sign"
  ).split(" "),
);

/**
 * Already upright or a font of its own, or an environment's name and columns: left as it is. «\begin{aligned}» with
 * its name in \text{} could not be drawn, and an answer showed «begin aligned» as words (Mac report B, EO 3.2.9).
 */
const protectedGroup =
  /\\(?:text|textrm|textbf|textit|mathrm|mathbf|mathbb|mathcal|mathit|mathsf|operatorname|mbox)\s*\{[^{}]*\}|\\begin\s*\{[^{}]*\}(?:\{[^{}]*\})?|\\end\s*\{[^{}]*\}/g;

const wordPattern = /(?<![\\A-Za-zÀ-ÖØ-öø-ÿ])[A-Za-zÀ-ÖØ-öø-ÿ]+(?![A-Za-zÀ-ÖØ-öø-ÿ{])/g;
/** What may stand between two words of one run: spaces, LaTeX's spaces, a comma. */
const gapPattern = /^(?:\s|\\[ ,;:]|~|,)+$/;
const accented = /[À-ÖØ-öø-ÿ]/;
/** A sentence's own first word: «A função…», «O ponto…», «É…». */
const articles = new Set(["A", "O", "E", "À", "É", "Á"]);

function isProseWord(word: string): boolean {
  if (mathNames.has(word)) return false;
  if (word.length >= 2) return true;
  return accented.test(word) || articles.has(word);
}

function uprightSegment(segment: string): string {
  const words = [...segment.matchAll(wordPattern)].map((match) => ({
    text: match[0],
    start: match.index,
    end: match.index + match[0].length,
  }));
  // Runs of prose words with only gaps between them.
  const runs: { start: number; end: number; words: string[] }[] = [];
  for (const word of words) {
    if (!isProseWord(word.text)) continue;
    const last = runs.at(-1);
    if (last && gapPattern.test(segment.slice(last.end, word.start))) {
      last.end = word.end;
      last.words.push(word.text);
    } else runs.push({ start: word.start, end: word.end, words: [word.text] });
  }
  let result = "";
  let at = 0;
  for (const run of runs) {
    const prose = run.words.some((word) => word.length >= 4 || accented.test(word));
    // A lone article is a point («A»), not the start of a sentence.
    if (!prose) continue;
    const before = run.start > 0 ? " " : "";
    const after = run.end < segment.length ? " " : "";
    const text = segment.slice(run.start, run.end).replace(/\\[ ,;:]|~/g, " ");
    result += segment.slice(at, run.start) + `\\text{${before}${text}${after}}`;
    at = run.end;
  }
  return result + segment.slice(at);
}

/** `latex` with the words of its sentences upright (`\text{…}`); maths, function names and \text groups unchanged. */
export function uprightProse(latex: string): string {
  let result = "";
  let at = 0;
  for (const match of latex.matchAll(protectedGroup)) {
    result += uprightSegment(latex.slice(at, match.index)) + match[0];
    at = match.index + match[0].length;
  }
  return result + uprightSegment(latex.slice(at));
}

/**
 * A minus straight after words is a number's sign: «\text{(C) } -3» is option C, minus three. KaTeX takes a minus
 * after any atom for a subtraction and set «(C) − 3» apart (FQ 2026 2.1, round C of the Mac test). Braced, it is a sign.
 */
export function signAfterWords(latex: string): string {
  // Only after words that end like a label («(C) », «vale », «x:»): «3\text{ m} - 2\text{ m}» is a subtraction.
  return latex.replace(
    /(\\(?:text|mbox|textrm)\{[^{}]*[\s:]\}\s*)-(?=\s*[\d.,]|\s*\\(?:frac|dfrac|tfrac|sqrt)\b)/gu,
    "$1{-}",
  );
}
