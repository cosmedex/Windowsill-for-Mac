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


def sky():
    img = Image.new("RGB", (W, H))
    d = ImageDraw.Draw(img)
    stops = [(0.0, (18, 26, 56)), (0.34, (46, 62, 112)), (0.5, (120, 112, 160)), (0.6, (226, 168, 152)),
             (1.0, (236, 196, 172))]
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


def mist(y, height, alpha):
    layer = Image.new("RGBA", (W, H), (226, 214, 226, 0))
    ImageDraw.Draw(layer).rectangle((0, y, W, y + height), fill=(226, 214, 226, alpha))
    return layer.filter(ImageFilter.GaussianBlur(height // 2))


def main():
    rng = random.Random(3)
    img = sky()
    # No stars here: the ones in screenshots should be Windowsill's own.
    # Mountains, far to near: lighter and hazier in the distance (atmospheric perspective).
    layers = [
        (H * 0.66, 170, 0.25, (104, 102, 146, 255), 2, 0.4),
        (H * 0.74, 210, 0.35, (72, 74, 118, 255), 1, 1.9),
        (H * 0.83, 190, 0.45, (44, 48, 86, 255), 0, 3.1),
        (H * 0.93, 150, 0.55, (24, 28, 56, 255), 0, 4.6),
    ]
    for index, (base, amplitude, roughness, colour, blur, phase) in enumerate(layers):
        img = Image.alpha_composite(img, ridge(rng, base, amplitude, roughness, colour, blur, phase))
        if index < 3:
            img = Image.alpha_composite(img, mist(int(base - 40), 160, 70 - index * 15))
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out = os.path.join(root, "packaging/screenshots/wallpaper.png")
    img.convert("RGB").save(out, optimize=True)
    img.convert("RGB").resize((1440, 900), Image.LANCZOS).save("/tmp/claude-0/s/846089334596/scratchpad/wallpaper-preview.png")
    print("Wrote", out)


if __name__ == "__main__":
    main()
