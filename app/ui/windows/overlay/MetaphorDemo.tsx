import * as T from "three";
import { useEffect, useRef } from "react";
import * as props from "@core/metaphors/props";
import { scene } from "@core/metaphors/sceneKit";
import { translatorFor } from "@core/i18n";
import { objects, lit } from "../../metaphors/sceneObjects";
const q = new URLSearchParams(location.search);
const t = translatorFor(q.get("lang") === "en" ? "en" : "pt-PT", "windows");
const entries = Object.entries(props);
function Gallery() {
  const canvas = useRef<HTMLCanvasElement>(null);
  useEffect(() => {
    const element = canvas.current!;
    const renderer = new T.WebGLRenderer({ canvas: element, alpha: true, antialias: true });
    const camera = new T.OrthographicCamera(0, 32, 24, 0, 0.1, 30);
    camera.position.z = 8;
    const root = lit();
    renderer.setSize(1600, 1200, false);
    const cleanup: (() => void)[] = [];
    entries.forEach(([, create], i) => {
      const x = (i % 10) * 160,
        y = 1200 - (Math.floor(i / 10) + 1) * 200 + 49;
      const model = objects(scene(create()), q.has("contrast"));
      model.group.rotation.set(0.35, Number(q.get("yaw") ?? -0.55), 0);
      root.add(model.group);
      model.group.position.set((x + 80) / 50, (y + 66) / 50, 0);
      cleanup.push(model.dispose);
    });
    renderer.render(root, camera);
    cleanup.forEach((f) => f());
    element.dataset.ready = "1";
    return () => renderer.dispose();
  }, []);
  return (
    <div style={{ position: "relative", width: "100vw", height: "75vw", background: "#101114", color: "white" }}>
      <canvas ref={canvas} aria-label={t("metaphor.props")} style={{ width: "100%", height: "100%" }} />
      <div
        style={{
          position: "absolute",
          inset: 0,
          display: "grid",
          gridTemplateColumns: "repeat(10,1fr)",
          gridAutoRows: "12.5vw",
        }}
      >
        {entries.map(([key]) => (
          <div
            key={key}
            style={{ textAlign: "center", fontSize: "1vw", paddingTop: "9.5vw", borderBottom: "1px solid #ffffff20" }}
          >
            {t(`metaphor.props.${key}`)}
          </div>
        ))}
      </div>
    </div>
  );
}
export function MetaphorDemo() {
  return <Gallery />;
}
