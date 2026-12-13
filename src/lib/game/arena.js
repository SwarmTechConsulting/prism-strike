import * as THREE from "three";
import { surface } from "./textures";

const CRATE_COLORS = [0xff8fb1, 0x8fd6ff, 0xffd166, 0xb9a2ff, 0x8ee6b6, 0xffb27a, 0x9be7ff, 0xffc2e0];

export const ARENA = {
  spawns: { blue: { x: 0, z: 54 }, red: { x: 0, z: -54 } },
  zone: { x: 0, z: 0, radius: 11 },
  healthPackSpots: [
    { x: -19, z: 19, y: 0 },
    { x: 19, z: 19, y: 0 },
    { x: -19, z: -19, y: 0 },
    { x: 19, z: -19, y: 0 },
    { x: 0, z: 30, y: 0 },
    { x: 0, z: -30, y: 0 },
    { x: -38, z: 0, y: 0 },
    { x: 38, z: 0, y: 0 },
    { x: 0, z: 0, y: 1.2 },
  ],
};

function seeded(seed) {
  let s = seed;
  return () => {
    s = (s * 1664525 + 1013904223) % 4294967296;
    return s / 4294967296;
  };
}

export function buildArena(scene) {
  const group = new THREE.Group();
  const colliders = [];
  const coverMeshes = [];
  const rand = seeded(20261213);

  const addBox = ({ x, z, w, h, d, color, y = 0, collide = true, shadow = true, kind = "stone" }) => {
    const repeat = Math.max(1, Math.min(4, Math.round(Math.max(w, d) / 3)));
    const mesh = new THREE.Mesh(
      new THREE.BoxGeometry(w, h, d),
      new THREE.MeshStandardMaterial({
        color,
        map: surface(kind, repeat),
        roughness: 0.88,
        metalness: 0.04,
      }),
    );
    mesh.position.set(x, y + h / 2, z);
    mesh.castShadow = shadow;
    mesh.receiveShadow = true;
    group.add(mesh);
    if (collide) {
      colliders.push({
        minX: x - w / 2,
        maxX: x + w / 2,
        minY: y,
        maxY: y + h,
        minZ: z - d / 2,
        maxZ: z + d / 2,
      });
      coverMeshes.push(mesh);
    }
    return mesh;
  };

  // ---- ground + plaza ----
  const ground = new THREE.Mesh(
    new THREE.PlaneGeometry(240, 240),
    new THREE.MeshStandardMaterial({ map: surface("grass", 52), roughness: 1, metalness: 0 }),
  );
  ground.rotation.x = -Math.PI / 2;
  ground.receiveShadow = true;
  group.add(ground);

  const plaza = new THREE.Mesh(
    new THREE.CircleGeometry(34, 48),
    new THREE.MeshStandardMaterial({ map: surface("tiles", 9), roughness: 0.9, metalness: 0 }),
  );
  plaza.rotation.x = -Math.PI / 2;
  plaza.position.y = 0.02;
  plaza.receiveShadow = true;
  group.add(plaza);

  const ring = new THREE.Mesh(
    new THREE.RingGeometry(33, 34.4, 64),
    new THREE.MeshStandardMaterial({
      color: 0xffd166,
      emissive: 0xffb703,
      emissiveIntensity: 0.45,
      roughness: 0.5,
    }),
  );
  ring.rotation.x = -Math.PI / 2;
  ring.position.y = 0.05;
  group.add(ring);

  // ---- central platform ----
  addBox({ x: 0, z: 0, w: 26, h: 1.2, d: 26, color: 0xf0e6ff });
  addBox({ x: 0, z: 0, w: 27.2, h: 0.35, d: 27.2, color: 0xd9c6ff, y: 0 });

  const addStairs = (side) => {
    for (let i = 0; i < 3; i += 1) {
      const height = 0.4 * (i + 1);
      const offset = 13 + (3 - i) * 1.5 - 0.75;
      if (side === "south") addBox({ x: 0, z: offset, w: 8, h: height, d: 1.5, color: 0xe4d6ff });
      if (side === "north") addBox({ x: 0, z: -offset, w: 8, h: height, d: 1.5, color: 0xe4d6ff });
      if (side === "east") addBox({ x: offset, z: 0, w: 1.5, h: height, d: 8, color: 0xe4d6ff });
      if (side === "west") addBox({ x: -offset, z: 0, w: 1.5, h: height, d: 8, color: 0xe4d6ff });
    }
  };
  ["north", "south", "east", "west"].forEach(addStairs);

  // pillars on the platform
  [
    [-9, -9],
    [9, -9],
    [-9, 9],
    [9, 9],
  ].forEach(([x, z], i) => {
    addBox({ x, z, w: 2.2, h: 7.5, d: 2.2, color: [0xff8fb1, 0x8fd6ff, 0xffd166, 0xb9a2ff][i], y: 1.2 });
  });

  // ---- corner platforms ----
  [
    [-42, -42],
    [42, -42],
    [-42, 42],
    [42, 42],
  ].forEach(([x, z]) => {
    addBox({ x, z, w: 14, h: 2.4, d: 14, color: 0xffe9c9 });
    const sx = x > 0 ? -1 : 1;
    const sz = z > 0 ? -1 : 1;
    for (let i = 0; i < 6; i += 1) {
      addBox({
        x: x + sx * (7 + (5 - i) * 1.4 + 0.7),
        z,
        w: 1.4,
        h: 0.4 * (i + 1),
        d: 6,
        color: 0xfff1dc,
      });
    }
    addBox({ x, z: z + sz * 9.5, w: 3, h: 3.4, d: 3, color: 0xffb27a });
  });

  // ---- long cover walls ----
  const walls = [
    [-30, 8, 12, 2.4, 1.2, 0xff8fb1],
    [30, -8, 12, 2.4, 1.2, 0x8fd6ff],
    [8, 30, 1.2, 2.4, 12, 0xffd166],
    [-8, -30, 1.2, 2.4, 12, 0xb9a2ff],
    [-24, -12, 9, 3, 1.2, 0x8ee6b6],
    [24, 12, 9, 3, 1.2, 0xffb27a],
    [0, 40, 16, 2, 1.2, 0x9be7ff],
    [0, -40, 16, 2, 1.2, 0xffc2e0],
  ];
  walls.forEach(([x, z, w, h, d, color]) => addBox({ x, z, w, h, d, color }));

  // ---- arches ----
  [-1, 1].forEach((sign) => {
    addBox({ x: sign * 26, z: 26, w: 1.6, h: 7, d: 1.6, color: 0x8b5cf6 });
    addBox({ x: sign * 32, z: 26, w: 1.6, h: 7, d: 1.6, color: 0x8b5cf6 });
    addBox({ x: sign * 29, z: 26, w: 8, h: 1.2, d: 1.8, color: 0xa855f7, y: 7 });
  });

  // ---- scattered crates ----
  for (let i = 0; i < 34; i += 1) {
    const angle = rand() * Math.PI * 2;
    const radius = 22 + rand() * 40;
    const x = Math.cos(angle) * radius;
    const z = Math.sin(angle) * radius;
    if (Math.abs(x) > 52 || Math.abs(z) > 52) continue;
    if (Math.abs(x) < 16 && Math.abs(z) < 16) continue;
    if (Math.abs(x) < 12 && Math.abs(z) > 44) continue;
    const size = 1.4 + rand() * 1.8;
    const height = 1.2 + rand() * 1.8;
    addBox({
      x,
      z,
      w: size,
      h: height,
      d: size,
      color: CRATE_COLORS[Math.floor(rand() * CRATE_COLORS.length)],
      y: 0,
      kind: "panel",
    });
  }

  // ---- decorative trees (no bullet collision) ----
  const treeSpots = [
    [-54, 20],
    [54, 20],
    [-54, -20],
    [54, -20],
    [20, 54],
    [-20, 54],
    [20, -54],
    [-20, -54],
    [-46, 46],
    [46, -46],
  ];
  treeSpots.forEach(([x, z], i) => {
    const trunk = new THREE.Mesh(
      new THREE.CylinderGeometry(0.4, 0.5, 3.2, 8),
      new THREE.MeshLambertMaterial({ color: 0xb98b5e }),
    );
    trunk.position.set(x, 1.6, z);
    trunk.castShadow = true;
    group.add(trunk);
    const leafColor = [0x6fdc8c, 0x9be07a, 0x7dd3a0][i % 3];
    [0, 1, 2].forEach((level) => {
      const cone = new THREE.Mesh(
        new THREE.ConeGeometry(2.6 - level * 0.55, 2.4, 9),
        new THREE.MeshLambertMaterial({ color: leafColor }),
      );
      cone.position.set(x, 3.6 + level * 1.25, z);
      cone.castShadow = true;
      group.add(cone);
    });
  });

  // ---- distant hills + clouds ----
  for (let i = 0; i < 14; i += 1) {
    const angle = (i / 14) * Math.PI * 2;
    const dist = 130 + rand() * 40;
    const hill = new THREE.Mesh(
      new THREE.ConeGeometry(18 + rand() * 14, 22 + rand() * 26, 7),
      new THREE.MeshLambertMaterial({ color: i % 2 ? 0xbfe6a8 : 0xa9dcf5 }),
    );
    hill.position.set(Math.cos(angle) * dist, 0, Math.sin(angle) * dist);
    group.add(hill);
  }
  for (let i = 0; i < 16; i += 1) {
    const puff = new THREE.Group();
    const mat = new THREE.MeshBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0.9 });
    for (let j = 0; j < 3; j += 1) {
      const sphere = new THREE.Mesh(new THREE.SphereGeometry(5 + rand() * 5, 10, 8), mat);
      sphere.position.set(j * 6 - 6, rand() * 2, rand() * 4);
      puff.add(sphere);
    }
    puff.position.set((rand() - 0.5) * 320, 62 + rand() * 26, (rand() - 0.5) * 320);
    group.add(puff);
  }

  scene.add(group);
  return { group, colliders, coverMeshes };
}