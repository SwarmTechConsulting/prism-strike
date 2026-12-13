import * as THREE from "three";
import { partFactory } from "./heroBody";

// Each hero's kit from the reference sheet: the gear that tells them apart
// at a glance from across the arena.
const SIGNATURES = {
  // Teal suit, lime trim, round medic shield slung on the back
  aegis(group, M) {
    const { add, box, cyl, sph, cone } = partFactory(group);

    [-1, 1].forEach((s) => {
      add(sph(0.12, M.accent), s * 0.34, 1.55, 0.03, false).scale.set(1.1, 0.6, 1);
    });

    const shield = new THREE.Group();
    const disc = new THREE.Mesh(new THREE.CylinderGeometry(0.43, 0.43, 0.06, 26), M.plate);
    disc.rotation.x = Math.PI / 2;
    disc.castShadow = true;
    const rim = new THREE.Mesh(new THREE.TorusGeometry(0.43, 0.035, 8, 30), M.chrome);
    const crossV = new THREE.Mesh(new THREE.BoxGeometry(0.1, 0.46, 0.05), M.glow);
    const crossH = new THREE.Mesh(new THREE.BoxGeometry(0.32, 0.1, 0.05), M.glow);
    crossV.position.z = -0.05;
    crossH.position.z = -0.05;
    shield.add(disc, rim, crossV, crossH);
    shield.position.set(0.3, 1.4, -0.24);
    shield.rotation.set(0.1, -0.35, 0.12);
    group.add(shield);

    [-1, 1].forEach((s) => {
      add(cone(0.085, 0.26, M.accent, 8), s * 0.27, 1.0, 0.15, false).rotation.set(
        0.5,
        0,
        s * 0.5,
      );
    });

    add(box(0.07, 0.1, 0.26, M.chrome), 0.37, 0.9, 0.12);
    add(cyl(0.022, 0.022, 0.12, M.glow, 8), 0.37, 0.92, 0.27, false).rotation.x = Math.PI / 2;
  },

  // Orange suit under heavy silver plate, amber visor, ram gauntlet, scattergun
  bulwark(group, M) {
    const { add, box, cyl, sph } = partFactory(group);

    [-1, 1].forEach((s) => {
      add(sph(0.22, M.plate), s * 0.39, 1.53, 0).scale.set(1.1, 0.82, 1.12);
      add(box(0.1, 0.2, 0.26, M.chrome), s * 0.46, 1.34, 0, false);
    });

    add(cyl(0.085, 0.085, 0.05, M.glow, 6), 0, 1.38, 0.31, false).rotation.x = Math.PI / 2;
    add(box(0.17, 0.24, 0.32, M.chrome), 0.42, 1.0, 0.08);

    const gun = new THREE.Group();
    const barrel = new THREE.Mesh(new THREE.CylinderGeometry(0.035, 0.035, 0.3, 10), M.chrome);
    barrel.rotation.x = Math.PI / 2;
    barrel.position.set(0, 0.01, 0.33);
    const stock = new THREE.Mesh(new THREE.BoxGeometry(0.08, 0.12, 0.16), M.plate);
    stock.position.set(0, -0.01, -0.26);
    gun.add(new THREE.Mesh(new THREE.BoxGeometry(0.09, 0.1, 0.4), M.chrome), barrel, stock);
    gun.position.set(0.14, 1.02, 0.28);
    gun.rotation.y = 0.16;
    group.add(gun);

    [-1, 1].forEach((s) => add(box(0.16, 0.14, 0.08, M.plate), s * 0.13, 0.5, 0.14, false));
  },

  // Hooded orange siege mage, red chevron visor, ember spikes, ember staff
  cinder(group, M) {
    const { add, box, cyl, cone } = partFactory(group);

    const hood = new THREE.Mesh(
      new THREE.SphereGeometry(0.3, 18, 14, Math.PI / 2 + 0.6, Math.PI * 2 - 1.2),
      M.cloth,
    );
    hood.position.set(0, 1.82, -0.02);
    hood.scale.set(1.05, 1.12, 1.05);
    hood.castShadow = true;
    group.add(hood);
    add(cone(0.16, 0.34, M.suit, 10), 0, 2.06, -0.14).rotation.x = -0.45;
    add(cyl(0.26, 0.3, 0.16, M.cloth), 0, 1.62, -0.02, false);

    add(box(0.2, 0.12, 0.1, M.chrome), 0, 1.69, 0.2, false);
    [-1, 1].forEach((s) => {
      add(box(0.14, 0.04, 0.04, M.glow), s * 0.07, 1.8, 0.255, false).rotation.z = -s * 0.4;
    });

    for (let i = 0; i < 8; i += 1) {
      const a = -1.15 + (i / 7) * 2.3;
      add(
        cone(0.05, 0.3, M.accent, 6),
        Math.sin(a) * 0.36,
        1.6 + Math.cos(a) * 0.12,
        -0.16,
        false,
      ).rotation.set(-0.5, 0, -a * 0.9);
    }

    add(cyl(0.075, 0.075, 0.05, M.glow, 6), 0, 1.38, 0.31, false).rotation.x = Math.PI / 2;

    const staff = new THREE.Group();
    const tip = new THREE.Mesh(new THREE.ConeGeometry(0.055, 0.2, 8), M.glow);
    tip.position.y = 1.02;
    staff.add(
      new THREE.Mesh(new THREE.CylinderGeometry(0.022, 0.022, 1.9, 8), M.chrome),
      new THREE.Mesh(new THREE.CylinderGeometry(0.013, 0.013, 1.86, 6), M.glow),
      tip,
    );
    staff.position.set(0.33, 1.1, 0.2);
    staff.rotation.set(0.16, 0, -0.2);
    group.add(staff);
  },

  // Mustard suit, white apron, cyan goggles, harness, rivet gun
  gearwork(group, M) {
    const { add, box, cyl, sph, tor } = partFactory(group);

    add(box(0.34, 0.44, 0.05, M.plate), 0, 1.16, 0.26);
    add(sph(0.17, M.plate), 0, 1.38, 0.26, false).scale.set(1, 0.62, 0.32);
    add(cyl(0.2, 0.24, 0.16, M.cloth, 12), 0, 1.6, 0, false);

    [-1, 1].forEach((s) => {
      add(box(0.055, 0.34, 0.05, M.chrome), s * 0.15, 1.5, 0.27, false).rotation.x = -0.1;
      add(tor(0.075, 0.022, M.chrome, 16), s * 0.09, 1.8, 0.26, false);
      add(sph(0.055, M.glow, 10), s * 0.09, 1.8, 0.255, false).scale.set(1, 1, 0.5);
      add(cyl(0.045, 0.045, 0.18, M.chrome, 8), s * 0.22, 0.84, 0.08, false);
    });

    const gun = new THREE.Group();
    const drum = new THREE.Mesh(new THREE.CylinderGeometry(0.09, 0.09, 0.1, 12), M.plate);
    drum.rotation.z = Math.PI / 2;
    drum.position.z = -0.1;
    const nozzle = new THREE.Mesh(new THREE.CylinderGeometry(0.028, 0.028, 0.16, 8), M.glow);
    nozzle.rotation.x = Math.PI / 2;
    nozzle.position.z = 0.22;
    gun.add(new THREE.Mesh(new THREE.BoxGeometry(0.1, 0.12, 0.32), M.chrome), drum, nozzle);
    gun.position.set(0.3, 1.0, 0.3);
    group.add(gun);
  },

  // Magenta suit, glowing faceplate, waist hoop, white thigh armour, twin SMGs
  nova(group, M) {
    const { add, box, cyl, tor } = partFactory(group);

    add(tor(0.4, 0.018, M.glow, 44), 0, 0.97, 0, false).rotation.set(Math.PI / 2, 0, 0.1);

    [-1, 1].forEach((s) => {
      add(box(0.17, 0.22, 0.2, M.plate), s * 0.19, 0.63, 0.05);
      add(box(0.14, 0.1, 0.18, M.plate), s * 0.2, 0.84, 0.03, false);
    });

    [-1, 1].forEach((s) => {
      const gun = new THREE.Group();
      const barrel = new THREE.Mesh(new THREE.CylinderGeometry(0.022, 0.022, 0.12, 8), M.chrome);
      barrel.rotation.x = Math.PI / 2;
      barrel.position.z = 0.18;
      const mag = new THREE.Mesh(new THREE.BoxGeometry(0.05, 0.13, 0.06), M.plate);
      mag.position.set(0, -0.1, 0.02);
      gun.add(new THREE.Mesh(new THREE.BoxGeometry(0.07, 0.1, 0.26), M.chrome), barrel, mag);
      gun.position.set(s * 0.36, 0.9, 0.18);
      gun.rotation.set(0, s * 0.12, s * 0.06);
      group.add(gun);
    });
  },

  // Violet suit, cape, cyan halo, long rail rifle and a floating survey orb
  prism(group, M) {
    const { add, box, cyl, sph, tor } = partFactory(group);

    const cape = new THREE.Mesh(
      new THREE.CylinderGeometry(0.24, 0.56, 1.24, 18, 1, true, Math.PI * 0.55, Math.PI * 0.9),
      M.cloth,
    );
    cape.position.set(0, 1.12, -0.08);
    cape.castShadow = true;
    group.add(cape);
    add(cyl(0.2, 0.27, 0.2, M.cloth, 14), 0, 1.63, 0, false);
    add(tor(0.2, 0.016, M.glow, 32), 0, 2.14, 0, false).rotation.x = Math.PI / 2;

    const rifle = new THREE.Group();
    const core = new THREE.Mesh(new THREE.BoxGeometry(0.035, 0.035, 0.86), M.glow);
    core.position.z = 0.05;
    const muzzle = new THREE.Mesh(new THREE.CylinderGeometry(0.022, 0.03, 0.18, 8), M.chrome);
    muzzle.rotation.x = Math.PI / 2;
    muzzle.position.z = 0.47;
    const scope = new THREE.Mesh(new THREE.BoxGeometry(0.05, 0.05, 0.22), M.plate);
    scope.position.set(0, 0.08, -0.05);
    rifle.add(new THREE.Mesh(new THREE.BoxGeometry(0.07, 0.11, 0.8), M.chrome), core, muzzle, scope);
    rifle.position.set(0.16, 1.02, 0.32);
    rifle.rotation.set(0.22, -0.3, -0.16);
    group.add(rifle);

    add(sph(0.075, M.glow, 10), 0.48, 1.72, 0.05, false);
    add(tor(0.1, 0.012, M.chrome, 18), 0.48, 1.72, 0.05, false).rotation.set(0.4, 0.2, 0);
  },
};

export function addSignature(group, M, hero) {
  const build = SIGNATURES[hero.id];
  if (build) build(group, M, hero);
}