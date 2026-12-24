// How exams really word a topic. The catalogue's triggers are the topic's names («distribuição binomial»); a question
// rarely says them («lança-se uma moeda equilibrada 8 vezes»). A cue only offers the scene: the model still decides
// whether it carries the idea, and the review whether it may be drawn.
import { plain } from "./binding";
import { fold } from "./intent";

/** Said to be left out of the problem, so not a topic of it: «despreze a resistência do ar». */
const setAside =
  /\b(?:despreze|desprezar|desprezando|desprezavel|despreza se|ignore|ignorar|ignorando|considere desprezavel|sem|neglect|neglecting|ignoring|no)\s+(?:a |o |as |os |the |qualquer |any )?(?:resistencia do ar|resistencia do meio|air resistance|air drag|atrito|friction)\b|\bresistencia do ar (?:e |seja )?desprez\w+/g;
export const aside = (text: string) => text.replace(setAside, " ");
/** Words of another topic that share a trigger's: the bounds of an integral are no limit, a shift in t no journey. */
export const without = (text: string) =>
  aside(text)
    // The spelling before the 1990 agreement, which many papers keep.
    .replace(/\bespectro/g, "espetro")
    .replace(/\bresistencia (?:do ar|do meio|aerodinamica|ao movimento)\b/g, " arrasto do ar ")
    .replace(/\b(?:air|drag|fluid) resistance\b/g, " air drag ")
    .replace(/\blimit(?:s|es) (?:of|de) integra(?:tion|cao)\b|\bintegration limits\b|\b(?:at the|and) limits\b/g, " ")
    .replace(/\bdeslocamento (?:no tempo|temporal|em [st])\b/g, " ");

/** On the folded text (no accents or symbols). */
const said: Record<string, RegExp> = {
  "bucket-rate":
    /\b(?:tanque|deposito|reservatorio|piscina|cisterna|balde|tank|pool)\b.*\b(?:litros?|l|m3|agua|water|litres?|liters?)\b.*\b(?:min\w*|segundo|hora|s|h|minute|second|hour)\b|\blitros? por (?:minuto|segundo|hora)\b/,
  "two-balls-drop":
    /\blancad[ao]s? horizontalmente\b|\bvelocidade (?:inicial )?horizontal\b.*\b(?:solo|altura|queda)\b|\bthrown horizontally\b/,
  "duck-doppler":
    /\b(?:ambulancia|sirene|buzina|comboio|fonte sonora|siren|ambulance|train)\b.*\bfrequencia\b|\bfrequenc(?:ia|y)\b.*\b(?:aproxima|afasta|approach\w*|reced\w*)\b/,
  "speedometer-odometer":
    /\bvelocidade\b.*\b(?:deslocamento|distancia percorrida|espaco percorrido)\b.*\b(?:entre|intervalo|de|t)\b|\bvelocity\b.*\b(?:displacement|distance)\b/,
  "doubling-jar": /\b(?:duplica\w*|dobra\w*) (?:de|a|em) .{0,16}(?:minutos?|horas?|dias?|anos?)\b|\bdoubles every\b/,
  "nested-boxes-classes": /\b(?:todos|todas) (?:os|as) .+ sao .+\b(?:logo|portanto)\b|\ball .+ are .+\btherefore\b/,
  "house-argumentative-text":
    /\btexto (?:bem estruturado|de opiniao)\b|\bponto de vista\b.*\bargumentos?\b|\bdois argumentos\b|\bopinion essay\b/,
  "river-causes-history":
    /\bcausas?\b|\bfatores que\b.*\b(?:levaram|contribuiram|explicam)\b|\bcontribu\w+ para\b|\bcauses?\b/,
  "bridge-argument": /\bargumento (?:solido|valido|dedutivo|cogente)\b|\bvalidade\b.*\bverdade\b|\bsound argument\b/,
  "galton-board":
    /\b(?:moeda|dado|coin|dice?)\b.*\b\d+ (?:vezes|times|lancamentos)\b.*\b(?:exatamente|exactly|pelo menos|at least|probabilidade)\b/,
  "marble-bag":
    /\b(?:saco|caixa|urna|bag|urn|box)\b.*\b(?:bolas?|fichas?|balls?|marbles?)\b.*\b(?:probabilidade|probability)\b|\bsem (?:os |as |o |a )?(?:repor|devolver)\b/,
  "bike-wheel-valve":
    /\bcirc(?:ulo|unferencia) trigonometric[ao]\b|\bsen(?:o)? \w+\b.*\bcos\b|\b(?:sen|sin|cos|tg|tan)\b.*\b(?:primeiro|segundo|terceiro|quarto|[1-4] o) quadrante\b|\b(?:first|second|third|fourth) quadrant\b.*\b(?:sin|cos|tan)\b|\b(?:sin|cos|tan)\b.*\b(?:first|second|third|fourth) quadrant\b/,
  "garden-paths-tree": /\bde quant[ao]s (?:maneiras|formas|modos)\b|\b(?:in )?how many (?:different )?ways\b/,
  "light-switches-logic":
    /\bformaliza\w*\b.*\b(?:argumento|proposic(?:ao|oes)|argument|propositions?)\b|\b(?:argumento|argument)\b.*\bformaliza\w*\b|\blogica proposicional\b|\bpropositional logic\b/,
  "dance-floor-heat":
    /\bpor conducao\b|\btransferencia de energia\b.*\bconducao\b|\bcondutividade termica\b|\bby conduction\b/,
  "hand-off-redox": /\bse oxida\w*\b|\boxida se\b|\bsofre (?:uma )?(?:oxidacao|reducao)\b|\b(?:is|gets) oxidi[sz]ed\b/,
  "stairs-slope": /\bdeclive\b|\btaxa media de variacao\b/,
  "gears-transformer": /\bespiras\b.*\b(?:primario|secundario)\b/,
  "spring-mass": /\boscila\w*\b.*\bmola\b|\bmola\b.*\boscila\w*\b/,
  "mountain-pass-activation": /\bcatalis(?:ador|e)\b|\benergia de ativacao\b/,
  "lock-key-enzyme":
    /\benzimatic\w+\b|\bespecificidade das? enzimas?\b|\b(?:lactase|amilase|catalase|sacarase|pepsina)\b/,
  "trophic-relay-energy":
    /\b(?:cadeia|teia) alimentar\b|\b(?:nivel|niveis) trofico?s?\b|\bconsumidor\w* (?:primari|secundari)\w+\b/,
  "newspaper-pile-strata": /\bestratos?\b|\bsobreposicao\b.*\b(?:camadas|rochas)\b/,
  "full-bus-saturation": /\bsolubilidade\b|\bpor dissolver\b|\bsaturad[ao]\b/,
};

/** A one-unknown linear equation written out: «5x + 2 = 2x + 14», but no square, no function, no second letter. */
export function linearEquation(question: string): boolean {
  const text = plain(question);
  if (/[²³^√]|\b(?:sen|sin|cos|tan|log|ln|lim)\b|\d*x\s*2\b(?=\s*[+=-])|\by\b/i.test(question)) return false;
  return /(?<![\w)])\d*\s*x\s*[+-]\s*\d+(?:\.\d+)?\s*=\s*\d*\s*x\s*[+-]\s*\d+(?![\d.]*\s*[x\w])/.test(text);
}

/** The scenes the question's own wording points at. */
export function cues(question: string, folded: string): string[] {
  const found = Object.entries(said).flatMap(([id, pattern]) => (pattern.test(folded) ? [id] : []));
  return linearEquation(question) ? [...found, "balance-scale"] : found;
}
export const foldedForCues = (question: string) => without(fold(question));
