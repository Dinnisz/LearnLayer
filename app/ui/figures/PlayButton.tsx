// The play button of a figure that moves (Dinis, 2026-12-08): the motion plays once and rests on its finished picture,
// and this plays it again. A triangle before the first play (reduced motion), a circling arrow after it.

import type { CSSProperties } from "react";
import { useT } from "../i18n";
import "./figures.css";

export function PlayButton({
  again,
  onPlay,
  className = "",
  style,
}: {
  again: boolean;
  onPlay: () => void;
  className?: string;
  style?: CSSProperties;
}) {
  const t = useT();
  const label = again ? t("Replay the animation") : t("Play the animation");
  return (
    <button
      type="button"
      className={`figure-play ${className}`.trim()}
      style={style}
      // A press here is not the start of a turn of the figure.
      onPointerDown={(event) => event.stopPropagation()}
      onMouseDown={(event) => event.stopPropagation()}
      onClick={(event) => {
        event.stopPropagation();
        onPlay();
      }}
      aria-label={label}
      title={label}
    >
      {again ? (
        <svg width="14" height="14" viewBox="0 0 16 16" aria-hidden="true">
          <path d="M13 8a5 5 0 1 1-1.6-3.7" fill="none" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" />
          <path
            d="M12.6 1.6v3.2H9.4"
            fill="none"
            stroke="currentColor"
            strokeWidth="1.6"
            strokeLinecap="round"
            strokeLinejoin="round"
          />
        </svg>
      ) : (
        <svg width="14" height="14" viewBox="0 0 16 16" aria-hidden="true">
          <path d="M5 3.2v9.6L12.6 8z" fill="currentColor" />
        </svg>
      )}
    </button>
  );
}
