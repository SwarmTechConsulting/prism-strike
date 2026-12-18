import * as THREE from "three";
import { ARENA } from "./arena";

// Preferred fighting distance per class: fighters brawl, mages hold lanes,
// healers sit just behind whoever needs them.
const RANGE_BAND = {
  fighter: { near: 5, far: 11, kite: 0 },
  mage: { near: 15, far: 26, kite: 9 },
  healer: { near: 10, far: 18, kite: 7 },
};

const FLAT = new THREE.Vector3();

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
  bot.underFireT = Math.max(0, bot.underFireT - dt);
  bot.jumpCd = Math.max(0, bot.jumpCd - dt);
  bot.strafeT -= dt;
  bot.buff.speedT = Math.max(0, bot.buff.speedT - dt);
  bot.buff.dmgT = Math.max(0, bot.buff.dmgT - dt);
  bot.thinkT -= dt;

  if (bot.thinkT <= 0) {
    bot.thinkT = 0.26 + Math.random() * 0.16;
    pickTarget(engine, bot);
    chooseCover(engine, bot);
    if (bot.abilityCd <= 0) botAbility(engine, bot);
    if (bot.ultCharge >= 100) botUltimate(engine, bot);
  }

  if (bot.strafeT <= 0) {
    bot.strafeT = 1.1 + Math.random() * 1.5;
    if (Math.random() > 0.3) bot.strafeDir *= -1;
  }

  steer(engine, bot, dt);
  aimAndFire(engine, bot, dt);
}

// ---------------------------------------------------------------- movement
function steer(engine, bot, dt) {
  const band = RANGE_BAND[bot.hero.className] || RANGE_BAND.fighter;
  const threat = bot.target && bot.target.alive ? bot.target : null;
  const desired = new THREE.Vector3();

  if (bot.dashT > 0) {
    bot.dashT -= dt;
    bot.vel.x = bot.dashDir.x * 26;
    bot.vel.z = bot.dashDir.z * 26;
    engine.combatants.forEach((e) => {
      if (!e.alive || e.team === bot.team) return;
      if (e.pos.distanceTo(bot.pos) < 2.4 && !bot.dashHitIds.includes(e.id)) {
        bot.dashHitIds.push(e.id);
        engine.applyDamage(e, 42, bot);
      }
    });
  } else {
    const hurt = bot.hp / bot.maxHp < 0.45;
    const retreating = hurt && threat && (bot.underFireT > 0 || bot.coverPos);

    if (retreating && bot.coverPos) {
      desired.copy(bot.coverPos).sub(bot.pos).setY(0);
      if (desired.length() < 1.4) desired.set(0, 0, 0);
      else desired.normalize();
      if (bot.grounded && bot.jumpCd <= 0 && Math.random() < 0.02) {
        bot.vel.y = 6.4;
        bot.jumpCd = 2.4;
      }
    } else if (threat) {
      desired.copy(fightVector(engine, bot, threat, band));
    } else if (bot.hero.className === "healer") {
      const ally = nearestAlly(engine, bot);
      if (ally && ally.pos.distanceTo(bot.pos) > 8) {
        desired.copy(ally.pos).sub(bot.pos).setY(0).normalize();
      } else {
        desired.copy(objectiveVector(engine, bot));
      }
    } else {
      desired.copy(engine.mode.id === "control" ? objectiveVector(engine, bot) : huntVector(engine, bot));
    }

    const sep = separation(engine, bot);
    if (sep.lengthSq() > 0) desired.addScaledVector(sep, 0.9);
    if (desired.lengthSq() > 1) desired.normalize();

    let speed = bot.hero.speed * (retreating ? 1.0 : 0.88);
    if (bot.buff.speedT > 0) speed *= 1.35;
    bot.vel.x += (desired.x * speed - bot.vel.x) * Math.min(1, dt * 10);
    bot.vel.z += (desired.z * speed - bot.vel.z) * Math.min(1, dt * 10);
  }

  if (threat) bot.yaw = Math.atan2(threat.pos.x - bot.pos.x, threat.pos.z - bot.pos.z);
  else if (bot.vel.lengthSq() > 1) bot.yaw = Math.atan2(bot.vel.x, bot.vel.z);

  const before = bot.pos.clone();
  engine.moveEntity(bot, dt);
  if (desired.lengthSq() > 0.4 && before.distanceTo(bot.pos) < 0.012 && bot.grounded) {
    bot.strafeDir *= -1;
    bot.coverPos = null;
  }
}

