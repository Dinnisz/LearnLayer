// Port of VectorFigure.Theme, VectorFigure.paint and VectorFigure.isAccent (LearnLayer/Problems/VectorFigure.swift @ ref
// 2026-11-04): the page's colours on the app's dark ground. Dark ink becomes the ink (white), anything saturated the
// nearest hue of a small palette (red, orange, green, blue, purple), and paper nothing: a red wire stays red, a blue
// curve blue, and there is no white plate.
//
// The Mac redraws the page's paths with these colours. On Windows pdf.js draws the page (from the same paths), on a
// transparent canvas, and `recolour` maps its pixels with the same rules: each pixel's colour is the colour the page
// printed there (its coverage is the alpha), so the rule for a stroke applies to it. What pdf.js can't say per pixel is
// whether paint was a fill and how big: a grey between dark ink and paper fades from the half ink of a grey stroke to
// the faint tint of a light fill (see docs/DECISOES.md).

export interface PageColor {
  r: number;
  g: number;
  b: number;
}

/** A colour of the palette, 0–255 per channel, and how opaque it is (0–1). */
export interface InkPaint {
  r: number;
  g: number;
  b: number;
  alpha: number;
}

export interface InkTheme {
  ink: PageColor;
  accent: PageColor;
  red: PageColor;
  orange: PageColor;
  green: PageColor;
  purple: PageColor;
}

const hex = (value: string): PageColor => {
  const digits = /^#?([0-9a-f]{6})$/iu.exec(value.trim())?.[1] ?? "0a74e0";
  const [r, g, b] = [0, 2, 4].map((at) => parseInt(digits.slice(at, at + 2), 16));
  return { r: r!, g: g!, b: b! };
};

export const InkThemes = {
  /** The stage's: white ink, the system blue, and the system's other hues as they are on a dark ground. */
  dark(accent = "#0a74e0"): InkTheme {
    return {
      ink: { r: 255, g: 255, b: 255 },
      accent: hex(accent),
      red: hex("#ff453a"),
      orange: hex("#ff9f0a"),
      green: hex("#30d158"),
      purple: hex("#bf5af2"),
    };
  },
  hex,
};

const luminanceOf = (c: PageColor) => 0.299 * c.r + 0.587 * c.g + 0.114 * c.b;
const saturationOf = (c: PageColor) => Math.max(c.r, c.g, c.b) - Math.min(c.r, c.g, c.b);

/** The hue of a colour in degrees (0–360), as NSColor's `getHue` gives it. */
function hueOf(c: PageColor): number {
  const max = Math.max(c.r, c.g, c.b);
  const min = Math.min(c.r, c.g, c.b);
  const delta = max - min;
  if (delta === 0) return 0;
  let hue: number;
  if (max === c.r) hue = ((c.g - c.b) / delta) % 6;
  else if (max === c.g) hue = (c.b - c.r) / delta + 2;
  else hue = (c.r - c.g) / delta + 4;
  hue *= 60;
  return hue < 0 ? hue + 360 : hue;
}

const paint = (color: PageColor, alpha: number): InkPaint => ({ ...color, alpha });

/** How far apart two page colours of one hue are (components 0–1) before they mean two things: two series of a chart. */
const apart = 0.3;
/** The least a colour covers to be one of them: pixels, and its share of its hue's. An edge's blend is neither. */
const leastPixels = 40;
const leastShare = 0.04;

const distance = (a: PageColor, b: PageColor) => Math.hypot(a.r - b.r, a.g - b.g, a.b - b.b);
/** `color` (0–255) a little darker (`step` 0) to a little lighter (`step` 1): white letters on it stay readable. */
const shadeOf = (color: PageColor, step: number): PageColor => {
  const along = -0.25 + 0.65 * step;
  const towards = (value: number) => Math.round(along < 0 ? value * (1 + along) : value + (255 - value) * along);
  return { r: towards(color.r), g: towards(color.g), b: towards(color.b) };
};
const colourOf = (key: number): PageColor => ({
  r: ((key >> 16) & 255) / 255,
  g: ((key >> 8) & 255) / 255,
  b: (key & 255) / 255,
});

