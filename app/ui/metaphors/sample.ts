import type { Narrate } from "../lesson/lessonPlayer";
export const parallelQuestion =
  "Duas resistências, R₁ = 6 Ω e R₂ = 3 Ω, estão ligadas em paralelo a uma pilha de 12 V. Determine a corrente fornecida pela pilha.";
export function metaphorSample() {
  if (!import.meta.env.DEV || typeof window === "undefined" || !window.location) return false;
  const q = new URLSearchParams(location.search);
  return q.get("demo") === "sample" && q.has("metaphors");
}
// Deterministic local clock, never a speech request.
export const sampleNarration: Narrate = (_text, _level, signal, tick) =>
  new Promise((resolve) => {
    const start = performance.now();
    const manual = new URLSearchParams(location.search).has("paced");
    let advance = false;
    const next = () => {
      advance = true;
    };
    if (manual) window.addEventListener("metaphor-next", next, { once: true });
    function frame() {
      const ms = performance.now() - start;
      if (signal.aborted || advance || (!manual && ms >= 4200)) {
        window.removeEventListener("metaphor-next", next);
        resolve();
        return;
      }
      if (ms < 4250) tick?.(Math.min(1, ms / 4200), ms / 1000);
      requestAnimationFrame(frame);
    }
    frame();
  });
