#!/usr/bin/env python3
"""Draws Windowsill's app icon: a window at dusk, snow falling, a soft drift on the sill.

Writes every size the macOS asset catalog needs into App/Resources/Assets.xcassets/AppIcon.appiconset.
Usage: python3 scripts/make-icon.py   (needs Pillow)
"""
import json
import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

S = 2048  # draw at 2× the 1024 master, then downsample for smooth edges
K = S / 1024


def k(v):
    return int(round(v * K))


def vertical_gradient(size, top, bottom):
    w, h = size
    img = Image.new("RGBA", size)
    px = img.load()
    for y in range(h):
        t = y / max(h - 1, 1)
        c = tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)) + (255,)
        for x in range(w):
            px[x, y] = c
    return img


def rounded_mask(size, box, radius):
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).rounded_rectangle(box, radius=radius, fill=255)
    return mask


def draw():
    canvas = Image.new("RGBA", (S, S), (0, 0, 0, 0))

    # macOS icon grid: an 824 pt rounded square centred in 1024.
    outer = (k(100), k(100), k(924), k(924))
    shape = rounded_mask((S, S), outer, k(185))

    # Window frame: warm off-white, lit from above.
    frame = vertical_gradient((S, S), (248, 244, 238), (226, 217, 204))
    canvas.paste(frame, (0, 0), shape)

    # The view outside: a dusk sky.
    pane_box = (k(196), k(186), k(828), k(724))
    pane_mask = rounded_mask((S, S), pane_box, k(30))
    sky = vertical_gradient((S, S), (22, 32, 66), (126, 136, 186))
    pane = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    pane.paste(sky, (0, 0), pane_mask)
    d = ImageDraw.Draw(pane)

    # Moon, top right: a crescent cut from a disc with a mask, plus a faint halo.
    mx, my, mr = k(690), k(296), k(40)
    halo = Image.new("RGBA", (S, S), (220, 226, 255, 0))
    ImageDraw.Draw(halo).ellipse((mx - mr * 2, my - mr * 2, mx + mr * 2, my + mr * 2), fill=(220, 226, 255, 40))
    pane = Image.alpha_composite(pane, halo.filter(ImageFilter.GaussianBlur(k(22))))
    crescent = Image.new("L", (S, S), 0)
    cdraw = ImageDraw.Draw(crescent)
    cdraw.ellipse((mx - mr, my - mr, mx + mr, my + mr), fill=255)
    cdraw.ellipse((mx - mr + k(22), my - mr - k(12), mx + mr + k(22), my + mr - k(12)), fill=0)
    crescent = crescent.filter(ImageFilter.GaussianBlur(k(1)))
    pane.paste(Image.new("RGBA", (S, S), (246, 242, 226, 255)), (0, 0), crescent)
    d = ImageDraw.Draw(pane)

    # Stars and snowflakes (deterministic).
    rng = random.Random(7)
    for _ in range(14):
        x = rng.uniform(k(220), k(800))
        y = rng.uniform(k(206), k(420))
        r = rng.uniform(k(2), k(4))
        d.ellipse((x - r, y - r, x + r, y + r), fill=(235, 240, 255, rng.randint(120, 200)))
    flakes = Image.new("RGBA", (S, S), (255, 255, 255, 0))
    fd = ImageDraw.Draw(flakes)
    # Mostly small, distant flakes; a few large, near ones.
    for _ in range(60):
        x = rng.uniform(k(210), k(814))
        y = rng.uniform(k(240), k(640))
        depth = rng.random() ** 2
        r = k(3) + depth * k(9)
        alpha = int(110 + 130 * depth)
        fd.ellipse((x - r, y - r, x + r, y + r), fill=(255, 255, 255, alpha))
    flakes = flakes.filter(ImageFilter.GaussianBlur(k(1.8)))
    pane = Image.alpha_composite(pane, flakes)

    # Snow banked against the bottom of the glass.
    drift = Image.new("RGBA", (S, S), (255, 255, 255, 0))
    dd = ImageDraw.Draw(drift)
    points = []
    left, right, base = pane_box[0], pane_box[2], pane_box[3]
    steps = 80
    for i in range(steps + 1):
        x = left + (right - left) * i / steps
        u = i / steps
        height = k(46) + k(34) * math.sin(math.pi * u) + k(9) * math.sin(u * 13.0 + 0.6)
        points.append((x, base - height))
    dd.polygon([(left, base)] + points + [(right, base)], fill=(250, 252, 255, 255))
    drift = drift.filter(ImageFilter.GaussianBlur(k(1.2)))
    # A cool shadow under the crest.
    shade = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shade)
    sd.line([(x, y + k(10)) for x, y in points], fill=(170, 186, 214, 110), width=k(8))
    shade = shade.filter(ImageFilter.GaussianBlur(k(6)))
    drift = Image.alpha_composite(drift, Image.composite(shade, Image.new("RGBA", (S, S)), drift.split()[3]))
    pane = Image.alpha_composite(pane, drift)

    # Keep everything inside the glass.
    clipped = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    clipped.paste(pane, (0, 0), pane_mask)

    # Inner shadow along the top of the glass, so it sits behind the frame.
    inner = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(inner).rectangle((pane_box[0], pane_box[1], pane_box[2], pane_box[1] + k(18)), fill=(0, 0, 20, 90))
    inner = inner.filter(ImageFilter.GaussianBlur(k(10)))
    clipped = Image.alpha_composite(clipped, Image.composite(inner, Image.new("RGBA", (S, S)), pane_mask))
    canvas = Image.alpha_composite(canvas, clipped)

    # Mullions: the cross of the window frame.
    cd = ImageDraw.Draw(canvas)
    mullion = (238, 231, 221, 255)
    cx = (pane_box[0] + pane_box[2]) // 2
    cy = k(440)
    cd.rectangle((cx - k(11), pane_box[1], cx + k(11), pane_box[3]), fill=mullion)
    cd.rectangle((pane_box[0], cy - k(10), pane_box[2], cy + k(10)), fill=mullion)

    # The sill: a ledge below the glass, with snow resting on it.
    sill_top = k(724)
    sill = vertical_gradient((S, S), (214, 203, 188), (190, 177, 160))
    sill_mask = rounded_mask((S, S), (k(150), sill_top, k(874), k(800)), k(18))
    sill_layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sill_layer.paste(sill, (0, 0), sill_mask)
    canvas = Image.alpha_composite(canvas, sill_layer)
    cd = ImageDraw.Draw(canvas)
    cd.rectangle((k(156), sill_top, k(868), sill_top + k(5)), fill=(250, 246, 240, 255))
    # Snow resting on the sill: a soft mound with rounded ends.
    sill_snow = Image.new("RGBA", (S, S), (255, 255, 255, 0))
    ssd = ImageDraw.Draw(sill_snow)
    outline = []
    for i in range(121):
        u = i / 120
        x = k(168) + (k(856) - k(168)) * u
        ends = math.sin(math.pi * u) ** 0.35  # rounds the mound down at both ends
        outline.append((x, sill_top + k(4) - ends * (k(14) + k(14) * math.sin(math.pi * u) + k(3) * math.sin(u * 19))))
    ssd.polygon([(k(168), sill_top + k(6))] + outline + [(k(856), sill_top + k(6))], fill=(255, 255, 255, 255))
    canvas = Image.alpha_composite(canvas, sill_snow.filter(ImageFilter.GaussianBlur(k(1.2))))

    # Clip to the icon shape and add a soft drop shadow.
    final = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    final.paste(canvas, (0, 0), shape)
    shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle(
        (outer[0], outer[1] + k(12), outer[2], outer[3] + k(12)), radius=k(185), fill=(0, 0, 0, 70))
    shadow = shadow.filter(ImageFilter.GaussianBlur(k(18)))
    return Image.alpha_composite(shadow, final)


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out = os.path.join(root, "App/Resources/Assets.xcassets/AppIcon.appiconset")
    master = draw().resize((1024, 1024), Image.LANCZOS)
    images = []
    for size in (16, 32, 128, 256, 512):
        for scale in (1, 2):
            px = size * scale
            name = f"icon_{size}x{size}{'@2x' if scale == 2 else ''}.png"
            master.resize((px, px), Image.LANCZOS).save(os.path.join(out, name))
            images.append({"filename": name, "idiom": "mac", "scale": f"{scale}x", "size": f"{size}x{size}"})
    with open(os.path.join(out, "Contents.json"), "w") as f:
        json.dump({"images": images, "info": {"author": "xcode", "version": 1}}, f, indent=2)
        f.write("\n")
    master.save(os.path.join(root, "docs/icon.png"))
    print("Wrote", len(images), "icon sizes")


if __name__ == "__main__":
    main()
