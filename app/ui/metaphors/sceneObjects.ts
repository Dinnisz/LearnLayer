import { quiet, thinned } from "./quiet";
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
export function objects(
  scene: MetaphorScene,
  contrast = false,
  focus?: string | null,
  reduced = false,
  specId = "",
  present?: (id: string) => boolean,
) {
  const materials = new Map<string, T.Material>();
  const group = new T.Group();
  const blue = new T.Color(SYSTEM_BLUE_DARK).multiplyScalar(contrast ? 1.6 : 1);
  // Restraint: while one part is in focus, the other blue parts rest in a pale tint of the same blue, so the one
  // full blue on the stage is the part being talked about (high contrast keeps every blue full).
  const rest = new T.Color(SYSTEM_BLUE_DARK).lerp(new T.Color(0xdde3ea), 0.62);
  const resting = (id: string) => (!!focus || quiet.blueOnlyOnFocus) && !contrast && !active(id);
  const people = new Map<string, T.Object3D[]>();
  const contacts = new Map<string, T.Object3D[]>();
  const positions = new Map(scene.parts.map((p) => [p.id, p]));
  function material(look: Look, basic = false, id = "") {
    const calm = id.startsWith("~");
    const key = look + basic + id;
    const cached = materials.get(key);
    if (cached) return cached;
    const alpha = contrast ? 1 : opacity[look];
    const options = {
      color: look.startsWith("accent")
        ? calm
          ? rest
          : blue
        : look === "shade" || (look === "floor" && contrast)
          ? 0x141414
          : look === "detail"
            ? 0xababab
            : 0xeeeeee,
      transparent: alpha < 1,
      opacity: alpha,
      depthWrite: alpha === 1,
      side: T.DoubleSide,
    };
    const m = basic
      ? new T.MeshBasicMaterial({ ...options, toneMapped: false })
      : // A soft clear coat over a satin base: one calm highlight on each piece, like a well-lit product shot.
        new T.MeshPhysicalMaterial({
          ...options,
          roughness: 0.4,
          metalness: 0.04,
          clearcoat: look.startsWith("accent") || look === "solid" ? 0.35 : 0,
          clearcoatRoughness: 0.3,
        });
    // Estimate silhouette distance in screen pixels inside the same material pass.
    // Avoid cloning every mesh (and every instance) to draw the contrast outline.
    if (contrast && !basic) {
      m.onBeforeCompile = (shader, renderer) => {
        shader.uniforms.outlinePixels = { value: 1.5 * renderer.getPixelRatio() };
        shader.fragmentShader =
          "uniform float outlinePixels;\n" +
          shader.fragmentShader.replace(
            "#include <colorspace_fragment>",
            `
          #include <colorspace_fragment>
          float facing=abs(dot(normal,normalize(vViewPosition)));
          float d=facing/max(fwidth(facing),0.00001);
          gl_FragColor.rgb=mix(vec3(1.),gl_FragColor.rgb,smoothstep(outlinePixels-.5,outlinePixels+.5,d));
        `,
          );
      };
    }
    m.forceSinglePass = true;
    materials.set(key, m);
    return m;
  }
  const within = (id: string) => !!focus && (id === focus || id.startsWith(focus + "."));
  // One strong blue: when the focus is a numbered set (twelve eggs, four wheels, five dolls), only its newest member
  // is blue; when the focused piece carries its own blue detail, only that detail is.
  const member = (id: string) => (focus ? /^\.[a-z]*(\d+)(\.|$)/i.exec(id.slice(focus.length))?.[1] : undefined);
  const numbers = scene.parts.map((p) => (within(p.id) ? member(p.id) : undefined)).filter((n) => n != null);
  const visible = scene.parts
    .filter((p) => within(p.id) && (!present || present(p.id)))
    .map((p) => member(p.id))
    .filter((n) => n != null);
  const newest =
    new Set(numbers).size >= 3 ? String(Math.max(...(visible.length ? visible : numbers).map(Number))) : undefined;
  const marked = scene.parts.some(
    (p) => within(p.id) && !p.id.includes(".cue") && p.id !== focus && p.look.startsWith("accent"),
  );
  const marking = marked && !scene.parts.every((p) => !within(p.id) || p.look.startsWith("accent"));
  const active = (id: string) =>
    within(id) &&
    (positions.get(id)?.detail ?? true) &&
    (marking ? !!positions.get(id)?.look.startsWith("accent") : !newest || member(id) == null || member(id) === newest);
  const dropped = thinned(specId, scene.parts);
  for (const { primitive: p, position, rotation, id, look } of scene.parts) {
    if (p.kind === "label" || dropped.has(id)) continue;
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
      const basic = p.kind === "particles" || p.kind === "arrow";
      const calm = tone.startsWith("accent") && resting(id) ? "~" : "";
      const mat = material(tone, basic, calm);
      const g =
        p.kind === "particles" && reduced
          ? geometry({ kind: "arrow", from: [0, -0.16, 0], to: [0, 0.16, 0] }).scale(0.57, 1, 0.57)
          : geometry(p);
      obj =
        p.kind === "particles"
          ? new T.InstancedMesh(g, mat, reduced ? Math.min(4, Math.ceil(p.count / 8)) : p.count)
          : new T.Mesh(g, mat);
      // The untouched material keeps the exercise’s original draw order.
      const fade = material(tone, basic, calm + id);
      fade.transparent = true;
      fade.depthWrite = false;
      obj.userData.fade = fade;
    }
    obj.position.set(...position);
    if (rotation) obj.rotation.set(...rotation);
    obj.name = id;
    group.add(obj);
    if (p.kind !== "particles" && !id.includes(".cue")) {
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
  const matrix = new T.Matrix4(),
    point = new T.Vector3(),
    white = new T.Color(0xffffff);
  for (const items of people.values()) {
    const mesh = new T.InstancedMesh(
      geometry(positions.get(items[0].name)!.primitive),
      material("solid", false, items[0].name),
      items.length,
    );
    const fade = new T.InstancedBufferAttribute(new Float32Array(items.length), 1);
    mesh.geometry.setAttribute("presence", fade);
    // Queue slots share one geometry per pose. Interpolate corresponding
    // limb vertices in the instance shader without allocating per walker.
    const gait =
      items.some((item) => item.name.startsWith("queue.slot")) && !reduced
        ? new T.InstancedBufferAttribute(new Float32Array(items.length), 1)
        : null;
    if (gait) {
      mesh.geometry.setAttribute("stride", gait);
      for (const sign of [-1, 1]) {
        const step = personGeometry("walk", sign);
        mesh.geometry.setAttribute(sign < 0 ? "leftFoot" : "rightFoot", step.attributes.position);
      }
    }
    const mat = mesh.material as T.Material;
    const compile = mat.onBeforeCompile;
    mat.customProgramCacheKey = () => "person" + Number(!!gait) + Number(contrast) * 2;
    mat.onBeforeCompile = (shader, renderer) => {
      compile.call(mat, shader, renderer);
      shader.vertexShader =
        "attribute float presence; varying float opacityFactor;\n" +
        shader.vertexShader.replace("#include <begin_vertex>", "#include <begin_vertex>\nopacityFactor=presence;");
      if (gait)
        shader.vertexShader =
          "attribute float stride; attribute vec3 leftFoot, rightFoot;\n" +
          shader.vertexShader.replace(
            "#include <begin_vertex>",
            "#include <begin_vertex>\ntransformed=mix(transformed,stride<0.0?leftFoot:rightFoot,abs(stride));",
          );
      shader.fragmentShader =
        "varying float opacityFactor;\n" +
        shader.fragmentShader.replace(
          "#include <opaque_fragment>",
          "diffuseColor.a*=opacityFactor;\n#include <opaque_fragment>",
        );
    };
    mesh.name = items[0].name;
    mesh.frustumCulled = false;
    effects.add(mesh);
    batches.push(() => {
      let fading = false;
      for (let i = 0; i < items.length; i++) {
        const obj = items[i];
        const alpha = obj.userData.presence ?? 1;
        fade.setX(i, alpha);
        gait?.setX(i, obj.userData.stride ?? 0);
        fading ||= alpha > 0 && alpha < 1;
        const p = positions.get(obj.name)!;
        if (p.primitive.kind !== "person") continue;
        const { width, height } = p.primitive;
        const scale = point.set(width, height, width).multiply(obj.scale);
        if (!obj.visible) scale.setScalar(0);
        mesh.setMatrixAt(i, matrix.compose(obj.position, obj.quaternion, scale));
        mesh.setColorAt(i, active(p.id) ? blue : p.look === "accent" ? (resting(p.id) ? rest : blue) : white);
      }
      if (gait) gait.needsUpdate = true;
      if (mat.transparent !== fading) {
        mat.transparent = fading;
        mat.needsUpdate = true;
      }
      fade.needsUpdate = true;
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
      point.copy(at).add(list[0].position).sub(initial);
      shadows.setMatrixAt(
        slot,
        matrix
          .makeScale(
            Math.max(0.38, size.x * 1.35) * (list[0].userData.presence ?? 1),
            1,
            Math.max(size.z * 1.5, 0.57) * (list[0].userData.presence ?? 1),
          )
          .setPosition(point),
      );
      shadows.instanceMatrix.needsUpdate = true;
    });
  }
  function sync() {
    for (let i = 0; i < batches.length; i++) batches[i]();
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
