"""Generates the seamless forest-floor albedo and normal map (original art for Nirwana: Dark Forest).

The texture tiles every ~4.5 m in game. Every stamp is drawn with wrap-around so there are no seams:
soil with moss patches, fallen leaves, pine needles, twigs and pebbles, plus a height map that is
turned into a tangent-space normal map so the ground catches light and shadows.
"""
from pathlib import Path
import math
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "textures"
SIZE = 1024
rng = random.Random(7419)
np_rng = np.random.default_rng(7419)


def tile_noise(cells: int, octaves: int) -> np.ndarray:
    """Seamless value noise in [0, 1] built from wrapped bilinear lattices."""
    total = np.zeros((SIZE, SIZE), dtype=np.float64)
    amplitude, weight = 1.0, 0.0
    for octave in range(octaves):
        n = cells * (2 ** octave)
        lattice = np_rng.random((n, n))
        coords = np.arange(SIZE) * n / SIZE
        i0 = np.floor(coords).astype(int)
        f = coords - i0
        f = f * f * (3 - 2 * f)
        i1 = (i0 + 1) % n
        a = lattice[np.ix_(i0, i0)]
        b = lattice[np.ix_(i0, i1)]
        c = lattice[np.ix_(i1, i0)]
        d = lattice[np.ix_(i1, i1)]
        fy, fx = f[:, None], f[None, :]
        layer = (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy
        total += layer * amplitude
        weight += amplitude
        amplitude *= 0.5
    return total / weight


def wrapped(draw_fn, x: float, y: float, reach: float) -> None:
    """Draws a stamp and its copies across the tile borders."""
    for dx in (-SIZE, 0, SIZE):
        for dy in (-SIZE, 0, SIZE):
            if -reach <= x + dx <= SIZE + reach and -reach <= y + dy <= SIZE + reach:
                draw_fn(x + dx, y + dy)


def make_road() -> None:
    """Seamless asphalt aggregate and fine cracks, with a tangent-space normal map."""
    broad = tile_noise(5, 4)
    grain = np_rng.random((SIZE, SIZE))
    aggregate = tile_noise(90, 2)
    value = 48.0 + broad * 22.0 + aggregate * 22.0 + grain * 12.0
    color = np.dstack((value * 0.96, value * 0.99, value)).clip(0, 255).astype(np.uint8)
    albedo = Image.fromarray(color, "RGB")
    height = (aggregate * 0.55 + grain * 0.25 + broad * 0.2)
    bump = Image.fromarray((height * 255).astype(np.uint8), "L")
    draw = ImageDraw.Draw(albedo)
    hdraw = ImageDraw.Draw(bump)
    for _ in range(18):
        x, y = rng.uniform(0, SIZE), rng.uniform(0, SIZE)
        angle = rng.uniform(0, math.tau)
        points = [(x, y)]
        for _segment in range(rng.randint(4, 9)):
            angle += rng.uniform(-0.55, 0.55)
            x += math.cos(angle) * rng.uniform(8, 22)
            y += math.sin(angle) * rng.uniform(8, 22)
            points.append((x, y))

        def crack(offset_x: float, offset_y: float, pts=points) -> None:
            shifted = [(px + offset_x, py + offset_y) for px, py in pts]
            draw.line(shifted, fill=(32, 34, 35), width=2)
            hdraw.line(shifted, fill=70, width=2)

        for dx in (-SIZE, 0, SIZE):
            for dy in (-SIZE, 0, SIZE):
                crack(dx, dy)
    albedo.filter(ImageFilter.GaussianBlur(0.25)).save(OUT / "asphalt.png", optimize=True)
    h = np.asarray(bump.filter(ImageFilter.GaussianBlur(0.65)), dtype=np.float64) / 255.0
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 3.5
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 3.5
    normal = np.dstack((-dx, dy, np.ones_like(h)))
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)
    Image.fromarray(((normal * 0.5 + 0.5) * 255).astype(np.uint8), "RGB").save(OUT / "asphalt_normal.png", optimize=True)
    print(OUT / "asphalt.png")
    print(OUT / "asphalt_normal.png")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    soil = tile_noise(4, 5)
    moss = tile_noise(3, 4)
    grit = np_rng.random((SIZE, SIZE))
    base_dirt = np.array([128, 106, 76], dtype=np.float64)
    dark_dirt = np.array([92, 75, 54], dtype=np.float64)
    moss_col = np.array([104, 122, 62], dtype=np.float64)
    t = soil[..., None]
    color = dark_dirt * (1 - t) + base_dirt * t
    moss_mask = np.clip((moss - 0.46) * 3.5, 0, 1)[..., None]
    color = color * (1 - moss_mask * 0.75) + moss_col * moss_mask * 0.75
    color *= (0.9 + grit[..., None] * 0.2)
    height = soil * 0.35 + moss_mask[..., 0] * 0.15 + grit * 0.08

    albedo = Image.fromarray(np.clip(color, 0, 255).astype(np.uint8), "RGB")
    bump = Image.fromarray(np.clip(height * 255, 0, 255).astype(np.uint8), "L")
    draw = ImageDraw.Draw(albedo)
    hdraw = ImageDraw.Draw(bump)

    leaf_colors = [(132, 84, 42), (146, 104, 50), (108, 66, 36), (150, 124, 64), (98, 58, 34), (120, 110, 56)]
    for _ in range(950):  # fallen leaves: small rotated ellipses with a darker vein
        x, y = rng.uniform(0, SIZE), rng.uniform(0, SIZE)
        length, width = rng.uniform(9, 20), rng.uniform(4, 8)
        angle = rng.uniform(0, math.pi)
        col = rng.choice(leaf_colors)
        shade = rng.uniform(0.8, 1.1)
        col = tuple(int(min(255, c * shade)) for c in col)

        def leaf(cx: float, cy: float, length=length, width=width, angle=angle, col=col) -> None:
            pts = []
            for k in range(12):
                a = k / 12 * math.tau
                px, py = math.cos(a) * length * 0.5, math.sin(a) * width * 0.5 * (1 - 0.35 * math.cos(a))
                pts.append((cx + px * math.cos(angle) - py * math.sin(angle), cy + px * math.sin(angle) + py * math.cos(angle)))
            draw.polygon(pts, fill=col)
            hdraw.polygon(pts, fill=150)
            ex, ey = math.cos(angle) * length * 0.5, math.sin(angle) * length * 0.5
            draw.line((cx - ex, cy - ey, cx + ex, cy + ey), fill=tuple(int(c * 0.7) for c in col), width=1)

        wrapped(leaf, x, y, 24)

    for _ in range(2600):  # pine needles
        x, y = rng.uniform(0, SIZE), rng.uniform(0, SIZE)
        length, angle = rng.uniform(6, 14), rng.uniform(0, math.tau)
        col = rng.choice([(122, 92, 52), (96, 74, 44), (140, 108, 60)])

        def needle(cx: float, cy: float, length=length, angle=angle, col=col) -> None:
            ex, ey = math.cos(angle) * length, math.sin(angle) * length
            draw.line((cx, cy, cx + ex, cy + ey), fill=col, width=1)
            hdraw.line((cx, cy, cx + ex, cy + ey), fill=140, width=1)

        wrapped(needle, x, y, 16)

    for _ in range(70):  # twigs
        x, y = rng.uniform(0, SIZE), rng.uniform(0, SIZE)
        length, angle = rng.uniform(22, 60), rng.uniform(0, math.tau)
        col = rng.choice([(74, 54, 36), (90, 66, 42), (62, 46, 32)])

        def twig(cx: float, cy: float, length=length, angle=angle, col=col) -> None:
            ex, ey = math.cos(angle) * length, math.sin(angle) * length
            draw.line((cx, cy, cx + ex, cy + ey), fill=col, width=3)
            draw.line((cx, cy, cx + ex, cy + ey), fill=tuple(min(255, c + 30) for c in col), width=1)
            hdraw.line((cx, cy, cx + ex, cy + ey), fill=200, width=3)
            mx, my = cx + ex * 0.55, cy + ey * 0.55
            draw.line((mx, my, mx + math.cos(angle + 0.6) * length * 0.3, my + math.sin(angle + 0.6) * length * 0.3), fill=col, width=2)

        wrapped(twig, x, y, 64)

    for _ in range(200):  # pebbles with a lit top edge
        x, y = rng.uniform(0, SIZE), rng.uniform(0, SIZE)
        r = rng.uniform(2.5, 7.5)
        grey = rng.randint(96, 138)
        col = (grey, grey - rng.randint(0, 8), grey - rng.randint(4, 16))

        def pebble(cx: float, cy: float, r=r, col=col) -> None:
            draw.ellipse((cx - r, cy - r * 0.8, cx + r, cy + r * 0.8), fill=col)
            draw.ellipse((cx - r * 0.6, cy - r * 0.7, cx + r * 0.3, cy - r * 0.1), fill=tuple(min(255, c + 28) for c in col))
            hdraw.ellipse((cx - r, cy - r * 0.8, cx + r, cy + r * 0.8), fill=230)

        wrapped(pebble, x, y, 10)

    albedo = albedo.filter(ImageFilter.GaussianBlur(0.45))
    albedo.save(OUT / "forest_floor.png", optimize=True)

    h = np.asarray(bump.filter(ImageFilter.GaussianBlur(1.2)), dtype=np.float64) / 255.0
    strength = 5.0
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * strength
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * strength
    normal = np.dstack((-dx, dy, np.ones_like(h)))
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)
    Image.fromarray(((normal * 0.5 + 0.5) * 255).astype(np.uint8), "RGB").save(OUT / "forest_floor_normal.png", optimize=True)
    print(OUT / "forest_floor.png")
    print(OUT / "forest_floor_normal.png")
    make_road()


if __name__ == "__main__":
    main()
