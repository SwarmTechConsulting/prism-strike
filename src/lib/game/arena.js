import * as THREE from "three";
import { surface } from "./textures";
import { PALETTE, chrome, frost, glowStrip, halo, pearl, rib, water } from "./visuals";

// Cover crates keep a clear hue so they never blend into the pearl deck.
const CRATE_COLORS = [0xff9ec4, 0x9fd8ff, 0xffd08a, 0xb9a2ff, 0x8ee6c8, 0xffb3a0];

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

  const mats = new Map();
  const materialFor = (kind, color, repeat) => {
    const key = `${kind}|${color}|${repeat}`;
    if (!mats.has(key)) {
      mats.set(
        key,
        kind === "frost"
          ? frost({ color, repeat })
          : kind === "chrome"
            ? chrome({ color })
            : pearl({ color, repeat }),
      );
    }
    return mats.get(key);
  };

  // Every collider keeps the exact footprint it had before, so movement,
  // line of sight, spawns and bot navigation behave the same.
  const addBox = ({
    x,
    z,
    w,
    h,
    d,
    color = PALETTE.pearl,
    y = 0,
    collide = true,
    shadow = true,
    kind = "pearl",
    glow = null,
  }) => {
    const repeat = Math.max(1, Math.min(5, Math.round(Math.max(w, d) / 4)));
    const mesh = new THREE.Mesh(
      new THREE.BoxGeometry(w, h, d),
      materialFor(kind, color, repeat),
    );
    mesh.position.set(x, y + h / 2, z);
    mesh.castShadow = shadow;
    mesh.receiveShadow = true;
    group.add(mesh);
    if (glow) {
      const cap = new THREE.Mesh(new THREE.BoxGeometry(w * 0.9, 0.08, d * 0.9), glowStrip(glow, 0.85));
      cap.position.set(0, h / 2 + 0.04, 0);
      mesh.add(cap);
    }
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

  // ---- deck + reflective basin ----
  const ground = new THREE.Mesh(
    new THREE.PlaneGeometry(320, 320),
    pearl({ repeat: 56, color: 0xfffbf7, roughness: 0.58, metalness: 0.06 }),
  );
  ground.rotation.x = -Math.PI / 2;
  ground.receiveShadow = true;
  group.add(ground);

  const basin = new THREE.Mesh(new THREE.RingGeometry(96, 150, 128), water({ repeat: 20 }));
  basin.rotation.x = -Math.PI / 2;
  basin.position.y = 0.02;
  group.add(basin);

  // ---- plaza ----
  const plaza = new THREE.Mesh(
    new THREE.CircleGeometry(34, 64),
    new THREE.MeshStandardMaterial({
      map: surface("terrace", 10),
      color: 0xfffdf9,
      roughness: 0.42,
      metalness: 0.1,
    }),
  );
  plaza.rotation.x = -Math.PI / 2;
  plaza.position.y = 0.03;
  plaza.receiveShadow = true;
  group.add(plaza);

  [18, 26, 33.6].forEach((radius, i) => {
    const inlay = new THREE.Mesh(
      new THREE.RingGeometry(radius - 0.09, radius + 0.09, 96),
      glowStrip(i === 2 ? PALETTE.violet : PALETTE.ice, i === 2 ? 0.75 : 0.35),
    );
    inlay.rotation.x = -Math.PI / 2;
    inlay.position.y = 0.06;
    group.add(inlay);
  });

  // shallow reflecting pools in the open diagonal lanes: walkable, purely visual
  [
    [26, 26],
    [-26, 26],
    [26, -26],
    [-26, -26],
  ].forEach(([x, z]) => {
    const pool = new THREE.Mesh(new THREE.CircleGeometry(6, 40), water({ repeat: 3 }));
    pool.rotation.x = -Math.PI / 2;
    pool.position.set(x, 0.05, z);
    group.add(pool);
    const rim = new THREE.Mesh(new THREE.RingGeometry(6, 6.4, 40), glowStrip(PALETTE.teal, 0.55));
    rim.rotation.x = -Math.PI / 2;
    rim.position.set(x, 0.06, z);
    group.add(rim);
  });

  // ---- central platform ----
  addBox({ x: 0, z: 0, w: 27.4, h: 0.35, d: 27.4, color: 0xe9e0ff, kind: "chrome" });
  addBox({ x: 0, z: 0, w: 26, h: 1.2, d: 26, color: 0xf4eeff, glow: PALETTE.violet });

  [
    [0, 13.1, 26, 0.32],
    [0, -13.1, 26, 0.32],
    [13.1, 0, 0.32, 26],
    [-13.1, 0, 0.32, 26],
  ].forEach(([x, z, w, d]) => {
    const trim = new THREE.Mesh(new THREE.BoxGeometry(w, 0.06, d), glowStrip(PALETTE.orchid, 0.9));
    trim.position.set(x, 1.24, z);
    group.add(trim);
  });

  // sweeping ribs springing from the four pylons to a lit apex
  const apex = new THREE.Vector3(0, 13.2, 0);
  [
    [9, 9],
    [9, -9],
    [-9, 9],
    [-9, -9],
  ].forEach(([x, z]) => {
    group.add(rib(new THREE.Vector3(x, 8.7, z), apex, { radius: 0.2, lift: 1.4 }));
  });
  const apexOrb = new THREE.Mesh(new THREE.SphereGeometry(0.7, 16, 12), glowStrip(0xf6e6ff));
  apexOrb.position.copy(apex);
  group.add(apexOrb);
  const apexHalo = halo(PALETTE.orchid, 16, 0.4);
  apexHalo.position.copy(apex);
  group.add(apexHalo);

  const addStairs = (side) => {
    for (let i = 0; i < 3; i += 1) {
      const height = 0.4 * (i + 1);
      const offset = 13 + (3 - i) * 1.5 - 0.75;
      const common = { h: height, color: 0xeef5ff, kind: "frost" };
      if (side === "south") addBox({ ...common, x: 0, z: offset, w: 8, d: 1.5 });
      if (side === "north") addBox({ ...common, x: 0, z: -offset, w: 8, d: 1.5 });
      if (side === "east") addBox({ ...common, x: offset, z: 0, w: 1.5, d: 8 });
      if (side === "west") addBox({ ...common, x: -offset, z: 0, w: 1.5, d: 8 });
    }
  };
  ["north", "south", "east", "west"].forEach(addStairs);

  // glass pylons on the platform
  [
    [-9, -9],
    [9, -9],
    [-9, 9],
    [9, 9],
  ].forEach(([x, z], i) => {
    addBox({
      x,
      z,
      w: 2.2,
      h: 7.5,
      d: 2.2,
      color: 0xeaf2ff,
      y: 1.2,
      kind: "frost",
      glow: [PALETTE.blush, PALETTE.ice, PALETTE.peach, PALETTE.lilac][i],
    });
  });

  // ---- corner terraces ----
  [
    [-42, -42],
    [42, -42],
    [-42, 42],
    [42, 42],
  ].forEach(([x, z]) => {
    addBox({ x, z, w: 14, h: 2.4, d: 14, color: 0xfff4ea, glow: PALETTE.peach });
    const sx = x > 0 ? -1 : 1;
    const sz = z > 0 ? -1 : 1;
    for (let i = 0; i < 6; i += 1) {
      addBox({
        x: x + sx * (7 + (5 - i) * 1.4 + 0.7),
        z,
        w: 1.4,
        h: 0.4 * (i + 1),
        d: 6,
        color: 0xfff6ee,
        kind: "pearl",
      });
    }
    addBox({
      x,
      z: z + sz * 9.5,
      w: 3,
      h: 3.4,
      d: 3,
      color: 0xf0f6ff,
      kind: "frost",
      glow: PALETTE.ice,
    });
  });

  // ---- cover walls ----
  const walls = [
    [-30, 8, 12, 2.4, 1.2, 0xf2e9ff, PALETTE.violet],
    [30, -8, 12, 2.4, 1.2, 0xe6f4ff, PALETTE.ice],
    [8, 30, 1.2, 2.4, 12, 0xfff0e2, PALETTE.peach],
    [-8, -30, 1.2, 2.4, 12, 0xefe6ff, PALETTE.lilac],
    [-24, -12, 9, 3, 1.2, 0xe4f6f0, PALETTE.teal],
    [24, 12, 9, 3, 1.2, 0xffe9e0, PALETTE.blush],
    [0, 40, 16, 2, 1.2, 0xe9f3ff, PALETTE.ice],
    [0, -40, 16, 2, 1.2, 0xffe8f2, PALETTE.blush],
  ];
  walls.forEach(([x, z, w, h, d, color, glow]) =>
    addBox({ x, z, w, h, d, color, glow, kind: "pearl" }),
  );

  // ---- gateway arches ----
  [-1, 1].forEach((sign) => {
    addBox({
      x: sign * 26,
      z: 26,
      w: 1.6,
      h: 7,
      d: 1.6,
      color: 0xeaf2ff,
      kind: "frost",
      glow: PALETTE.violet,
    });
    addBox({
      x: sign * 32,
      z: 26,
      w: 1.6,
      h: 7,
      d: 1.6,
      color: 0xeaf2ff,
      kind: "frost",
      glow: PALETTE.violet,
    });
    addBox({ x: sign * 29, z: 26, w: 8, h: 1.2, d: 1.8, color: 0xf4f0ff, y: 7, kind: "chrome" });
    group.add(
      rib(
        new THREE.Vector3(sign * 26, 8.2, 26),
        new THREE.Vector3(sign * 32, 8.2, 26),
        { radius: 0.16, lift: 1.2, glow: PALETTE.orchid },
      ),
    );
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
    const color = CRATE_COLORS[Math.floor(rand() * CRATE_COLORS.length)];
    addBox({
      x,
      z,
      w: size,
      h: height,
      d: size,
      color,
      y: 0,
      kind: rand() > 0.55 ? "frost" : "pearl",
      glow: color,
    });
  }

  // ---- lantern pylons where the tree line used to be ----
  const pylonSpots = [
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
  const pylonLights = [PALETTE.blush, PALETTE.ice, PALETTE.peach, PALETTE.lilac];
  pylonSpots.forEach(([x, z], i) => {
    const column = new THREE.Mesh(
      new THREE.CylinderGeometry(0.26, 0.52, 4.6, 10),
      materialFor("chrome", 0xf6f9ff, 1),
    );
    column.position.set(x, 2.3, z);
    column.castShadow = true;
    group.add(column);
    const tip = new THREE.Mesh(new THREE.SphereGeometry(0.62, 12, 10), glowStrip(pylonLights[i % 4]));
    tip.position.set(x, 4.9, z);
    group.add(tip);
    const glow = halo(pylonLights[i % 4], 7, 0.4);
    glow.position.set(x, 4.9, z);
    group.add(glow);
  });

  // ---- stadium shell around the deck ----
  const shell = new THREE.Mesh(
    new THREE.TorusGeometry(112, 5.2, 10, 64),
    materialFor("pearl", 0xf7f3ff, 4),
  );
  shell.rotation.x = Math.PI / 2;
  shell.position.y = 16;
  group.add(shell);

  const shellRing = new THREE.Mesh(
    new THREE.RingGeometry(105.4, 106.6, 96),
    glowStrip(PALETTE.lilac, 0.5),
  );
  shellRing.rotation.x = -Math.PI / 2;
  shellRing.position.y = 17.2;
  group.add(shellRing);

  for (let i = 0; i < 16; i += 1) {
    const a = (i / 16) * Math.PI * 2;
    const mast = new THREE.Mesh(
      new THREE.BoxGeometry(1.8, 9, 0.7),
      materialFor("chrome", 0xf9f7ff, 1),
    );
    mast.position.set(Math.cos(a) * 112, 22, Math.sin(a) * 112);
    mast.rotation.y = -a;
    group.add(mast);
    const tip = new THREE.Mesh(new THREE.SphereGeometry(0.6, 10, 8), glowStrip(PALETTE.ice));
    tip.position.set(Math.cos(a) * 112, 27, Math.sin(a) * 112);
    group.add(tip);
  }

  // ---- distant city ----
  const towerGeom = new THREE.BoxGeometry(1, 1, 1);
  const tipGeom = new THREE.SphereGeometry(1, 8, 6);
  const towerTints = [0xf9f5ff, 0xf2f7ff, 0xfff6ef, 0xf6f1ff];
  const towerGlows = [PALETTE.blush, PALETTE.ice, PALETTE.peach, PALETTE.lilac, PALETTE.teal];
  for (let i = 0; i < 46; i += 1) {
    const angle = (i / 46) * Math.PI * 2 + rand() * 0.08;
    const dist = 152 + rand() * 108;
    const w = 5 + rand() * 7;
    const d = 5 + rand() * 7;
    const h = 34 + rand() * 96;
    const x = Math.cos(angle) * dist;
    const z = Math.sin(angle) * dist;

    const tower = new THREE.Mesh(towerGeom, materialFor("pearl", towerTints[i % 4], 3));
    tower.position.set(x, h / 2, z);
    tower.scale.set(w, h, d);
    group.add(tower);

    const strip = new THREE.Mesh(new THREE.BoxGeometry(0.5, h * 0.78, 0.5), glowStrip(towerGlows[i % 5], 0.85));
    strip.position.set(x - Math.cos(angle) * (w / 2 + 0.2), h * 0.52, z - Math.sin(angle) * (d / 2 + 0.2));
    group.add(strip);

    const tip = new THREE.Mesh(tipGeom, glowStrip(towerGlows[i % 5]));
    tip.position.set(x, h + 1.2, z);
    tip.scale.setScalar(1.1);
    group.add(tip);

    if (i % 3 === 0) {
      const light = halo(towerGlows[i % 5], 16, 0.32);
      light.position.set(x, h + 1.2, z);
      group.add(light);
    }
  }

  // ---- elevated highways crossing the city ----
  group.add(
    rib(new THREE.Vector3(-150, 26, -120), new THREE.Vector3(140, 30, 150), {
      radius: 1.8,
      lift: 22,
      color: 0xf4f7ff,
      glow: PALETTE.blush,
    }),
  );
  group.add(
    rib(new THREE.Vector3(160, 24, -110), new THREE.Vector3(-120, 28, -160), {
      radius: 1.4,
      lift: 18,
      color: 0xf7f4ff,
      glow: PALETTE.ice,
    }),
  );

  // ---- soft pastel cloud bank ----
  for (let i = 0; i < 16; i += 1) {
    const puff = new THREE.Group();
    const tint = [0xffeaf3, 0xeee6ff, 0xfff4e6][i % 3];
    const mat = new THREE.MeshBasicMaterial({
      color: tint,
      transparent: true,
      opacity: 0.72,
      depthWrite: false,
    });
    for (let j = 0; j < 3; j += 1) {
      const sphere = new THREE.Mesh(new THREE.SphereGeometry(5 + rand() * 5, 10, 8), mat);
      sphere.position.set(j * 6 - 6, rand() * 2, rand() * 4);
      puff.add(sphere);
    }
    puff.position.set((rand() - 0.5) * 340, 74 + rand() * 34, (rand() - 0.5) * 340);
    group.add(puff);
  }

  scene.add(group);
  return { group, colliders, coverMeshes };
}