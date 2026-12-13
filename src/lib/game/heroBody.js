import * as THREE from "three";
import { surface } from "./textures";

const TEAM_RING = { blue: 0x4f8bff, red: 0xff5c8a };

// Shared look for all six heroes, taken from the reference sheets:
// pearl helmet with a lit visor, coloured bodysuit, chrome trim, pearl plates.
export function createHeroMaterials(hero) {
  const suit = new THREE.MeshStandardMaterial({
    color: hero.color,
    map: surface("suit"),
    roughness: 0.42,
    metalness: 0.18,
    emissive: new THREE.Color(hero.color),
    emissiveIntensity: 0.1,
  });
  const cloth = suit.clone();
  cloth.side = THREE.DoubleSide;
  return {
    suit,
    cloth,
    plate: new THREE.MeshStandardMaterial({
      color: 0xfbf9ff,
      roughness: 0.2,
      metalness: 0.42,
      emissive: new THREE.Color(0xc9b8ff),
      emissiveIntensity: 0.06,
    }),
    chrome: new THREE.MeshStandardMaterial({
      color: 0xd7d9e6,
      roughness: 0.16,
      metalness: 0.72,
    }),
    glow: new THREE.MeshBasicMaterial({ color: hero.glow }),
    accent: new THREE.MeshStandardMaterial({
      color: hero.glow,
      roughness: 0.22,
      metalness: 0.3,
      emissive: new THREE.Color(hero.glow),
      emissiveIntensity: 0.75,
    }),
  };
}

// Primitive helpers so each body part is one readable line.
export function partFactory(group) {
  const add = (mesh, x, y, z, cast = true) => {
    mesh.position.set(x, y, z);
    mesh.castShadow = cast;
    group.add(mesh);
    return mesh;
  };
  return {
    add,
    box: (w, h, d, mat) => new THREE.Mesh(new THREE.BoxGeometry(w, h, d), mat),
    cyl: (rt, rb, h, mat, seg = 12) =>
      new THREE.Mesh(new THREE.CylinderGeometry(rt, rb, h, seg), mat),
    sph: (r, mat, seg = 14) =>
      new THREE.Mesh(new THREE.SphereGeometry(r, seg, Math.max(8, seg - 2)), mat),
    cap: (r, len, mat, seg = 10) => new THREE.Mesh(new THREE.CapsuleGeometry(r, len, 4, seg), mat),
    tor: (r, tube, mat, seg = 24) => new THREE.Mesh(new THREE.TorusGeometry(r, tube, 8, seg), mat),
    cone: (r, h, mat, seg = 10) => new THREE.Mesh(new THREE.ConeGeometry(r, h, seg), mat),
  };
}

export function buildHeroBody(group, M, hero) {
  const { add, box, cyl, sph, cap } = partFactory(group);
  const { suit, plate, chrome, glow } = M;

  // legs, knees, boots
  [-1, 1].forEach((s) => {
    add(cap(0.098, 0.3, suit), s * 0.13, 0.66, 0);
    add(cap(0.082, 0.26, suit), s * 0.13, 0.33, 0);
    add(sph(0.088, plate), s * 0.13, 0.5, 0.05).scale.set(1, 1, 0.9);
    add(box(0.19, 0.13, 0.31, plate), s * 0.13, 0.07, 0.045);
  });

  // hips and belt
  add(box(0.4, 0.22, 0.28, suit), 0, 0.95, 0);
  add(box(0.44, 0.06, 0.3, chrome), 0, 0.9, 0, false);

  // torso and rounded pearl breastplate
  add(cap(0.26, 0.4, suit), 0, 1.25, 0);
  add(sph(0.3, plate), 0, 1.35, 0.1).scale.set(1.02, 0.88, 0.6);
  add(box(0.3, 0.13, 0.1, chrome), 0, 1.53, 0.17, false);

  // pauldrons and arms
  [-1, 1].forEach((s) => {
    add(sph(0.15, plate), s * 0.33, 1.5, 0).scale.set(1.12, 0.86, 1.02);
    add(cap(0.072, 0.2, suit), s * 0.36, 1.28, 0);
    add(cap(0.066, 0.18, suit), s * 0.37, 1.03, 0.02);
    add(sph(0.085, chrome), s * 0.37, 0.88, 0.04);
  });

  // neck, helmet, chin plate, ear discs
  add(cyl(0.1, 0.13, 0.14, suit), 0, 1.64, 0);
  add(sph(0.235, plate), 0, 1.79, 0.01).scale.set(0.95, 1.06, 1);
  add(box(0.2, 0.1, 0.12, chrome), 0, 1.68, 0.17, false);
  [-1, 1].forEach((s) => {
    add(cyl(0.055, 0.055, 0.03, chrome, 12), s * 0.215, 1.79, 0, false).rotation.z = Math.PI / 2;
  });

  // face: chrome band with a lit visor, unless the hero's own kit replaces it
  add(box(0.29, 0.13, 0.1, chrome), 0, 1.8, 0.21, false);
  if (hero.id === "nova") {
    add(box(0.26, 0.15, 0.06, glow), 0, 1.8, 0.24, false);
    add(sph(0.15, glow), 0, 1.8, 0.22, false).scale.set(0.95, 0.55, 0.45);
  } else if (hero.id !== "gearwork" && hero.id !== "cinder") {
    add(cap(0.042, 0.19, glow, 8), 0, 1.8, 0.25, false).rotation.z = Math.PI / 2;
  }
}

// Team ring on the deck: the clearest friend / enemy cue in the arena.
export function addTeamRing(group, team) {
  const ring = new THREE.Mesh(
    new THREE.RingGeometry(0.45, 0.58, 24),
    new THREE.MeshBasicMaterial({
      color: TEAM_RING[team] || 0xffffff,
      transparent: true,
      opacity: 0.8,
      side: THREE.DoubleSide,
    }),
  );
  ring.rotation.x = -Math.PI / 2;
  ring.position.y = 0.03;
  group.add(ring);
}