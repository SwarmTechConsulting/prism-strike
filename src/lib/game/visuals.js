import * as THREE from "three";
import { glowTexture, surface } from "./textures";

// Shared art direction for the arena and the heroes:
// pearl-white shells, chrome trim, frosted glass, shallow reflective water,
// lit by lavender, orchid, ice and peach light.
export const PALETTE = {
  pearl: 0xfdfcff,
  shell: 0xf4eeff,
  lavender: 0xe6d9f2,
  lilac: 0xd1b3e3,
  orchid: 0xd9b5e6,
  blush: 0xffc9e2,
  ice: 0xbfe2ff,
  teal: 0xb0e6e0,
  peach: 0xf8dcc4,
  violet: 0x9d7bff,
  indigo: 0x4a4e69,
  deep: 0x22223b,
};

export function pearl({
  color = PALETTE.pearl,
  repeat = 1,
  roughness = 0.42,
  metalness = 0.14,
  emissive = 0x000000,
  emissiveIntensity = 0,
} = {}) {
  return new THREE.MeshStandardMaterial({
    color,
    map: surface("pearl", repeat),
    roughness,
    metalness,
    emissive,
    emissiveIntensity,
  });
}

export function frost({
  color = 0xeef5ff,
  repeat = 1,
  roughness = 0.16,
  metalness = 0.3,
  emissive = 0xbfd8ff,
  emissiveIntensity = 0.22,
} = {}) {
  return new THREE.MeshStandardMaterial({
    color,
    map: surface("frost", repeat),
    roughness,
    metalness,
    emissive,
    emissiveIntensity,
  });
}

export function chrome({
  color = 0xffffff,
  roughness = 0.2,
  metalness = 0.55,
  emissive = 0x8fa8d8,
  emissiveIntensity = 0.08,
} = {}) {
  return new THREE.MeshStandardMaterial({ color, roughness, metalness, emissive, emissiveIntensity });
}

export function water({ color = 0xe6f6ff, repeat = 14 } = {}) {
  return new THREE.MeshStandardMaterial({
    map: surface("water", repeat),
    color,
    roughness: 0.14,
    metalness: 0.35,
    emissive: 0x8fd0e6,
    emissiveIntensity: 0.28,
  });
}

export function glowStrip(color, opacity = 1) {
  return new THREE.MeshBasicMaterial({ color, transparent: opacity < 1, opacity });
}

// Soft additive halo, used for lantern tips and distant lights.
export function halo(color, size, opacity = 0.45) {
  const sprite = new THREE.Sprite(
    new THREE.SpriteMaterial({
      map: glowTexture(),
      color,
      transparent: true,
      opacity,
      depthWrite: false,
      blending: THREE.AdditiveBlending,
    }),
  );
  sprite.scale.setScalar(size);
  return sprite;
}

// Sweeping structural rib: chrome shell around a lit core.
export function rib(from, to, { radius = 0.22, lift = 6, color = 0xeef3ff, glow = PALETTE.violet } = {}) {
  const mid = from.clone().add(to).multiplyScalar(0.5);
  mid.y += lift;
  const curve = new THREE.CatmullRomCurve3([from.clone(), mid, to.clone()]);
  const group = new THREE.Group();
  group.add(new THREE.Mesh(new THREE.TubeGeometry(curve, 22, radius, 8, false), chrome({ color })));
  group.add(
    new THREE.Mesh(
      new THREE.TubeGeometry(curve, 22, radius * 0.4, 6, false),
      glowStrip(glow, 0.9),
    ),
  );
  return group;
}