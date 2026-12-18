# PBR materials

Texture sets in this folder come from [ambientCG](https://ambientcg.com), dedicated to the public domain under [CC0 1.0](https://docs.ambientcg.com/license/). No credit is required; we list them so they are easy to trace and replace. They were taken from the [zuujis-cc0](https://github.com/zuujis-cc0) GitHub mirrors (ambientcg.com is blocked from the build sandbox), pinned to exact commits in `godot/tools/materials/fetch_cc0.py`, which also does the processing: 1024 px, albedo made near-neutral so each map's tint still sets the colour, roughness ranges clamped, and occlusion/roughness/metalness packed into `orm.jpg` (R/G/B).

| Folder | Used for | Source |
| --- | --- | --- |
| `floor/` | outdoor plaza floors | ambientCG Tiles105 |
| `panel/` | pearl wall panels (colour and roughness from Plastic013A, seams from MetalPlates013) | ambientCG Plastic013A, MetalPlates013 |
| `metal/` | brushed graphite metal | ambientCG Metal009 |
| `hex/` | hex deck plates | ambientCG MetalPlates017A |
| `terrazzo/` | Neon Vault's polished dark floor | ambientCG Terrazzo003 |
| `suit/` | hero undersuit weave (object-space detail) | ambientCG Fabric012 |
| `pearl/` | hero armour and first-person weapon grain (normal and roughness only) | ambientCG Plastic013A |
| `concrete/` | the megastructure under and around the decks, billboard frames, airship hulls | ambientCG Concrete007 |
| `marble/` | Halo Crescent's hub floor | ambientCG Marble012 |
| `marble_dark/` | Neon Vault's stage | ambientCG Marble017 |
| `tread/` | ramps (pearl outdoors, graphite in Neon Vault) | ambientCG DiamondPlate007B |
| `grass/` | lawns in the planters | ambientCG Grass005 |
| `bark/` | tree trunks | ambientCG Bark004 |

To swap one, change its entry in `fetch_cc0.py` and run `python3 godot/tools/materials/fetch_cc0.py <name>`. Maps fall back to the generated textures in `art/arena/textures/` when a folder is missing.
