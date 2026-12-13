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


def noise_1d(n_cells, seed):
    """Smooth 1D noise in [-1, 1] across the canvas width."""
    rng = np.random.default_rng(seed)
    pts = rng.uniform(-1, 1, n_cells + 3)
    xs = np.linspace(0, n_cells, S)
    return np.interp(xs, np.arange(n_cells + 3), pts).astype(np.float32)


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
    return gradient([(0.00, (44, 116, 164)), (0.12, (52, 126, 172)), (0.32, (96, 164, 198)),
                     (0.44, (156, 204, 214)), (0.53, (214, 230, 218)), (0.59, (255, 226, 190)),
                     (0.65, (255, 204, 158)), (0.74, (255, 192, 146)), (1.0, (255, 200, 160))])


def sun(art):
    sx, sy, sr = (k(v) for v in SUN)
    d = np.sqrt((XX - sx) ** 2 + (YY - sy) ** 2)
    # Wide warm bloom over the horizon, then a tighter inner glow, then the disc.
    art = over(art, (255, 184, 128), np.clip(1 - d / k(520), 0, 1) ** 2.2 * 0.55)
    art = over(art, (255, 226, 184), np.clip(1 - d / k(250), 0, 1) ** 1.6 * 0.8)
    disc = np.clip((sr - d) / k(1.6) + 0.5, 0, 1)
    limb = np.clip(d / sr, 0, 1) ** 3  # a faintly warmer limb, as a low sun has
    colour = np.stack([np.full_like(d, 255), 250 - 14 * limb, 236 - 40 * limb], -1)
    return art * (1 - disc[..., None]) + colour * disc[..., None]


def blur_1d(y, r):
    rr = max(int(k(r)), 1)
    kern = np.exp(-np.linspace(-3, 3, rr * 6 + 1) ** 2)
    kern /= kern.sum()
    return np.convolve(np.pad(y, rr * 3, mode="edge"), kern, mode="valid")


def _unit(v):
    v = np.asarray(v, np.float32)
    return v / np.linalg.norm(v)


SKY_DIR = _unit((0, -1, 0.55))  # light from the open sky above (x right, y down, z toward the viewer)


