#!/usr/bin/env python3
"""Draws Windowsill's app icon, "First light": a dawn sky, a big low sun, and lumpy snow drifts,
seen through a quiet pane of window glass.

Writes:
  App/Resources/Assets.xcassets/AppIcon.appiconset/*.png (+ Contents.json)   every size the catalog lists
  docs/icon.png                                                               512 px, for the README
  packaging/dmg/VolumeIcon.icns                                               the mounted DMG's volume icon
  docs/icon-preview.png                                                       16–512 px on light and dark, plus a Dock

Usage: python3 scripts/make-icon.py   (needs Pillow and numpy: pip install pillow numpy)

Everything is drawn at 2048 px (2× the 1024 master) in a 1024-unit coordinate space, then downsampled.
"""
import json
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

S = 2048
K = S / 1024
BODY = (100, 100, 924, 924)  # macOS icon grid: an 824-unit body in a 1024 canvas
SUN = (640, 600, 92)  # centre x, centre y, radius (≈22% of the body's width)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ICONSET = os.path.join(ROOT, "App/Resources/Assets.xcassets/AppIcon.appiconset")

YY, XX = np.mgrid[0:S, 0:S].astype(np.float32)
UX = np.arange(S, dtype=np.float32) / K  # pixel column → 1024 units


def k(v):
    return v * K


# ---------------------------------------------------------------------------------------------
# Small drawing kit


def squircle_mask():
    """Apple's macOS template: an 824-unit square with ~185-unit corners. Drawn at 2× and
    downsampled for a crisp anti-aliased edge (a soft edge turns grey over the shadow)."""
    x0, y0, x1, y1 = (k(v) * 2 for v in BODY)
    big = Image.new("L", (S * 2, S * 2), 0)
    ImageDraw.Draw(big).rounded_rectangle((x0, y0, x1, y1), radius=k(185) * 2, fill=255)
    return big.resize((S, S), Image.LANCZOS)


def gradient(stops):
    """Vertical multi-stop gradient as a float RGB array. stops: [(t, (r, g, b)), ...]."""
    t = np.linspace(0, 1, S)
    line = np.stack([np.interp(t, [s[0] for s in stops], [s[1][c] for s in stops]) for c in range(3)], -1)
    return np.repeat(line[:, None, :], S, axis=1).astype(np.float32)


def over(base, colour, alpha):
    """Composite a flat colour with a per-pixel alpha (0–1) over a float RGB array."""
    a = np.clip(alpha, 0, 1)[..., None]
    return base * (1 - a) + np.asarray(colour, np.float32) * a


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def value_noise(cells_x, cells_y, seed):
    """Smooth 2D noise in [0, 1] at canvas size: a random grid upsampled bicubically."""
    rng = np.random.default_rng(seed)
    grid = Image.fromarray(rng.random((cells_y, cells_x)).astype(np.float32))
    return np.clip(np.array(grid.resize((S, S), Image.BICUBIC)), 0, 1)


def _box(a, r, axis):
    c = np.cumsum(np.pad(a, [(r + 1, r) if i == axis else (0, 0) for i in range(a.ndim)], mode="edge"),
                  axis=axis, dtype=np.float64)
    hi = np.take(c, np.arange(2 * r + 1, c.shape[axis]), axis=axis)
    lo = np.take(c, np.arange(0, c.shape[axis] - 2 * r - 1), axis=axis)
    return ((hi - lo) / (2 * r + 1)).astype(np.float32)


def blur_f(arr, r):
    """Near-Gaussian blur of a float array (three box passes; r in 1024 units)."""
    rad = max(int(round(k(r) * 0.95)), 1)
    out = arr.astype(np.float32)
    for _ in range(3):
        out = _box(_box(out, rad, 0), rad, 1)
    return out


# ---------------------------------------------------------------------------------------------
# The scene


