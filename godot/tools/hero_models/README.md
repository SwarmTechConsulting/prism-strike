# Hero models

Builds `godot/art/heroes/*.glb` from CC0 Quaternius base bodies (via the `@netforge/asset-library-files` npm package, which mirrors them with licence notes) plus procedural armour that follows each hero's portrait in `art/ui/portraits/`.

```sh
cd godot/tools/hero_models
npm i --no-save @gltf-transform/core@4 @gltf-transform/extensions@4 @gltf-transform/functions@4 meshoptimizer @netforge/asset-library-files@0.2.0
node recolor.mjs ../../art/heroes   # base body per hero, recoloured, decompressed
node rebind.mjs ../../art/heroes/*.glb   # flatten the armature so Godot scales it right
node armour.mjs ../../art/heroes    # helmet, visor, plates, weapon and signature extras
```

- `armour.mjs` `HEROES` sets each hero's base body, suit and visor colours, bulk and weapon; `EXTRAS` holds the signature pieces (Nova's ring, Prism's halo and cape, Cinder's hood, Aegis's shield, Gearwork's goggles and harness).
- Armour is attached rigidly to bones, so every animation clip keeps working. The gun-ready idle is renamed to `Idle` so heroes stand with their weapon ready.
- Weapons follow the Quaternius convention: barrel along the pointing index finger.
