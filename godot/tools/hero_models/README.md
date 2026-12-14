# Placeholder hero models

Rebuilds `godot/art/heroes/*.glb` from CC0 Quaternius characters (via the `@netforge/asset-library-files` npm package, which mirrors them with licence notes).

```sh
cd godot/tools/hero_models
npm i --no-save @gltf-transform/core@4 @gltf-transform/extensions@4 @gltf-transform/functions@4 meshoptimizer @netforge/asset-library-files@0.2.0
node recolor.mjs ../../art/heroes
node rebind.mjs ../../art/heroes/*.glb
```

Which model and colours each hero gets is the `HEROES` table in `recolor.mjs`.
