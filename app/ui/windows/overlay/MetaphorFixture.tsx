import fixture from "@core/metaphors/fixtures/parallel-ohm.lesson.json";
import { validate } from "@core/metaphors/metaphorLesson";
import { MascotLessons } from "@core/lesson/mascotLesson";
import { MetaphorCatalog } from "@core/metaphors/catalog";
import { MetaphorSelector } from "@core/metaphors/selection";
import { translatorFor } from "@core/i18n";
import MetaphorCanvas from "../../metaphors/MetaphorCanvas";
export const parallelQuestion =
  "Duas resistências, R₁ = 6 Ω e R₂ = 3 Ω, estão ligadas em paralelo a uma pilha de 12 V. Determine a corrente fornecida pela pilha.";
export function fixtureLesson(level = "R0") {
  const lesson = MascotLessons.decode(JSON.stringify(fixture));
  if (level === "R2") lesson.analogy!.id = "absent";
  const ctx = {
    questionText: parallelQuestion,
    work: "Step 1: R_eq = 2 Ω\nStep 2: I = " + (level === "R1" ? 7 : 6) + " A",
    language: "pt" as const,
    metaphors: MetaphorSelector.candidates({ question: parallelQuestion }),
  };
  return { ctx, lesson: validate(ctx, lesson) };
}
export function MetaphorFixture({ level }: { level: string }) {
  const { ctx, lesson } = fixtureLesson(level);
  const { state, declaration, level: actual } = lesson.review!;
  const t = translatorFor("pt-PT", "windows");
  const spec = MetaphorCatalog.byId(declaration.id ?? "");
  return (
    <main
      style={{
        background: "#101114",
        color: "white",
        height: "100vh",
        padding: "5vh 4vw",
        display: "grid",
        gridTemplateColumns: "2fr 1fr",
        gap: "3vw",
        alignItems: "center",
      }}
    >
      <section>
        <h1>
          {t("metaphor.validation")} · {actual}
        </h1>
        <div style={{ height: "59vh" }}>
          {state && spec ? (
            <MetaphorCanvas
              state={state}
              spec={spec}
              focus={lesson.beats[1].scene?.part}
              action="open"
              progress={1}
              t={t}
            />
          ) : (
            <h2 data-ready="spoken" style={{ padding: "24vh 0", textAlign: "center" }}>
              {t("metaphor.spoken")}
            </h2>
          )}
        </div>
        <p style={{ fontSize: 24, lineHeight: 1.45 }}>{lesson.beats[1].say}</p>
      </section>
      <aside style={{ borderLeft: "1px solid #fff4", paddingLeft: "2vw", fontSize: 22, lineHeight: 1.45 }}>
        <p>{ctx.questionText}</p>
        <pre>{ctx.work}</pre>
        <pre style={{ fontSize: 17 }}>
          {JSON.stringify(
            {
              id: level === "R2" ? "absent" : declaration.id,
              variant: declaration.variant,
              bindings: declaration.bindings.map((b) => b.symbol + " → " + b.param),
              scene: lesson.beats[1].scene,
            },
            null,
            2,
          )}
        </pre>
        <strong>{t("metaphor.limit")}</strong>
        <p>{lesson.beats[2].say}</p>
      </aside>
    </main>
  );
}
