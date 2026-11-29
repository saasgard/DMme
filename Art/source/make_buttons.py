"""Draws the minimap / floating button art: backgrounds, bubble and glow.

    python Art/source/make_buttons.py      (needs Pillow)

Each texture covers 40x40 units, centred on the 31x31 button; the part outside
the picture is room for the shadow and the unread glow. Written in 64 and 128 px: the game
makes no mipmaps for TGA, so a texture far bigger than it's shown looks rough.
"""
import os
from PIL import Image, ImageChops, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "Media")
N = 1024                # drawn big, scaled down at the end
U = N / 40.0            # pixels per unit
MID = 20.0


def px(v):
    return int(round(v * U))


def box(cx, cy, w, h):
    return [px(cx - w / 2), px(cy - h / 2), px(cx + w / 2), px(cy + h / 2)]


def mask(draw):
    m = Image.new("L", (N, N), 0)
    draw(ImageDraw.Draw(m))
    return m


def disc(d, cx=MID, cy=MID):
    return mask(lambda g: g.ellipse(box(cx, cy, d, d), fill=255))


def square(size, r):
    return mask(lambda g: g.rounded_rectangle(box(MID, MID, size, size), px(r), fill=255))


def gradient(stops):
    """top to bottom; stops: [(0..1, (r, g, b)), ...] over the whole canvas"""
    ramp = Image.new("RGB", (1, N))
    for i in range(N):
        t = i / (N - 1.0)
        for (a, ca), (b, cb) in zip(stops, stops[1:]):
            if t <= b:
                k = (t - a) / (b - a) if b > a else 0
                ramp.putpixel((0, i), tuple(int(round(x + (y - x) * k)) for x, y in zip(ca, cb)))
                break
    return ramp.resize((N, N))


def fit(colors, lo, hi):
    """spread colours evenly between two heights (units)"""
    n = len(colors) - 1
    return [(0, colors[0])] + [((lo + (hi - lo) * i / n) / 40.0, c) for i, c in enumerate(colors)] + [(1, colors[-1])]


def over(img, rgb, m, alpha=1.0):
    """paint a colour or an image through a mask"""
    layer = rgb.copy() if isinstance(rgb, Image.Image) else Image.new("RGB", (N, N), rgb)
    layer = layer.convert("RGBA")
    layer.putalpha(m.point(lambda v: int(v * alpha)))
    img.alpha_composite(layer)


def blur(m, units):
    return m.filter(ImageFilter.GaussianBlur(units * U))


def grow(m, units):
    """grow (or shrink) a mask"""
    steps = max(1, px(abs(units)) // 2)
    f = ImageFilter.MaxFilter(5) if units > 0 else ImageFilter.MinFilter(5)
    for _ in range(steps):
        m = m.filter(f)
    return m


def cut(a, b):
    return ImageChops.subtract(a, b)


def both(a, b):
    return ImageChops.multiply(a, b)


def shift(m, dy):
    return ImageChops.offset(m, 0, px(dy))


def bubble(cx, cy, w, h, r):
    """speech bubble with the tail at the bottom left"""
    def draw(g):
        g.rounded_rectangle(box(cx, cy, w, h), px(r), fill=255)
        left, bottom = cx - w / 2, cy + h / 2
        g.polygon([(px(left + w * 0.17), px(bottom - 0.8)),
                   (px(left + w * 0.11), px(bottom + h * 0.31)),
                   (px(left + w * 0.50), px(bottom - 0.8))], fill=255)
    return mask(draw)


def dots(cx, cy, gap, d):
    def draw(g):
        for i in (-1, 0, 1):
            g.ellipse(box(cx + i * gap, cy, d, d), fill=255)
    return mask(draw)


def square_back():
    """flat rounded square, like the Dark theme's windows"""
    img = Image.new("RGBA", (N, N))
    over(img, (0, 0, 0), blur(shift(square(25, 5.8), 0.6), 0.8), 0.6)
    over(img, (12, 12, 15), square(25.6, 6.1))
    over(img, gradient(fit([(64, 62, 78), (44, 43, 54)], 7, 33)), square(24.6, 5.6))
    over(img, gradient(fit([(34, 33, 42), (16, 16, 20)], 7, 33)), square(23.2, 4.9))
    return img


def circle_back():
    """flat circle in the same style"""
    img = Image.new("RGBA", (N, N))
    over(img, (0, 0, 0), blur(shift(disc(25.6), 0.6), 0.8), 0.6)
    over(img, (12, 12, 15), disc(26.4))
    over(img, gradient(fit([(64, 62, 78), (44, 43, 54)], 7, 33)), disc(25.4))
    over(img, gradient(fit([(34, 33, 42), (16, 16, 20)], 7, 33)), disc(24))
    return img


def face():
    """for inside the game's own minimap ring (that one is added in code)"""
    img = Image.new("RGBA", (N, N))
    inner = disc(22.5)
    over(img, (13, 12, 14), inner)
    over(img, (44, 41, 46), both(blur(disc(13, MID, 17.5), 3), inner))
    return img


def speech():
    """the bubble in greys, tinted in code; the dots and outline stay dark"""
    img = Image.new("RGBA", (N, N))
    b = bubble(MID, 19, 14.6, 9.8, 3.1)
    over(img, (0, 0, 0), blur(shift(b, 0.5), 0.6), 0.6)
    over(img, (14, 13, 17), grow(b, 0.4))
    over(img, gradient(fit([(235, 235, 235), (160, 160, 160)], 14, 26)), b)
    over(img, (255, 255, 255), cut(b, shift(b, 0.5)), 0.35)
    over(img, (22, 20, 26), dots(MID, 19, 3.9, 2.4))
    return img


def white(m):
    img = Image.new("RGBA", (N, N), (255, 255, 255, 0))
    img.putalpha(m)
    return img


def halo(shape):
    """soft light around the edge (tinted in code, drawn additively)"""
    edge = cut(grow(shape, 0.5), grow(shape, -0.8))
    soft = blur(edge, 1.5).point(lambda v: min(255, int(v * 1.5)))
    return ImageChops.lighter(soft, blur(edge, 0.25))


def save(name, img, sizes):
    # scale with premultiplied alpha, so transparent pixels don't darken edges
    for s in sizes:
        small = img.convert("RGBa").resize((s, s), Image.LANCZOS).convert("RGBA")
        # plain 32-bit TGA, bottom row first, like Media/icon.tga
        data = small.transpose(Image.FLIP_TOP_BOTTOM).tobytes("raw", "BGRA")
        with open(os.path.join(OUT, "%s%d.tga" % (name, s)), "wb") as f:
            f.write(bytes([0, 0, 2] + [0] * 9 + [s, 0, s, 0, 32, 8]) + data)


save("btn-square-", square_back(), (64, 128))
save("btn-circle-", circle_back(), (64, 128))
save("btn-face-", face(), (64, 128))
save("btn-bubble-", speech(), (64, 128))
save("btn-round-glow-", white(halo(disc(25.6))), (64,))
save("btn-square-glow-", white(halo(square(25.2, 5.8))), (64,))
save("btn-bubble-glow-", white(halo(bubble(MID, 19, 14.6, 9.8, 3.1))), (64,))
