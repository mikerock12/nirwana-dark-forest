from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import math

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "ui"
OUT.mkdir(parents=True, exist_ok=True)
size = 512
im = Image.new("RGBA", (size, size))
p = im.load()
for y in range(size):
    for x in range(size):
        d = min(1.0, math.hypot(x - 270, y - 190) / 390)
        p[x, y] = (int(25 - d * 15), int(57 - d * 36), int(48 - d * 31), 255)
d = ImageDraw.Draw(im)
d.ellipse((294, 58, 406, 170), fill=(224, 222, 181, 255))
d.ellipse((326, 51, 410, 147), fill=(28, 48, 43, 255))
for x, h in [(65, 230), (148, 315), (235, 260), (342, 325), (432, 240)]:
    base = 438
    d.rectangle((x - 8, base - h // 3, x + 8, base), fill=(15, 26, 22, 255))
    for level, width in [(0.3, 70), (0.53, 94), (0.75, 118)]:
        cy = base - int(h * level)
        d.polygon([(x, base - h), (x - width // 2, cy + 55), (x + width // 2, cy + 55)], fill=(12, 31, 25, 255))
d.polygon([(238, 416), (260, 320), (278, 416), (260, 446)], fill=(167, 71, 47, 255))
try:
    font = ImageFont.truetype(str(ROOT / "assets" / "fonts" / "Cinzel.ttf"), 39)
except OSError:
    font = ImageFont.load_default()
d.text((256, 470), "NIRWANA", font=font, anchor="mm", fill=(235, 228, 204, 255), stroke_width=1, stroke_fill=(4, 12, 9, 255))
im.save(OUT / "icon.png")
im.save(OUT / "icon.ico", sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
print("Branding generated")