class Drift:
    """One bank of snow, painted the way an illustrator would: a body, then a row of soft lumps
    along its crest. Each lump is shaded as a flattened ellipsoid, lit by the sky from above and
    grazed by the low sun from behind, so its top glows warm and its underside turns cool blue."""

    def __init__(self, shadow, sky_lit, sun_lit, sun_reach=260, haze=None):
        self.col = np.zeros((S, S, 3), np.float32)
        self.alpha = np.zeros((S, S), np.float32)
        self.shadow = np.asarray(shadow, np.float32)
        self.sky_lit = np.asarray(sky_lit, np.float32)
        self.sun_lit = np.asarray(sun_lit, np.float32)
        self.sun_reach = sun_reach
        self.haze = haze

    def reach(self, x):
        return 0.3 + 0.7 * math.exp(-((x - SUN[0]) / self.sun_reach) ** 2)

    def body(self, top, fade=160):
        """Fill below a top line (1024-unit y per pixel column); sky-lit, cooling with depth."""
        t = k(top)[None, :]
        a = np.clip((YY - t) / k(0.8) + 0.5, 0, 1)
        d = np.maximum((YY - t) / K, 0)
        self.face = over(self.sky_lit[None, :], self.shadow, np.array([0.12]))[0]
        c = over(np.broadcast_to(self.face, (S, S, 3)).copy(), self.shadow, smoothstep(0, fade, d) * 0.45)
        self._put(c, a)

    def lump(self, cx, cy, rx, ry, shade=0.45):
        """A soft ellipsoid lump, with a contact shadow on the snow below it."""
        s = 1.0 if SUN[0] >= cx else -1.0  # the sun's side
        sun_dir = _unit((0.9 * s, -0.32, -0.3))  # low, to the side, slightly behind
        # Contact shadow first: a soft, cool darkening offset down and away from the sun.
        x0, x1 = int(k(cx - rx * 1.6)), int(k(cx + rx * 1.6)) + 1
        y0, y1 = int(k(cy - ry * 1.2)), int(k(cy + ry * 2.4)) + 1
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, S), min(y1, S)
        xs, ys = XX[y0:y1, x0:x1] / K, YY[y0:y1, x0:x1] / K
        u, v = (xs - cx + s * rx * 0.12) / (rx * 1.04), (ys - cy - ry * 0.42) / (ry * 1.04)
        r = np.sqrt(u * u + v * v)
        sh = np.clip(1 - r, 0, 1) ** 0.6 * smoothstep(0.0, 0.5, 1.4 - r) * shade
        sh = blur_f(np.pad(sh, 0), 0)  # (kept crisp enough; the falloff above is already soft)
        reg = self.col[y0:y1, x0:x1]
        a = (sh * self.alpha[y0:y1, x0:x1])[..., None]
        self.col[y0:y1, x0:x1] = reg * (1 - a) + self.shadow * a

        # The lump itself: a domed cap whose lower half melts into the drift's face, so the row
        # reads as one lumpy bank rather than separate stones.
        u, v = (xs - cx) / rx, (ys - cy) / ry
        rr = u * u + v * v
        cap = np.clip((1 - np.sqrt(rr)) * min(rx, ry) * K + 0.5, 0, 1)
        below = np.sqrt(np.clip(1 - u * u, 0, 1)) * (1 - smoothstep(0.0, 1.3, v))
        inside = np.where(v <= 0, cap, below)
        vv = np.minimum(v, 0)
        w = np.sqrt(np.clip(1 - u * u - vv * vv, 0, 1))
        rz = rx * 0.75
        tilt = np.exp(-np.maximum(v, 0) * 1.8)  # sideways tilt fades down the face
        n = np.stack([u / rx * tilt, vv / ry, w / rz + (1 - tilt) / rz], -1)
        n /= np.linalg.norm(n, axis=-1, keepdims=True) + 1e-6
        sky = np.clip(n @ SKY_DIR, 0, 1)
        sun = np.clip(n @ sun_dir, 0, 1) ** 1.5 * self.reach(cx)
        c = np.broadcast_to(self.shadow, rr.shape + (3,)).copy()
        c = over(c, self.sky_lit, np.clip(0.3 + 0.9 * sky, 0, 1))
        c = over(c, self.sun_lit, np.clip(sun * 1.1, 0, 1))
        c = over(c, self.face, smoothstep(0.0, 0.8, v))
        full = np.zeros((S, S, 3), np.float32)
        fa = np.zeros((S, S), np.float32)
        full[y0:y1, x0:x1], fa[y0:y1, x0:x1] = c, inside
        self._put(full, fa)

    def underside(self, strength, top=12, depth=70):
        """The shaded underside below an overhanging lip: cool shadow just beneath the crest,
        softening downward, so the bank reads as volume."""
        crest_px = np.argmax(self.alpha > 0.5, axis=0).astype(np.float32)
        d = (YY - crest_px[None, :]) / K
        band = smoothstep(top * 0.6, top * 1.4, d) * (1 - smoothstep(top * 1.5, depth, d))
        a = (band * strength(UX)[None, :] * self.alpha)[..., None]
        self.col = self.col * (1 - a) + self.shadow * a

    def _put(self, c, a):
        a3 = a[..., None]
        self.col = self.col * (1 - a3) + c * a3
        self.alpha = self.alpha + a * (1 - self.alpha)

    def onto(self, art, seed):
        col = self.col
        if self.haze:
            col = over(col, self.haze[0], self.haze[1])
        rng = np.random.default_rng(seed)
        col = col + (blur_f(rng.normal(0, 1, (S, S)), 0.4) * 2.4)[..., None]  # fine powder grain
        a = self.alpha[..., None]
        return art * (1 - a) + col * a


def lumps_along(guide, x0, x1, rx_range, flat, seed, sink=0.25, step=(0.75, 1.15)):
    """Lumps of varied size along a guide curve (function of x), back to front."""
    rng = np.random.default_rng(seed)
    out, x = [], x0
    while x < x1:
        rx = rng.uniform(*rx_range)
        ry = rx * flat * rng.uniform(0.8, 1.15)
        out.append((x, guide(x) + ry * sink + rng.uniform(-1, 1) * ry * 0.18, rx, ry))
        x += rx * rng.uniform(*step)
    return sorted(out, key=lambda l: l[1])


