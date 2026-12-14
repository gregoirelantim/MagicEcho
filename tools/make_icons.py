#!/usr/bin/env python3
"""Magic Echo app icon generator.

Design: a magical flame (white-gold core, violet tips) whose echoes ripple out
as arcs on both sides, inside a gold rune ring, on a deep indigo night.
Rendered 4x supersampled with PIL + numpy, then exported to:
  - tools/icon_master_1024.png
  - Android  apps/client/android/app/src/main/res/mipmap-*/ic_launcher.png
  - iOS      apps/client/ios/Runner/Assets.xcassets/AppIcon.appiconset (+ Contents.json, no alpha)
  - Web      apps/client/web/icons/Icon-*.png, Icon-maskable-*.png, web/favicon.png
Usage: python3 tools/make_icons.py [--preview out.png]
"""
import json
import math
import os
import random
import sys

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CLIENT = os.path.join(ROOT, 'apps', 'client')
SS = 4096  # supersampled canvas


def hexc(h, a=255):
    h = h.lstrip('#')
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def radial_bg(size, cx, cy, rad, stops):
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    d = np.sqrt((x - cx) ** 2 + (y - cy) ** 2) / rad
    d = np.clip(d, 0, 1)
    out = np.zeros((size, size, 3), np.float32)
    for i in range(len(stops) - 1):
        t0, c0 = stops[i]
        t1, c1 = stops[i + 1]
        m = (d >= t0) & (d <= t1)
        k = ((d - t0) / max(1e-6, t1 - t0))[m][:, None]
        out[m] = np.array(c0[:3]) * (1 - k) + np.array(c1[:3]) * k
    return Image.fromarray(out.astype(np.uint8), 'RGB').convert('RGBA')


def vertical_grad(size, stops):
    t = np.linspace(0, 1, size, dtype=np.float32)
    col = np.zeros((size, 4), np.float32)
    for i in range(len(stops) - 1):
        t0, c0 = stops[i]
        t1, c1 = stops[i + 1]
        m = (t >= t0) & (t <= t1)
        k = ((t - t0) / max(1e-6, t1 - t0))[m][:, None]
        col[m] = np.array(c0) * (1 - k) + np.array(c1) * k
    arr = np.repeat(col[:, None, :], size, axis=1)
    return Image.fromarray(arr.astype(np.uint8), 'RGBA')


def bezier(p0, p1, p2, p3, n=40):
    pts = []
    for i in range(n + 1):
        t = i / n
        a = (1 - t) ** 3
        b = 3 * (1 - t) ** 2 * t
        c = 3 * (1 - t) * t * t
        d = t ** 3
        pts.append((a * p0[0] + b * p1[0] + c * p2[0] + d * p3[0], a * p0[1] + b * p1[1] + c * p2[1] + d * p3[1]))
    return pts


def flame_path(cx, by, h, w):
    """Three-tongued flame standing on (cx, by), height h, half width w."""
    S = lambda x, y: (cx + x * w, by - y * h)
    pts = []
    pts += bezier(S(0, 0), S(-0.75, 0.02), S(-1.0, 0.3), S(-0.78, 0.52))
    pts += bezier(S(-0.78, 0.52), S(-0.66, 0.68), S(-0.72, 0.8), S(-0.86, 0.9))  # left tongue tip
    pts += bezier(S(-0.86, 0.9), S(-0.5, 0.82), S(-0.36, 0.7), S(-0.3, 0.6))
    pts += bezier(S(-0.3, 0.6), S(-0.34, 0.8), S(-0.16, 0.92), S(0.0, 1.0))  # main tip
    pts += bezier(S(0.0, 1.0), S(0.06, 0.86), S(0.34, 0.74), S(0.3, 0.6))
    pts += bezier(S(0.3, 0.6), S(0.42, 0.66), S(0.5, 0.74), S(0.82, 0.8))  # right tongue
    pts += bezier(S(0.82, 0.8), S(0.7, 0.66), S(1.02, 0.34), S(0.76, 0.12))
    pts += bezier(S(0.76, 0.12), S(0.6, 0.0), S(0.3, 0.0), S(0, 0))
    return pts


def mask_from(draw_fn):
    m = Image.new('L', (SS, SS), 0)
    draw_fn(ImageDraw.Draw(m))
    return m


