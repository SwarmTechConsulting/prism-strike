# Hero models

Drop one model per hero here, named by hero id:

`bulwark.glb` · `nova.glb` · `prism.glb` · `cinder.glb` · `aegis.glb` · `gearwork.glb`

The game picks each file up automatically (`scripts/hero_model.gd`). Until a file exists, that hero keeps its placeholder capsule.

- **Format:** glTF binary (`.glb`), or `.gltf`. Textures embedded.
- **Scale and position:** anything. The loader scales the model to 1.8 m tall and stands it on the ground.
- **Facing:** +Z, as Meshy, Blender's glTF export and Mixamo produce. A model that faces another way can be corrected with `model_yaw` in `data/heroes.json` (degrees).
- **Animations (optional):** clips whose names contain `idle` and `run` or `walk` play automatically from movement speed.
- **Budget:** aim for under 30k triangles and 2048 px textures per hero, so six heroes stay light.

## Current models (placeholders)

Recoloured Quaternius characters, CC0 1.0 (public domain, no credit required; credited anyway). Sources: quaternius.com, via the `@netforge/asset-library-files` npm mirror. Rebuild with `tools/hero_models/`.

| Hero | Base model |
| --- | --- |
| bulwark | Adventurer |
| nova | Adventurer (no backpack) |
| prism | Hooded Adventurer (no sword) |
| cinder | King |
| aegis | Hooded Adventurer (no sword) |
| gearwork | Base Human |

Replace any file with a Meshy or hand-made model of the same name to upgrade that hero.
