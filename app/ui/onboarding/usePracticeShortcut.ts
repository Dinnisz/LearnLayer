import { useEffect, useState } from "react";
import { usePlatformName } from "../i18n";
import { onOptionClickInWindow } from "../native";

/** Only the rehearsal card intercepts the shortcut. macOS can forward the click from its global tap. */
export function usePracticeShortcut(enabled: boolean) {
  const mac = usePlatformName() === "macos";
  const [held, setHeld] = useState(false);
  useEffect(() => {
    if (!enabled) return;
    const reset = () => setHeld(false);
    const key = (e: KeyboardEvent) => {
      if (e.key !== "Alt") return;
      e.preventDefault();
      setHeld(e.type === "keydown");
    };
    window.addEventListener("keydown", key);
    window.addEventListener("keyup", key);
    window.addEventListener("blur", reset);
    return () => {
      window.removeEventListener("keydown", key);
      window.removeEventListener("keyup", key);
      window.removeEventListener("blur", reset);
    };
  }, [enabled]);

  useEffect(() => {
    if (!enabled || !mac) return;
    const stop = onOptionClickInWindow((x, y) => {
      const element = window.document.elementFromPoint(x, y);
      element?.dispatchEvent(
        new MouseEvent("click", { bubbles: true, cancelable: true, altKey: true, clientX: x, clientY: y }),
      );
    });
    return () => void stop.then((unlisten) => unlisten());
  }, [enabled, mac]);
  return held;
}
