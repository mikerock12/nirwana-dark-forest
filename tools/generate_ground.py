from pathlib import Path
import random
from PIL import Image, ImageDraw, ImageFilter

root = Path(__file__).resolve().parents[1]
out = root / "assets" / "textures"
out.mkdir(parents=True, exist_ok=True)
rng = random.Random(7419)
size = 512
image = Image.new("RGB", (size, size))
pixels = image.load()
for y in range(size):
    for x in range(size):
        wave = 0.5 + 0.5 * __import__('math').sin(x * 0.041 + __import__('math').sin(y * 0.025) * 2.0)
        grain = rng.random()
        pixels[x, y] = (int(40 + wave * 17 + grain * 20), int(49 + wave * 22 + grain * 19), int(27 + wave * 11 + grain * 13))
draw = ImageDraw.Draw(image)
for i in range(1900):
    x, y = rng.randrange(size), rng.randrange(size)
    color = rng.choice([(66, 62, 35), (34, 48, 25), (77, 57, 32), (49, 67, 33), (31, 35, 24)])
    draw.ellipse((x, y, x + rng.randrange(1, 5), y + rng.randrange(1, 3)), fill=color)
image = image.filter(ImageFilter.GaussianBlur(0.35))
image.save(out / "forest_floor.png")
print(out / "forest_floor.png")
