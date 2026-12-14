"""Generates the arena's tiling textures (albedo, normal, roughness) procedurally.

Everything here is drawn from code, so the output has no third-party licence.
Run from the repo root:  python3 godot/tools/arena_textures/generate.py
Writes PNGs to godot/art/arena/textures/. Deterministic (fixed seeds).
"""
import os
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "art", "arena", "textures")


def value_noise(size, cells, seed):
    """Tileable smooth value noise in [0, 1]."""
    rng = np.random.default_rng(seed)
    grid = rng.random((cells, cells))
    t = np.linspace(0, cells, size, endpoint=False)
    i0 = np.floor(t).astype(int)
    f = t - i0
    f = f * f * (3 - 2 * f)
    i1 = (i0 + 1) % cells
    a = grid[np.ix_(i0, i0)]
    b = grid[np.ix_(i0, i1)]
    c = grid[np.ix_(i1, i0)]
    d = grid[np.ix_(i1, i1)]
    fy = f[:, None]
    fx = f[None, :]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def fbm(size, seed, octaves=5, base=4):
    out = np.zeros((size, size))
    amp, total = 1.0, 0.0
    for o in range(octaves):
        out += value_noise(size, base * 2 ** o, seed + o) * amp
        total += amp
        amp *= 0.5
    return out / total


def normal_from_height(h, strength):
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * strength
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * strength
    n = np.stack([-dx, dy, np.ones_like(h)], axis=-1)  # OpenGL (+Y up), Godot's default
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n * 0.5 + 0.5


def bevel(dist, width):
    """Height profile: 0 inside the seam, rising smoothly to 1 over `width` pixels."""
    x = np.clip(dist / width, 0, 1)
    return x * x * (3 - 2 * x)


def panel_distance(size, cols, rows):
    """Distance in pixels to the nearest panel edge for a cols x rows grid."""
    y, x = np.mgrid[0:size, 0:size].astype(float)
    pw, ph = size / cols, size / rows
    dx = np.minimum(x % pw, pw - x % pw)
    dy = np.minimum(y % ph, ph - y % ph)
    return np.minimum(dx, dy), x, y, pw, ph


def save(name, arr, mode="RGB"):
    arr = np.clip(arr, 0, 1)
    img = Image.fromarray((arr * 255 + 0.5).astype(np.uint8), mode)
    img.save(os.path.join(OUT, name), optimize=True)


def tint(gray, color):
    return gray[..., None] * np.array(color)[None, None, :]