def add_glow(img, mask, color, blur, strength=1.0):
    g = Image.new('RGBA', (SS, SS), color)
    a = mask.filter(ImageFilter.GaussianBlur(blur))
    if strength != 1.0:
        a = a.point(lambda v: min(255, int(v * strength)))
    g.putalpha(a)
    rgb = Image.alpha_composite(Image.new('RGBA', (SS, SS), (0, 0, 0, 255)), g)
    return ImageChops.add(img, rgb)


def ring_mask(cx, cy, r, w, gaps=(), start=0.0):
    """Ring (annulus) with angular gaps [(a0, a1) degrees]."""
    m = Image.new('L', (SS, SS), 0)
    d = ImageDraw.Draw(m)
    d.ellipse([cx - r - w / 2, cy - r - w / 2, cx + r + w / 2, cy + r + w / 2], fill=255)
    d.ellipse([cx - r + w / 2, cy - r + w / 2, cx + r - w / 2, cy + r - w / 2], fill=0)
    for a0, a1 in gaps:
        d.pieslice([cx - r - w, cy - r - w, cx + r + w, cy + r + w], a0 + start, a1 + start, fill=0)
    return m


def arc_mask(cx, cy, r, w, a0, a1):
    m = Image.new('L', (SS, SS), 0)
    d = ImageDraw.Draw(m)
    d.arc([cx - r, cy - r, cx + r, cy + r], a0, a1, fill=255, width=int(w))
    # round caps
    for a in (a0, a1):
        x = cx + r * math.cos(math.radians(a))
        y = cy + r * math.sin(math.radians(a))
        d.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=255)
    return m


def paste_col(img, mask, color):
    layer = Image.new('RGBA', (SS, SS), color)
    layer.putalpha(mask)
    return Image.alpha_composite(img, layer)


def paste_img(img, src, mask):
    s = src.copy()
    s.putalpha(ImageChops.multiply(src.getchannel('A'), mask))
    return Image.alpha_composite(img, s)


