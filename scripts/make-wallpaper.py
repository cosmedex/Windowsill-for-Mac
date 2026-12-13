#!/usr/bin/env python3
"""Draws the wallpaper used for README screenshots: blue-hour mountains layered in mist.

Original artwork (no licensing questions), dark enough that snow and light read clearly.
Writes packaging/screenshots/wallpaper.png. Usage: python3 scripts/make-wallpaper.py
"""
import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

W, H = 2880, 1800


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


DUSK = {
    "sky": [(0.0, (18, 26, 56)), (0.34, (46, 62, 112)), (0.5, (120, 112, 160)), (0.6, (226, 168, 152)),
            (1.0, (236, 196, 172))],
    "ridges": [(104, 102, 146), (72, 74, 118), (44, 48, 86), (24, 28, 56)],
    "mist": (226, 214, 226),
}
DAY = {
    "sky": [(0.0, (96, 146, 206)), (0.45, (150, 190, 228)), (0.62, (214, 230, 240)), (1.0, (236, 240, 242))],
    "ridges": [(150, 176, 204), (112, 142, 178), (78, 106, 146), (50, 72, 108)],
    "mist": (236, 242, 248),
}


def sky(stops):
    img = Image.new("RGB", (W, H))
    d = ImageDraw.Draw(img)
    for y in range(H):
        t = y / (H - 1)
        for (t0, c0), (t1, c1) in zip(stops, stops[1:]):
            if t0 <= t <= t1:
                d.line([(0, y), (W, y)], fill=lerp(c0, c1, (t - t0) / (t1 - t0)))
                break
    return img.convert("RGBA")


def ridge(rng, base, amplitude, roughness, colour, blur, seed_phase):
    layer = Image.new("RGBA", (W, H), colour[:3] + (0,))
    pts = []
    for i in range(0, W + 1, 6):
        x = i / W
        y = base
        y -= amplitude * (0.55 * math.sin(x * 2.1 + seed_phase) + 0.3 * math.sin(x * 5.3 + seed_phase * 1.7))
        y -= amplitude * roughness * (0.5 * math.sin(x * 17 + seed_phase * 3) + 0.25 * math.sin(x * 41 + seed_phase))
        pts.append((i, y))
    ImageDraw.Draw(layer).polygon([(0, H)] + pts + [(W, H)], fill=colour)
    if blur:
        layer = layer.filter(ImageFilter.GaussianBlur(blur))
    return layer


def mist(y, height, alpha, colour):
    layer = Image.new("RGBA", (W, H), colour + (0,))
    ImageDraw.Draw(layer).rectangle((0, y, W, y + height), fill=colour + (alpha,))
    return layer.filter(ImageFilter.GaussianBlur(height // 2))


def render(palette):
    rng = random.Random(3)
    img = sky(palette["sky"])
    # No stars here: the ones in screenshots should be Windowsill's own.
    # Mountains, far to near: lighter and hazier in the distance (atmospheric perspective).
    shapes = [(H * 0.66, 170, 0.25, 2, 0.4), (H * 0.74, 210, 0.35, 1, 1.9), (H * 0.83, 190, 0.45, 0, 3.1),
              (H * 0.93, 150, 0.55, 0, 4.6)]
    for index, ((base, amplitude, roughness, blur, phase), colour) in enumerate(zip(shapes, palette["ridges"])):
        img = Image.alpha_composite(img, ridge(rng, base, amplitude, roughness, colour + (255,), blur, phase))
        if index < 3:
            img = Image.alpha_composite(img, mist(int(base - 40), 160, 70 - index * 15, palette["mist"]))
    return img.convert("RGB")


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    for name, palette in (("wallpaper.png", DUSK), ("wallpaper-day.png", DAY)):
        out = os.path.join(root, "packaging/screenshots", name)
        image = render(palette)
        image.save(out, optimize=True)
        image.resize((1440, 900), Image.LANCZOS).save(
            os.path.join("/tmp/claude-0/s/846089334596/scratchpad", name.replace(".png", "-preview.png")))
        print("Wrote", out)


if __name__ == "__main__":
    main()