export const PageInk = {
  /** The palette colour nearest in hue to a saturated page colour (components 0–1). */
  tint(color: PageColor, theme: InkTheme): PageColor {
    const degrees = hueOf(color);
    if (degrees < 18 || degrees >= 335) return theme.red;
    if (degrees < 70) return theme.orange;
    if (degrees < 170) return theme.green;
    if (degrees < 255) return theme.accent;
    return theme.purple;
  },

  isAccent(color: PageColor): boolean {
    return saturationOf(color) > 0.35;
  },

  /**
   * The theme's colour for a page colour (components 0–1), or null where the paper's colour would have been (the app
   * draws no background). `share` is the part of the figure a fill covers.
   */
  paint(color: PageColor, filled: boolean, share: number, theme: InkTheme): InkPaint | null {
    const luminance = luminanceOf(color);
    const saturation = saturationOf(color);
    if (luminance > 0.93 && saturation < 0.15) return null;
    if (saturation > 0.35) return paint(PageInk.tint(color, theme), filled ? 0.28 : 1);
    if (filled) {
      // Small solid marks (arrowheads, junction dots) are ink; big areas only a tint.
      if (luminance < 0.35) return paint(theme.ink, share < 0.04 ? 1 : 0.16);
      return paint(theme.ink, 0.12);
    }
    return paint(theme.ink, luminance < 0.4 ? 1 : 0.5);
  },

  /**
   * The paint for one pixel pdf.js drew (components 0–1): a stroke's (`paint` with `filled: false`), except that a grey
   * lighter than the stroke's half ink fades towards a light fill's tint, since a pixel doesn't say which it was.
   */
  pixel(color: PageColor, theme: InkTheme): InkPaint | null {
    const luminance = luminanceOf(color);
    const saturation = saturationOf(color);
    if (luminance > 0.93 && saturation < 0.15) return null;
    if (saturation > 0.35) return paint(PageInk.tint(color, theme), 1);
    if (luminance < 0.4) return paint(theme.ink, 1);
    const along = Math.min(1, (luminance - 0.4) / (0.93 - 0.4));
    return paint(theme.ink, 0.5 + (0.12 - 0.5) * along);
  },

  /**
   * The shades of the palette's hues that a figure needs: one hue used for two page colours, such as the dark and the
   * light blue bars of Geografia A 2026 figure 1A, would show two series as one (Dinis, 2026-12-31). The darkest page
   * colour gets a darker shade of the palette's, the lightest a lighter one. A hue with one page colour is not listed.
   */
  shades(data: Uint8ClampedArray, theme: InkTheme): Map<PageColor, { page: PageColor; shade: PageColor }[]> {
    const counts = new Map<number, number>();
    for (let at = 0; at + 3 < data.length; at += 4) {
      if (data[at + 3]! < 255) continue;
      const key = (data[at]! << 16) | (data[at + 1]! << 8) | data[at + 2]!;
      counts.set(key, (counts.get(key) ?? 0) + 1);
    }
    const hues = new Map<PageColor, { page: PageColor; count: number }[]>();
    for (const [key, count] of counts) {
      const page = colourOf(key);
      if (!PageInk.isAccent(page)) continue;
      const tint = PageInk.tint(page, theme);
      hues.set(tint, [...(hues.get(tint) ?? []), { page, count }]);
    }
    const shades = new Map<PageColor, { page: PageColor; shade: PageColor }[]>();
    for (const [tint, colours] of hues) {
      const total = colours.reduce((sum, { count }) => sum + count, 0);
      const kept: PageColor[] = [];
      for (const { page, count } of colours.sort((a, b) => b.count - a.count)) {
        if (count < leastPixels || count < total * leastShare || kept.length === 3) break;
        if (kept.every((other) => distance(other, page) > apart)) kept.push(page);
      }
      if (kept.length < 2) continue;
      kept.sort((a, b) => luminanceOf(a) - luminanceOf(b));
      shades.set(
        tint,
        kept.map((page, index) => ({ page, shade: shadeOf(tint, index / (kept.length - 1)) })),
      );
    }
    return shades;
  },

  /** Maps the pixels of a canvas pdf.js drew on a transparent ground (RGBA, not premultiplied), in place. */
  recolour(data: Uint8ClampedArray, theme: InkTheme): void {
    const known = new Map<number, InkPaint | null>();
    const shades = PageInk.shades(data, theme);
    for (let at = 0; at + 3 < data.length; at += 4) {
      const alpha = data[at + 3]!;
      if (alpha === 0) continue;
      const key = (data[at]! << 16) | (data[at + 1]! << 8) | data[at + 2]!;
      let found = known.get(key);
      if (found === undefined) {
        const page = colourOf(key);
        found = PageInk.pixel(page, theme);
        const own = found && PageInk.isAccent(page) ? shades.get(PageInk.tint(page, theme)) : undefined;
        if (own)
          found = paint(own.reduce((a, b) => (distance(b.page, page) < distance(a.page, page) ? b : a)).shade, 1);
        known.set(key, found);
      }
      if (!found) {
        data[at + 3] = 0;
        continue;
      }
      data[at] = found.r;
      data[at + 1] = found.g;
      data[at + 2] = found.b;
      data[at + 3] = Math.round(alpha * found.alpha);
    }
  },

  /**
   * A picture of the screen (opaque, the paper painted in) in the stage's ink, as the Mac's white-ink image: the paper
   * clear, grey and black text white with the darkness as its coverage (so anti-aliased edges stay smooth), coloured
   * ink in the palette. False, and the picture untouched, when it is not dark ink on light paper (a dark page).
   */
  recolourPicture(data: Uint8ClampedArray, theme: InkTheme): boolean {
    let light = 0;
    let pixels = 0;
    for (let at = 0; at + 3 < data.length; at += 16) {
      pixels += 1;
      if (luminanceOf({ r: data[at]! / 255, g: data[at + 1]! / 255, b: data[at + 2]! / 255 }) > 0.6) light += 1;
    }
    if (pixels === 0 || light / pixels < 0.5) return false;
    for (let at = 0; at + 3 < data.length; at += 4) {
      const color = { r: data[at]! / 255, g: data[at + 1]! / 255, b: data[at + 2]! / 255 };
      const luminance = luminanceOf(color);
      const coverage = Math.min(1, Math.max(0, (0.93 - luminance) / (0.93 - 0.3)));
      if (coverage === 0) {
        data[at + 3] = 0;
        continue;
      }
      const ink = saturationOf(color) > 0.35 ? PageInk.tint(color, theme) : theme.ink;
      data[at] = ink.r;
      data[at + 1] = ink.g;
      data[at + 2] = ink.b;
      data[at + 3] = Math.round(data[at + 3]! * coverage);
    }
    return true;
  },
};
