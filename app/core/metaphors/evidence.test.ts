import { it, expect } from "vitest";
import calculus from "./fixtures/calculo.json";
import general from "./fixtures/geral.json";
import { MetaphorSelector } from "./selection";
import { MetaphorCatalog } from "./catalog";
import { review } from "./metaphorLesson";
import { law } from "./evidence";
const ids = [
  "zoom-lens-tangent",
  "speedometer-odometer",
  "car-prediction-taylor",
  "water-circuit",
  "water-circuit",
  "restaurant-queue",
  "restaurant-queue",
  "bucket-rate",
  "bucket-rate",
  "vending-machine-photoelectric",
  "coin-flip-decay",
  "balloons-vsepr",
  "energy-stairs",
  "ice-skaters-push",
  "market-stalls",
];
// Text as extracted by pdfPages, including detached exponents and indices.
for (const [i, questionText] of [...calculus, ...general.slice(0, 12)].entries())
  it("grounds PDF " + i + " " + ids[i], () => {
    const id = ids[i],
      metaphors = MetaphorSelector.candidates({ question: questionText });
    expect(metaphors.map((c) => c.id)).toContain(id);
    const work = i === 5 ? "Saem A e B. Fica C." : i === 6 ? "Saem 7, 5 e 3." : "";
    const info = review({ questionText, work, language: "pt", metaphors }, { id });
    expect(info.level, JSON.stringify(info)).toBe("R0");
    const state = info.state!,
      s = MetaphorCatalog.byId(id)!;
    const inputs = Object.fromEntries(info.declaration.bindings.map((b) => [b.param, b.value!]));
    if (s.tier === "Q")
      for (const [k, n] of Object.entries(
        s.derive({ ...inputs, ...(state.values.hc ? { hc: state.values.hc } : {}) }, state.variant),
      ))
        expect(state.values[k]).toBeCloseTo(n!);
  });
it("recognises exact laws", () => {
  expect(law("g(x)=e*x")).toBeNull();
  expect(law("f(x)=x².")).toBe("square");
  expect(law("f(x)=x^2")).toBe("square");
  expect(law("f(x)=x²+x")).toBeNull();
  expect(law("s(t) = 5t²")).toBe("quadraticPosition");
  expect(law("g(x) = eˣ")).toBe("exp");
  expect(law("g(x) = e^x")).toBe("exp");
});
it.each(["[1, 3]", "entre 0 e 4 s"])("binds times in %s", (interval) => {
  const questionText = "Velocidade instantânea v(t) = 2t, em m/s, " + interval;
  const r = review(
    { questionText, work: null, language: "pt", metaphors: MetaphorSelector.candidates({ question: questionText }) },
    { id: "speedometer-odometer" },
  );
  expect(r.level).toBe("R0");
  expect([r.state?.values.a, r.state?.values.b]).toEqual(interval.match(/\d+/g)?.map(Number));
});
it("cannot use a substring of a different molecule", () => {
  const questionText = general[8].replace("NH\n3", "NH3OH");
  const info = review(
    { questionText, work: "", language: "pt", metaphors: MetaphorSelector.candidates({ question: questionText }) },
    { id: "balloons-vsepr", variant: "NH3" },
  );
  expect(info.level).not.toBe("R0");
});
