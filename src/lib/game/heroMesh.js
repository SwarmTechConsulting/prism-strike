import * as THREE from "three";
import { surface } from "./textures";

const TEAM_RING = { blue: 0x4f8bff, red: 0xff5c8a };

// Six silhouettes built from the same pearl / glass / chrome language as the
// arena, so every hero reads as native to the stadium.
export function buildHeroMesh(hero, team) {
  const group = new THREE.Group();

  const suitMat = new THREE.MeshStandardMaterial({
    color: hero.color,
    map: surface("suit"),
    roughness: 0.46,
    metalness: 0.22,
    emissive: new THREE.Color(hero.color),
    emissiveIntensity: 0.16,
  });
  const plateMat = new THREE.MeshStandardMaterial({
    color: 0xf8f5ff,
    roughness: 0.24,
    metalness: 0.45,
    emissive: new THREE.Color(0xcbb8ff),
    emissiveIntensity: 0.08,
  });
  const accentMat = new THREE.MeshStandardMaterial({
    color: hero.glow,
    roughness: 0.18,
    metalness: 0.5,
    emissive: new THREE.Color(hero.glow),
    emissiveIntensity: 0.6,
  });
  const glowMat = new THREE.MeshBasicMaterial({ color: hero.glow });
  const teamMat = new THREE.MeshBasicMaterial({ color: TEAM_RING[team] || 0xffffff });

  const box = (w, h, d, mat) => new THREE.Mesh(new THREE.BoxGeometry(w, h, d), mat);
  const cyl = (rt, rb, h, mat, seg = 10) =>
    new THREE.Mesh(new THREE.CylinderGeometry(rt, rb, h, seg), mat);
  const sph = (r, mat, seg = 12) => new THREE.Mesh(new THREE.SphereGeometry(r, seg, seg), mat);
  const put = (mesh, x, y, z, cast = true) => {
    mesh.position.set(x, y, z);
    mesh.castShadow = cast;
    group.add(mesh);
    return mesh;
  };

  // legs + boots
  put(cyl(0.13, 0.16, 0.86, suitMat), -0.16, 0.46, 0);
  put(cyl(0.13, 0.16, 0.86, suitMat), 0.16, 0.46, 0);
  put(box(0.26, 0.18, 0.42, plateMat), -0.16, 0.11, 0.04);
  put(box(0.26, 0.18, 0.42, plateMat), 0.16, 0.11, 0.04);

  // hips, torso, chest shell
  put(box(0.5, 0.24, 0.34, suitMat), 0, 0.94, 0);
  put(new THREE.Mesh(new THREE.CapsuleGeometry(0.32, 0.52, 5, 12), suitMat), 0, 1.24, 0);
  put(box(0.5, 0.42, 0.2, plateMat), 0, 1.32, 0.16);
  put(box(0.16, 0.1, 0.06, glowMat), 0, 1.34, 0.27, false);
  put(box(0.44, 0.08, 0.2, teamMat), 0, 1.12, 0.16, false);

  // arms
  put(cyl(0.1, 0.1, 0.5, suitMat), -0.4, 1.22, 0);
  put(cyl(0.1, 0.1, 0.5, suitMat), 0.4, 1.22, 0);

  // neck, helmet, visor
  put(cyl(0.14, 0.18, 0.12, suitMat), 0, 1.6, 0);
  put(sph(0.26, plateMat), 0, 1.78, 0);
  put(box(0.34, 0.1, 0.1, glowMat), 0, 1.79, 0.21, false);

  // ---- class + hero signature details ----
  if (hero.id === "bulwark") {
    put(box(0.34, 0.22, 0.44, plateMat), -0.44, 1.5, 0);
    put(box(0.34, 0.22, 0.44, plateMat), 0.44, 1.5, 0);
    put(box(0.12, 0.4, 0.46, accentMat), -0.46, 1.22, 0.06);
    put(box(0.3, 0.14, 0.3, accentMat), 0, 1.56, -0.28);
    put(box(0.3, 0.12, 0.12, glowMat), 0, 1.36, -0.36, false);
  } else if (hero.id === "nova") {
    put(box(0.08, 0.3, 0.42, accentMat), 0, 2.02, -0.06);
    put(box(0.14, 0.2, 0.12, accentMat), -0.26, 1.02, 0.2);
    put(box(0.14, 0.2, 0.12, accentMat), 0.26, 1.02, 0.2);
    put(box(0.24, 0.14, 0.26, plateMat), -0.16, 0.78, 0.06);
    put(box(0.24, 0.14, 0.26, plateMat), 0.16, 0.78, 0.06);
    // the glowing hoop she wears at the waist in her portrait
    const band = put(
      new THREE.Mesh(new THREE.TorusGeometry(0.36, 0.025, 6, 24), glowMat),
      0,
      0.96,
      0,
      false,
    );
    band.rotation.x = Math.PI / 2;
    band.rotation.z = 0.1;
  } else if (hero.id === "prism") {
    const cape = put(box(0.66, 1.05, 0.07, accentMat), 0, 1.12, -0.32);
    cape.rotation.x = 0.08;
    const haloRing = put(
      new THREE.Mesh(new THREE.TorusGeometry(0.3, 0.03, 6, 22), glowMat),
      0,
      2.14,
      0,
      false,
    );
    haloRing.rotation.x = Math.PI / 2;
    put(sph(0.12, glowMat), 0.52, 1.62, 0.12, false);
    put(cyl(0.02, 0.02, 0.6, accentMat), 0, 1.95, 0);
    put(box(0.4, 0.1, 0.16, plateMat), 0, 1.55, 0.1);
  } else if (hero.id === "cinder") {
    const hood = put(new THREE.Mesh(new THREE.ConeGeometry(0.34, 0.46, 10), suitMat), 0, 1.94, -0.02);
    hood.castShadow = true;
    for (let i = 0; i < 6; i += 1) {
      const a = (i / 6) * Math.PI * 2;
      const ember = put(
        new THREE.Mesh(new THREE.ConeGeometry(0.1, 0.34, 6), accentMat),
        Math.cos(a) * 0.36,
        1.5,
        Math.sin(a) * 0.3,
        false,
      );
      ember.rotation.z = Math.cos(a) * 0.4;
    }
    [0.55, 1.1, 1.7].forEach((h, i) => {
      put(sph(0.06, glowMat), 0.5 - i * 0.12, h + 0.7, 0.18, false);
    });
    put(box(0.22, 0.34, 0.14, plateMat), 0, 1.1, -0.34);
  } else if (hero.id === "aegis") {
    put(box(0.5, 0.5, 0.24, plateMat), 0, 1.28, -0.34);
    put(box(0.09, 0.34, 0.08, glowMat), 0, 1.3, -0.48, false);
    put(box(0.34, 0.09, 0.08, glowMat), 0, 1.3, -0.48, false);
    [-0.28, 0.28].forEach((x) => {
      const dome = put(sph(0.16, accentMat), x, 1.48, -0.1, false);
      dome.scale.set(1, 0.7, 1);
    });
    [-0.36, 0.36].forEach((x, i) => {
      const petal = put(sph(0.14, accentMat), x, 1.12, -0.42, false);
      petal.scale.set(1, 1.5, 0.5);
      petal.rotation.z = i ? 0.4 : -0.4;
    });
  } else {
    // gearwork
    put(box(0.44, 0.62, 0.09, plateMat), 0, 1.02, 0.22);
    put(cyl(0.07, 0.07, 0.7, accentMat), -0.2, 1.3, -0.34);
    put(cyl(0.07, 0.07, 0.5, accentMat), 0.2, 1.4, -0.34);
    [-0.1, 0.1].forEach((x) => {
      const lens = put(
        new THREE.Mesh(new THREE.TorusGeometry(0.075, 0.025, 6, 14), glowMat),
        x,
        1.9,
        0.22,
        false,
      );
      lens.rotation.x = Math.PI / 2;
    });
    put(box(0.36, 0.16, 0.4, plateMat), 0.42, 1.52, 0);
    put(box(0.5, 0.1, 0.36, accentMat), 0, 1.06, 0.02);
  }

  // team ring on the deck: the clearest friend / enemy cue
  const ring = new THREE.Mesh(
    new THREE.RingGeometry(0.45, 0.58, 22),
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

  return group;
}