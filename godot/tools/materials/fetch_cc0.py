#!/usr/bin/env python3
"""Fetches PrismStrike's PBR materials: CC0 texture sets from ambientCG, taken from
the zuujis-cc0 GitHub mirrors (ambientcg.com itself is blocked from the build
sandbox), pinned to exact commits so the result never changes.

    pip install numpy pillow
    python3 godot/tools/materials/fetch_cc0.py

For each material it writes godot/art/materials/<name>/ with
  albedo.jpg   colour, made near-neutral (desaturated, mean brightness 0.82) so
               the map's own tint (pearl, lavender, graphite) still sets the colour
  normal.jpg   OpenGL normal map (+Y up), as Godot expects
  orm.jpg      packed occlusion (R), roughness (G) and metalness (B)
at 1024 x 1024. Sources and licences are listed in art/materials/CREDITS.md.
"""

import io
import os
import sys
import urllib.request

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "art", "materials"))
SIZE = 1024

# mirror repo -> pinned commit
REPOS = {
    "ambientcg-materials-tiles-4": "16d1c2166b1affdd772f3bfd60a19d1e807ef015",
    "ambientcg-materials-metal-plates": "4edd7c5c56d9ddc9e28af4424305431062bd0f4d",
    "ambientcg-materials-plastic": "8ac6c87f154ba9428b1d4deaa81bd7354a197ad5",
    "ambientcg-materials-metal": "0a6eece644b53edf934906e2ad4de31463176fc9",
    "ambientcg-materials-terrazzo": "560391cfe47e17df699d124a1b79dd27bf1513c3",
    "ambientcg-materials-fabric": "e4c532a86293402c73d0af8a5152fa03bba8c745",
    "ambientcg-materials-concrete": "d1ceaaa85373c38fa812616db114e285edd8365a",
    "ambientcg-materials-marble": "1cec05955df9504efbce8d2522bbfddea63abb6a",
    "ambientcg-materials-diamond-plate": "614901f85a1e792a5674d79ed20ca80f54a1daa1",
    "ambientcg-materials-grass": "17bf05d58901a9d712bf6ecd6f5342eb2f64194d",
    "ambientcg-materials-bark": "0d3e299eb2fe563a83a94cd5cc3fb0a43e0a8dd0",
}

# name -> how to build it. Each map source is (repo, asset).
MATERIALS = {
    # white plaza tiles for the outdoor floors
    "floor": {"color": ("ambientcg-materials-tiles-4", "Tiles105"), "normal": ("ambientcg-materials-tiles-4", "Tiles105"),
              "rough": ("ambientcg-materials-tiles-4", "Tiles105"), "ao": ("ambientcg-materials-tiles-4", "Tiles105"), "metal": 0.0,
              "rough_range": [0.3, 0.7]},
    # pearl wall panels: smooth plastic skin with sci-fi panel seams
    "panel": {"color": ("ambientcg-materials-plastic", "Plastic013A"), "normal": ("ambientcg-materials-metal-plates", "MetalPlates013"),
              "rough": ("ambientcg-materials-plastic", "Plastic013A"), "rough_detail": ("ambientcg-materials-metal-plates", "MetalPlates013"),
              "ao_from_disp": ("ambientcg-materials-metal-plates", "MetalPlates013"), "metal": 0.0},
    # brushed graphite metal
    "metal": {"color": ("ambientcg-materials-metal", "Metal009"), "normal": ("ambientcg-materials-metal", "Metal009"),
              "rough": ("ambientcg-materials-metal", "Metal009"), "metalness": ("ambientcg-materials-metal", "Metal009")},
    # hex deck plates
    "hex": {"color": ("ambientcg-materials-metal-plates", "MetalPlates017A"), "normal": ("ambientcg-materials-metal-plates", "MetalPlates017A"),
            "rough": ("ambientcg-materials-metal-plates", "MetalPlates017A"), "ao": ("ambientcg-materials-metal-plates", "MetalPlates017A"),
            "metalness": ("ambientcg-materials-metal-plates", "MetalPlates017A")},
    # Neon Vault's polished dark terrazzo floor
    "terrazzo": {"color": ("ambientcg-materials-terrazzo", "Terrazzo003"), "normal": ("ambientcg-materials-terrazzo", "Terrazzo003"),
                 "rough": ("ambientcg-materials-terrazzo", "Terrazzo003"), "metal": 0.0, "keep_colour": True,
                 "rough_range": [0.12, 0.55]},
    # hero undersuit weave and armour skin (detail maps)
    "suit": {"color": ("ambientcg-materials-fabric", "Fabric012"), "normal": ("ambientcg-materials-fabric", "Fabric012"),
             "rough": ("ambientcg-materials-fabric", "Fabric012"), "metal": 0.0},
    "pearl": {"color": ("ambientcg-materials-plastic", "Plastic013A"), "normal": ("ambientcg-materials-plastic", "Plastic013A"),
              "rough": ("ambientcg-materials-plastic", "Plastic013A"), "metal": 0.0},
    # architectural formwork concrete (panel seams, tie holes) for the megastructure below the decks
    "concrete": {"color": ("ambientcg-materials-concrete", "Concrete007"), "normal": ("ambientcg-materials-concrete", "Concrete007"),
                 "rough": ("ambientcg-materials-concrete", "Concrete007"), "ao": ("ambientcg-materials-concrete", "Concrete007"),
                 "metal": 0.0, "rough_range": [0.55, 0.92]},
    # polished white marble with grey veins: Halo Crescent's hub and spawn floors
    "marble": {"color": ("ambientcg-materials-marble", "Marble012"), "normal": ("ambientcg-materials-marble", "Marble012"),
               "rough": ("ambientcg-materials-marble", "Marble012"), "ao_from_disp": ("ambientcg-materials-marble", "Marble012"),
               "metal": 0.0, "rough_range": [0.06, 0.32]},
    # black marble with white veins: Neon Vault's stage and spawn floors
    "marble_dark": {"color": ("ambientcg-materials-marble", "Marble017"), "normal": ("ambientcg-materials-marble", "Marble017"),
                    "rough": ("ambientcg-materials-marble", "Marble017"), "ao_from_disp": ("ambientcg-materials-marble", "Marble017"),
                    "metal": 0.0, "keep_colour": True, "rough_range": [0.05, 0.3]},
    # diamond tread plate for ramps and catwalks
    "tread": {"color": ("ambientcg-materials-diamond-plate", "DiamondPlate007B"), "normal": ("ambientcg-materials-diamond-plate", "DiamondPlate007B"),
              "rough": ("ambientcg-materials-diamond-plate", "DiamondPlate007B"), "ao": ("ambientcg-materials-diamond-plate", "DiamondPlate007B"),
              "metalness": ("ambientcg-materials-diamond-plate", "DiamondPlate007B")},
    # lawn in the planters, under the shrubs
    "grass": {"color": ("ambientcg-materials-grass", "Grass005"), "normal": ("ambientcg-materials-grass", "Grass005"),
              "rough": ("ambientcg-materials-grass", "Grass005"), "ao": ("ambientcg-materials-grass", "Grass005"),
              "metal": 0.0, "keep_colour": True},
    # pale bark for the tree trunks
    "bark": {"color": ("ambientcg-materials-bark", "Bark004"), "normal": ("ambientcg-materials-bark", "Bark004"),
             "rough": ("ambientcg-materials-bark", "Bark004"), "ao": ("ambientcg-materials-bark", "Bark004"),
             "metal": 0.0, "keep_colour": True},
}