def scene():
    art = sky()
    art = sun(art)

    # Far ridge: low, hazy, warm with distance.
    far = Drift(shadow=(226, 208, 206), sky_lit=(255, 238, 226), sun_lit=(255, 230, 204),
                haze=((255, 224, 198), 0.3))
    g = lambda x: 666 + 5 * math.sin(x / 70 + 1.0)
    far.body(np.array([g(x) + 3 for x in UX]), fade=60)
    for l in lumps_along(g, 60, 990, (60, 110), 0.14, seed=21, step=(0.6, 0.9)):
        far.lump(*l, shade=0.0)
    art = far.onto(art, 21)

    # Middle drift: rises toward the right and buries the bottom of the sun.
    mid = Drift(shadow=(128, 162, 212), sky_lit=(242, 247, 253), sun_lit=(255, 224, 186), sun_reach=220)
    g = lambda x: 716 - 30 * min(max((x - 100) / 824, 0), 1)
    mid.body(np.array([g(x) + 6 for x in UX]))
    for l in lumps_along(g, 60, 1000, (40, 80), 0.3, seed=33, step=(0.55, 0.85)):
        mid.lump(*l, shade=0.25)
    mid.underside(lambda x: 0.32 + 0 * x, top=10, depth=44)
    art = mid.onto(art, 33)

    # Front drift, the hero: a bold swell high on the left, lumps along its crest, an overhanging
    # lip with a blue underside, sweeping down to the right.
    front = Drift(shadow=(102, 140, 204), sky_lit=(243, 248, 253), sun_lit=(255, 228, 194), sun_reach=320)
    g = lambda x: 852 - 166 * math.exp(-((x - 230) / 280) ** 2) + 8 * min(max((x - 600) / 324, 0), 1)
    front.body(np.array([g(x) + 8 for x in UX]), fade=200)
    for l in lumps_along(g, 40, 1010, (56, 110), 0.3, seed=47, sink=0.3, step=(0.55, 0.85)):
        front.lump(*l, shade=0.3)
    front.underside(lambda x: 0.75 * np.exp(-((x - 260) / 300) ** 2) + 0.2, top=16, depth=90)
    art = front.onto(art, 47)

    # A firmer bottom edge: the snow at the very bottom sits in the drift's own shade.
    art = over(art, (98, 134, 192), smoothstep(820, 924, YY / K) ** 1.5 * 0.32)
    return art


def glass(art, mask_arr):
    """The windowpane, whispering: one soft diagonal sheen and a frost feather in the top-left corner."""
    u = (XX + YY) / (2 * S)  # 0 top-left → 1 bottom-right
    sheen = np.exp(-((u - 0.36) / 0.08) ** 2) * 0.06 * np.clip(1.15 - YY / S, 0, 1)
    art = over(art, (255, 255, 255), sheen * mask_arr)

    # Frost: a faint crystalline bloom in the corner, feathering out unevenly.
    cx, cy = k(100), k(100)
    r = np.sqrt((XX - cx) ** 2 + (YY - cy) ** 2) / k(300)
    edge = value_noise(10, 10, 92) * 0.35  # uneven reach
    reach = np.clip(1 - r - edge + 0.15, 0, 1) ** 1.6
    crystals = blur_f(value_noise(160, 160, 91), 1.0) ** 1.5
    frost = reach * (0.55 + 0.45 * crystals)
    art = over(art, (244, 250, 253), np.clip(frost, 0, 1) * 0.2 * mask_arr)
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
    sizes = [16, 32, 64, 128, 256, 512]
    W = 40 + sum(sizes) + 24 * (len(sizes) - 1) + 40
    row_h = 512 + 80
    dock_h = 360
    sheet = Image.new("RGBA", (W, row_h * 2 + dock_h * 2 + 40), (246, 246, 248, 255))
    d = ImageDraw.Draw(sheet)
    d.rectangle((0, row_h, W, row_h * 2), fill=(30, 31, 36, 255))
    f = font(18)
    for row, label_col in ((0, (90, 90, 100)), (1, (190, 190, 200))):
        x = 40
        for s in sizes:
            img = sized(master, s)
            y = row * row_h + 40 + (512 - s) // 2
            sheet.alpha_composite(img, (x, y))
            text = f"{s}"
            d.text((x + s / 2 - d.textlength(text, font=f) / 2, row * row_h + 40 + 512 + 10), text, font=f,
                   fill=label_col)
            x += s + 24
    shots = os.path.join(ROOT, "packaging/screenshots")
    dw = (W - 60) // 2
    for i, name in enumerate(("wallpaper-day.png", "wallpaper.png")):
        sheet.alpha_composite(dock(master, os.path.join(shots, name), w=dw, h=dock_h),
                              (20 + i * (dw + 20), row_h * 2 + 20))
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