def render(scale_content=1.0):
    C = SS / 2
    img = radial_bg(SS, C, SS * 0.47, SS * 0.72,
                    [(0, hexc('#3B1D72')), (0.42, hexc('#170A30')), (1.0, hexc('#05030B'))])
    rnd = random.Random(7)
    # faint star specks
    specks = Image.new('L', (SS, SS), 0)
    sd = ImageDraw.Draw(specks)
    for _ in range(140):
        x, y = rnd.uniform(0, SS), rnd.uniform(0, SS)
        r = rnd.uniform(3, 9)
        sd.ellipse([x - r, y - r, x + r, y + r], fill=rnd.randint(60, 160))
    img = paste_col(img, specks, hexc('#BFA8FF'))

    k = scale_content
    cy = C + SS * 0.01
    # outer broken echo rings (violet + teal)
    img = add_glow(img, ring_mask(C, cy, SS * 0.445 * k, SS * 0.012, [(80, 100), (200, 230), (320, 335)]),
                   hexc('#7A3CFF'), 30, 1.2)
    img = paste_col(img, ring_mask(C, cy, SS * 0.445 * k, SS * 0.010, [(80, 100), (200, 230), (320, 335)]),
                    hexc('#9A6CFF', 200))
    img = paste_col(img, ring_mask(C, cy, SS * 0.475 * k, SS * 0.005, [(20, 60), (140, 170), (250, 300)]),
                    hexc('#3FE8D8', 150))

    # gold rune ring
    gr = SS * 0.385 * k
    gw = SS * 0.042 * k
    gold_m = ring_mask(C, cy, gr, gw)
    img = add_glow(img, gold_m, hexc('#FFB040'), 60, 0.7)
    gold = vertical_grad(SS, [(0.0, hexc('#FFF2B8')), (0.35, hexc('#F0B848')), (0.7, hexc('#B0701E')),
                              (1.0, hexc('#6A3E10'))])
    img = paste_img(img, gold, gold_m)
    inner_line = ring_mask(C, cy, gr - gw * 0.28, SS * 0.004)
    img = paste_col(img, inner_line, hexc('#5A3008', 200))
    # rune notches on the ring
    notch = Image.new('L', (SS, SS), 0)
    nd = ImageDraw.Draw(notch)
    for i in range(12):
        a = math.radians(i * 30 + 15)
        x, y = C + gr * math.cos(a), cy + gr * math.sin(a)
        s = gw * 0.42
        if i % 3 == 0:
            nd.polygon([(x - s * math.cos(a), y - s * math.sin(a)), (x + s * math.sin(a) * 0.6, y - s * math.cos(a) * 0.6),
                        (x + s * math.cos(a), y + s * math.sin(a)), (x - s * math.sin(a) * 0.6, y + s * math.cos(a) * 0.6)],
                       fill=255)
        else:
            nd.ellipse([x - s * 0.32, y - s * 0.32, x + s * 0.32, y + s * 0.32], fill=255)
    img = paste_col(img, notch, hexc('#3A1C06', 230))

    # echo arcs on both sides of the flame (the "echo")
    fcx, fcy = C, cy + SS * 0.02
    for side in (0, 180):
        for j, (r, w, col) in enumerate([(0.17, 0.026, '#E0A0FF'), (0.235, 0.020, '#A46CFF'), (0.30, 0.014, '#5FE0E0')]):
            m = arc_mask(fcx, fcy, SS * r * k, SS * w * k, side - 38 + j * 4, side + 38 - j * 4)
            img = add_glow(img, m, hexc(col), 26, 0.9)
            img = paste_col(img, m, hexc(col, 235 - j * 45))

    # the flame
    fh, fw = SS * 0.40 * k, SS * 0.15 * k
    fby = cy + SS * 0.20 * k
    outer = flame_path(fcx, fby, fh, fw)
    fm = mask_from(lambda d: d.polygon(outer, fill=255))
    img = add_glow(img, fm, hexc('#9A3CFF'), 120, 1.1)
    img = add_glow(img, fm, hexc('#FFB040'), 50, 0.8)
    grad = vertical_grad(SS, [(0.0, hexc('#C070FF')), ((fby - fh) / SS, hexc('#C070FF')),
                              ((fby - fh * 0.55) / SS, hexc('#FF8A3A')), ((fby - fh * 0.2) / SS, hexc('#FFD060')),
                              (fby / SS, hexc('#FFF6D8')), (1.0, hexc('#FFF6D8'))])
    img = paste_img(img, grad, fm)
    # violet edge (cel rim) + inner white-gold core
    edge = fm.filter(ImageFilter.MinFilter(41))
    rim = ImageChops.subtract(fm, edge)
    img = paste_col(img, rim, hexc('#7A2CFF', 200))
    core = flame_path(fcx, fby - fh * 0.02, fh * 0.6, fw * 0.55)
    cm = mask_from(lambda d: d.polygon(core, fill=255))
    img = add_glow(img, cm, hexc('#FFE8A0'), 40, 1.0)
    img = paste_col(img, cm, hexc('#FFFBEA', 245))
    # ink outline around the flame for small sizes
    ol = ImageChops.subtract(fm.filter(ImageFilter.MaxFilter(25)), fm)
    img = paste_col(img, ol, hexc('#12081E', 200))

    # sparks
    sp = Image.new('L', (SS, SS), 0)
    spd = ImageDraw.Draw(sp)
    for i in range(9):
        a = rnd.uniform(-2.4, -0.7)
        r = rnd.uniform(0.18, 0.33) * SS * k
        x, y = fcx + math.cos(a) * r, fcy + math.sin(a) * r * 0.9
        s = rnd.uniform(8, 18)
        spd.ellipse([x - s, y - s, x + s, y + s], fill=255)
    img = add_glow(img, sp, hexc('#5FFFE8'), 18, 1.2)
    img = paste_col(img, sp, hexc('#E8FFFA'))

    # vignette
    y, x = np.mgrid[0:SS, 0:SS].astype(np.float32)
    d = np.sqrt((x - C) ** 2 + (y - C) ** 2) / (SS * 0.71)
    v = (np.clip((d - 0.62) / 0.38, 0, 1) ** 1.6 * 170).astype(np.uint8)
    vig = Image.new('RGBA', (SS, SS), (0, 0, 0, 255))
    vig.putalpha(Image.fromarray(v, 'L'))
    img = Image.alpha_composite(img, vig)
    return img


def rounded(img, radius_frac):
    s = img.size[0]
    m = Image.new('L', (s * 4, s * 4), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, s * 4 - 1, s * 4 - 1], radius=int(s * 4 * radius_frac), fill=255)
    m = m.resize((s, s), Image.LANCZOS)
    out = img.copy()
    out.putalpha(m)
    return out


def sized(master, px):
    return master.resize((px, px), Image.LANCZOS)


