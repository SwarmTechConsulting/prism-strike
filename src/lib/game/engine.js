import * as THREE from "three";
import { ARENA, buildArena } from "./arena";
import { HEROES, getHero } from "./heroes";
import { getMode } from "./modes";
import {
  updateAura,
  updateDrones,
  updateFields,
  updateHealthPacks,
  updateMines,
  updateProjectiles,
} from "./systems";
import { updateBot } from "./bots";
import { glowTexture, surface } from "./textures";
import { installControls, readControls } from "./controls";

const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const rand = (a, b) => a + Math.random() * (b - a);
const RADIUS = 0.45;
const tmpColor = new THREE.Color();
const BOT_NAMES = ["Vex", "Juno", "Halo", "Rook", "Pixel", "Tamsin", "Orbit", "Cobalt"];
const TEAM_COLORS = { blue: 0x3b82f6, red: 0xff5c8a };

export class GameEngine {
  constructor({ canvas, modeId, heroId, onState, onEnd }) {
    this.canvas = canvas;
    this.mode = getMode(modeId);
    this.heroId = heroId;
    this.onState = onState || (() => {});
    this.onEnd = onEnd || (() => {});

    this.combatants = [];
    this.projectiles = [];
    this.effects = [];
    this.drones = [];
    this.mines = [];
    this.fields = [];
    this.healthPacks = [];
    this.killFeed = [];
    this.keys = new Set();
    this.settings = readControls();
    this.aiming = false;
    this.sprinting = false;
    this.scoreboard = false;
    this.meleeCd = 0;
    this.meleeT = 0;
    this.aimBlend = 0;

    this.yaw = 0;
    this.pitch = 0;
    this.recoil = 0;
    this.bobPhase = 0;
    this.firing = false;
    this.locked = false;
    this.paused = true;
    this.ended = false;
    this.disposed = false;

    this.score = { blue: 0, red: 0 };
    this.roundWins = { blue: 0, red: 0 };
    this.roundNumber = 1;
    this.roundOver = false;
    this.roundResetT = 0;
    this.timeLeft = this.mode.duration || 0;
    this.elapsed = 0;
    this.zoneCounts = { blue: 0, red: 0 };
    this.ultimatesUsed = 0;
    this.hitTick = 0;
    this.hurtTick = 0;
    this.hurtAmount = 0;
    this.hudAcc = 0;
    this.idSeq = 0;
    this.botNameIdx = 0;
    this.zonePos = new THREE.Vector3(ARENA.zone.x, 0, ARENA.zone.z);

    this.initScene();
    this.initMatch();
    this.bindEvents();
    this.resize();
    this.last = performance.now();
    this.loop = this.loop.bind(this);
    this.raf = requestAnimationFrame(this.loop);
    this.pushHud();
  }

