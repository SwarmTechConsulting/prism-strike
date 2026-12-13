import * as THREE from "three";
import { ARENA } from "./arena";

export function updateBot(engine, bot, dt) {
  if (!bot.alive) {
    if (engine.mode.id === "elim") return;
    bot.respawnIn -= dt;
    if (bot.respawnIn <= 0) engine.respawn(bot);
    return;
  }

  bot.fireCd -= dt;
  bot.abilityCd -= dt;
  bot.spawnGuardT = Math.max(0, bot.spawnGuardT - dt);
  bot.thinkT -= dt;

  if (bot.thinkT <= 0) {
    bot.thinkT = 0.32 + Math.random() * 0.22;
    pickTarget(engine, bot);
    if (bot.abilityCd <= 0 && bot.target && Math.random() > 0.45) botAbility(engine, bot);
    if (bot.ultCharge >= 100 && bot.target && Math.random() > 0.5) botUltimate(engine, bot);
  }

  const target = bot.target && bot.target.alive ? bot.target : null;
  const desired = new THREE.Vector3();

  if (target) {
    const toT = target.pos.clone().sub(bot.pos);
    const dist = toT.length();
    const flat = new THREE.Vector3(toT.x, 0, toT.z).normalize();
    if (dist > bot.pref + 2.5) desired.copy(flat);
    else if (dist < bot.pref - 3.5) desired.copy(flat).multiplyScalar(-1);
    else desired.set(-flat.z, 0, flat.x).multiplyScalar(bot.strafeDir);

    bot.yaw = Math.atan2(flat.x, flat.z);
    if (
      bot.fireCd <= 0 &&
      dist < bot.hero.weapon.range &&
      engine.hasLineOfSight(bot.pos, target.pos)
    ) {
      botShoot(engine, bot, target);
    }
  } else if (engine.mode.id === "control") {
    const toZ = new THREE.Vector3(engine.zonePos.x - bot.pos.x, 0, engine.zonePos.z - bot.pos.z);
    if (toZ.length() > 4) desired.copy(toZ.normalize());
  } else {
    const ep = bot.team === "blue" ? ARENA.spawns.red : ARENA.spawns.blue;
    const toE = new THREE.Vector3(ep.x - bot.pos.x, 0, ep.z - bot.pos.z);
    if (toE.length() > 8) desired.copy(toE.normalize());
  }

  if (bot.avoidT > 0) {
    bot.avoidT -= dt;
    desired.set(-desired.z, 0, desired.x).multiplyScalar(bot.strafeDir);
  }

  const speed = bot.hero.speed * 0.82;
  bot.vel.x += (desired.x * speed - bot.vel.x) * Math.min(1, dt * 8);
  bot.vel.z += (desired.z * speed - bot.vel.z) * Math.min(1, dt * 8);

  const before = bot.pos.clone();
  engine.moveEntity(bot, dt);
  if (desired.lengthSq() > 0.4 && before.distanceTo(bot.pos) < 0.01 && bot.grounded) {
    bot.avoidT = 0.5;
    bot.strafeDir *= -1;
  }
}

export function pickTarget(engine, bot) {
  let best = null;
  let bestD = Infinity;
  engine.combatants.forEach((c) => {
    if (!c.alive || c.team === bot.team) return;
    const d = c.pos.distanceTo(bot.pos);
    if (d < bestD && d < 75 && engine.hasLineOfSight(bot.pos, c.pos)) {
      best = c;
      bestD = d;
    }
  });
  bot.target = best;
}

export function botShoot(engine, bot, target) {
  const w = bot.hero.weapon;
  bot.fireCd = w.cooldown * (1.2 + Math.random() * 0.6);
  const origin = bot.pos.clone().setY(bot.pos.y + 1.45);
  const aim = target.pos.clone().setY(target.pos.y + 1.05);
  const dir = aim.sub(origin).normalize();
  const spread = 0.024 + (bot.hero.className === "mage" ? 0.004 : 0.022);
  const shotDir = engine.spreadDir(dir, spread);
  const hit = engine.castRay(origin, shotDir, w.range, bot.team, bot.id);
  engine.addTracer(origin, hit.point, bot.hero.glow);
  if (hit.type === "entity") {
    const scale =
      bot.hero.className === "mage" ? 0.5 : bot.hero.className === "fighter" ? 1.2 : 0.55;
    engine.applyDamage(hit.entity, w.damage * scale, bot);
  }
}

export function botAbility(engine, bot) {
  const target = bot.target;
  if (!target) return;
  const dist = bot.pos.distanceTo(target.pos);
  if (dist > 24) return;
  const kind = bot.hero.ability.kind;
  bot.abilityCd = bot.hero.ability.cooldown * (1.2 + Math.random() * 0.5);

  if (kind === "drone") {
    const dir = target.pos.clone().sub(bot.pos).setY(0).normalize();
    engine.spawnDrone(bot, dir);
  } else if (kind === "healField") {
    engine.spawnHealField(bot);
  } else if (kind === "mine") {
    engine.spawnMine(bot, target.pos.clone());
  } else {
    engine.areaDamage(target.pos, 4.6, 32, bot);
    engine.addRing(target.pos, bot.hero.color, 7, 0.4);
  }
}

export function botUltimate(engine, bot) {
  const target = bot.target;
  if (!target) return;
  bot.ultCharge = 0;
  const kind = bot.hero.ultimate.kind;
  if (kind === "teamHeal") {
    engine.combatants.forEach((e) => {
      if (e.team !== bot.team || !e.alive) return;
      e.hp = Math.min(e.maxHp, e.hp + 130);
      e.shield = Math.max(e.shield, 50);
    });
    engine.addRing(bot.pos, 0x22d3a8, 12, 0.6);
  } else if (kind === "beam") {
    const dir = target.pos.clone().setY(1).sub(bot.pos.clone().setY(1.4)).normalize();
    engine.castBeam(bot, dir, 150);
  } else if (kind === "barrage") {
    engine.spawnBarrage(target.pos.clone(), bot, 4, 55);
  } else {
    engine.areaDamage(bot.pos, 8.5, 60, bot);
    engine.addRing(bot.pos, bot.hero.color, 12, 0.6);
  }
}