def main():
    master_big = render(1.0)
    master = master_big.resize((1024, 1024), Image.LANCZOS)
    master.save(os.path.join(ROOT, 'tools', 'icon_master_1024.png'))
    maskable_big = render(0.86)
    maskable = maskable_big.resize((1024, 1024), Image.LANCZOS)

    # Android legacy launcher icons (rounded square)
    res = os.path.join(CLIENT, 'android', 'app', 'src', 'main', 'res')
    for name, px in [('mdpi', 48), ('hdpi', 72), ('xhdpi', 96), ('xxhdpi', 144), ('xxxhdpi', 192)]:
        d = os.path.join(res, 'mipmap-' + name)
        os.makedirs(d, exist_ok=True)
        rounded(sized(master, px), 0.2).save(os.path.join(d, 'ic_launcher.png'))

    # iOS (no alpha anywhere)
    ios = os.path.join(CLIENT, 'ios', 'Runner', 'Assets.xcassets', 'AppIcon.appiconset')
    os.makedirs(ios, exist_ok=True)
    spec = [
        ('20x20', 'iphone', 2), ('20x20', 'iphone', 3), ('29x29', 'iphone', 1), ('29x29', 'iphone', 2),
        ('29x29', 'iphone', 3), ('40x40', 'iphone', 2), ('40x40', 'iphone', 3), ('60x60', 'iphone', 2),
        ('60x60', 'iphone', 3), ('20x20', 'ipad', 1), ('20x20', 'ipad', 2), ('29x29', 'ipad', 1),
        ('29x29', 'ipad', 2), ('40x40', 'ipad', 1), ('40x40', 'ipad', 2), ('76x76', 'ipad', 1),
        ('76x76', 'ipad', 2), ('83.5x83.5', 'ipad', 2), ('1024x1024', 'ios-marketing', 1),
    ]
    images = []
    written = set()
    for size, idiom, scale in spec:
        base = float(size.split('x')[0])
        px = int(round(base * scale))
        fname = 'Icon-App-%sx%s@%dx.png' % (size.split('x')[0], size.split('x')[0], scale)
        if fname not in written:
            sized(master, px).convert('RGB').save(os.path.join(ios, fname))
            written.add(fname)
        images.append({'size': size, 'idiom': idiom, 'filename': fname, 'scale': '%dx' % scale})
    with open(os.path.join(ios, 'Contents.json'), 'w') as f:
        json.dump({'images': images, 'info': {'version': 1, 'author': 'xcode'}}, f, indent=2)

    # Web
    web = os.path.join(CLIENT, 'web')
    os.makedirs(os.path.join(web, 'icons'), exist_ok=True)
    rounded(sized(master, 192), 0.2).save(os.path.join(web, 'icons', 'Icon-192.png'))
    rounded(sized(master, 512), 0.2).save(os.path.join(web, 'icons', 'Icon-512.png'))
    sized(maskable, 192).convert('RGB').save(os.path.join(web, 'icons', 'Icon-maskable-192.png'))
    sized(maskable, 512).convert('RGB').save(os.path.join(web, 'icons', 'Icon-maskable-512.png'))
    rounded(sized(master, 64), 0.2).save(os.path.join(web, 'favicon.png'))

    if '--preview' in sys.argv:
        out = sys.argv[sys.argv.index('--preview') + 1]
        W, H = 2400, 1350
        prev = Image.new('RGBA', (W, H), hexc('#0E1016'))
        prev.alpha_composite(rounded(sized(master, 900), 0.2), (60, 225))
        light = Image.new('RGBA', (1300, 560), hexc('#E9E6EF'))
        prev.alpha_composite(light, (1040, 120))
        dark = Image.new('RGBA', (1300, 560), hexc('#1A1C24'))
        prev.alpha_composite(dark, (1040, 720))
        x = 1090
        for px in (192, 144, 96, 72, 48, 32):
            ic = rounded(sized(master, px), 0.2)
            prev.alpha_composite(ic, (x, 400 - px // 2))
            prev.alpha_composite(ic, (x, 1000 - px // 2))
            x += px + 60
        mk = sized(maskable, 220)
        cm = Image.new('L', (220, 220), 0)
        ImageDraw.Draw(cm).ellipse([0, 0, 219, 219], fill=255)
        mk.putalpha(cm)
        prev.alpha_composite(mk, (2080, 900))
        prev.convert('RGB').save(out)


if __name__ == '__main__':
    main()
