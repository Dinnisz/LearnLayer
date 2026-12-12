// Paint in a unit square so the thumbnail and player share the same contours.
export function paintOrb(canvas: HTMLCanvasElement, colors: string[], time: number, energy: number) {
  const ctx = canvas.getContext('2d')!;
  const size = canvas.width;
  ctx.setTransform(size, 0, 0, size, 0, 0);
  const [light, bright, mid, deep] = colors;
  const sky = ctx.createLinearGradient(.9, 0, .24, 1);
  sky.addColorStop(0, light);
  sky.addColorStop(.48, bright);
  sky.addColorStop(1, deep);
  ctx.fillStyle = sky;
  ctx.fillRect(0, 0, 1, 1);

  // Crossing ribbons with a thin illuminated crest and a transparent lower edge.
  for (let i = 0; i < 5; i++) {
    const flip = i % 2 === 0;
    const phase = time * 2.4 + i * 1.6;
    const y = .32 + i * .105 + Math.sin(phase) * (.055 + energy * .13);
    const bend = .27 + energy * .32 + .09 * Math.cos(phase);
    const slope = flip ? .16 : -.17;
    ctx.beginPath();
    ctx.moveTo(0, y + slope);
    ctx.bezierCurveTo(.36, y + (flip ? -bend : bend), .65, y + (flip ? bend : -bend), 1, y - slope);
    const fill = ctx.createLinearGradient(.3, y - .12, .62, y + .33);
    fill.addColorStop(0, [light, mid, bright, deep, mid][i] + 'c0');
    fill.addColorStop(.52, [bright, bright, mid, mid, deep][i] + '99');
    fill.addColorStop(1, deep + '00');
    ctx.strokeStyle = 'rgba(255,255,255,.36)';
    ctx.lineWidth = .002;
    ctx.stroke();
    ctx.lineTo(1, 1);
    ctx.lineTo(0, 1);
    ctx.fillStyle = fill;
    ctx.fill();
  }
  const glow = ctx.createRadialGradient(.26, .2, 0, .26, .2, .54);
  glow.addColorStop(0, '#ffffffa0');
  glow.addColorStop(1, '#ffffff00');
  ctx.fillStyle = glow;
  ctx.fillRect(0, 0, 1, 1);
  const rim = ctx.createRadialGradient(.5, .5, .32, .5, .5, .5);
  rim.addColorStop(0, deep + '00');
  rim.addColorStop(.88, deep + '35');
  rim.addColorStop(1, '#ffffff70');
  ctx.fillStyle = rim;
  ctx.fillRect(0, 0, 1, 1);
}
