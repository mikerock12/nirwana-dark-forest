"""Generates original PBR textures, trim materials, macro noise, pine impostor, and weather sprites
for Nirwana: Dark Forest (Smells Like Tech, original procedural art).

Outputs (all seamless where tiled, sized for VRAM compression + mipmaps on Windows & Android):
- assets/textures/cabin_wood.png, cabin_wood_normal.png, cabin_wood_orm.png
- assets/textures/cabin_roof.png, cabin_roof_normal.png
- assets/textures/mossy_stone.png, mossy_stone_normal.png
- assets/textures/asphalt_orm.png
- assets/textures/macro_noise.png
- assets/textures/pine_impostor.png
- assets/textures/rain_streak.png
- assets/textures/snow_flake.png
"""
from __future__ import annotations

import math
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "textures"


def tile_noise(size: int, cells: int, octaves: int, rng: np.random.Generator) -> np.ndarray:
    total = np.zeros((size, size), dtype=np.float64)
    amp, weight = 1.0, 0.0
    for octave in range(octaves):
        n = cells * (2 ** octave)
        lattice = rng.random((n, n))
        coords = np.arange(size) * n / size
        i0 = np.floor(coords).astype(int)
        f = coords - i0
        f = f * f * (3.0 - 2.0 * f)
        i1 = (i0 + 1) % n
        a = lattice[np.ix_(i0, i0)]
        b = lattice[np.ix_(i0, i1)]
        c = lattice[np.ix_(i1, i0)]
        d = lattice[np.ix_(i1, i1)]
        fy, fx = f[:, None], f[None, :]
        layer = (a * (1.0 - fx) + b * fx) * (1.0 - fy) + (c * (1.0 - fx) + d * fx) * fy
        total += layer * amp
        weight += amp
        amp *= 0.5
    return total / weight


def height_to_normal(height: np.ndarray, strength: float) -> Image.Image:
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * strength
    n = np.dstack((-dx, dy, np.ones_like(height)))
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return Image.fromarray(((n * 0.5 + 0.5) * 255.0).clip(0, 255).astype(np.uint8), "RGB")