def sky():
    """Pale aqua overhead warming to peach at the horizon. A deeper teal at the top keeps the
    shape defined on light backgrounds; the pale aqua band keeps blue and peach from meeting in
    grey or violet."""
    return gradient([(0.00, (30, 122, 236)), (0.14, (46, 146, 246)), (0.30, (98, 184, 252)),
                     (0.42, (162, 216, 253)), (0.5, (236, 242, 240)), (0.545, (255, 222, 150)),
                     (0.6, (255, 184, 86)), (0.7, (255, 170, 80)), (1.0, (255, 196, 120))])


def sun(art):
    sx, sy, sr = (k(v) for v in SUN)
    d = np.sqrt((XX - sx) ** 2 + (YY - sy) ** 2)
    # Wide warm bloom over the horizon, then a tighter inner glow, then the disc.
    # Light adds (a screen blend), so the warm bloom brightens the aqua instead of greying it.
    def screen(base, colour, a):
        c = np.asarray(colour, np.float32) * a[..., None]
        return 255 - (255 - base) * (255 - c) / 255

    art = screen(art, (255, 176, 90), np.clip(1 - d / k(480), 0, 1) ** 2.0 * 0.5)
    art = screen(art, (255, 236, 190), np.clip(1 - d / k(170), 0, 1) ** 2.2 * 0.6)
    disc = np.clip((sr - d) / k(1.6) + 0.5, 0, 1)
    limb = np.clip(d / sr, 0, 1) ** 8  # a faintly warmer limb, as a low sun has
    colour = np.stack([np.full_like(d, 255), 252 - 10 * limb, 242 - 26 * limb], -1)
    return art * (1 - disc[..., None]) + colour * disc[..., None]


def _unit(v):
    v = np.asarray(v, np.float32)
    return v / np.linalg.norm(v)


SKY_DIR = _unit((0, -1, 0.6))  # light from the open sky above (x right, y down, z toward the viewer)