function fightVector(engine, bot, threat, band) {
  const to = threat.pos.clone().sub(bot.pos).setY(0);
  const dist = to.length() || 1;
  const forward = to.divideScalar(dist);
  const side = FLAT.set(-forward.z, 0, forward.x).clone();

  if (bot.hero.className === "mage") {
    if (dist < band.kite) return forward.multiplyScalar(-1);
    if (dist > band.far) return forward;
    return side.multiplyScalar(bot.strafeDir).addScaledVector(forward, 0.12);
  }

  if (bot.hero.className === "healer") {
    const ally = mostWoundedAlly(engine, bot) || nearestAlly(engine, bot);
    if (ally) {
      const toAlly = ally.pos.clone().sub(bot.pos).setY(0);
      if (toAlly.length() > 10) return toAlly.normalize();
    }
    if (dist < band.kite) return forward.multiplyScalar(-1);
    return side.multiplyScalar(bot.strafeDir).addScaledVector(forward, 0.15);
  }

  // fighter: close the gap, then orbit inside the band and look for a ram
  if (dist > band.far) {
    if (bot.abilityCd <= 0 && bot.hero.ability.kind === "dash" && dist > 7 && dist < 20) {
      bot.abilityCd = bot.hero.ability.cooldown;
      bot.dashT = 0.24;
      bot.dashDir.copy(forward);
      bot.dashHitIds = [];
      engine.addRing(bot.pos, bot.hero.color, 4, 0.3);
    }
    return forward;
  }
  if (dist < band.near) return side.multiplyScalar(bot.strafeDir).addScaledVector(forward, -0.3);
  return side.multiplyScalar(bot.strafeDir).addScaledVector(forward, 0.2);
}

function objectiveVector(engine, bot) {
  const out = new THREE.Vector3();
  if (engine.mode.id === "control") {
    const toZone = new THREE.Vector3(
      engine.zonePos.x - bot.pos.x,
      0,
      engine.zonePos.z - bot.pos.z,
    );
    const d = toZone.length();
    const holding = engine.zoneCounts[bot.team] > engine.zoneCounts[bot.team === "blue" ? "red" : "blue"];
    const ring = bot.hero.className === "mage" ? 10 : bot.hero.className === "healer" ? 7 : 2;
    if (d > ring + 2) return toZone.normalize();
    if (holding) return out.set(-toZone.z, 0, toZone.x).normalize().multiplyScalar(0.4);
    return out;
  }
  const spawn = bot.team === "blue" ? ARENA.spawns.red : ARENA.spawns.blue;
  const toSpawn = new THREE.Vector3(spawn.x - bot.pos.x, 0, spawn.z - bot.pos.z);
  if (toSpawn.length() > 10) return toSpawn.normalize();
  return out;
}

function huntVector(engine, bot) {
  let best = null;
  let bd = Infinity;
  engine.combatants.forEach((e) => {
    if (!e.alive || e.team === bot.team) return;
    const d = e.pos.distanceTo(bot.pos);
    if (d < bd) {
      bd = d;
      best = e;
    }
  });
  if (!best) return objectiveVector(engine, bot);
  return best.pos.clone().sub(bot.pos).setY(0).normalize();
}

function separation(engine, bot) {
  const v = new THREE.Vector3();
  engine.combatants.forEach((a) => {
    if (a === bot || !a.alive || a.team !== bot.team) return;
    const d = a.pos.clone().sub(bot.pos).setY(0);
    const len = d.length();
    if (len > 0.001 && len < 4.5) v.addScaledVector(d.normalize(), (4.5 - len) / 4.5);
  });
  return v;
}

// ---------------------------------------------------------------- cover
function chooseCover(engine, bot) {
  const threat = bot.target && bot.target.alive ? bot.target : null;
  if (!threat || bot.hp / bot.maxHp > 0.45) {
    bot.coverPos = null;
    return;
  }
  if (bot.coverPos && Math.random() > 0.35) return;
  let best = null;
  let bestScore = -Infinity;
  for (let i = 0; i < 10; i += 1) {
    const a = (i / 10) * Math.PI * 2;
    for (const r of [4.5, 7.5]) {
      const x = bot.pos.x + Math.cos(a) * r;
      const z = bot.pos.z + Math.sin(a) * r;
      if (Math.abs(x) > 58 || Math.abs(z) > 58) continue;
      const spot = new THREE.Vector3(x, 0, z);
      if (engine.hasLineOfSight(threat.pos, spot)) continue;
      const score = -spot.distanceTo(bot.pos) + (threat.pos.distanceTo(spot) > 9 ? 0.8 : 0);
      if (score > bestScore) {
        bestScore = score;
        best = spot;
      }
    }
  }
  bot.coverPos = best;
}