def make_cabin_wood() -> None:
    size = 512
    rng = np.random.default_rng(1041)
    # Stretched wood grain along X
    grain_x = tile_noise(size, 4, 4, rng)
    fine = tile_noise(size, 24, 3, rng)
    ys = np.arange(size)[:, None]
    xs = np.arange(size)[None, :]
    planks = 8
    plank_h = size // planks
    plank_idx = (ys // plank_h)
    plank_local_y = (ys % plank_h) / float(plank_h)
    # Wood rings modulated per plank
    phase = plank_idx * 3.7 + grain_x * 6.5
    rings = 0.5 + 0.5 * np.sin((plank_local_y * 7.0 + phase) * math.tau * 0.45)
    # Plank seams & bevels
    seam = np.minimum(plank_local_y, 1.0 - plank_local_y)
    groove = np.clip(seam / 0.06, 0.0, 1.0)
    # Staggered vertical joints per plank
    joint_x = ((plank_idx * 173 + 91) % size)
    dx_joint = np.minimum(np.abs(xs - joint_x), size - np.abs(xs - joint_x))
    v_groove = np.clip(dx_joint / 4.0, 0.0, 1.0)
    cavity = groove * v_groove
    # Per-plank tone variation
    plank_tone = 0.84 + 0.28 * (((plank_idx * 37 + 13) % 11) / 10.0)
    base = plank_tone * (0.72 + rings * 0.24 + fine * 0.14) * (0.42 + 0.58 * cavity)
    r = (base * 116.0).clip(0, 255)
    g = (base * 84.0).clip(0, 255)
    b = (base * 58.0).clip(0, 255)
    # Slight moss near bottom/seams
    moss_n = tile_noise(size, 6, 3, rng)
    moss = np.clip((moss_n - 0.58) * 3.2, 0.0, 1.0) * (1.0 - cavity * 0.65)
    r = r * (1.0 - moss * 0.45) + 52.0 * moss * 0.45
    g = g * (1.0 - moss * 0.45) + 74.0 * moss * 0.45
    b = b * (1.0 - moss * 0.45) + 42.0 * moss * 0.45
    albedo = Image.fromarray(np.dstack((r, g, b)).astype(np.uint8), "RGB")
    albedo.save(OUT / "cabin_wood.png", optimize=True)

    height = (cavity * 0.62 + rings * 0.22 + fine * 0.16).clip(0.0, 1.0)
    height_img = Image.fromarray((height * 255.0).astype(np.uint8), "L").filter(ImageFilter.GaussianBlur(0.6))
    h_smooth = np.asarray(height_img, dtype=np.float64) / 255.0
    height_to_normal(h_smooth, 4.5).save(OUT / "cabin_wood_normal.png", optimize=True)

    ao = (0.45 + 0.55 * cavity).clip(0.0, 1.0)
    rough = (0.74 + (1.0 - rings) * 0.16 + (1.0 - cavity) * 0.10).clip(0.0, 1.0)
    metal = np.zeros_like(ao)
    orm = np.dstack((ao * 255, rough * 255, metal * 255)).clip(0, 255).astype(np.uint8)
    Image.fromarray(orm, "RGB").save(OUT / "cabin_wood_orm.png", optimize=True)


def make_cabin_roof() -> None:
    size = 512
    rng = np.random.default_rng(2083)
    noise = tile_noise(size, 8, 4, rng)
    moss_n = tile_noise(size, 5, 3, rng)
    ys = np.arange(size)[:, None]
    xs = np.arange(size)[None, :]
    rows = 12
    cols = 8
    row_h = size / float(rows)
    col_w = size / float(cols)
    row_idx = np.floor(ys / row_h).astype(int)
    local_y = (ys % row_h) / row_h
    stagger_x = (xs + (row_idx % 2) * (col_w * 0.5)) % size
    col_idx = np.floor(stagger_x / col_w).astype(int)
    local_x = (stagger_x % col_w) / col_w
    h_gap = np.clip(np.minimum(local_x, 1.0 - local_x) / 0.055, 0.0, 1.0)
    v_lip = np.clip(local_y / 0.10, 0.0, 1.0)
    tile_tone = 0.78 + 0.34 * (((row_idx * 19 + col_idx * 31) % 13) / 12.0)
    shade = tile_tone * (0.75 + 0.25 * local_y) * (0.45 + 0.55 * h_gap * v_lip) * (0.85 + noise * 0.28)
    r = shade * 50.0
    g = shade * 58.0
    b = shade * 55.0
    moss = np.clip((moss_n - 0.56) * 3.0, 0.0, 1.0) * (1.0 - local_y * 0.55)
    r = r * (1.0 - moss * 0.5) + 48.0 * moss * 0.5
    g = g * (1.0 - moss * 0.5) + 72.0 * moss * 0.5
    b = b * (1.0 - moss * 0.5) + 42.0 * moss * 0.5
    Image.fromarray(np.dstack((r, g, b)).clip(0, 255).astype(np.uint8), "RGB").save(OUT / "cabin_roof.png", optimize=True)
    height = (local_y * 0.55 + h_gap * v_lip * 0.30 + noise * 0.15).clip(0.0, 1.0)
    h_smooth = np.asarray(Image.fromarray((height * 255).astype(np.uint8), "L").filter(ImageFilter.GaussianBlur(0.7)), dtype=np.float64) / 255.0
    height_to_normal(h_smooth, 4.8).save(OUT / "cabin_roof_normal.png", optimize=True)


def make_mossy_stone() -> None:
    size = 512
    rng = np.random.default_rng(3119)
    n1 = tile_noise(size, 6, 4, rng)
    n2 = tile_noise(size, 18, 3, rng)
    moss_n = tile_noise(size, 5, 3, rng)
    # Voronoi-like rocky facets on tiled grid
    py_rng = random.Random(3119)
    pts = [(py_rng.uniform(0, size), py_rng.uniform(0, size)) for _ in range(42)]
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float64)
    d1 = np.full((size, size), 1e9, dtype=np.float64)
    d2 = np.full((size, size), 1e9, dtype=np.float64)
    cid = np.zeros((size, size), dtype=np.int32)
    for idx, (px, py) in enumerate(pts):
        dx = np.abs(xx - px)
        dx = np.minimum(dx, size - dx)
        dy = np.abs(yy - py)
        dy = np.minimum(dy, size - dy)
        dist = np.sqrt(dx * dx + dy * dy)
        closer = dist < d1
        d2 = np.where(closer, d1, np.minimum(d2, dist))
        cid = np.where(closer, idx, cid)
        d1 = np.where(closer, dist, d1)
    edge = np.clip((d2 - d1) / 9.0, 0.0, 1.0)
    stone_tone = 0.78 + 0.34 * ((cid * 17 % 11) / 10.0)
    base = stone_tone * (0.48 + 0.52 * edge) * (0.78 + n1 * 0.28 + n2 * 0.16)
    r = base * 102.0
    g = base * 108.0
    b = base * 102.0
    moss = np.clip((moss_n - 0.48) * 2.6, 0.0, 1.0) * (1.0 - edge * 0.55)
    r = r * (1.0 - moss * 0.6) + 52.0 * moss * 0.6
    g = g * (1.0 - moss * 0.6) + 78.0 * moss * 0.6
    b = b * (1.0 - moss * 0.6) + 46.0 * moss * 0.6
    Image.fromarray(np.dstack((r, g, b)).clip(0, 255).astype(np.uint8), "RGB").save(OUT / "mossy_stone.png", optimize=True)
    height = (edge * 0.58 + n1 * 0.24 + n2 * 0.18).clip(0.0, 1.0)
    h_smooth = np.asarray(Image.fromarray((height * 255).astype(np.uint8), "L").filter(ImageFilter.GaussianBlur(0.8)), dtype=np.float64) / 255.0
    height_to_normal(h_smooth, 5.2).save(OUT / "mossy_stone_normal.png", optimize=True)


