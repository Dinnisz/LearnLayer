// The figure's values and how they are read, apart from the compilers: the figure modules import this, never
// premadeFigure.ts, so loading one of them first cannot meet the compilers half-initialised (a cycle through
// animated.ts that left `vectorTheoremFigures` uninitialised when the answer check loaded first, 2026-11-27).

import { swiftDouble } from "./illustration";
import { parseDouble } from "./illustrationTemplate";

export type PremadeValue = string | number | boolean | PremadeValue[] | { [key: string]: PremadeValue };

export interface PremadeFigure {
  type: string;
  params: Record<string, PremadeValue>;
}

export const isObject = (value: unknown): value is Record<string, PremadeValue> =>
  typeof value === "object" && value !== null && !Array.isArray(value);

export const Premade = {
  string(value: PremadeValue | undefined): string | null {
    if (typeof value === "string") return value;
    if (typeof value === "number") return swiftDouble(value);
    return null;
  },
  number(value: PremadeValue | undefined): number | null {
    if (typeof value === "number") return value;
    if (typeof value === "string") return parseDouble(value.replace(/,/g, "."));
    return null;
  },
  bool(value: PremadeValue | undefined): boolean | null {
    return typeof value === "boolean" ? value : null;
  },
  array(value: PremadeValue | undefined): PremadeValue[] | null {
    return Array.isArray(value) ? value : null;
  },
  object(value: PremadeValue | undefined): Record<string, PremadeValue> | null {
    return isObject(value) ? value : null;
  },
};
