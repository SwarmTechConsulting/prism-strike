import * as THREE from "three";
import { addTeamRing, buildHeroBody, createHeroMaterials } from "./heroBody";
import { addSignature } from "./heroSignatures";

// Composes one hero model: shared pearl / chrome body, then their own kit.
export function buildHeroMesh(hero, team) {
  const group = new THREE.Group();
  const materials = createHeroMaterials(hero);
  buildHeroBody(group, materials, hero);
  addSignature(group, materials, hero);
  addTeamRing(group, team);
  return group;
}