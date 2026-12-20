import * as T from "three";
import { SYSTEM_BLUE_DARK } from "../styles/accent";
import type { Look, MetaphorScene, ScenePrimitive, Point } from "@core/metaphors/types";
export const vector = (p: Point) => new T.Vector3(...p);
export function geometry(p: ScenePrimitive) {
  switch (p.kind) {
    case "box":
      return new T.BoxGeometry(...p.size);
    case "sphere":
      return new T.SphereGeometry(p.radius, 24, 16);
    case "cylinder":
      return new T.CylinderGeometry(p.radiusTop, p.radiusBottom, p.height, 32, 1, p.open);
    case "torus":
      return new T.TorusGeometry(p.radius, p.tube, 8, 32);
    case "tube":
      return new T.TubeGeometry(new T.CatmullRomCurve3(p.path.map(vector)), 48, p.radius, 8);
    case "particles":
      return new T.IcosahedronGeometry(0.052);
    case "surface": {
      const [x0, x1, z0, z1] = p.extent;
      const h = p.heights.length,
        w = p.heights[0].length;
      const g = new T.PlaneGeometry(x1 - x0, z1 - z0, w - 1, h - 1);
      g.rotateX(-Math.PI / 2).translate((x0 + x1) / 2, 0, (z1 + z0) / 2);
      p.heights.flat().forEach((v, i) => g.attributes.position.setY(i, v));
      g.computeVertexNormals();
      return g;
    }
    case "arrow": {
      const a = vector(p.from),
        b = vector(p.to),
        axis = b.clone().sub(a);
      const len = axis.length(),
        neck = Math.max(0.01, len - 0.23);
      return new T.LatheGeometry(
        [
          [0, 0],
          [0.042, 0],
          [0.042, neck],
          [0.135, neck],
          [0, len],
        ].map(([x, y]) => new T.Vector2(x, y)),
        8,
      )
        .applyQuaternion(new T.Quaternion().setFromUnitVectors(new T.Vector3(0, 1, 0), axis.normalize()))
        .translate(a.x, a.y, a.z);
    }
    case "liquid":
      return new T.CylinderGeometry(0.7, 0.7, p.level, 32);
    case "gauge":
      return new T.CylinderGeometry(0.6, 0.6, 0.1, 32).rotateX(Math.PI / 2);
    case "label":
      return new T.BufferGeometry();
  }
}
export function objects(scene: MetaphorScene, contrast = false) {
  const materials = new Map<Look, T.Material>();
  const group = new T.Group();
  const edges = new T.LineBasicMaterial({ color: 0xffffff, transparent: true, opacity: contrast ? 1 : 0.35 });
  const opacity = { structure: 0.55, faint: 0.22, accent: 1, accentFaint: 0.55, line: 0.7, accentLine: 1 };
  for (const { primitive: p, position, rotation, id, look } of scene.parts) {
    if (p.kind === "label") continue;
    let mat = materials.get(look);
    if (!mat) {
      const alpha = contrast ? (look === "faint" ? 0.55 : look === "structure" ? 0.9 : 1) : opacity[look];
      const Material =
        look === "accent" || look.toLowerCase().includes("line") ? T.MeshBasicMaterial : T.MeshLambertMaterial;
      mat = new Material({
        color: look.startsWith("accent") ? SYSTEM_BLUE_DARK : 0xffffff,
        transparent: alpha < 1,
        opacity: alpha,
        depthWrite: alpha === 1,
        side: T.DoubleSide,
      });
      mat.forceSinglePass = true;
      materials.set(look, mat);
    }
    const g = geometry(p);
    const mesh = p.kind === "particles" ? new T.InstancedMesh(g, mat, p.count) : new T.Mesh(g, mat);
    mesh.position.set(...position);
    if (rotation) mesh.rotation.set(...rotation);
    mesh.name = id;
    if ((p.kind === "box" || p.kind === "cylinder") && look !== "accent" && scene.parts.length < 29) {
      const outline = new T.LineSegments(new T.EdgesGeometry(g, 24), edges);
      outline.name = id;
      mesh.add(outline);
    }
    group.add(mesh);
  }
  function dispose() {
    group.traverse((m) => {
      if (m instanceof T.Mesh || m instanceof T.LineSegments) m.geometry.dispose();
      if (m instanceof T.InstancedMesh) m.dispose();
    });
    for (const mat of materials.values()) mat.dispose();
    edges.dispose();
    group.clear();
  }
  return { group, dispose };
}
export function lit() {
  const scene = new T.Scene(),
    sun = new T.DirectionalLight(0xffffff, 1.6);
  sun.position.set(4, 7, 5);
  scene.add(new T.AmbientLight(0xffffff, 1.4), sun);
  return scene;
}
