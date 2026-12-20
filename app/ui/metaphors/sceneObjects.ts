import { RoundedBoxGeometry } from "three/examples/jsm/geometries/RoundedBoxGeometry.js";
import { personGeometry } from "./person";
import { contact } from "./studio";
export { lit } from "./studio";
import * as T from "three";
import { SYSTEM_BLUE_DARK } from "../styles/accent";
import type { Look, MetaphorScene, ScenePrimitive, Point } from "@core/metaphors/types";
export const vector = (p: Point) => new T.Vector3(...p);
export function geometry(p: ScenePrimitive) {
  switch (p.kind) {
    case "box":
      return new RoundedBoxGeometry(...p.size, 2, Math.min(...p.size) * 0.08);
    case "person":
      return personGeometry(p.pose);
    case "profile": {
      const g = new T.LatheGeometry(
        p.points.map(([x, y]) => new T.Vector2(x, y)),
        32,
      );
      if (p.folds) {
        const a = g.attributes.position;
        for (let i = 0; i < a.count; i++) {
          const x = a.getX(i),
            z = a.getZ(i),
            y = a.getY(i);
          const scale = 1 + (0.033 + 0.07 * Math.max(0, y)) * Math.cos(p.folds * Math.atan2(x, z) + y);
          a.setXYZ(i, x * scale, y, z * scale);
        }
        g.computeVertexNormals();
      }
      return g;
    }
    case "sphere":
      return new T.SphereGeometry(p.radius, 24, 16);
    case "cylinder": {
      const a = p.radiusBottom,
        b = p.radiusTop,
        h = p.height / 2,
        r = Math.min(a * 0.12, b * 0.12, h * 0.43);
      const profile = [
        [a - r, -h],
        [a, -h + r],
        [b, h - r],
        [b - r, h],
      ];
      if (!p.open) {
        profile.unshift([0, -h], [a - 1.15 * r, -h]);
        profile.push([b - 1.15 * r, h], [0, h]);
      }
      return new T.LatheGeometry(
        profile.map(([x, y]) => new T.Vector2(x, y)),
        32,
      );
    }
    case "torus":
      return new T.TorusGeometry(p.radius, p.tube, 8, 32);
    case "tube":
      return new T.TubeGeometry(
        new T.CatmullRomCurve3(p.path.map(vector)),
        Math.max(48, p.path.length - 1),
        p.radius,
        8,
      );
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
const opacity = {
  floor: 0.085,
  solid: 1,
  shade: 1,
  detail: 1,
  structure: 0.55,
  faint: 0.24,
  accent: 1,
  accentFaint: 0.55,
  line: 0.7,
  accentLine: 1,
};
export function objects(scene: MetaphorScene, contrast = false, focus?: string | null, reduced = false) {
  const materials = new Map<string, T.Material>();
  const group = new T.Group();
  const blue = new T.Color(SYSTEM_BLUE_DARK).multiplyScalar(contrast ? 1.6 : 1);
  const people = new Map<string, T.Object3D[]>();
  const contacts = new Map<string, T.Object3D[]>();
  const positions = new Map(scene.parts.map((p) => [p.id, p]));
  function material(look: Look, basic = false) {
    const key = look + basic;
    const cached = materials.get(key);
    if (cached) return cached;
    const alpha = contrast ? 1 : opacity[look];
    const options = {
      color: look.startsWith("accent") ? blue : look === "shade" ? 0x141414 : look === "detail" ? 0xababab : 0xeeeeee,
      transparent: alpha < 1,
      opacity: alpha,
      depthWrite: alpha === 1,
      side: T.DoubleSide,
    };
    const m = basic
      ? new T.MeshBasicMaterial({ ...options, toneMapped: false })
      : new T.MeshStandardMaterial({ ...options, roughness: 0.43, metalness: 0.06 });
    m.forceSinglePass = true;
    materials.set(key, m);
    return m;
  }
  const active = (id: string) =>
    !!focus && (positions.get(id)?.detail ?? true) && (id === focus || id.startsWith(focus + "."));
  for (const { primitive: p, position, rotation, id, look } of scene.parts) {
    if (p.kind === "label") continue;
    let obj: T.Object3D;
    if (p.kind === "person") {
      obj = new T.Object3D();
      const batch = people.get(p.pose) ?? [];
      batch.push(obj);
      people.set(p.pose, batch);
    } else {
      const tone =
        active(id) && look !== "shade" && (look !== "faint" || id === focus)
          ? look === "faint"
            ? "faint"
            : "accent"
          : look;
      const mat = material(tone, p.kind === "particles" || p.kind === "arrow");
      const g =
        p.kind === "particles" && reduced
          ? geometry({ kind: "arrow", from: [0, -0.16, 0], to: [0, 0.16, 0] }).scale(0.57, 1, 0.57)
          : geometry(p);
      obj =
        p.kind === "particles"
          ? new T.InstancedMesh(g, mat, reduced ? Math.min(4, Math.ceil(p.count / 8)) : p.count)
          : new T.Mesh(g, mat);
    }
    obj.position.set(...position);
    if (rotation) obj.rotation.set(...rotation);
    obj.name = id;
    group.add(obj);
    if (p.kind !== "particles") {
      const key = p.kind === "person" ? id : id.split(".")[0];
      const list = contacts.get(key) ?? [];
      list.push(obj);
      contacts.set(key, list);
    }
  }
  const batches: Array<() => void> = [];
  const effects = new T.Group();
  effects.name = "effects";
  group.add(effects);
  for (const items of people.values()) {
    const mesh = new T.InstancedMesh(
      geometry(positions.get(items[0].name)!.primitive),
      material("solid"),
      items.length,
    );
    mesh.name = items[0].name;
    mesh.frustumCulled = false;
    effects.add(mesh);
    batches.push(() => {
      items.forEach((obj, i) => {
        const p = positions.get(obj.name)!;
        if (p.primitive.kind !== "person") return;
        const { width, height } = p.primitive;
        const scale = new T.Vector3(width, height, width).multiply(obj.scale);
        if (!obj.visible) scale.setScalar(0);
        mesh.setMatrixAt(i, new T.Matrix4().compose(obj.position, obj.quaternion, scale));
        mesh.setColorAt(i, active(p.id) || p.look === "accent" ? blue : new T.Color(0xffffff));
      });
      mesh.instanceMatrix.needsUpdate = true;
      if (mesh.instanceColor) mesh.instanceColor.needsUpdate = true;
    });
  }
  const shadowMat = new T.MeshBasicMaterial({ map: contact, transparent: true, depthWrite: false, toneMapped: false });
  materials.set("contact", shadowMat);
  const shadows = new T.InstancedMesh(new T.PlaneGeometry(1, 1).rotateX(-Math.PI / 2), shadowMat, contacts.size);
  shadows.name = scene.parts[0]?.id ?? "";
  shadows.frustumCulled = false;
  effects.add(shadows);
  let index = 0;
  for (const list of contacts.values()) {
    const initial = list[0].position.clone();
    const bounds = new T.Box3();
    for (const item of list) bounds.expandByObject(item);
    const size = bounds.getSize(new T.Vector3());
    const at = bounds.getCenter(new T.Vector3());
    at.y = bounds.min.y - 0.012;
    if (bounds.isEmpty()) {
      at.copy(initial);
      at.y -= 0.748;
      size.set(0.55, 1, 0.6);
    }
    const slot = index++;
    batches.push(() => {
      const point = at.clone().add(list[0].position).sub(initial);
      shadows.setMatrixAt(
        slot,
        new T.Matrix4()
          .makeScale(
            ...((list[0].visible
              ? [Math.max(0.38, size.x * 1.35), 1, Math.max(size.z * 1.5, 0.57)]
              : [0, 0, 0]) as Point),
          )
          .setPosition(point),
      );
      shadows.instanceMatrix.needsUpdate = true;
    });
  }
  // An expanded back-facing shell gives a constant-width outline even on WebGL
  // implementations which clamp native line widths to one pixel.
  if (contrast) {
    const outline = new T.ShaderMaterial({
      side: T.BackSide,
      uniforms: { resolution: { value: new T.Vector2(1600, 1200) } },
      vertexShader: `
uniform vec2 resolution;
void main(){
 vec4 p=vec4(position,1.0);vec3 n=normal;
 #ifdef USE_INSTANCING
 p=instanceMatrix*p;n=mat3(instanceMatrix)*n;
 #endif
 vec4 clip=projectionMatrix*modelViewMatrix*p;
 vec2 dir=(normalMatrix*n).xy;
 clip.xy+=3.0*dir/max(length(dir),0.00001)*clip.w/resolution;
 gl_Position=clip;
}`,
      fragmentShader: "void main(){gl_FragColor=vec4(1.0);}",
    });
    materials.set("edge", outline);
    for (const m of [...group.children, ...effects.children]) {
      if (!(m instanceof T.Mesh) || m === shadows || positions.get(m.name)?.primitive.kind === "particles") continue;
      const border =
        m instanceof T.InstancedMesh
          ? new T.InstancedMesh(m.geometry, outline, m.count)
          : new T.Mesh(m.geometry, outline);
      if (border instanceof T.InstancedMesh && m instanceof T.InstancedMesh) border.instanceMatrix = m.instanceMatrix;
      border.name = m.name;
      border.onBeforeRender = (renderer) => {
        renderer.getSize(outline.uniforms.resolution.value);
      };
      m.add(border);
    }
  }
  function sync() {
    batches.forEach((f) => f());
  }
  sync();
  function dispose() {
    const resources = new Set<T.BufferGeometry>();
    group.traverse((m) => {
      if (m instanceof T.Mesh) resources.add(m.geometry);
      if (m instanceof T.InstancedMesh) m.dispose();
    });
    for (const g of resources) g.dispose();
    for (const mat of materials.values()) mat.dispose();
    group.clear();
  }
  return { group, dispose, sync };
}
