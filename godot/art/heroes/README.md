# Hero models

Drop one model per hero here, named by hero id:

`bulwark.glb` · `nova.glb` · `prism.glb` · `cinder.glb` · `aegis.glb` · `gearwork.glb`

The game picks each file up automatically (`scripts/hero_model.gd`). Until a file exists, that hero keeps its placeholder capsule.

- **Format:** glTF binary (`.glb`), or `.gltf`. Textures embedded.
- **Scale and position:** anything. The loader scales the model to 1.8 m tall and stands it on the ground.
- **Facing:** +Z, as Meshy, Blender's glTF export and Mixamo produce. A model that faces another way can be corrected with `model_yaw` in `data/heroes.json` (degrees).
- **Animations (optional):** clips whose names contain `idle` and `run` or `walk` play automatically from movement speed.
- **Budget:** aim for under 30k triangles and 2048 px textures per hero, so six heroes stay light.
