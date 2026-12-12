// A voice drawn as the landing page draws it: a planet whose clouds flow and swell with the voice (voiceOrb.ts).

import { useEffect, useRef } from "react";
import { paintOrb } from "./voiceOrb";

export function VoicePlanet({
  colors,
  resolution,
  time = 0,
  energy = 0,
  className,
}: {
  colors: string[];
  /** The canvas's side in pixels: the planet is drawn pixel by pixel, so the smaller the cheaper. */
  resolution: number;
  time?: number;
  energy?: number;
  className?: string;
}) {
  const canvas = useRef<HTMLCanvasElement>(null);
  useEffect(() => {
    if (canvas.current) paintOrb(canvas.current, colors, time, energy);
  }, [colors, time, energy]);
  return (
    <canvas
      ref={canvas}
      className={className ? `voice-planet ${className}` : "voice-planet"}
      width={resolution}
      height={resolution}
      aria-hidden="true"
    />
  );
}
