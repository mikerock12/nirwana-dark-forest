"""Original layered menu backdrop for Nirwana: Dark Forest (night forest under the moon).

Writes PNG layers to assets/ui/menu/: sky, ridge, trees_far, trees_mid, trees_near, fog.
The game stacks them with parallax, scrolling fog, fireflies and blinking eyes.
"""
from __future__ import annotations

import math
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "ui" / "menu"
W, H = 2048, 1080
rnd = random.Random(4471)


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(len(a)))


def sky() -> Image.Image:
    img = Image.new("RGB", (W, H))
    px = img.load()
    top, mid, horizon = (4, 8, 14), (12, 24, 34), (34, 58, 62)
    for y in range(H):
        t = y / H
        c = lerp(top, mid, t / 0.55) if t < 0.55 else lerp(mid, horizon, (t - 0.55) / 0.45)
        for x in range(W):
            px[x, y] = c
    draw = ImageDraw.Draw(img)
    for _ in range(420):
        x, y = rnd.randrange(W), rnd.randrange(int(H * 0.62))
        b = rnd.randint(110, 235)
        r = 1 if rnd.random() < 0.85 else 2
        draw.ellipse((x - r, y - r, x + r, y + r), fill=(b, b, min(255, b + 15)))
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    g = ImageDraw.Draw(glow)
    mx, my = int(W * 0.70), int(H * 0.25)
    for radius, alpha in ((380, 18), (260, 30), (170, 50), (115, 80)):
        g.ellipse((mx - radius, my - radius, mx + radius, my + radius), fill=(190, 215, 210, alpha))
    glow = glow.filter(ImageFilter.GaussianBlur(60))
    img = Image.alpha_composite(img.convert("RGBA"), glow)
    moon = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    m = ImageDraw.Draw(moon)
    m.ellipse((mx - 78, my - 78, mx + 78, my + 78), fill=(236, 233, 212, 255))
    for _ in range(14):
        cx, cy = mx + rnd.randint(-50, 50), my + rnd.randint(-50, 50)
        if (cx - mx) ** 2 + (cy - my) ** 2 < 60 ** 2:
            r = rnd.randint(6, 17)
            m.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(204, 205, 190, 255))
    moon = moon.filter(ImageFilter.GaussianBlur(1.2))
    img = Image.alpha_composite(img, moon)
    haze = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    hz = ImageDraw.Draw(haze)
    for y in range(int(H * 0.55), H):
        a = int(70 * ((y - H * 0.55) / (H * 0.45)) ** 1.4)
        hz.line((0, y, W, y), fill=(70, 100, 98, a))
    return Image.alpha_composite(img, haze)


def ridge() -> Image.Image:
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    pts = [(0, H)]
    for x in range(0, W + 16, 16):
        y = H * 0.56 + math.sin(x * 0.0021) * 45 + math.sin(x * 0.0057 + 1.3) * 22 + math.sin(x * 0.013) * 8
        pts.append((x, y))
    pts.append((W, H))
    d.polygon(pts, fill=(22, 38, 46, 255))
    return img.filter(ImageFilter.GaussianBlur(1.5))


def pine(draw: ImageDraw.ImageDraw, x: float, base: float, height: float, color, jag: float = 1.0) -> None:
    width = height * rnd.uniform(0.26, 0.34)
    layers = max(4, int(height / 34))
    trunk_w = max(2, width * 0.08)
    draw.rectangle((x - trunk_w, base - height * 0.12, x + trunk_w, base + 4), fill=color)
    for i in range(layers):
        t = i / layers
        y_bottom = base - height * (0.1 + t * 0.82)
        y_top = y_bottom - height * 0.28
        half = width * (1 - t * 0.85) * 0.5 * rnd.uniform(0.9, 1.1)
        pts = [(x, y_top)]
        steps = 6
        for s in range(steps + 1):
            px = x + half - 2 * half * (s / steps)
            pts.append((px, y_bottom - (rnd.uniform(2, 9) * jag if s % 2 else 0)))
        draw.polygon(pts, fill=color)
    draw.polygon([(x - width * 0.06, base - height * 0.9), (x, base - height * 1.0), (x + width * 0.06, base - height * 0.9)], fill=color)


def tree_layer(count: int, base_range, height_range, color, blur: float, avoid=(), haze=None) -> Image.Image:
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    xs = sorted(rnd.uniform(-60, W + 60) for _ in range(count))
    for x in xs:
        if any(W * lo < x < W * hi for lo, hi in avoid):
            continue
        base = rnd.uniform(*base_range)
        pine(d, x, base, rnd.uniform(*height_range), color)
    if base_range[1] < H:
        d.rectangle((0, int(base_range[1]) - 2, W, H), fill=color)
    if haze:
        overlay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        o = ImageDraw.Draw(overlay)
        top = int(base_range[0] - height_range[1])
        for y in range(top, H):
            a = int(haze[3] * max(0.0, 1 - (y - top) / (H - top)) ** 1.5)
            o.line((0, y, W, y), fill=(haze[0], haze[1], haze[2], a))
        mask = img.split()[3]
        tinted = Image.alpha_composite(img, overlay)
        tinted.putalpha(mask)
        img = tinted
    return img.filter(ImageFilter.GaussianBlur(blur)) if blur else img


def fog() -> Image.Image:
    fw, fh = 1024, 512
    img = Image.new("RGBA", (fw * 2, fh), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    for _ in range(70):
        x = rnd.uniform(0, fw)
        y = rnd.uniform(fh * 0.35, fh * 0.95)
        rx, ry = rnd.uniform(90, 260), rnd.uniform(25, 70)
        a = rnd.randint(18, 46)
        for offset in (0, fw):
            d.ellipse((x + offset - rx, y - ry, x + offset + rx, y + ry), fill=(170, 195, 192, a))
    img = img.filter(ImageFilter.GaussianBlur(28))
    return img.crop((fw // 2, 0, fw // 2 + fw, fh))


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    sky().convert("RGB").save(OUT / "sky.jpg", quality=90, optimize=True)
    ridge().save(OUT / "ridge.png", optimize=True)
    tree_layer(70, (H * 0.66, H * 0.70), (150, 260), (16, 30, 36, 255), 1.2, avoid=((0.66, 0.74),), haze=(60, 92, 94, 120)).save(OUT / "trees_far.png", optimize=True)
    tree_layer(34, (H * 0.80, H * 0.86), (300, 480), (9, 17, 21, 255), 0.6, avoid=((0.63, 0.77),), haze=(40, 66, 70, 70)).save(OUT / "trees_mid.png", optimize=True)
    tree_layer(12, (H * 0.97, H * 1.02), (620, 980), (3, 6, 8, 255), 0.0, avoid=((0.2, 0.86),)).save(OUT / "trees_near.png", optimize=True)
    fog().save(OUT / "fog.png", optimize=True)
    for f in sorted(OUT.glob("*.*")):
        if f.suffix in (".png", ".jpg"):
            print(f.name, f.stat().st_size // 1024, "KiB")


if __name__ == "__main__":
    main()