def make_asphalt_orm() -> None:
    size = 512
    rng = np.random.default_rng(4217)
    broad = tile_noise(size, 4, 4, rng)
    grain = tile_noise(size, 32, 2, rng)
    # Subtle tire-track polishing bands + puddle depressions
    xs = np.linspace(0.0, 1.0, size)[None, :]
    tracks = np.exp(-((xs - 0.28) / 0.10) ** 2) + np.exp(-((xs - 0.72) / 0.10) ** 2)
    ao = (0.78 + broad * 0.16 + grain * 0.06).clip(0.0, 1.0)
    rough = (0.90 - tracks * 0.16 - (1.0 - broad) * 0.18 + (grain - 0.5) * 0.10).clip(0.35, 0.98)
    metal = np.zeros_like(ao)
    Image.fromarray(np.dstack((ao * 255, rough * 255, metal * 255)).clip(0, 255).astype(np.uint8), "RGB").save(OUT / "asphalt_orm.png", optimize=True)


def make_macro_noise() -> None:
    size = 512
    rng = np.random.default_rng(5501)
    r = tile_noise(size, 4, 4, rng)
    g = tile_noise(size, 10, 4, rng)
    b = tile_noise(size, 6, 3, rng)
    img = np.dstack((r * 255, g * 255, b * 255)).clip(0, 255).astype(np.uint8)
    Image.fromarray(img, "RGB").save(OUT / "macro_noise.png", optimize=True)


def make_pine_impostor() -> None:
    """Stylized layered pine silhouette matching Kenney pine.glb proportions and colors."""
    w, h = 256, 512
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    cx = w // 2
    # Trunk (Kenney warm brown)
    draw.polygon([(cx - 18, h - 10), (cx + 18, h - 10), (cx + 12, h - 108), (cx - 12, h - 108)], fill=(122, 76, 44, 255))
    draw.polygon([(cx, h - 10), (cx + 18, h - 10), (cx + 12, h - 108), (cx, h - 108)], fill=(96, 58, 34, 255))
    # Four layered pine tiers (Kenney stylized forest green with subtle top/side shading)
    tiers = [
        (h - 95, h - 225, 112, (62, 114, 60)),
        (h - 185, h - 320, 96, (68, 124, 64)),
        (h - 275, h - 410, 76, (76, 134, 68)),
        (h - 360, h - 492, 52, (84, 144, 74)),
    ]
    for y_bot, y_top, half_w, col in tiers:
        dark = (int(col[0] * 0.74), int(col[1] * 0.74), int(col[2] * 0.78), 255)
        light = (min(255, int(col[0] * 1.08)), min(255, int(col[1] * 1.08)), min(255, int(col[2] * 1.04)), 255)
        # Left lit half
        draw.polygon([(cx, y_top), (cx - half_w, y_bot), (cx, y_bot + 16)], fill=light)
        # Right shaded half
        draw.polygon([(cx, y_top), (cx + half_w, y_bot), (cx, y_bot + 16)], fill=dark)
        # Underside shadow skirt
        skirt = (int(col[0] * 0.56), int(col[1] * 0.58), int(col[2] * 0.62), 255)
        draw.polygon([(cx - half_w * 0.85, y_bot), (cx + half_w * 0.85, y_bot), (cx, y_bot + 16)], fill=skirt)
    img.save(OUT / "pine_impostor.png", optimize=True)


def make_weather_sprites() -> None:
    # Rain streak: slender translucent streak with soft tapered ends
    rw, rh = 32, 128
    yy, xx = np.mgrid[0:rh, 0:rw].astype(np.float64)
    nx = (xx - rw * 0.5) / (rw * 0.22)
    ny = (yy - rh * 0.5) / (rh * 0.46)
    alpha = np.exp(-nx * nx * 2.2) * np.clip(1.0 - ny * ny, 0.0, 1.0)
    rgba = np.dstack((
        np.full_like(alpha, 210),
        np.full_like(alpha, 228),
        np.full_like(alpha, 245),
        alpha * 220,
    )).clip(0, 255).astype(np.uint8)
    Image.fromarray(rgba, "RGBA").save(OUT / "rain_streak.png", optimize=True)

    # Soft snow flake
    s = 64
    yy, xx = np.mgrid[0:s, 0:s].astype(np.float64)
    d = np.sqrt(((xx - s * 0.5) / (s * 0.45)) ** 2 + ((yy - s * 0.5) / (s * 0.45)) ** 2)
    a = np.clip(1.0 - d, 0.0, 1.0) ** 1.7
    srgba = np.dstack((
        np.full_like(a, 240),
        np.full_like(a, 246),
        np.full_like(a, 255),
        a * 240,
    )).clip(0, 255).astype(np.uint8)
    Image.fromarray(srgba, "RGBA").save(OUT / "snow_flake.png", optimize=True)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    make_cabin_wood()
    make_cabin_roof()
    make_mossy_stone()
    make_asphalt_orm()
    make_macro_noise()
    make_pine_impostor()
    make_weather_sprites()
    print("Generated PBR textures, macro noise, pine impostor, and weather sprites in", OUT)


if __name__ == "__main__":
    main()
