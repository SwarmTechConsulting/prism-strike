import * as THREE from "three";

// First-person kit: your own hero's weapon, sleeve and glove, so the character
// you picked in the lobby is the one you see in the arena.
export function buildViewModel(hero) {
  const group = new THREE.Group();

  const plate = new THREE.MeshStandardMaterial({
    color: 0xfbf9ff,
    roughness: 0.22,
    metalness: 0.5,
    emissive: new THREE.Color(0xc9b8ff),
    emissiveIntensity: 0.1,
  });
  const chrome = new THREE.MeshStandardMaterial({
    color: 0xd7d9e6,
    roughness: 0.16,
    metalness: 0.72,
  });
  const suit = new THREE.MeshStandardMaterial({
    color: hero.color,
    roughness: 0.45,
    metalness: 0.2,
    emissive: new THREE.Color(hero.color),
    emissiveIntensity: 0.14,
  });
  const glow = new THREE.MeshBasicMaterial({ color: hero.glow });

  const add = (mesh, x, y, z) => {
    mesh.position.set(x, y, z);
    group.add(mesh);
    return mesh;
  };
  const box = (w, h, d, mat) => new THREE.Mesh(new THREE.BoxGeometry(w, h, d), mat);
  const cyl = (r, h, mat, seg = 10) => new THREE.Mesh(new THREE.CylinderGeometry(r, r, h, seg), mat);
  const barrel = (r, h, mat, x, y, z) => {
    const mesh = add(cyl(r, h, mat), x, y, z);
    mesh.rotation.x = Math.PI / 2;
    return mesh;
  };

  // forearm and gloved hand gripping the weapon
  add(new THREE.Mesh(new THREE.CapsuleGeometry(0.055, 0.2, 4, 8), suit), -0.02, -0.2, 0.18).rotation.x =
    1.15;
  add(new THREE.Mesh(new THREE.SphereGeometry(0.075, 12, 10), chrome), 0, -0.14, 0.1);

  if (hero.id === "bulwark") {
    add(box(0.14, 0.16, 0.6, chrome), 0, 0, -0.08);
    barrel(0.05, 0.34, chrome, 0, 0.02, -0.46);
    add(box(0.1, 0.12, 0.22, plate), 0, -0.02, 0.28);
    add(box(0.06, 0.04, 0.1, glow), 0, 0.1, -0.08);
  } else if (hero.id === "nova") {
    add(box(0.11, 0.13, 0.42, chrome), 0, 0, -0.02);
    barrel(0.03, 0.2, chrome, 0, 0.01, -0.32);
    add(box(0.05, 0.14, 0.06, plate), 0, -0.11, 0.06);
    add(box(0.04, 0.03, 0.08, glow), 0, 0.09, -0.04);
  } else if (hero.id === "prism") {
    add(box(0.09, 0.12, 0.8, chrome), 0, 0, -0.16);
    add(box(0.035, 0.035, 0.9, glow), 0, 0.01, -0.22);
    add(box(0.06, 0.06, 0.24, plate), 0, 0.1, -0.08);
    barrel(0.028, 0.2, chrome, 0, 0, -0.64);
  } else if (hero.id === "cinder") {
    barrel(0.022, 1.1, chrome, 0, 0, -0.3);
    barrel(0.014, 1.0, glow, 0, 0, -0.32);
    const tip = add(new THREE.Mesh(new THREE.ConeGeometry(0.05, 0.18, 8), glow), 0, 0, -0.9);
    tip.rotation.x = -Math.PI / 2;
  } else if (hero.id === "gearwork") {
    add(box(0.12, 0.14, 0.44, chrome), 0, 0, -0.04);
    add(new THREE.Mesh(new THREE.CylinderGeometry(0.1, 0.1, 0.12, 12), plate), 0, 0, 0.02).rotation.z =
      Math.PI / 2;
    barrel(0.03, 0.24, glow, 0, 0.01, -0.34);
  } else {
    // aegis sidearm
    add(box(0.08, 0.11, 0.3, chrome), 0, 0, -0.02);
    barrel(0.025, 0.16, glow, 0, 0.02, -0.24);
    add(box(0.05, 0.12, 0.06, plate), 0, -0.1, 0.06);
  }

  return group;
}