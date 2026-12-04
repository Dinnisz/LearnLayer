import { useEffect, useState } from "react";
import { AnimatedMascot } from "../../components/Mascot";
import { awardCorrect, emptyProgress, localDay } from "@core/voice/studyRewards";
import type { MascotTransient } from "@core/voice/mascotMotion";
export function RewardDemo() {
  const [answer, setAnswer] = useState(""),
    [cue, setCue] = useState<MascotTransient | null>(null),
    [reading, setReading] = useState(false),
    [event, setEvent] = useState("correct");
  useEffect(() => {
    if (!cue) return;
    const timer = setTimeout(() => setCue(null), 1350);
    return () => clearTimeout(timer);
  }, [cue]);
  const submit = () => {
    if (reading) return;
    if (answer.trim() !== "4") {
      setCue("wrong");
      return;
    }
    const progress = {
      ...emptyProgress(),
      correct: event === "levelUp" ? 9 : 0,
      streak: event === "streak" ? 2 : 0,
      day: event === "streak" ? localDay(new Date()) - 1 : null,
    };
    setCue(awardCorrect(progress, "fixture", new Date(), false).reward);
  };
  return (
    <section>
      <h2>Resolve 2x + 3 = 11.</h2>
      <p>Feedback local depois de verificar a resposta.</p>
      <div style={{ display: "flex", gap: 32, justifyContent: "center", padding: 36 }}>
        {(["thinking", "speaking", "wrong", "correct"] as const).map((state) => (
          <div key={state} style={{ textAlign: "center" }}>
            <AnimatedMascot
              size={90}
              level={0.4}
              speaking={state === "speaking"}
              presence={state === "thinking" ? "thinking" : state === "speaking" ? "speaking" : "idle"}
              transient={state === "wrong" ? "wrong" : state === "correct" ? "levelUp" : null}
            />
            <p>{{ thinking: "A pensar", speaking: "A explicar", wrong: "Preocupado", correct: "A celebrar" }[state]}</p>
          </div>
        ))}
      </div>
      <label>
        Cenário de teste{" "}
        <select value={event} onChange={(e) => setEvent(e.target.value)}>
          <option value="correct">Resposta certa</option>
          <option value="streak">Novo dia de estudo</option>
          <option value="levelUp">Décima resposta certa</option>
        </select>
      </label>
      <p>
        <label>
          x = <input aria-label="Resposta" value={answer} onChange={(e) => setAnswer(e.target.value)} />
        </label>{" "}
        <button onClick={submit}>Verificar</button>
      </p>
      <div style={{ padding: 48, textAlign: "center", minHeight: 160 }}>
        <AnimatedMascot key={cue ?? "idle"} size={120} level={0} speaking={false} transient={reading ? null : cue} />
        <p role="status">
          {cue === "correct"
            ? "Resposta certa!"
            : cue === "streak"
              ? "3 dias seguidos!"
              : cue === "levelUp"
                ? "Nível 2!"
                : cue === "wrong"
                  ? "Vamos tentar outra vez."
                  : ""}
        </p>
      </div>
      <label>
        <input
          type="checkbox"
          checked={reading}
          onChange={(e) => {
            setReading(e.target.checked);
            setCue(null);
          }}
        />
        Ler a resolução (sem partículas)
      </label>
      {reading && <p>Subtrai 3: 2x = 8. Divide por 2: x = 4.</p>}
    </section>
  );
}