SUFFIX = {"color": "Color", "normal": "NormalGL", "rough": "Roughness", "rough_detail": "Roughness", "ao": "AmbientOcclusion",
          "metalness": "Metalness", "ao_from_disp": "Displacement"}

_cache = {}


def fetch(repo, asset, kind):
    url = "https://raw.githubusercontent.com/zuujis-cc0/%s/%s/%s/1K-JPG/%s_1K-JPG_%s.jpg" % (repo, REPOS[repo], asset, asset, SUFFIX[kind])
    if url not in _cache:
        print("  get", url.split("/")[-1])
        with urllib.request.urlopen(url, timeout=60) as r:
            _cache[url] = Image.open(io.BytesIO(r.read())).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)
    return _cache[url]


def grey(img):
    return np.asarray(img.convert("L"), dtype=np.float32) / 255.0


def save(arr, path):
    Image.fromarray(np.clip(arr * 255.0 + 0.5, 0, 255).astype(np.uint8)).save(path, quality=92)


def build(name, spec):
    print(name)
    d = os.path.join(OUT, name)
    os.makedirs(d, exist_ok=True)
    col = np.asarray(fetch(*spec["color"], "color"), dtype=np.float32) / 255.0
    if not spec.get("keep_colour"):
        lum = col @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
        col = col * 0.25 + lum[..., None] * 0.75
        col = col * (0.82 / max(col.mean(), 1e-3))
    save(np.clip(col, 0, 1), os.path.join(d, "albedo.jpg"))
    nrm = np.asarray(fetch(*spec["normal"], "normal"), dtype=np.float32) / 255.0
    save(nrm, os.path.join(d, "normal.jpg"))
    rough = grey(fetch(*spec["rough"], "rough"))
    if "rough_detail" in spec:
        det = grey(fetch(*spec["rough_detail"], "rough_detail"))
        rough = np.clip(rough + (det - det.mean()) * 0.25, 0.04, 1.0)
    if "rough_range" in spec:
        lo, hi = spec["rough_range"]
        rough = lo + rough * (hi - lo)
    if "ao" in spec:
        ao = grey(fetch(*spec["ao"], "ao"))
    elif "ao_from_disp" in spec:
        disp = grey(fetch(*spec["ao_from_disp"], "ao_from_disp"))
        ao = np.clip(0.55 + (disp - disp.min()) / max(np.ptp(disp), 1e-3) * 0.6, 0.0, 1.0)
    else:
        ao = np.ones_like(rough)
    if "metalness" in spec:
        metal = grey(fetch(*spec["metalness"], "metalness"))
    else:
        metal = np.full_like(rough, float(spec.get("metal", 0.0)))
    save(np.stack([ao, rough, metal], axis=-1), os.path.join(d, "orm.jpg"))


def main():
    names = sys.argv[1:] or list(MATERIALS)
    for n in names:
        build(n, MATERIALS[n])


if __name__ == "__main__":
    main()