def floor_tiles():
    # 4 m square: 2 x 2 large tiles, each split into a 4 x 4 grid of fine lines.
    s = 1024
    dist, x, y, pw, ph = panel_distance(s, 2, 2)
    fine, *_ = panel_distance(s, 8, 8)
    n = fbm(s, 11)
    h = bevel(dist - 3, 5) * 0.9 + bevel(fine - 0.5, 1.5) * 0.1
    seam = 1 - bevel(dist - 2, 3)
    shade = 0.93 + (n - 0.5) * 0.05
    # one tile in four is a slightly cooler inlay so large floors read at a distance
    tile_id = (x // pw).astype(int) + (y // ph).astype(int) * 2
    shade = np.where(tile_id == 3, shade - 0.035, shade)
    albedo = tint(shade, (0.97, 0.96, 1.0)) * (1 - seam[..., None] * 0.55)
    albedo = albedo + seam[..., None] * np.array([0.10, 0.08, 0.22]) * 0.4
    rough = 0.42 + (n - 0.5) * 0.2 + seam * 0.35
    save("floor_albedo.png", albedo)
    save("floor_normal.png", normal_from_height(h + n * 0.02, 6.0))
    save("floor_rough.png", rough, "L")


def wall_panels():
    # 4 m square: tall panels 1 m wide and 2 m high, deep rounded seams.
    s = 1024
    dist, x, y, pw, ph = panel_distance(s, 4, 2)
    n = fbm(s, 23, base=3)
    h = bevel(dist - 2, 10)
    seam = 1 - bevel(dist - 1, 3)
    # soft vertical gradient inside each panel, like pearlescent paint catching light
    grad = 1 - (y % ph) / ph * 0.05
    albedo = tint(grad * (0.96 + (n - 0.5) * 0.03), (0.985, 0.975, 1.0))
    albedo *= 1 - seam[..., None] * 0.5
    rough = 0.22 + (n - 0.5) * 0.12 + seam * 0.4
    save("panel_albedo.png", albedo)
    save("panel_normal.png", normal_from_height(h, 4.0))
    save("panel_rough.png", rough, "L")


def brushed_metal():
    s = 512
    rng = np.random.default_rng(31)
    streaks = rng.random((s, 1)) * np.ones((1, s))
    streaks = (streaks + np.roll(streaks, 1, 0) + np.roll(streaks, -1, 0)) / 3
    n = fbm(s, 37)
    # Dark graphite with a faint brush: the contrast material against the pearl.
    g = 0.30 + (streaks - 0.5) * 0.025 + (n - 0.5) * 0.04
    save("metal_albedo.png", tint(g, (0.80, 0.78, 0.98)))
    save("metal_normal.png", normal_from_height(streaks * 0.15, 1.0))
    save("metal_rough.png", 0.38 + (streaks - 0.5) * 0.05 + (n - 0.5) * 0.12, "L")


def hex_grate():
    # 2 m square of hexagonal deck plates, used on bridges and ramps.
    s = 512
    y, x = np.mgrid[0:s, 0:s].astype(float)
    # 4 columns x 4 rows keeps the lattice periodic in the square, so the texture
    # tiles; the cells come out a little taller than regular hexagons.
    w = s / 4
    row = s / 4
    best = np.full((s, s), 1e9)
    second = np.full((s, s), 1e9)
    for j in range(-1, 8):
        for i in range(-1, 6):
            cx = i * w + (w / 2 if j % 2 else 0)
            cy = j * row
            d = np.hypot(x - cx, y - cy)
            second = np.minimum(second, np.maximum(best, d))
            best = np.minimum(best, d)
    edge = second - best  # 0 on the cell border
    h = bevel(edge - 2, 6)
    n = fbm(s, 41)
    seam = 1 - bevel(edge - 1, 2.5)
    albedo = tint(0.86 + (n - 0.5) * 0.06, (0.93, 0.92, 1.0)) * (1 - seam[..., None] * 0.6)
    save("hex_albedo.png", albedo)
    save("hex_normal.png", normal_from_height(h, 3.0))
    save("hex_rough.png", 0.35 + seam * 0.4 + (n - 0.5) * 0.1, "L")


def windows():
    # Facade for the distant skyline: a grid of windows, some lit. RGB = emission colour.
    s = 512
    rng = np.random.default_rng(53)
    cols, rows = 16, 32
    lit = rng.random((rows, cols))
    warm = rng.random((rows, cols)) > 0.7
    y, x = np.mgrid[0:s, 0:s]
    ci = (x * cols // s)
    ri = (y * rows // s)
    fx = (x * cols / s) % 1
    fy = (y * rows / s) % 1
    pane = (fx > 0.15) & (fx < 0.85) & (fy > 0.2) & (fy < 0.8)
    level = np.where(lit[ri, ci] > 0.55, 0.35 + lit[ri, ci] * 0.65, 0.04)
    cool = np.array([0.72, 0.80, 1.0])
    hot = np.array([1.0, 0.78, 0.92])
    col = np.where(warm[ri, ci][..., None], hot, cool)
    out = col * (level * pane)[..., None]
    save("windows_emission.png", out)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    floor_tiles()
    wall_panels()
    brushed_metal()
    hex_grate()
    windows()
    print("wrote", sorted(os.listdir(OUT)))
