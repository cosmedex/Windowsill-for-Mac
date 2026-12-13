#!/usr/bin/env python3
"""Draws the scene behind the DMG install window: snow falling at dusk over soft drifts.

Writes packaging/dmg/backdrop.png (640×400) and backdrop@2x.png. The text and arrow are added on
macOS by packaging/dmg/make-background.swift, in the system font. Layout must match settings.py.
Usage: python3 scripts/make-dmg-backdrop.py   (needs Pillow)
"""
import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

W, H = 640, 400


def render(scale):
    w, h = W * scale, H * scale

    def s(v):
        return int(round(v * scale))

    # Dusk sky: deep blue at the top, softening toward the horizon. Mid-tone where the icon labels
    # sit, so Finder's labels read in both light (black text) and dark (white text) appearance.
    sky = Image.new("RGB", (w, h))
    px = sky.load()
    stops = [(0.0, (30, 40, 74)), (0.55, (84, 103, 146)), (1.0, (140, 156, 192))]
    for y in range(h):
        t = y / (h - 1)
        for (t0, c0), (t1, c1) in zip(stops, stops[1:]):
            if t0 <= t <= t1:
                u = (t - t0) / (t1 - t0)
                c = tuple(int(c0[i] + (c1[i] - c0[i]) * u) for i in range(3))
                break
        for x in range(w):
            px[x, y] = c
    img = sky.convert("RGBA")

    rng = random.Random(11)

    # A faint moon glow, top right.
    glow = Image.new("RGBA", (w, h), (210, 220, 255, 0))
    ImageDraw.Draw(glow).ellipse((s(500), s(-40), s(660), s(120)), fill=(210, 220, 255, 60))
    img = Image.alpha_composite(img, glow.filter(ImageFilter.GaussianBlur(s(30))))
    moon = Image.new("L", (w, h), 0)
    md = ImageDraw.Draw(moon)
    md.ellipse((s(566), s(26), s(594), s(54)), fill=255)
    md.ellipse((s(574), s(20), s(602), s(48)), fill=0)
    img.paste(Image.new("RGBA", (w, h), (244, 240, 226, 255)), (0, 0), moon.filter(ImageFilter.GaussianBlur(s(0.6))))

    # Stars, fading out toward the horizon.
    stars = ImageDraw.Draw(img)
    for _ in range(40):
        x, y = rng.uniform(0, W), rng.uniform(0, 150)
        r = rng.uniform(0.4, 1.0)
        a = int((1 - y / 150) * rng.uniform(90, 200))
        stars.ellipse((s(x - r), s(y - r), s(x + r), s(y + r)), fill=(235, 240, 255, a))

    # Snowflakes in depth: many small and soft, a few large and near.
    flakes = Image.new("RGBA", (w, h), (255, 255, 255, 0))
    fd = ImageDraw.Draw(flakes)
    for _ in range(140):
        x, y = rng.uniform(0, W), rng.uniform(0, H - 40)
        # Keep the title and the two icons clear.
        if 120 < x < 520 and 28 < y < 92:
            continue
        if (abs(x - 190) < 70 or abs(x - 450) < 70) and 135 < y < 290:
            continue
        depth = rng.random() ** 2
        r = 0.7 + depth * 2.6
        a = int(90 + 150 * depth)
        fd.ellipse((s(x - r), s(y - r), s(x + r), s(y + r)), fill=(255, 255, 255, a))
    img = Image.alpha_composite(img, flakes.filter(ImageFilter.GaussianBlur(s(0.5))))

    # Two layers of drift along the bottom, echoing the snow behind the Dock.
    def drift(base, amplitude, phase, colour, shadow):
        layer = Image.new("RGBA", (w, h), colour[:3] + (0,))
        d = ImageDraw.Draw(layer)
        # Real snow is lumpy: a rolling base shape with rounded clumps of different sizes on top.
        lumps = random.Random(int(phase * 1000))
        clumps = [(lumps.uniform(-20, W + 20), lumps.uniform(11, 30), lumps.uniform(0.6, 3.0)) for _ in range(60)]
        pts = []
        for i in range(641):
            x = W * i / 640
            y = base - amplitude * (0.55 + 0.45 * math.sin(x / 95 + phase)) - 4 * math.sin(x / 31 + phase * 2)
            y -= sum(hgt * math.exp(-(((x - cx) / wid) ** 2)) for cx, wid, hgt in clumps)
            pts.append((s(x), s(y)))
        d.polygon([(0, h)] + pts + [(w, h)], fill=colour)
        layer = layer.filter(ImageFilter.GaussianBlur(s(0.8)))
        if shadow:
            line = Image.new("RGBA", (w, h), (150, 168, 204, 0))
            ImageDraw.Draw(line).line([(x, y + s(5)) for x, y in pts], fill=(150, 168, 204, 120), width=s(4))
            line = line.filter(ImageFilter.GaussianBlur(s(4)))
            layer = Image.alpha_composite(layer, Image.composite(line, Image.new("RGBA", (w, h)), layer.split()[3]))
        return layer

    img = Image.alpha_composite(img, drift(372, 22, 0.8, (226, 233, 245, 200), False))
    img = Image.alpha_composite(img, drift(392, 16, 2.4, (252, 253, 255, 255), True))
    return img


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out = os.path.join(root, "packaging/dmg")
    render(1).save(os.path.join(out, "backdrop.png"))
    render(2).save(os.path.join(out, "backdrop@2x.png"))
    print("Wrote backdrop.png and backdrop@2x.png")


if __name__ == "__main__":
    main()
