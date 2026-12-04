// A reading that is not a question: an exam's instruction («Resolva os itens 2.1., 2.2. e 2.3. sem recorrer à
// calculadora») or a source's reference («T. Kuhn, A Estrutura das Revoluções Científicas, Lisboa, Guerra e Paz,
// 2009, p. 45»). Opened as one, the stage sat on «Reading…» for a minute, or the hint told the student to copy the
// exam's question (Mac report 2026-11-23, A4 and B19). Such a click says there is no question there instead, and
// nothing is sent to the model.

const requestVerb =
  /\b(?:determine|calcule|mostre|prove|indique|explique|justifique|identifique|selecione|seleccione|escolha|complete|escreva|apresente|compare|refira|transcreva|classifique|descreva|interprete|estude|caracterize|relacione|explicite|distinga|enuncie|discuta|avalie|comente|defina|find|calculate|show|explain|write|choose|describe|identify|state|prove|solve|resolva)\b/iu;

/** «Resolva os itens 2.1., 2.2. e 2.3. sem recorrer à calculadora», «Na resposta aos itens de escolha múltipla…». */
const instruction =
  /^(?:resolva os itens\b|responda aos itens\b|na resposta (?:a|aos) (?:cada um dos )?itens\b|nas respostas aos itens\b|os itens\b.*\bcalculadora\b|answer (?:all|each of) the (?:items|questions)\b)/iu;

/** A source's reference: initials and a name, a publisher's place or «p. 45», and a year. */
const reference =
  /(?:^\s*(?:[A-ZÀ-Ý]\.\s*){1,3}[A-ZÀ-Ý][\p{L}-]+\s*,|\b(?:Lisboa|Porto|Coimbra|London|New York|Paris|Madrid)\s*,|\bpp?\.\s*\d|\btrad\.|\bed\.)/u;

export function isNotAQuestion(text: string): boolean {
  const line = text.replace(/\s+/gu, " ").trim();
  if (line === "" || line.includes("?") || line.length > 260) return false;
  if (instruction.test(line)) return true;
  if (requestVerb.test(line)) return false;
  return reference.test(line) && /\b(?:1[5-9]|20)\d\d\b/u.test(line);
}

/**
 * A reading whose last line announces a formula it doesn't bring («…é dado, em função da taxa de juro anual, j, em
 * percentagem, por»): half a question, cut at its centred formula.
 */
export function endsAnnouncingFormula(text: string): boolean {
  // The sentence may run over several lines: the text as one line, its last sentence.
  const joined = text.replace(/\s+/gu, " ").trim();
  return /\b(?:dad[oa]s?|definid[oa]s?|representad[oa]s?|given|defined)\b[^.!?;]{0,140}\b(?:por|pela|pelo|by)\s*:?$/iu.test(
    joined,
  );
}

/**
 * An answer saying the question came cut («Não é possível resolver esta parte: o enunciado chega cortado…»): nothing
 * to explain, the student brings the whole question instead (Mac report 2026-11-23, A6).
 */
export function saysQuestionCut(answer: string): boolean {
  return /\b(?:enunciado|pergunta|quest[aã]o|texto|question|statement)\b[^.]{0,60}\b(?:cortad[oa]|incomplet[oa]|truncad[oa]|n[ãa]o\s+(?:est[áa]\s+)?vis[íi]vel|cut off|incomplete|truncated|is cut|not\s+(?:fully\s+)?visible)(?![\p{L}])/iu.test(
    answer,
  );
}
