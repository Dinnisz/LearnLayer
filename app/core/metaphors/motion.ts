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

// The figure's entrance: it rises in (CSS, 0.45 s), its objects assemble from the floor up 40 ms apart (at most
// 0.4 s for the whole set), each easing in over 0.32 s, and the labels fade in last.
export const entrance = { piece: 0.32, gap: 0.04, spread: 0.4, labels: [0.45, 0.75] as const, seconds: 0.75 };
export function entranceAt(seconds: number, rank: number, count: number) {
  const gap = count > 1 ? Math.min(entrance.gap, entrance.spread / (count - 1)) : 0;
  // A critically damped spring: the piece arrives with weight and settles without a bounce.
  return spring(phase(seconds, rank * gap, rank * gap + entrance.piece));
}
// The first action waits for the entrance by starting later and finishing on time, so the speech is never delayed
// and the last pose stays the same.
export function afterEntrance(u: number, duration: number) {
  return phase(u, Math.min(0.4, (entrance.seconds * 0.6) / Math.max(duration, 0.01)), 1);
}

// Dimensionless displacement over 1.5 periods of the original oscillator.
// The second mass lands before time starts. Only the loss example decays.
export function springTime(linear: number, heavy: boolean) {
  return heavy ? phase(linear, 0.22, 1) : linear;
}
export function oscillation(t: number, heavy: boolean, damped: boolean) {
  return Math.cos((3 * Math.PI * t) / (heavy ? Math.SQRT2 : 1)) * (damped ? Math.exp(-1.5 * t) : 1);
}