  // ---------------------------------------------------------------- scene
  initScene() {
    this.scene = new THREE.Scene();
    this.scene.fog = new THREE.Fog(0xdfefff, 110, 300);

    this.camera = new THREE.PerspectiveCamera(76, 1, 0.1, 700);
    this.camera.rotation.order = "YXZ";

    this.renderer = new THREE.WebGLRenderer({ canvas: this.canvas, antialias: true });
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 1.75));
    this.renderer.shadowMap.enabled = true;
    this.renderer.shadowMap.type = THREE.PCFSoftShadowMap;

    const sky = new THREE.Mesh(
      new THREE.SphereGeometry(460, 24, 16),
      new THREE.ShaderMaterial({
        uniforms: {
          topColor: { value: new THREE.Color("#7fd0ff") },
          bottomColor: { value: new THREE.Color("#fff4d6") },
        },
        vertexShader: `
          varying vec3 vPos;
          void main() {
            vPos = position;
            gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
          }
        `,
        fragmentShader: `
          uniform vec3 topColor;
          uniform vec3 bottomColor;
          varying vec3 vPos;
          void main() {
            float h = normalize(vPos).y * 0.5 + 0.5;
            gl_FragColor = vec4(mix(bottomColor, topColor, smoothstep(0.0, 1.0, h)), 1.0);
          }
        `,
        side: THREE.BackSide,
        depthWrite: false,
      }),
    );
    this.scene.add(sky);

    const hemi = new THREE.HemisphereLight(0xd6ecff, 0xffe9bf, 0.95);
    this.scene.add(hemi);

    const sun = new THREE.DirectionalLight(0xfff2cf, 2.3);
    sun.position.set(70, 95, 45);
    sun.castShadow = true;
    sun.shadow.mapSize.set(1536, 1536);
    sun.shadow.camera.left = -62;
    sun.shadow.camera.right = 62;
    sun.shadow.camera.top = 62;
    sun.shadow.camera.bottom = -62;
    sun.shadow.camera.near = 1;
    sun.shadow.camera.far = 260;
    sun.shadow.bias = -0.0012;
    sun.shadow.normalBias = 0.03;
    this.scene.add(sun);
    this.sun = sun;

    const fill = new THREE.DirectionalLight(0xcfe6ff, 0.5);
    fill.position.set(-60, 45, -70);
    this.scene.add(fill);

    // sun bloom in the sky
    const sunGlow = new THREE.Sprite(
      new THREE.SpriteMaterial({
        map: glowTexture(),
        color: 0xfff4d0,
        transparent: true,
        depthWrite: false,
        fog: false,
        blending: THREE.AdditiveBlending,
      }),
    );
    sunGlow.position.copy(sun.position).multiplyScalar(2.8);
    sunGlow.scale.setScalar(210);
    this.scene.add(sunGlow);

    // prism corner lights: coloured bounce around the arena
    [
      [-34, 9, -34, 0xff5c8a],
      [34, 9, -34, 0x22d3ee],
      [-34, 9, 34, 0xa3e635],
      [34, 9, 34, 0xa855f7],
    ].forEach(([x, y, z, color]) => {
      const light = new THREE.PointLight(color, 240, 74, 2);
      light.position.set(x, y, z);
      this.scene.add(light);
    });

    // beacon over the control point, tinted by whoever holds it
    this.zoneLight = new THREE.PointLight(0xffffff, 300, 52, 2);
    this.zoneLight.position.set(ARENA.zone.x, 7, ARENA.zone.z);
    this.scene.add(this.zoneLight);

    const arenaData = buildArena(this.scene);
    this.colliders = arenaData.colliders;
    this.coverMeshes = arenaData.coverMeshes;
    this.raycaster = new THREE.Raycaster();

    this.initHealthPacks();
  }

  initHealthPacks() {
    ARENA.healthPackSpots.forEach((spot) => {
      const group = new THREE.Group();
      const box = new THREE.Mesh(
        new THREE.BoxGeometry(0.62, 0.62, 0.62),
        new THREE.MeshLambertMaterial({ color: 0x2ee6a8, emissive: 0x0f7a58 }),
      );
      const barA = new THREE.Mesh(
        new THREE.BoxGeometry(0.4, 0.12, 0.08),
        new THREE.MeshBasicMaterial({ color: 0xffffff }),
      );
      barA.position.z = 0.32;
      const barB = barA.clone();
      barB.rotation.z = Math.PI / 2;
      group.add(box, barA, barB);
      group.position.set(spot.x, spot.y + 0.9, spot.z);
      group.castShadow = true;
      this.scene.add(group);
      this.healthPacks.push({
        mesh: group,
        pos: new THREE.Vector3(spot.x, spot.y, spot.z),
        active: true,
        respawnT: 0,
      });
    });
  }

  // ---------------------------------------------------------------- match
  initMatch() {
    const spawn = ARENA.spawns;
    const playerHero = getHero(this.heroId);

    this.player = this.makeCombatant({
      name: "You",
      team: "blue",
      hero: playerHero,
      isPlayer: true,
      spawn: { x: spawn.blue.x, z: spawn.blue.z },
    });

    const mateClasses = ["fighter", "mage", "healer"].filter((c) => c !== playerHero.className);
    const offsets = [
      { x: -4.5, z: 2 },
      { x: 4.5, z: 2 },
    ];
    mateClasses.slice(0, 2).forEach((cls, i) => {
      const options = HEROES.filter((h) => h.className === cls);
      this.makeCombatant({
        name: BOT_NAMES[this.botNameIdx++ % BOT_NAMES.length],
        team: "blue",
        hero: options[i % options.length],
        spawn: { x: spawn.blue.x + offsets[i].x, z: spawn.blue.z + offsets[i].z },
      });
    });

    ["fighter", "mage", "healer"].forEach((cls, i) => {
      const options = HEROES.filter((h) => h.className === cls);
      this.makeCombatant({
        name: BOT_NAMES[this.botNameIdx++ % BOT_NAMES.length],
        team: "red",
        hero: options[i % options.length],
        spawn: { x: spawn.red.x + (i - 1) * 4.5, z: spawn.red.z - 2 },
      });
    });

    this.initViewModel();
  }

  initViewModel() {
    const hero = this.player.hero;
    const group = new THREE.Group();
    const body = new THREE.Mesh(
      new THREE.BoxGeometry(0.13, 0.15, 0.55),
      new THREE.MeshLambertMaterial({ color: 0x2b2440 }),
    );
    const accent = new THREE.Mesh(
      new THREE.BoxGeometry(0.1, 0.05, 0.24),
      new THREE.MeshBasicMaterial({ color: hero.glow }),
    );
    accent.position.set(0, 0.07, -0.06);
    const grip = new THREE.Mesh(
      new THREE.BoxGeometry(0.09, 0.18, 0.11),
      new THREE.MeshLambertMaterial({ color: hero.color }),
    );
    grip.position.set(0, -0.13, 0.11);
    group.add(body, accent, grip);
    group.position.set(0.3, -0.27, -0.62);
    group.rotation.set(0.02, -0.07, 0.04);
    this.camera.add(group);
    this.scene.add(this.camera);
    this.viewModel = group;

    this.muzzleLight = new THREE.PointLight(hero.glow, 0, 18, 2);
    this.muzzleLight.position.set(0.22, -0.14, -0.5);
    this.camera.add(this.muzzleLight);
  }

  makeCombatant({ name, team, hero, isPlayer = false, spawn }) {
    const maxHp = isPlayer ? hero.hp : Math.round(hero.hp * 0.85);
    const c = {
      id: `c${this.idSeq++}`,
      name,
      team,
      hero,
      isPlayer,
      hp: maxHp,
      maxHp,
      shield: 0,
      pos: new THREE.Vector3(spawn.x, 0, spawn.z),
      vel: new THREE.Vector3(),
      yaw: team === "blue" ? Math.PI : 0,
      alive: true,
      respawnIn: 0,
      spawnGuardT: 1.2,
      kills: 0,
      deaths: 0,
      damage: 0,
      streak: 0,
      bestStreak: 0,
      ultCharge: 0,
      abilityCd: 0,
      fireCd: 0,
      reloadT: 0,
      ammo: hero.weapon.ammo,
      buff: { speedT: 0, dmgT: 0, auraT: 0, auraTick: 0 },
      dashT: 0,
      dashDir: new THREE.Vector3(),
      dashHitIds: [],
      grounded: true,
      crouching: false,
      target: null,
      thinkT: rand(0, 0.4),
      strafeDir: Math.random() > 0.5 ? 1 : -1,
      pref: hero.className === "fighter" ? 7 : hero.className === "mage" ? 22 : 14,
      mesh: null,
    };
    if (!isPlayer) {
      c.mesh = this.createBotMesh(hero, team);
      c.mesh.position.copy(c.pos);
      c.mesh.rotation.y = c.yaw;
      this.scene.add(c.mesh);
    }
    this.combatants.push(c);
    return c;
  }

  createBotMesh(hero, team) {
    const group = new THREE.Group();
    const body = new THREE.Mesh(
      new THREE.CapsuleGeometry(0.38, 0.8, 4, 10),
      new THREE.MeshStandardMaterial({
        color: hero.color,
        map: surface("suit"),
        roughness: 0.55,
        metalness: 0.14,
        emissive: new THREE.Color(hero.color),
        emissiveIntensity: 0.14,
      }),
    );
    body.position.y = 1.02;
    body.castShadow = true;
    group.add(body);

    const head = new THREE.Mesh(
      new THREE.SphereGeometry(0.27, 12, 10),
      new THREE.MeshLambertMaterial({ color: 0xffe2c4 }),
    );
    head.position.y = 1.7;
    head.castShadow = true;
    group.add(head);

    const visor = new THREE.Mesh(
      new THREE.BoxGeometry(0.34, 0.12, 0.12),
      new THREE.MeshBasicMaterial({ color: hero.glow }),
    );
    visor.position.set(0, 1.72, 0.24);
    group.add(visor);

    const shoulders = new THREE.Mesh(
      new THREE.BoxGeometry(0.96, 0.2, 0.42),
      new THREE.MeshLambertMaterial({ color: hero.glow }),
    );
    shoulders.position.y = 1.42;
    shoulders.castShadow = true;
    group.add(shoulders);

    const ring = new THREE.Mesh(
      new THREE.RingGeometry(0.45, 0.58, 20),
      new THREE.MeshBasicMaterial({
        color: TEAM_COLORS[team],
        transparent: true,
        opacity: 0.85,
        side: THREE.DoubleSide,
      }),
    );
    ring.rotation.x = -Math.PI / 2;
    ring.position.y = 0.03;
    group.add(ring);

    // class silhouette details
    if (hero.className === "fighter") {
      [-0.46, 0.46].forEach((x) => {
        const pad = new THREE.Mesh(
          new THREE.BoxGeometry(0.26, 0.16, 0.36),
          new THREE.MeshStandardMaterial({
            color: hero.glow,
            roughness: 0.35,
            metalness: 0.4,
          }),
        );
        pad.position.set(x, 1.44, 0);
        pad.castShadow = true;
        group.add(pad);
      });
    } else if (hero.className === "mage") {
      const cape = new THREE.Mesh(
        new THREE.BoxGeometry(0.64, 1.05, 0.08),
        new THREE.MeshStandardMaterial({ color: hero.glow, roughness: 0.75 }),
      );
      cape.position.set(0, 1.0, -0.34);
      cape.rotation.x = 0.1;
      cape.castShadow = true;
      group.add(cape);
      const orb = new THREE.Mesh(
        new THREE.SphereGeometry(0.13, 10, 8),
        new THREE.MeshBasicMaterial({ color: hero.glow }),
      );
      orb.position.set(0.52, 1.6, 0.12);
      group.add(orb);
    } else {
      const pack = new THREE.Mesh(
        new THREE.BoxGeometry(0.54, 0.52, 0.24),
        new THREE.MeshStandardMaterial({ color: hero.glow, roughness: 0.5, metalness: 0.2 }),
      );
      pack.position.set(0, 1.18, -0.36);
      pack.castShadow = true;
      const cross = new THREE.Mesh(
        new THREE.BoxGeometry(0.09, 0.32, 0.06),
        new THREE.MeshBasicMaterial({ color: 0xff4d6d }),
      );
      cross.position.set(0, 1.2, -0.5);
      const crossB = cross.clone();
      crossB.rotation.z = Math.PI / 2;
      group.add(pack, cross, crossB);
    }

    return group;
  }

  // ---------------------------------------------------------------- events
  // Input binding, pointer lock and control settings live in ./controls

  resize() {
    if (!this.renderer) return;
    const parent = this.canvas.parentElement;
    const w = parent?.clientWidth || this.canvas.clientWidth || 960;
    const h = parent?.clientHeight || this.canvas.clientHeight || 540;
    if (w === 0 || h === 0) return;
    this.renderer.setSize(w, h, false);
    this.camera.aspect = w / h;
    this.camera.updateProjectionMatrix();
  }

  // ---------------------------------------------------------------- loop
  loop(now) {
    if (this.disposed) return;
    const dt = Math.min(0.05, (now - this.last) / 1000);
    this.last = now;
    if (!this.paused && !this.ended) this.update(dt);
    this.updateCamera(dt);
    this.renderer.render(this.scene, this.camera);
    this.raf = requestAnimationFrame(this.loop);
  }

  update(dt) {
    this.elapsed += dt;
    this.hurtAmount = Math.max(0, this.hurtAmount - dt * 1.6);
    if (this.mode.duration) this.timeLeft = Math.max(0, this.timeLeft - dt);

    this.updatePlayer(dt);
    this.combatants.forEach((c) => {
      if (!c.isPlayer) updateBot(this, c, dt);
    });
    updateHealthPacks(this, dt);
    updateProjectiles(this, dt);
    updateDrones(this, dt);
    updateMines(this, dt);
    updateFields(this, dt);
    updateAura(this, dt);
    this.updateEffects(dt);
    this.updateRules(dt);

    if (this.zoneLight) {
      const blue = this.zoneCounts.blue;
      const red = this.zoneCounts.red;
      tmpColor.set(blue > red ? 0x3b82f6 : red > blue ? 0xff5c8a : 0xffffff);
      this.zoneLight.color.lerp(tmpColor, Math.min(1, dt * 4));
      this.zoneLight.intensity = 300 + Math.sin(this.elapsed * 3) * 70;
    }

    this.hudAcc += dt;
    if (this.hudAcc > 0.08) {
      this.hudAcc = 0;
      this.pushHud();
    }
  }

  updateCamera(dt) {
    const p = this.player;
    if (!p) return;
    const eye = p.crouching ? 1.12 : 1.62;
    const moving = Math.hypot(p.vel.x, p.vel.z);
    this.bobPhase += dt * moving * 1.7;
    const bob = p.grounded ? Math.sin(this.bobPhase) * 0.018 * Math.min(1, moving / 5) : 0;
    this.camera.position.set(p.pos.x, p.pos.y + eye + bob, p.pos.z);
    this.recoil = Math.max(0, this.recoil - dt * 0.55);
    this.camera.rotation.set(clamp(this.pitch, -1.45, 1.45) + this.recoil, this.yaw, 0, "YXZ");

    if (this.muzzleLight) {
      this.muzzleLight.intensity = Math.max(0, this.muzzleLight.intensity - dt * 400);
    }

    // aim down sights narrows the view, sprinting widens it
    this.aimBlend += ((this.aiming ? 1 : 0) - this.aimBlend) * Math.min(1, dt * 12);
    const zoom = this.aiming ? (p.hero.className === "mage" ? 0.6 : 0.8) : 1;
    const fovTarget = 76 * zoom * (this.sprinting ? 1.07 : 1);
    if (Math.abs(this.camera.fov - fovTarget) > 0.04) {
      this.camera.fov += (fovTarget - this.camera.fov) * Math.min(1, dt * 9);
      this.camera.updateProjectionMatrix();
    }

    if (this.viewModel) {
      const swing = this.meleeT > 0 ? Math.sin((1 - this.meleeT / 0.28) * Math.PI) : 0;
      this.viewModel.position.set(
        0.3 - this.aimBlend * 0.14,
        -0.27 + bob * 0.8 + this.aimBlend * 0.05,
        -0.62 + this.recoil * 1.6 - this.aimBlend * 0.08,
      );
      this.viewModel.rotation.set(0.02 - swing * 0.9, -0.07 + swing * 0.55, 0.04 - swing * 0.6);
    }
  }

  // ---------------------------------------------------------------- player
  updatePlayer(dt) {
    const p = this.player;
    p.fireCd = Math.max(0, p.fireCd - dt);
    p.abilityCd = Math.max(0, p.abilityCd - dt);
    p.spawnGuardT = Math.max(0, p.spawnGuardT - dt);
    p.buff.speedT = Math.max(0, p.buff.speedT - dt);
    p.buff.dmgT = Math.max(0, p.buff.dmgT - dt);

    if (!p.alive) {
      if (this.mode.id === "elim") return;
      p.respawnIn -= dt;
      if (p.respawnIn <= 0) this.respawn(p);
      return;
    }

    if (p.reloadT > 0) {
      p.reloadT -= dt;
      if (p.reloadT <= 0) p.ammo = p.hero.weapon.ammo;
    }

    const sprint = this.keys.has("ShiftLeft") || this.keys.has("ShiftRight");
    p.crouching =
      this.keys.has("ControlLeft") || this.keys.has("ControlRight") || this.keys.has("KeyC");
    this.sprinting = sprint && !p.crouching && !this.aiming;
    this.meleeCd = Math.max(0, this.meleeCd - dt);
    this.meleeT = Math.max(0, this.meleeT - dt);

    const forward = new THREE.Vector3(-Math.sin(this.yaw), 0, -Math.cos(this.yaw));
    const right = new THREE.Vector3(Math.cos(this.yaw), 0, -Math.sin(this.yaw));
    const dir = new THREE.Vector3();
    if (this.keys.has("KeyW") || this.keys.has("ArrowUp")) dir.add(forward);
    if (this.keys.has("KeyS") || this.keys.has("ArrowDown")) dir.sub(forward);
    if (this.keys.has("KeyD") || this.keys.has("ArrowRight")) dir.add(right);
    if (this.keys.has("KeyA") || this.keys.has("ArrowLeft")) dir.sub(right);
    if (dir.lengthSq() > 0) dir.normalize();

    let speed = p.hero.speed;
    if (this.sprinting) speed *= 1.22;
    if (p.crouching) speed *= 0.55;
    if (this.aiming) speed *= 0.74;
    if (p.buff.speedT > 0) speed *= 1.35;

    if (p.dashT > 0) {
      p.dashT -= dt;
      p.vel.x = p.dashDir.x * 26;
      p.vel.z = p.dashDir.z * 26;
      this.combatants.forEach((e) => {
        if (!e.alive || e.team === p.team) return;
        if (e.pos.distanceTo(p.pos) < 2.3 && !p.dashHitIds.includes(e.id)) {
          p.dashHitIds.push(e.id);
          this.applyDamage(e, 45, p);
        }
      });
    } else {
      p.vel.x += (dir.x * speed - p.vel.x) * Math.min(1, dt * 12);
      p.vel.z += (dir.z * speed - p.vel.z) * Math.min(1, dt * 12);
    }

    if (this.keys.has("Space") && p.grounded) {
      p.vel.y = 7.4;
      p.grounded = false;
    }

    this.moveEntity(p, dt);

    if (this.firing && p.fireCd <= 0 && p.reloadT <= 0) this.playerShoot();
  }

  startReload(p) {
    if (!p || !p.alive || p.reloadT > 0) return;
    if (p.ammo >= p.hero.weapon.ammo) return;
    p.reloadT = p.hero.weapon.reload;
  }

  playerShoot() {
    const p = this.player;
    const w = p.hero.weapon;
    if (p.ammo <= 0) {
      this.startReload(p);
      return;
    }
    p.ammo -= 1;
    p.fireCd = w.cooldown;

    const dmgMul = p.buff.dmgT > 0 ? 1.5 : 1;
    const origin = this.camera.position.clone();
    const baseDir = new THREE.Vector3();
    this.camera.getWorldDirection(baseDir);
    const right = new THREE.Vector3().setFromMatrixColumn(this.camera.matrixWorld, 0);
    const muzzle = origin
      .clone()
      .addScaledVector(baseDir, 0.75)
      .addScaledVector(right, 0.22)
      .add(new THREE.Vector3(0, -0.16, 0));

    if (this.muzzleLight) this.muzzleLight.intensity = 90;

    const pellets = w.pellets || 1;
    for (let i = 0; i < pellets; i += 1) {
      const dir = this.spreadDir(baseDir, w.spread * (this.aiming ? 0.35 : 1));
      const hit = this.castRay(origin, dir, w.range, p.team, p.id);
      this.addTracer(muzzle, hit.point, p.hero.glow);
      if (hit.type === "entity") {
        this.applyDamage(hit.entity, w.damage * dmgMul, p);
        this.addFlash(hit.point, "#ffe066", 0.6);
      } else if (hit.type === "cover") {
        this.addFlash(hit.point, "#ffffff", 0.45);
      }
    }

    this.recoil = Math.min(0.075, this.recoil + (w.type === "sniper" ? 0.06 : 0.014));
    if (p.ammo <= 0) this.startReload(p);
  }

  melee() {
    const p = this.player;
    if (!p || !p.alive || this.meleeCd > 0 || this.paused || this.ended) return;
    this.meleeCd = 0.75;
    this.meleeT = 0.28;
    const dir = new THREE.Vector3();
    this.camera.getWorldDirection(dir);
    const origin = this.camera.position.clone();
    const damage = p.hero.className === "fighter" ? 46 : 28;

    this.combatants.forEach((e) => {
      if (!e.alive || e.team === p.team) return;
      const chest = e.pos.clone().setY(e.pos.y + 1.1);
      const to = chest.clone().sub(origin);
      if (to.length() > 3.2) return;
      if (to.normalize().dot(dir) < 0.45) return;
      if (!this.hasLineOfSight(origin, chest)) return;
      this.applyDamage(e, damage, p);
      this.addFlash(chest, "#fff2b0", 0.7);
    });

    this.addRing(origin.clone().addScaledVector(dir, 1.5), p.hero.glow, 1.6, 0.22);
    this.pushHud();
  }

  // ---------------------------------------------------------------- abilities
  useAbility() {
    const p = this.player;
    if (!p.alive || p.abilityCd > 0 || this.paused) return;
    const kind = p.hero.ability.kind;
    p.abilityCd = p.hero.ability.cooldown;
    const dir = new THREE.Vector3();
    this.camera.getWorldDirection(dir);
    const flat = new THREE.Vector3(dir.x, 0, dir.z).normalize();

    if (kind === "dash") {
      p.dashT = 0.22;
      p.dashDir.copy(flat);
      p.dashHitIds = [];
      this.addRing(p.pos, p.hero.color, 4, 0.3);
    } else if (kind === "slam") {
      this.areaDamage(p.pos, 7, 45, p);
      this.addRing(p.pos, p.hero.color, 9, 0.45);
    } else if (kind === "drone") {
      this.spawnDrone(p, flat);
    } else if (kind === "orb") {
      this.spawnProjectile({
        pos: this.camera.position.clone().addScaledVector(dir, 1),
        vel: dir.clone().multiplyScalar(30),
        damage: 55,
        radius: 4.5,
        team: p.team,
        ownerId: p.id,
        color: p.hero.color,
        kind: "orb",
        homing: true,
      });
    } else if (kind === "healField") {
      this.spawnHealField(p);
    } else if (kind === "mine") {
      this.spawnMine(p, p.pos.clone());
    }
    this.pushHud();
  }

  useUltimate() {
    const p = this.player;
    if (!p.alive || p.ultCharge < 100 || this.paused) return;
    p.ultCharge = 0;
    this.ultimatesUsed += 1;
    const kind = p.hero.ultimate.kind;
    const dir = new THREE.Vector3();
    this.camera.getWorldDirection(dir);
    const aimPoint = this.camera.position.clone().addScaledVector(dir, 20);

    if (kind === "overdrive") {
      this.areaDamage(p.pos, 9, 60, p);
      p.buff.speedT = 8;
      p.buff.dmgT = 8;
      this.addRing(p.pos, p.hero.color, 15, 0.65);
    } else if (kind === "aura") {
      p.buff.auraT = 5;
      p.buff.auraTick = 0;
      this.addRing(p.pos, p.hero.color, 8, 0.5);
    } else if (kind === "beam") {
      this.castBeam(p, dir, 220);
    } else if (kind === "barrage") {
      const isGear = p.hero.id === "gearwork";
      this.spawnBarrage(aimPoint, p, isGear ? 6 : 10, isGear ? 60 : 70);
    } else if (kind === "teamHeal") {
      this.combatants.forEach((e) => {
        if (e.team !== p.team || !e.alive) return;
        e.hp = Math.min(e.maxHp, e.hp + 160);
        e.shield = Math.max(e.shield, 60);
        this.addRing(e.pos, 0x22d3a8, 4, 0.5);
      });
    }
    this.pushHud();
  }

  castBeam(owner, dir, damage) {
    const origin = owner.isPlayer ? this.camera.position.clone() : owner.pos.clone().setY(1.5);
    const hit = this.castRay(origin, dir, 140, owner.team, owner.id);
    const end = hit.point;
    const lineLen = origin.distanceTo(end);
    this.combatants.forEach((e) => {
      if (!e.alive || e.team === owner.team) return;
      const toE = e.pos.clone().setY(1).sub(origin);
      const t = toE.dot(dir);
      if (t < 0 || t > lineLen) return;
      const closest = origin.clone().addScaledVector(dir, t);
      if (closest.distanceTo(e.pos.clone().setY(1)) < 2.4) this.applyDamage(e, damage, owner);
    });
    this.addBeam(origin, end, owner.hero.color);
  }

  spawnBarrage(center, owner, count, damage) {
    for (let i = 0; i < count; i += 1) {
      const target = center
        .clone()
        .add(new THREE.Vector3(rand(-9, 9), 0, rand(-9, 9)));
      const start = target.clone().add(new THREE.Vector3(rand(-5, 5), 30 + rand(0, 8), rand(-5, 5)));
      this.spawnProjectile({
        pos: start,
        vel: new THREE.Vector3(target.x - start.x, -30, target.z - start.z),
        damage,
        radius: 4.6,
        team: owner.team,
        ownerId: owner.id,
        color: owner.hero.color,
        kind: "meteor",
      });
    }
  }

  spawnProjectile({ pos, vel, damage, radius, team, ownerId, color, kind, homing }) {
    const mesh = new THREE.Mesh(
      new THREE.SphereGeometry(kind === "meteor" ? 0.45 : 0.3, 10, 8),
      new THREE.MeshBasicMaterial({ color }),
    );
    mesh.position.copy(pos);
    this.scene.add(mesh);
    this.projectiles.push({
      pos: pos.clone(),
      vel: vel.clone(),
      mesh,
      damage,
      radius,
      team,
      ownerId,
      color,
      kind,
      homing: !!homing,
      life: 6,
    });
  }

  spawnDrone(owner, dir) {
    const group = new THREE.Group();
    const core = new THREE.Mesh(
      new THREE.SphereGeometry(0.28, 10, 8),
      new THREE.MeshLambertMaterial({ color: owner.hero.glow }),
    );
    const halo = new THREE.Mesh(
      new THREE.TorusGeometry(0.42, 0.05, 6, 16),
      new THREE.MeshBasicMaterial({ color: owner.hero.color }),
    );
    halo.rotation.x = Math.PI / 2;
    group.add(core, halo);
    group.position
      .copy(owner.pos)
      .add(new THREE.Vector3(0, 1.9, 0))
      .addScaledVector(dir.clone().setY(0).normalize(), 1.8);
    this.scene.add(group);
    this.drones.push({
      mesh: group,
      pos: group.position.clone(),
      team: owner.team,
      ownerId: owner.id,
      life: 12,
      fireCd: 0.8,
      color: owner.hero.color,
      glow: owner.hero.glow,
      home: group.position.clone(),
    });
  }

  spawnMine(owner, pos) {
    const mesh = new THREE.Mesh(
      new THREE.CylinderGeometry(0.36, 0.42, 0.16, 12),
      new THREE.MeshLambertMaterial({ color: owner.hero.color }),
    );
    mesh.position.set(pos.x, 0.12, pos.z);
    this.scene.add(mesh);
    this.mines.push({
      mesh,
      pos: new THREE.Vector3(pos.x, 0.12, pos.z),
      team: owner.team,
      ownerId: owner.id,
      armT: 1,
      color: owner.hero.color,
    });
  }

  spawnHealField(owner) {
    const disc = new THREE.Mesh(
      new THREE.CircleGeometry(9, 36),
      new THREE.MeshBasicMaterial({
        color: 0x22d3a8,
        transparent: true,
        opacity: 0.24,
        side: THREE.DoubleSide,
      }),
    );
    disc.rotation.x = -Math.PI / 2;
    disc.position.set(owner.pos.x, owner.pos.y + 0.06, owner.pos.z);
    this.scene.add(disc);
    this.fields.push({ disc, pos: owner.pos.clone(), team: owner.team, life: 5, color: 0x22d3a8 });
  }

  // ---------------------------------------------------------------- physics
  moveEntity(e, dt) {
    e.vel.y -= 22 * dt;
    e.pos.x += e.vel.x * dt;
    e.pos.z += e.vel.z * dt;
    this.resolveHorizontal(e.pos);
    const ground = this.groundHeightAt(e.pos.x, e.pos.z, e.pos.y);
    if (e.pos.y <= ground + 0.02) {
      e.pos.y = ground;
      if (e.vel.y < 0) e.vel.y = 0;
      e.grounded = true;
    } else {
      e.grounded = false;
    }
    e.pos.x = clamp(e.pos.x, -62, 62);
    e.pos.z = clamp(e.pos.z, -62, 62);
    if (e.mesh) {
      e.mesh.position.set(e.pos.x, e.pos.y, e.pos.z);
      e.mesh.rotation.y = e.yaw;
    }
  }

  resolveHorizontal(pos) {
    for (let iter = 0; iter < 2; iter += 1) {
      for (let i = 0; i < this.colliders.length; i += 1) {
        const c = this.colliders[i];
        if (pos.y >= c.maxY - 0.05) continue;
        if (c.maxY - pos.y <= 0.62) continue;
        if (c.minY > pos.y + 1.7) continue;
        const cx = clamp(pos.x, c.minX, c.maxX);
        const cz = clamp(pos.z, c.minZ, c.maxZ);
        const dx = pos.x - cx;
        const dz = pos.z - cz;
        const d2 = dx * dx + dz * dz;
        if (d2 > RADIUS * RADIUS) continue;
        if (d2 > 1e-5) {
          const d = Math.sqrt(d2);
          const push = RADIUS - d;
          pos.x += (dx / d) * push;
          pos.z += (dz / d) * push;
        } else {
          const left = pos.x - c.minX;
          const rightEdge = c.maxX - pos.x;
          const back = pos.z - c.minZ;
          const front = c.maxZ - pos.z;
          const m = Math.min(left, rightEdge, back, front);
          if (m === left) pos.x = c.minX - RADIUS;
          else if (m === rightEdge) pos.x = c.maxX + RADIUS;
          else if (m === back) pos.z = c.minZ - RADIUS;
          else pos.z = c.maxZ + RADIUS;
        }
      }
    }
  }

  groundHeightAt(x, z, feetY) {
    let ground = 0;
    for (let i = 0; i < this.colliders.length; i += 1) {
      const c = this.colliders[i];
      if (x < c.minX - 0.2 || x > c.maxX + 0.2 || z < c.minZ - 0.2 || z > c.maxZ + 0.2) continue;
      if (c.maxY <= feetY + 0.62 && c.maxY > ground) ground = c.maxY;
    }
    return ground;
  }

  // ---------------------------------------------------------------- combat
  spreadDir(dir, amount) {
    if (!amount) return dir.clone().normalize();
    const d = dir.clone().normalize();
    const up = Math.abs(d.y) > 0.9 ? new THREE.Vector3(1, 0, 0) : new THREE.Vector3(0, 1, 0);
    const side = new THREE.Vector3().crossVectors(d, up).normalize();
    const up2 = new THREE.Vector3().crossVectors(side, d).normalize();
    const a = Math.random() * Math.PI * 2;
    const r = Math.sqrt(Math.random()) * amount;
    return d
      .addScaledVector(side, Math.cos(a) * r)
      .addScaledVector(up2, Math.sin(a) * r)
      .normalize();
  }

  hasLineOfSight(from, to) {
    const a = from.clone().setY(from.y + 1.4);
    const b = to.clone().setY(to.y + 1.1);
    const dir = b.clone().sub(a);
    const dist = dir.length();
    if (dist < 0.5) return true;
    this.raycaster.set(a, dir.normalize());
    this.raycaster.near = 0.2;
    this.raycaster.far = dist - 0.3;
    return this.raycaster.intersectObjects(this.coverMeshes, false).length === 0;
  }

  castRay(origin, dir, maxDist, team, shooterId) {
    this.raycaster.set(origin, dir.clone().normalize());
    this.raycaster.near = 0.05;
    this.raycaster.far = maxDist;
    const hits = this.raycaster.intersectObjects(this.coverMeshes, false);
    let best = {
      dist: maxDist,
      type: null,
      point: origin.clone().addScaledVector(dir.clone().normalize(), maxDist),
      entity: null,
    };
    if (hits.length) {
      best = { dist: hits[0].distance, type: "cover", point: hits[0].point.clone(), entity: null };
    }
    for (let i = 0; i < this.combatants.length; i += 1) {
      const e = this.combatants[i];
      if (!e.alive || e.id === shooterId || e.team === team) continue;
      const center = e.pos.clone().setY(e.pos.y + (e.isPlayer && e.crouching ? 0.9 : 1.05));
      const toC = center.clone().sub(origin);
      const t = toC.dot(dir.clone().normalize());
      if (t < 0 || t > best.dist) continue;
      const closest = origin.clone().addScaledVector(dir.clone().normalize(), t);
      if (closest.distanceTo(center) <= 0.55) {
        best = { dist: t, type: "entity", point: closest, entity: e };
      }
    }
    return best;
  }

  applyDamage(target, amount, attacker) {
    if (!target || !target.alive || target.spawnGuardT > 0) return;
    let dmg = amount;
    if (target.shield > 0) {
      const absorbed = Math.min(target.shield, dmg);
      target.shield -= absorbed;
      dmg -= absorbed;
    }
    target.hp -= dmg;
    if (attacker && attacker !== target) {
      attacker.damage += amount;
      attacker.ultCharge = Math.min(100, attacker.ultCharge + amount * 0.38);
      if (attacker.isPlayer) this.hitTick += 1;
    }
    if (target.isPlayer) {
      this.hurtTick += 1;
      this.hurtAmount = Math.min(1, this.hurtAmount + amount / 110);
    }
    if (target.hp <= 0) this.kill(target, attacker);
  }

  areaDamage(center, radius, damage, owner) {
    this.combatants.forEach((e) => {
      if (!e.alive || (owner && e.team === owner.team)) return;
      const d = e.pos.distanceTo(center);
      if (d <= radius) this.applyDamage(e, damage * (1 - 0.3 * (d / radius)), owner);
    });
  }

  kill(target, attacker) {
    if (!target.alive) return;
    target.alive = false;
    target.hp = 0;
    target.deaths += 1;
    target.streak = 0;
    if (target.mesh) target.mesh.visible = false;

    const scorer = attacker && attacker !== target ? attacker : null;
    if (scorer) {
      scorer.kills += 1;
      scorer.streak += 1;
      scorer.bestStreak = Math.max(scorer.bestStreak, scorer.streak);
      scorer.ultCharge = Math.min(100, scorer.ultCharge + 15);
      if (this.mode.id === "tdm") this.score[scorer.team] += 1;
    }

    this.killFeed.unshift({
      id: `k${this.idSeq++}`,
      killer: scorer ? scorer.name : "Arena",
      victim: target.name,
      killerHero: scorer ? scorer.hero.callsign : "",
      victimHero: target.hero.callsign,
      killerTeam: scorer ? scorer.team : null,
      victimTeam: target.team,
      color: target.hero.color,
    });
    this.killFeed = this.killFeed.slice(0, 5);

    this.addFlash(target.pos.clone().setY(1), target.hero.color, 1.6);

    if (this.mode.id === "elim") {
      this.checkRoundEnd();
    } else {
      target.respawnIn = this.mode.id === "control" ? 4 : 3;
      if (this.mode.id === "tdm" && scorer && this.score[scorer.team] >= this.mode.target) {
        this.finishMatch(scorer.team);
      }
    }
  }

  respawn(e) {
    const spawn = e.team === "blue" ? ARENA.spawns.blue : ARENA.spawns.red;
    e.pos.set(spawn.x + rand(-4, 4), 0, spawn.z + rand(-2, 2));
    e.vel.set(0, 0, 0);
    e.hp = e.maxHp;
    e.shield = 0;
    e.alive = true;
    e.respawnIn = 0;
    e.spawnGuardT = 1.2;
    e.ammo = e.hero.weapon.ammo;
    e.reloadT = 0;
    e.target = null;
    e.yaw = e.team === "blue" ? Math.PI : 0;
    if (e.mesh) {
      e.mesh.visible = true;
      e.mesh.position.copy(e.pos);
      e.mesh.rotation.y = e.yaw;
    }
    if (e.isPlayer) {
      this.yaw = 0;
      this.pitch = 0;
      this.firing = false;
    }
  }

  checkRoundEnd() {
    if (this.mode.id !== "elim" || this.roundOver) return;
    const blueAlive = this.combatants.some((c) => c.team === "blue" && c.alive);
    const redAlive = this.combatants.some((c) => c.team === "red" && c.alive);
    if (blueAlive && redAlive) return;
    this.roundOver = true;
    this.roundResetT = 3.4;
    if (blueAlive) this.roundWins.blue += 1;
    else if (redAlive) this.roundWins.red += 1;
    this.killFeed.unshift({
      id: `r${this.idSeq++}`,
      killer: blueAlive ? "Your team" : redAlive ? "Enemy team" : "Nobody",
      victim: "takes the round",
      killerHero: "",
      victimHero: "",
      killerTeam: blueAlive ? "blue" : "red",
      victimTeam: null,
      color: "#8b5cf6",
    });
  }

  resetRound() {
    this.roundOver = false;
    this.roundNumber += 1;
    const blueSpawn = ARENA.spawns.blue;
    const redSpawn = ARENA.spawns.red;
    let blueIdx = 0;
    let redIdx = 0;
    this.combatants.forEach((c) => {
      const isBlue = c.team === "blue";
      const base = isBlue ? blueSpawn : redSpawn;
      const idx = isBlue ? blueIdx++ : redIdx++;
      c.pos.set(base.x + (idx - 1) * 4.5, 0, base.z + (isBlue ? 0 : -2));
      c.vel.set(0, 0, 0);
      c.hp = c.maxHp;
      c.shield = 0;
      c.alive = true;
      c.spawnGuardT = 1.4;
      c.ammo = c.hero.weapon.ammo;
      c.reloadT = 0;
      c.ultCharge = Math.min(100, c.ultCharge * 0.5);
      c.target = null;
      c.yaw = isBlue ? Math.PI : 0;
      if (c.mesh) {
        c.mesh.visible = true;
        c.mesh.position.copy(c.pos);
        c.mesh.rotation.y = c.yaw;
      }
    });
    this.yaw = 0;
    this.pitch = 0;
    this.projectiles.forEach((pr) => this.scene.remove(pr.mesh));
    this.projectiles = [];
  }

  // ---------------------------------------------------------------- systems
  addTracer(from, to, color) {
    const geo = new THREE.BufferGeometry().setFromPoints([from.clone(), to.clone()]);
    const line = new THREE.Line(
      geo,
      new THREE.LineBasicMaterial({ color, transparent: true, opacity: 0.9 }),
    );
    this.scene.add(line);
    this.effects.push({ type: "tracer", obj: line, t: 0, life: 0.1 });
  }

  addRing(pos, color, maxR, life) {
    const mesh = new THREE.Mesh(
      new THREE.RingGeometry(0.45, 0.6, 30),
      new THREE.MeshBasicMaterial({
        color,
        transparent: true,
        opacity: 0.85,
        side: THREE.DoubleSide,
      }),
    );
    mesh.rotation.x = -Math.PI / 2;
    mesh.position.set(pos.x, pos.y + 0.12, pos.z);
    this.scene.add(mesh);
    this.effects.push({ type: "ring", obj: mesh, t: 0, life, maxR });
  }

  addFlash(pos, color, scale = 1) {
    const mesh = new THREE.Mesh(
      new THREE.SphereGeometry(0.3 * scale, 8, 6),
      new THREE.MeshBasicMaterial({ color, transparent: true, opacity: 0.9 }),
    );
    mesh.position.copy(pos);
    this.scene.add(mesh);
    this.effects.push({ type: "flash", obj: mesh, t: 0, life: 0.24 });
  }

  addBeam(from, to, color) {
    const dir = to.clone().sub(from);
    const len = dir.length();
    if (len < 0.5) return;
    const mesh = new THREE.Mesh(
      new THREE.CylinderGeometry(0.18, 0.18, len, 8, 1, true),
      new THREE.MeshBasicMaterial({
        color,
        transparent: true,
        opacity: 0.95,
        side: THREE.DoubleSide,
      }),
    );
    mesh.position.copy(from).add(dir.clone().multiplyScalar(0.5));
    mesh.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), dir.clone().normalize());
    this.scene.add(mesh);
    this.effects.push({ type: "beam", obj: mesh, t: 0, life: 0.6 });
  }

  updateEffects(dt) {
    for (let i = this.effects.length - 1; i >= 0; i -= 1) {
      const fx = this.effects[i];
      fx.t += dt;
      const k = fx.t / fx.life;
      if (fx.type === "tracer") fx.obj.material.opacity = 0.9 * (1 - k);
      if (fx.type === "ring") {
        const s = 1 + k * (fx.maxR / 0.6);
        fx.obj.scale.setScalar(s);
        fx.obj.material.opacity = 0.85 * (1 - k);
      }
      if (fx.type === "flash") {
        fx.obj.scale.setScalar(1 + k * 2.2);
        fx.obj.material.opacity = 0.9 * (1 - k);
      }
      if (fx.type === "beam") fx.obj.material.opacity = 0.95 * (1 - k);
      if (k >= 1) {
        this.scene.remove(fx.obj);
        if (fx.obj.geometry) fx.obj.geometry.dispose();
        if (fx.obj.material) fx.obj.material.dispose();
        this.effects.splice(i, 1);
      }
    }
  }

  updateRules(dt) {
    if (this.mode.id === "control") {
      this.zoneCounts = { blue: 0, red: 0 };
      this.combatants.forEach((c) => {
        if (!c.alive) return;
        const d = Math.hypot(c.pos.x - this.zonePos.x, c.pos.z - this.zonePos.z);
        if (d <= ARENA.zone.radius) this.zoneCounts[c.team] += 1;
      });
      if (this.zoneCounts.blue > 0 && this.zoneCounts.red === 0) {
        this.score.blue += dt * 1.6 * Math.min(3, this.zoneCounts.blue);
      } else if (this.zoneCounts.red > 0 && this.zoneCounts.blue === 0) {
        this.score.red += dt * 1.6 * Math.min(3, this.zoneCounts.red);
      }
      if (this.score.blue >= this.mode.target) return this.finishMatch("blue");
      if (this.score.red >= this.mode.target) return this.finishMatch("red");
    }

    if (this.roundOver) {
      this.roundResetT -= dt;
      if (this.roundResetT <= 0) {
        if (this.roundWins.blue >= 3) return this.finishMatch("blue");
        if (this.roundWins.red >= 3) return this.finishMatch("red");
        this.resetRound();
      }
      return;
    }

    if (this.mode.duration && this.timeLeft <= 0) {
      const winner =
        this.score.blue === this.score.red ? null : this.score.blue > this.score.red ? "blue" : "red";
      return this.finishMatch(winner);
    }
  }

  // ---------------------------------------------------------------- results
  finishMatch(winner) {
    if (this.ended) return;
    this.ended = true;
    this.firing = false;
    this.keys.clear();
    if (document.pointerLockElement) document.exitPointerLock?.();

    const p = this.player;
    const mvp = [...this.combatants].sort(
      (a, b) => b.kills - a.kills || a.deaths - b.deaths || b.damage - a.damage,
    )[0];

    const results = {
      mode: this.mode.id,
      modeName: this.mode.name,
      heroId: p.hero.id,
      heroName: p.hero.callsign,
      className: p.hero.className,
      result: winner === "blue" ? "win" : winner === "red" ? "loss" : "draw",
      scoreBlue: Math.round(this.score.blue),
      scoreRed: Math.round(this.score.red),
      roundWins: { ...this.roundWins },
      kills: p.kills,
      deaths: p.deaths,
      damage: Math.round(p.damage),
      ultimatesUsed: this.ultimatesUsed,
      durationSeconds: Math.round(this.elapsed),
      bestStreak: p.bestStreak,
      mvp: mvp ? `${mvp.name} · ${mvp.hero.callsign}` : "",
      scoreboard: this.combatants.map((c) => ({
        name: c.name,
        hero: c.hero.callsign,
        className: c.hero.className,
        team: c.team,
        kills: c.kills,
        deaths: c.deaths,
        damage: Math.round(c.damage),
        isPlayer: !!c.isPlayer,
      })),
    };

    this.onEnd(results);
    this.pushHud();
  }

  pushHud() {
    const p = this.player;
    if (!p) return;
    const w = p.hero.weapon;
    this.onState({
      paused: this.paused,
      ended: this.ended,
      hp: Math.max(0, Math.round(p.hp)),
      maxHp: Math.round(p.maxHp),
      shield: Math.round(p.shield),
      ammo: p.ammo,
      ammoMax: w.ammo,
      reloading: p.reloadT > 0,
      reloadPct: p.reloadT > 0 ? 1 - p.reloadT / w.reload : 1,
      ult: Math.round(p.ultCharge),
      ultReady: p.ultCharge >= 100,
      ultName: p.hero.ultimate.name,
      abilityName: p.hero.ability.name,
      abilityCd: Math.max(0, p.abilityCd),
      abilityMax: p.hero.ability.cooldown,
      abilityReady: p.abilityCd <= 0,
      scores: { blue: Math.round(this.score.blue), red: Math.round(this.score.red) },
      timeLeft: Math.max(0, Math.ceil(this.timeLeft)),
      mode: this.mode.id,
      modeName: this.mode.name,
      target: this.mode.target,
      roundWins: { ...this.roundWins },
      roundNumber: this.roundNumber,
      roundOver: this.roundOver,
      roundResetIn: Math.max(0, Math.ceil(this.roundResetT)),
      zone: { ...this.zoneCounts },
      alive: p.alive,
      respawnIn: Math.max(0, Math.round(p.respawnIn * 10) / 10),
      killFeed: this.killFeed.slice(0, 4),
      hero: {
        callsign: p.hero.callsign,
        name: p.hero.name,
        className: p.hero.className,
        color: p.hero.color,
        glow: p.hero.glow,
      },
      hit: this.hitTick,
      hurt: this.hurtTick,
      hurtAmount: this.hurtAmount,
      weapon: w.name,
      aiming: this.aiming,
      scoreboard: this.scoreboard,
      meleeReady: this.meleeCd <= 0,
      settings: { ...this.settings },
      roster: this.combatants.map((c) => ({
        id: c.id,
        name: c.name,
        team: c.team,
        callsign: c.hero.callsign,
        className: c.hero.className,
        color: c.hero.color,
        kills: c.kills,
        deaths: c.deaths,
        damage: Math.round(c.damage),
        isPlayer: c.isPlayer,
      })),
    });
  }

  dispose() {
    this.disposed = true;
    cancelAnimationFrame(this.raf);
    window.removeEventListener("keydown", this.onKeyDown);
    window.removeEventListener("keyup", this.onKeyUp);
    window.removeEventListener("mousedown", this.onMouseDown);
    window.removeEventListener("mouseup", this.onMouseUp);
    document.removeEventListener("mousemove", this.onMouseMove);
    document.removeEventListener("pointerlockchange", this.onLockChange);
    window.removeEventListener("resize", this.onResize);
    if (this.canvas) this.canvas.removeEventListener("contextmenu", this.onContext);
    if (this.ro) this.ro.disconnect();
    if (document.pointerLockElement) document.exitPointerLock?.();
    this.scene?.traverse((obj) => {
      if (obj.geometry) obj.geometry.dispose();
      if (obj.material) {
        const mats = Array.isArray(obj.material) ? obj.material : [obj.material];
        mats.forEach((m) => m.dispose());
      }
    });
    this.renderer?.dispose();
  }
}

installControls(GameEngine);