import { scored } from "./score";
// The scenes a lesson may offer the model. A scene is integrated once it has a five-shot score (score.ts), a reference
// lesson (fixtures/scores/<id>.json) and its closing result; until then the student never sees it. The tests in
// integrated.test.ts hold every scored scene to the other two.
export const integrated: ReadonlySet<string> = new Set(scored);