// ---------------------------------------------------------------- targeting
export function pickTarget(engine, bot) {
  const focus = teamFocus(engine, bot.team);
  let best = null;
  let bestScore = -Infinity;
  engine.combatants.forEach((c) => {
    if (!c.alive || c.team === bot.team) return;
    const d = c.pos.distanceTo(bot.pos);
    if (d > 80 || !engine.hasLineOfSight(bot.pos, c.pos)) return;
    let score = -d * 0.02;
    if (focus && c.id === focus.id) score += 3;
    if (c.hero.className === "healer") score += 1.1;
    if (c.isPlayer) score += 0.4;
    if (bot.hero.className === "mage" && d > 14) score += 0.5;
    if (bot.hero.className === "fighter" && d < 14) score += 0.6;
    if (score > bestScore) {
      bestScore = score;
      best = c;
    }
  });
  bot.target = best;
}

// The whole squad converges on the same enemy: the medic first, then whoever
// is closest to dying.
function teamFocus(engine, team) {
  const cache = engine.focusCache || (engine.focusCache = {});
  const cached = cache[team];
  if (cached && engine.elapsed - cached.t < 1.2 && cached.target && cached.target.alive) {
    return cached.target;
  }
  let best = null;
  let bestScore = -Infinity;
  engine.combatants.forEach((e) => {
    if (!e.alive || e.team === team) return;
    let score = (1 - (e.hp + e.shield) / e.maxHp) * 2.2;
    if (e.hero.className === "healer") score += 1.4;
    if (e.isPlayer) score += 0.3;
    if (score > bestScore) {
      bestScore = score;
      best = e;
    }
  });
  cache[team] = { target: best, t: engine.elapsed };
  return best;
}

function mostWoundedAlly(engine, bot) {
  let best = null;
  let worst = 0.85;
  engine.combatants.forEach((a) => {
    if (!a.alive || a.team !== bot.team || a === bot) return;
    const pct = a.hp / a.maxHp;
    if (pct < worst && a.pos.distanceTo(bot.pos) < 32) {
      worst = pct;
      best = a;
    }
  });
  return best;
}

function nearestAlly(engine, bot) {
  let best = null;
  let bd = Infinity;
  engine.combatants.forEach((a) => {
    if (!a.alive || a.team !== bot.team || a === bot) return;
    const d = a.pos.distanceTo(bot.pos);
    if (d < bd) {
      bd = d;
      best = a;
    }
  });
  return best;
}

// ---------------------------------------------------------------- shooting
function aimAndFire(engine, bot, dt) {
  const target = bot.target && bot.target.alive ? bot.target : null;
  if (!target) {
    bot.aimT = 0;
    return;
  }
  const dist = bot.pos.distanceTo(target.pos);
  if (dist > bot.hero.weapon.range) {
    bot.aimT = 0;
    return;
  }
  bot.aimT += dt;
  if (bot.fireCd > 0) return;
  if (!engine.hasLineOfSight(bot.pos, target.pos)) {
    bot.aimT = 0;
    return;
  }
  botShoot(engine, bot, target, dist);
}

export function botShoot(engine, bot, target, dist) {
  const w = bot.hero.weapon;
  bot.fireCd = w.cooldown * (0.9 + Math.random() * 0.35);
  const origin = bot.pos.clone().setY(bot.pos.y + 1.45);
  // lead the target so moving enemies get hit
  const flight = Math.min(0.5, dist / 90);
  const aim = target.pos
    .clone()
    .setY(target.pos.y + 1.02)
    .addScaledVector(target.vel, flight * 0.8);
  const dir = aim.sub(origin).normalize();
  // aim tightens the longer the bot keeps a target in view
  const settle = Math.min(1, bot.aimT / 0.8);
  const base = bot.hero.className === "mage" ? 0.018 : 0.036;
  const spread = base * (1.15 - settle * 0.5) + dist * 0.0004;
  const shotDir = engine.spreadDir(dir, spread);
  const hit = engine.castRay(origin, shotDir, w.range, bot.team, bot.id);
  engine.addTracer(origin, hit.point, bot.hero.glow);
  if (hit.type === "entity") {
    const roleScale =
      bot.hero.className === "mage" ? 0.45 : bot.hero.className === "fighter" ? 0.95 : 0.5;
    const dmg = w.damage * roleScale * (bot.buff.dmgT > 0 ? 1.5 : 1);
    engine.applyDamage(hit.entity, dmg, bot);
  }
}

