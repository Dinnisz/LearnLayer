const unit = (x: number) => Math.min(1, Math.max(0, x));
export function phase(u: number, from: number, to: number) {
  return from === to ? Number(u >= to) : unit((u - from) / (to - from));
}
export function easeInOut(u: number) {
  u = unit(u);
  return u * u * (3 - 2 * u);
}
export const easeOut = (u: number) => 1 - (1 - unit(u)) ** 3;
export const ramp = (u: number, from: number, to: number) => easeInOut(phase(u, from, to));
export function spring(u: number) {
  const x = 9 * unit(u);
  return (1 - (1 + x) * Math.exp(-x)) / (1 - 10 * Math.exp(-9));
}
export function stagger(i: number, n: number, u: number, spread = 0.65) {
  const delay = n <= 1 ? 0 : (unit(spread) * i) / (n - 1);
  return n <= 1 ? easeInOut(u) : ramp(u, delay, Math.min(1, delay + 1 - unit(spread)));
}
// Shrink both margins on very short lines so the last pose is always reached.
export function speechClock(progress: number, seconds: number) {
  const lead = Math.min(0.15, seconds / 6);
  const duration = seconds - lead * 3;
  const elapsed = progress * seconds - lead;
  return { duration, elapsed, u: phase(elapsed, 0, duration) };
}
export function keyframes(u: number, duration: number, stops: readonly number[]) {
  const next = stops.findIndex((t) => t >= u);
  const to = stops[next] ?? 1,
    from = stops[next - 1] ?? 0;
  return { from, to, mix: phase(u, Math.max(from, to - 0.2 / duration), to) };
}
export const pulse = (u: number, a = 0, b = 1) => ramp(u, a, (a + b) / 2) * (1 - ramp(u, (a + b) / 2, b));
export function stepTime(u: number, count: number) {
  const n = Math.max(1, Math.floor(count)),
    x = u * n,
    i = Math.floor(x);
  return (i + ramp(x - i, 0.06, 0.92)) / n;
}
export const mix = (a: number, b: number, u: number) => (u === 1 ? b : a + (b - a) * u);
