import { scored } from "./score";
/**
 * The scenes a lesson may offer the model: every scored scene since 2026-12-22, when each one was played in a real
 * lesson and its sentences read against the picture (docs/METAFORAS-3D-PROGRESSO.md). A new scene joins by getting a
 * score; the tests in integrated.test.ts hold each one to a reference lesson and a blue piece that is the one its
 * sentence names. To keep a scored scene out of lessons, filter it here.
 */
export const launched: readonly string[] = scored;
export const integrated: ReadonlySet<string> = new Set(launched);