// ---------------------------------------------------------------- abilities
function botAbility(engine, bot) {
  const target = bot.target;
  if (!target || !target.alive) return;
  const dist = bot.pos.distanceTo(target.pos);
  const kind = bot.hero.ability.kind;

  if (kind === "dash") return; // handled while closing the gap

  if (kind === "slam") {
    if (dist > 7) return;
    bot.abilityCd = bot.hero.ability.cooldown;
    engine.areaDamage(bot.pos, 7, 45, bot);
    engine.addRing(bot.pos, bot.hero.color, 9, 0.45);
  } else if (kind === "drone") {
    if (dist < 10 || dist > 42) return;
    bot.abilityCd = bot.hero.ability.cooldown;
    engine.spawnDrone(bot, target.pos.clone().sub(bot.pos).setY(0).normalize());
  } else if (kind === "orb") {
    if (dist < 8 || dist > 45) return;
    bot.abilityCd = bot.hero.ability.cooldown;
    const dir = target.pos
      .clone()
      .setY(target.pos.y + 1)
      .sub(bot.pos.clone().setY(1.4))
      .normalize();
    engine.spawnProjectile({
      pos: bot.pos.clone().setY(1.5).addScaledVector(dir, 1),
      vel: dir.clone().multiplyScalar(30),
      damage: bot.hero.ability.damage ?? 55,
      radius: 4.5,
      team: bot.team,
      ownerId: bot.id,
      color: bot.hero.color,
      kind: "orb",
      homing: true,
    });
  } else if (kind === "healField") {
    const ally = mostWoundedAlly(engine, bot);
    if (ally && ally.pos.distanceTo(bot.pos) < 18) {
      bot.abilityCd = bot.hero.ability.cooldown;
      engine.spawnHealField(bot, ally.pos);
    } else if (bot.hp / bot.maxHp < 0.65) {
      bot.abilityCd = bot.hero.ability.cooldown;
      engine.spawnHealField(bot);
    }
  } else if (kind === "mine") {
    if (dist > 30) return;
    bot.abilityCd = bot.hero.ability.cooldown;
    const spot = bot.pos.clone().lerp(target.pos, 0.45);
    engine.spawnMine(bot, spot);
  }
}

function botUltimate(engine, bot) {
  const kind = bot.hero.ultimate.kind;
  const target = bot.target && bot.target.alive ? bot.target : null;
  const near = engine.combatants.filter(
    (e) => e.alive && e.team !== bot.team && e.pos.distanceTo(bot.pos) < 9,
  );

  if (kind === "overdrive") {
    if (!near.length) return;
    bot.ultCharge = 0;
    engine.areaDamage(bot.pos, 9, 60, bot);
    bot.buff.speedT = 8;
    bot.buff.dmgT = 8;
    engine.addRing(bot.pos, bot.hero.color, 15, 0.65);
  } else if (kind === "aura") {
    if (near.length < 2) return;
    bot.ultCharge = 0;
    bot.buff.auraT = 5;
    bot.buff.auraTick = 0;
    engine.addRing(bot.pos, bot.hero.color, 8, 0.5);
  } else if (kind === "beam") {
    if (!target || bot.pos.distanceTo(target.pos) < 10) return;
    bot.ultCharge = 0;
    const dir = target.pos
      .clone()
      .setY(1)
      .sub(bot.pos.clone().setY(1.5))
      .normalize();
    engine.castBeam(bot, dir, 220);
  } else if (kind === "barrage") {
    if (!target) return;
    bot.ultCharge = 0;
    engine.spawnBarrage(target.pos.clone(), bot, 10, bot.hero.ultimate.damage ?? 70);
  } else if (kind === "teamHeal") {
    const hurt = engine.combatants.filter(
      (e) => e.alive && e.team === bot.team && e.hp < e.maxHp * 0.7,
    );
    if (hurt.length < 2) return;
    bot.ultCharge = 0;
    engine.combatants.forEach((e) => {
      if (e.team !== bot.team || !e.alive) return;
      e.hp = Math.min(e.maxHp, e.hp + (bot.hero.ultimate.heal ?? 110));
      e.shield = Math.max(e.shield, 60);
      engine.addRing(e.pos, 0x22d3a8, 4, 0.5);
    });
  } else if (kind === "turret") {
    if (!target || bot.pos.distanceTo(target.pos) > 36) return;
    bot.ultCharge = 0;
    engine.spawnTurret(bot);
    engine.combatants.forEach((e) => {
      if (e.team !== bot.team || !e.alive) return;
      if (e.pos.distanceTo(bot.pos) < 10) e.shield = Math.max(e.shield, 40);
    });
    engine.addRing(bot.pos, bot.hero.color, 10, 0.5);
  }
}