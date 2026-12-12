// Port of landing/src/scripts/voiceOrb.ts @ b2d4f42: the voice planets of the landing page, drawn the same in Settings.
// A seamless cloud map shared by all planets. Warp the latitude with several
// scales of noise to get broad currents with fine wisps along their edges.
const width = 1024;
const height = 512;
function atmosphere() {
  let seed = 317;
  const grid = Float32Array.from({ length: 65536 }, () => {
    seed = (Math.imul(1664525, seed) + 1013904223) | 0;
    return seed / 2147483648;
  });
  function noise(x: number, y: number, period: number) {
    const ix = Math.floor(x),
      iy = Math.floor(y);
    const a = ix & (period - 1),
      b = (ix + 1) & (period - 1);
    const c = (iy & 255) * 256,
      d = ((iy + 1) & 255) * 256;
    let u = x - ix,
      v = y - iy;
    u *= u * (3 - 2 * u);
    v *= v * (3 - 2 * v);
    return (grid[c + a] * (1 - u) + grid[c + b] * u) * (1 - v) + (grid[d + a] * (1 - u) + grid[d + b] * u) * v;
  }
  const map = new Float32Array(width * height);
  for (let i = 0; i < map.length; i++) {
    const x = (i % width) / width,
      y = (i >> 10) / height;
    const flow = noise(x * 8, y * 5, 8) + 0.36 * noise(x * 16, y * 11, 16) + 0.11 * noise(x * 32, y * 22, 32);
    const u = x + 0.045 * flow,
      v = y + 0.086 * flow;
    const band = v * 27 + noise(u * 8, v * 12, 8) * 2 + 0.28 * noise(u * 32, v * 42, 32);
    map[i] =
      0.5 +
      0.21 * Math.sin(band) +
      0.085 * Math.sin(2.2 * band) +
      0.035 * Math.cos(6 * band) +
      0.23 * noise(u * 8, v * 8, 8) +
      0.028 * noise(u * 128, v * 180, 128);
  }
  return map;
}

let clouds: Float32Array;
const cache = new WeakMap<HTMLCanvasElement, ReturnType<typeof project>>();

// Cache spherical coordinates and lighting. Only the atmosphere rotates.
function project(canvas: HTMLCanvasElement, colors: string[]) {
  const size = canvas.width;
  const image = canvas.getContext("2d")!.createImageData(size, size);
  const longitude = new Int32Array(size * size);
  const latitude = new Int32Array(size * size);
  const light = new Float32Array(size * size);
  const rim = new Float32Array(size * size);
  const seed = parseInt(colors[1].slice(1), 16);
  const tilt = ((seed % 101) / 100 - 0.5) * 1.5;
  const cos = Math.cos(tilt),
    sin = Math.sin(tilt);
  for (let i = 0; i < light.length; i++) {
    const x = (((i % size) + 0.5) * 2) / size - 1,
      y = ((Math.floor(i / size) + 0.5) * 2) / size - 1;
    // Bake the circular silhouette into the pixels, independent of CSS compositing.
    const radius = Math.hypot(x, y);
    image.data[i * 4 + 3] = 255 * Math.min(1, 0.5 + ((1 - radius) * size) / 2);
    if (!image.data[i * 4 + 3]) continue;
    const z = Math.sqrt(Math.max(0, 1 - x * x - y * y));
    longitude[i] = (seed % width) + Math.round((Math.atan2(x * cos - y * sin, z) * width) / (2 * Math.PI));
    latitude[i] = Math.round(256 + Math.asin(x * sin + y * cos) * 134 + z * 32);
    light[i] = 0.55 * z - 0.46 * x - 0.73 * y;
    rim[i] = Math.pow(1 - z, 3);
  }
  const stops = ["#100b36", ...colors.slice().reverse(), "#fffefa"].map((hex) => parseInt(hex.slice(1), 16));
  const palette = new Uint8ClampedArray(256 * 3);
  for (let i = 0; i < 256; i++) {
    const t = (i * 5) / 256,
      j = Math.floor(t);
    for (let k = 0; k < 3; k++) {
      const shift = 16 - 8 * k;
      const a = (stops[j] >> shift) & 255,
        b = (stops[j + 1] >> shift) & 255;
      palette[i * 3 + k] = a + (b - a) * (t - j);
    }
  }
  return { colors, image, longitude, latitude, light, rim, palette };
}

export function paintOrb(canvas: HTMLCanvasElement, colors: string[], time: number, energy: number) {
  clouds ??= atmosphere();
  let globe = cache.get(canvas);
  if (globe?.colors !== colors) {
    globe = project(canvas, colors);
    cache.set(canvas, globe);
  }
  const { image, longitude, latitude, light, rim, palette } = globe;
  const pixels = image.data;
  const drift = Math.round(time * 29);
  const rows = new Int32Array(height);
  for (let y = 0; y < height; y++) {
    rows[y] = drift + Math.round((12 + energy * 14) * Math.sin(y * 0.043 + time * 0.8));
  }
  for (let i = 0; i < light.length; i++) {
    if (!pixels[i * 4 + 3]) continue;
    const y = latitude[i];
    const x = (longitude[i] + rows[y]) & 1023;
    const cloud = clouds[y * width + x];
    const value = cloud * 0.74 + 0.08 + light[i] * 0.32 + energy * (0.07 + cloud * 0.09);
    const index = Math.max(0, Math.min(255, Math.round(value * 255))) * 3;
    const glow = rim[i] * (0.52 + energy * 0.4);
    for (let k = 0; k < 3; k++) {
      const color = palette[index + k];
      pixels[i * 4 + k] = color + (255 - color) * glow;
    }
  }
  canvas.getContext("2d")!.putImageData(image, 0, 0);
}
