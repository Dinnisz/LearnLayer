import * as T from "three";
import { RoomEnvironment } from "three/examples/jsm/environments/RoomEnvironment.js";
// A render target belongs to its context. Retain the filtered pixels so a later
// canvas can upload the same room without regenerating the PMREM.
let room: T.DataTexture | undefined;
function environment(renderer: T.WebGLRenderer) {
  if (room) return room;
  const generator = new T.PMREMGenerator(renderer);
  const source = new RoomEnvironment();
  const target = generator.fromScene(source, 0.04, 0.1, 100, { size: 64 });
  try {
    const pixels = new Uint16Array(target.width * target.height * 4);
    renderer.readRenderTargetPixels(target, 0, 0, target.width, target.height, pixels);
    const texture = new T.DataTexture(pixels, target.width, target.height, T.RGBAFormat, T.HalfFloatType);
    texture.mapping = T.CubeUVReflectionMapping;
    texture.minFilter = texture.magFilter = T.LinearFilter;
    texture.needsUpdate = true;
    room = texture;
    return texture;
  } finally {
    target.dispose();
    source.dispose();
    generator.dispose();
  }
}
export function lit(renderer?: T.WebGLRenderer) {
  const scene = new T.Scene();
  if (renderer) {
    renderer.toneMapping = T.ACESFilmicToneMapping;
    renderer.toneMappingExposure = 0.92;
    scene.environment = environment(renderer);
    scene.environmentIntensity = 0.47;
  }
  const key = new T.DirectionalLight(0xffffff, 1.4);
  key.position.set(-3, 5, 4);
  const rim = new T.DirectionalLight(0xffffff, 0.52);
  rim.position.set(2, 3, -5);
  scene.add(new T.AmbientLight(0xffffff, 0.3), key, rim);
  return scene;
}
const size = 96;
const pixels = new Uint8Array(size * size * 4);
for (let i = 0; i < size * size; i++) {
  const r = Math.hypot(((i % size) + 0.5) / size - 0.5, (Math.floor(i / size) + 0.5) / size - 0.5);
  // A darker core with a shorter tail: the piece reads as resting on the floor, not floating over a smudge.
  pixels[4 * i + 3] = Math.round(205 * Math.max(0, 1 - 4 * r * r) ** 4.2);
}
export const contact = new T.DataTexture(pixels, size, size);
contact.magFilter = contact.minFilter = T.LinearFilter;
contact.needsUpdate = true;