def drift(art, top, lumps, shadow, sky_lit, sun_lit, seed, lip=30, undercut=None, sun_reach=260,
          ripple=0.0, haze=None, soft=0.3, deep=(40, 260, 0.3)):
    """Paint one bank of snow over `art`, shaded as a surface.

    The bank is a relief (height toward the viewer, in units) built from a body and a row of
    lumps joined by a smooth maximum, so lumps merge with soft creases instead of seams. The body
    rolls over at the crest; with an undercut, it dips just below the lip so that band faces down,
    out of the light: an overhang. Light: sky from above, the low sun grazing from the side and a
    little behind, so crests glow warm and hollows go cool blue.

    top: crest guide per pixel column (units). lumps: [(x, y, rx, ry), ...].
    """
    t = k(top)[None, :]
    d = (YY - t) / K  # depth below the guide, in units
    dp = np.maximum(d, 0)
    body = lip * (1 - np.exp(-dp / (lip * 0.3))) + 0.22 * dp
    if undercut is not None:
        uc = np.asarray(undercut(UX), np.float32)[None, :] if callable(undercut) else undercut
        body -= uc * lip * np.exp(-((dp - lip * 1.1) / (lip * 0.45)) ** 2)
    body = np.where(d < 0, d * 3.0, body)
    if ripple:  # faint wind-sculpted undulation across the face
        wave = value_noise(9, 16, seed) + 0.5 * value_noise(18, 30, seed + 1)
        body += (wave - 0.75) * ripple * smoothstep(lip * 0.5, lip * 2.5, dp)

    acc = np.exp(soft * np.clip(body, -60, None))
    for cx, cy, rx, ry in lumps:
        x0, x1 = max(int(k(cx - rx * 1.3)), 0), min(int(k(cx + rx * 1.3)) + 1, S)
        y0, y1 = max(int(k(cy - ry * 1.3)), 0), min(int(k(cy + ry * 1.3)) + 1, S)
        xs, ys = XX[y0:y1, x0:x1] / K, YY[y0:y1, x0:x1] / K
        u, v = (xs - cx) / rx, (ys - cy) / ry
        r2 = u * u + v * v
        dc = max(cy - float(top[int(np.clip(k(cx), 0, S - 1))]), 0)
        base = lip * (1 - math.exp(-dc / (lip * 0.3))) * 0.8  # sit the lump on the bank's surface
        rz = rx * 0.32
        z = np.where(r2 < 1, base + rz * np.sqrt(np.clip(1 - r2, 0, 1)), base - rz * 3 * (np.sqrt(r2) - 1))
        acc[y0:y1, x0:x1] += np.exp(soft * np.clip(z, -60, None))
    F = np.log(acc) / soft
    F = blur_f(F, 0.5)

    alpha = np.clip(F * K * 0.5 + 0.5, 0, 1)  # crisp, anti-aliased silhouette where the relief rises
    fy, fx = np.gradient(F)
    n = np.stack([-fx * K, -fy * K, np.ones_like(F)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)

    s = np.tanh((SUN[0] - XX / K) / 60)  # which side the sun lies on
    sun_dir = np.stack([0.9 * s, np.full_like(s, -0.34), np.full_like(s, -0.3)], -1)
    sun_dir /= np.linalg.norm(sun_dir, axis=-1, keepdims=True)
    sky = np.clip(n @ SKY_DIR, 0, 1)
    sun = np.clip(np.sum(n * sun_dir, -1), 0, 1) ** 1.4
    reach = 0.35 + 0.65 * np.exp(-((XX / K - SUN[0]) / sun_reach) ** 2)
    bounce = np.clip(n @ _unit((0, 1, 0.3)), 0, 1)

    col = np.empty((S, S, 3), np.float32)
    col[:] = np.asarray(shadow, np.float32)
    col = over(col, sky_lit, np.clip(0.12 + 0.95 * sky + 0.35 * bounce, 0, 1))
    col = over(col, sun_lit, np.clip(sun * reach * 1.15, 0, 1))
    col = over(col, sun_lit, np.clip(-n[..., 1], 0, 1) ** 3 * reach * 0.55)  # warm light along the crests
    col = over(col, shadow, smoothstep(deep[0], deep[1], dp) * deep[2])  # deep in the drift, less light reaches
    if haze:
        col = over(col, haze[0], haze[1])
    rng = np.random.default_rng(seed)
    col += (blur_f(rng.normal(0, 1, (S, S)), 0.4) * 2.4)[..., None]  # fine powder grain
    a = alpha[..., None]
    return art * (1 - a) + col * a


def lumps_along(guide, x0, x1, rx_range, flat, seed, sink=0.3, step=(0.5, 0.8)):
    """Lumps of varied size riding along a crest guide."""
    rng = np.random.default_rng(seed)
    out, x = [], x0
    while x < x1:
        rx = rng.uniform(*rx_range)
        ry = rx * flat * rng.uniform(0.8, 1.15)
        out.append((x, guide(x) + ry * sink + rng.uniform(-1, 1) * ry * 0.2, rx, ry))
        x += rx * rng.uniform(*step)
    return out


def scene():
    art = sky()
    art = sun(art)

    # Far ridge: low, hazy, warm with distance.
    g = lambda x: 666 + 5 * math.sin(x / 70 + 1.0)
    top = np.array([g(x) for x in UX], np.float32)
    art = drift(art, top, lumps_along(g, 60, 990, (60, 110), 0.12, seed=21, sink=0.6),
                shadow=(236, 220, 214), sky_lit=(255, 246, 236), sun_lit=(255, 236, 200), seed=21, lip=8,
                haze=((255, 232, 196), 0.3))

    # Middle drift: rises toward the right and buries the bottom of the sun.
    g = lambda x: 716 - 30 * min(max((x - 100) / 824, 0), 1)
    top = np.array([g(x) for x in UX], np.float32)
    art = drift(art, top, lumps_along(g, 40, 1000, (24, 64), 0.3, seed=33, step=(0.45, 0.9)),
                shadow=(160, 194, 244), sky_lit=(250, 252, 255), sun_lit=(255, 224, 168), seed=33,
                lip=16, undercut=0.3, sun_reach=240, ripple=4, deep=(14, 110, 0.6))

    # Front drift, the hero: a bold swell high on the left, lumps along its crest, an overhanging
    # lip with a cool underside, sweeping down to the right.
    g = lambda x: 852 - 166 * math.exp(-((x - 230) / 280) ** 2) + 8 * min(max((x - 600) / 324, 0), 1)
    top = np.array([g(x) for x in UX], np.float32)
    art = drift(art, top, lumps_along(g, 30, 1010, (26, 90), 0.34, seed=47, step=(0.4, 0.85)),
                shadow=(128, 170, 238), sky_lit=(252, 253, 255), sun_lit=(255, 226, 170), seed=47,
                lip=30, undercut=lambda x: 0.25 + 0.85 * np.exp(-((x - 250) / 190) ** 2),
                sun_reach=360, ripple=14)

    # A firmer bottom edge: the snow at the very bottom sits in the drift's own shade.
    art = over(art, (120, 162, 232), smoothstep(800, 924, YY / K) ** 1.5 * 0.3)
    return art


def glass(art, mask_arr):
    """The windowpane, whispering: one soft diagonal sheen and a frost feather in the top-left corner."""
    u = (XX + YY) / (2 * S)  # 0 top-left → 1 bottom-right
    sheen = np.exp(-((u - 0.36) / 0.08) ** 2) * 0.06 * np.clip(1.15 - YY / S, 0, 1)
    art = over(art, (255, 255, 255), sheen * mask_arr)

    # Frost: a few fern-like feathers growing in from the top-left corner, over a faint bloom.
    cx, cy = k(100), k(100)
    r = np.sqrt((XX - cx) ** 2 + (YY - cy) ** 2) / k(250)
    art = over(art, (240, 248, 252), np.clip(1 - r, 0, 1) ** 2 * 0.1 * mask_arr)
    ferns = Image.new("L", (S, S), 0)
    fd = ImageDraw.Draw(ferns)
    rng = np.random.default_rng(5)

    def frond(x, y, ang, length, width, depth):
        steps = max(int(length / 4), 2)
        px, py = x, y
        for i in range(1, steps + 1):
            a = ang + 0.12 * math.sin(i * 0.35 + depth * 2)
            nx, ny = px + math.cos(a) * length / steps, py + math.sin(a) * length / steps
            fd.line((k(px), k(py), k(nx), k(ny)), fill=int(255 * (1 - i / (steps + 2))), width=max(int(k(width)), 1))
            if depth > 0 and i < steps - 1 and i % (2 if depth > 1 else 1) == 0:
                rest = length * (1 - i / steps)
                for side in (-1, 1):  # short barbs swept toward the tip, like frost on a pane
                    frond(nx, ny, a + side * rng.uniform(0.6, 0.8), rest * rng.uniform(0.18, 0.28),
                          width * 0.75, depth - 1)
            px, py = nx, ny

    # Roots along the rounded corner, pointing inward.
    for t, length in ((0.12, 100), (0.38, 140), (0.68, 115)):
        th = math.pi + t * math.pi / 2  # along the corner arc, from the left edge to the top edge
        rx, ry = 100 + 185 + math.cos(th) * 185, 100 + 185 + math.sin(th) * 185
        inward = th + math.pi + rng.uniform(-0.25, 0.25)
        frond(rx, ry, inward, length, 1.2, 2)
    ferns = np.array(ferns.filter(ImageFilter.GaussianBlur(k(0.5)))).astype(np.float32) / 255
    art = over(art, (246, 251, 254), ferns * 0.2 * mask_arr)

    # Liquid-glass edge: a bright specular rim along the top, fading around the sides, and a soft
    # gloss falling from the top, the way macOS 26 lights its icons.
    m_img = Image.fromarray((mask_arr * 255).astype(np.uint8))
    inner = np.array(m_img.filter(ImageFilter.GaussianBlur(k(5)))).astype(np.float32) / 255
    rim = np.clip(mask_arr - inner, 0, 1) * 2.2
    top_weight = np.clip(1.25 - YY / (S * 0.55), 0.15, 1)
    art = over(art, (255, 255, 255), rim * top_weight * 0.75)
    gloss = np.exp(-(((XX - S * 0.5) / (S * 0.42)) ** 2 + ((YY - k(120)) / k(230)) ** 2)) * 0.14
    art = over(art, (255, 255, 255), gloss * mask_arr)
    return art


def draw():
    mask = squircle_mask()
    m = np.array(mask).astype(np.float32) / 255
    art = glass(scene(), m)
    body = np.dstack([np.clip(art, 0, 255), m * 255]).astype(np.uint8)
    body = Image.fromarray(body, "RGBA")
    # Apple's soft drop shadow, offset down; no outline.
    sh = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sm = mask.transform(mask.size, Image.AFFINE, (1, 0, 0, 0, 1, -k(10)))
    sh.putalpha(sm.point(lambda v: int(v * 0.26)))
    sh = sh.filter(ImageFilter.GaussianBlur(k(18)))
    return Image.alpha_composite(sh, body)


# ---------------------------------------------------------------------------------------------
# Outputs


def sized(master, px):
    img = master.resize((px, px), Image.LANCZOS)
    if px <= 64:  # small sizes lose edge contrast in the resample; win a little back
        img = img.filter(ImageFilter.UnsharpMask(radius=0.6, percent=60 if px > 32 else 90, threshold=0))
    return img


def font(size):
    for path in ("/System/Library/Fonts/SFNS.ttf", "/System/Library/Fonts/Helvetica.ttc",
                 "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"):
        if os.path.exists(path):
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def dock(master, wallpaper, w=1000, h=360, size=128):
    """The icon in a frosted Dock between two neutral placeholder tiles."""
    if os.path.exists(wallpaper):
        bg = Image.open(wallpaper).convert("RGBA")
        bg = bg.resize((w, int(w * bg.height / bg.width)), Image.LANCZOS)
        bg = bg.crop((0, bg.height - h, w, bg.height))
    else:
        bg = Image.new("RGBA", (w, h), (120, 150, 190, 255))
    pad, gap, n = 18, 22, 5
    dock_w, dock_h = n * size + (n - 1) * gap + 2 * pad, size + 2 * 14
    x0, y0 = (w - dock_w) // 2, h - dock_h - 14
    region = bg.crop((x0, y0, x0 + dock_w, y0 + dock_h)).filter(ImageFilter.GaussianBlur(20))
    region = Image.blend(region, Image.new("RGBA", region.size, (255, 255, 255, 255)), 0.3)
    rmask = Image.new("L", region.size, 0)
    ImageDraw.Draw(rmask).rounded_rectangle((0, 0, dock_w - 1, dock_h - 1), radius=30, fill=255)
    bg.paste(region, (x0, y0), rmask)
    ImageDraw.Draw(bg).rounded_rectangle((x0, y0, x0 + dock_w - 1, y0 + dock_h - 1), radius=30,
                                         outline=(255, 255, 255, 120), width=1)
    tiles = [(236, 238, 242), (64, 140, 230), None, (52, 56, 64), (250, 250, 250)]
    for i, tint in enumerate(tiles):
        ix, iy = x0 + pad + i * (size + gap), y0 + 14
        full = size * 1024 // 824  # the master's margin is part of the icon
        off = (full - size) // 2
        if tint is None:
            bg.alpha_composite(master.resize((full, full), Image.LANCZOS), (ix - off, iy - off))
        else:  # placeholder neighbours, so the icon is judged in company
            t = Image.new("RGBA", (full, full), (0, 0, 0, 0))
            tm = Image.new("L", (full, full), 0)
            ImageDraw.Draw(tm).rounded_rectangle((off, off, off + size, off + size), radius=int(size * 0.225),
                                                 fill=255)
            sh = Image.new("RGBA", (full, full), (0, 0, 0, 0))
            sh.putalpha(tm.transform(tm.size, Image.AFFINE, (1, 0, 0, 0, 1, -2)).point(lambda v: v * 0.26))
            t = Image.alpha_composite(sh.filter(ImageFilter.GaussianBlur(3)), t)
            t.paste(Image.new("RGBA", (full, full), tint + (255,)), (0, 0), tm)
            bg.alpha_composite(t, (ix - off, iy - off))
    return bg


def preview(master):
    """Contact sheet: 16–512 px on light and dark, the small sizes magnified pixel for pixel, and
    the icon in a Dock over the day and dusk wallpapers."""
    sizes = [16, 32, 64, 128, 256, 512]
    W = 40 + sum(sizes) + 24 * (len(sizes) - 1) + 40
    row_h, zoom_h, dock_h = 512 + 80, 128 + 70, 300
    H = row_h * 2 + zoom_h * 2 + (dock_h + 20) * 2 + 20
    sheet = Image.new("RGBA", (W, H), (246, 246, 248, 255))
    d = ImageDraw.Draw(sheet)
    f = font(18)
    dark = (30, 31, 36, 255)
    y = 0
    for bg, label_col in (((246, 246, 248, 255), (90, 90, 100)), (dark, (190, 190, 200))):
        d.rectangle((0, y, W, y + row_h), fill=bg)
        x = 40
        for s in sizes:
            sheet.alpha_composite(sized(master, s), (x, y + 40 + (512 - s) // 2))
            text = f"{s}"
            d.text((x + s / 2 - d.textlength(text, font=f) / 2, y + 40 + 512 + 10), text, font=f, fill=label_col)
            x += s + 24
        y += row_h
    # The small sizes magnified pixel for pixel: what Finder lists and Spotlight really show.
    for bg, label_col in (((246, 246, 248, 255), (90, 90, 100)), (dark, (190, 190, 200))):
        d.rectangle((0, y, W, y + zoom_h), fill=bg)
        x = 40
        for s in (16, 32, 64):
            tile = Image.new("RGBA", (s, s), bg)
            tile.alpha_composite(sized(master, s))
            sheet.alpha_composite(tile.resize((128, 128), Image.NEAREST), (x, y + 24))
            text = f"{s} px, magnified"
            d.text((x, y + 24 + 128 + 8), text, font=f, fill=label_col)
            x += 128 + 60
        y += zoom_h
    shots = os.path.join(ROOT, "packaging/screenshots")
    for name in ("wallpaper-day.png", "wallpaper.png"):
        sheet.alpha_composite(dock(master, os.path.join(shots, name), w=W - 40, h=dock_h), (20, y + 20))
        y += dock_h + 20
    return sheet.convert("RGB")


def main():
    master = draw().resize((1024, 1024), Image.LANCZOS)

    with open(os.path.join(ICONSET, "Contents.json")) as f:
        contents = json.load(f)
    for entry in contents["images"]:
        px = int(entry["size"].split("x")[0]) * int(entry["scale"].rstrip("x"))
        sized(master, px).save(os.path.join(ICONSET, entry["filename"]))
    with open(os.path.join(ICONSET, "Contents.json"), "w") as f:
        json.dump(contents, f, indent=2)
        f.write("\n")

    sized(master, 512).save(os.path.join(ROOT, "docs/icon.png"))
    master.save(os.path.join(ROOT, "packaging/dmg/VolumeIcon.icns"),
                sizes=[(16, 16), (32, 32), (64, 64), (128, 128), (256, 256), (512, 512), (1024, 1024)])
    preview(master).save(os.path.join(ROOT, "docs/icon-preview.png"), optimize=True)
    print(f"Wrote {len(contents['images'])} icon sizes, docs/icon.png, VolumeIcon.icns and docs/icon-preview.png")


if __name__ == "__main__":
    main()
