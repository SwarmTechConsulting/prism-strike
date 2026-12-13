export function updateHealthPacks(engine, dt) {
  engine.healthPacks.forEach((pack) => {
    if (!pack.active) {
      pack.respawnT -= dt;
      if (pack.respawnT <= 0) {
        pack.active = true;
        pack.mesh.visible = true;
      }
      return;
    }
    pack.mesh.rotation.y += dt * 1.4;
    pack.mesh.position.y = pack.pos.y + 0.9 + Math.sin(engine.elapsed * 2 + pack.pos.x) * 0.08;
    for (let i = 0; i < engine.combatants.length; i += 1) {
      const c = engine.combatants[i];
      if (!c.alive || c.hp >= c.maxHp) continue;
      if (c.pos.distanceTo(pack.pos) < 1.6) {
        c.hp = Math.min(c.maxHp, c.hp + 40);
        pack.active = false;
        pack.respawnT = 18;
        pack.mesh.visible = false;
        engine.addRing(pack.pos, 0x2ee6a8, 4, 0.4);
        break;
      }
    }
  });
}

export function updateProjectiles(engine, dt) {
  for (let i = engine.projectiles.length - 1; i >= 0; i -= 1) {
    const pr = engine.projectiles[i];
    pr.life -= dt;
    if (pr.homing) {
      let nearest = null;
      let nd = Infinity;
      engine.combatants.forEach((e) => {
        if (!e.alive || e.team === pr.team) return;
        const d = e.pos.distanceTo(pr.pos);
        if (d < nd && d < 26) {
          nearest = e;
          nd = d;
        }
      });
      if (nearest) {
        const steer = nearest.pos
          .clone()
          .setY(nearest.pos.y + 1)
          .sub(pr.pos)
          .normalize()
          .multiplyScalar(30);
        pr.vel.lerp(steer, Math.min(1, dt * 2.2));
      }
    }
    if (pr.kind === "meteor") pr.vel.y -= 16 * dt;
    pr.pos.addScaledVector(pr.vel, dt);
    pr.mesh.position.copy(pr.pos);

    let boom = false;
    if (pr.pos.y <= 0.35) boom = true;
    if (!boom) {
      for (let j = 0; j < engine.combatants.length; j += 1) {
        const e = engine.combatants[j];
        if (!e.alive || e.team === pr.team) continue;
        if (e.pos.distanceTo(pr.pos) < 1.3) {
          boom = true;
          break;
        }
      }
    }
    if (!boom && pr.pos.length() > 90) boom = true;
    if (pr.life <= 0) boom = true;

    if (boom) {
      explode(engine, pr.pos.clone(), pr.radius, pr.damage, pr.team, pr.color, pr.ownerId);
      engine.scene.remove(pr.mesh);
      pr.mesh.geometry.dispose();
      pr.mesh.material.dispose();
      engine.projectiles.splice(i, 1);
    }
  }
}

export function explode(engine, pos, radius, damage, team, color, ownerId) {
  const owner = engine.combatants.find((c) => c.id === ownerId) || null;
  engine.combatants.forEach((e) => {
    if (!e.alive || e.team === team) return;
    const d = e.pos.distanceTo(pos);
    if (d <= radius) engine.applyDamage(e, damage * (1 - 0.3 * (d / radius)), owner);
  });
  engine.addRing(pos, color, radius * 2.1, 0.45);
  engine.addFlash(pos.clone().setY(pos.y + 0.5), color, 1.5);
}

export function updateDrones(engine, dt) {
  for (let i = engine.drones.length - 1; i >= 0; i -= 1) {
    const d = engine.drones[i];
    d.life -= dt;
    d.fireCd -= dt;
    d.mesh.rotation.y += dt * (d.spin || 2);
    if (!d.fixed) d.mesh.position.y = d.home.y + Math.sin(engine.elapsed * 3) * 0.18;

    let nearest = null;
    let nd = Infinity;
    engine.combatants.forEach((e) => {
      if (!e.alive || e.team === d.team) return;
      const dist = e.pos.distanceTo(d.pos);
      if (dist < nd && dist < 34 && engine.hasLineOfSight(d.pos, e.pos)) {
        nearest = e;
        nd = dist;
      }
    });

    if (nearest && d.fixed) {
      d.mesh.lookAt(nearest.pos.x, d.mesh.position.y, nearest.pos.z);
    }

    if (nearest && d.fireCd <= 0) {
      d.fireCd = d.cadence || 0.62;
      const origin = d.pos.clone();
      const aim = nearest.pos.clone().setY(nearest.pos.y + 1);
      const dir = aim.sub(origin).normalize();
      const hit = engine.castRay(origin, dir, 40, d.team, d.ownerId);
      engine.addTracer(origin, hit.point, d.glow);
      if (hit.type === "entity") {
        const owner = engine.combatants.find((c) => c.id === d.ownerId) || null;
        engine.applyDamage(hit.entity, d.damage || 12, owner);
      }
    }

    if (d.life <= 0) {
      engine.scene.remove(d.mesh);
      engine.drones.splice(i, 1);
    }
  }
}

export function updateMines(engine, dt) {
  for (let i = engine.mines.length - 1; i >= 0; i -= 1) {
    const m = engine.mines[i];
    m.armT -= dt;
    m.mesh.rotation.y += dt * 1.5;
    m.mesh.position.y = 0.12 + Math.sin(engine.elapsed * 4) * 0.03;
    let triggered = false;
    if (m.armT <= 0) {
      engine.combatants.forEach((e) => {
        if (!e.alive || e.team === m.team) return;
        if (e.pos.distanceTo(m.pos) < 3.4) triggered = true;
      });
    }
    if (triggered) {
      explode(engine, m.pos.clone(), 5, 70, m.team, m.color, m.ownerId);
      engine.scene.remove(m.mesh);
      engine.mines.splice(i, 1);
    }
  }
}

export function updateFields(engine, dt) {
  for (let i = engine.fields.length - 1; i >= 0; i -= 1) {
    const f = engine.fields[i];
    f.life -= dt;
    f.disc.material.opacity = 0.24 * Math.max(0, f.life / 5);
    f.disc.rotation.z += dt * 0.4;
    engine.combatants.forEach((e) => {
      if (!e.alive || e.team !== f.team) return;
      if (e.pos.distanceTo(f.pos) <= 9 && e.hp < e.maxHp) {
        e.hp = Math.min(e.maxHp, e.hp + 12 * dt);
      }
    });
    if (f.life <= 0) {
      engine.scene.remove(f.disc);
      f.disc.geometry.dispose();
      f.disc.material.dispose();
      engine.fields.splice(i, 1);
    }
  }
}

// Nova's Iron Hurricane: works for the player and for bots wearing the same ult
export function updateAura(engine, dt) {
  engine.combatants.forEach((c) => {
    if (c.buff.auraT <= 0 || !c.alive) return;
    c.buff.auraT -= dt;
    c.buff.auraTick -= dt;
    if (c.buff.auraTick > 0) return;
    c.buff.auraTick = 0.5;
    engine.combatants.forEach((e) => {
      if (!e.alive || e.team === c.team) return;
      if (e.pos.distanceTo(c.pos) < 7) engine.applyDamage(e, 35, c);
    });
    engine.addRing(c.pos, c.hero.color, 7.5, 0.35);
  });
}