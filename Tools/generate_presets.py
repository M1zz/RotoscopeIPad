#!/usr/bin/env python3
"""Generates the bundled "따라 그리기" guide presets.

Each preset is a folder of 20 transparent PNGs (1600x1200): a big, friendly
character in the paper-cut style of 조물조물 (round shapes, two tones, navy
eyes, pink cheeks). The rule a kid can see without words:

  * what has an ink outline is what you trace,
  * what has none (sun, hills, clouds, waves) is only the scenery.

The home card shows the picture in full color; the page shows it faded
(`GuidePreset.pageOpacity`) so the kid's own lines stand out. On playback
the guides are hidden, so only the child's drawing animates.

Run from the repo root:
    python3 Tools/generate_presets.py              # all presets
    python3 Tools/generate_presets.py 03_bird_2    # just one (for tweaking)

Output: RotoscopeiPad/Presets/<name>/frame_00.png … frame_19.png

Presets/retired/ holds the first edition of the ten sets. Works started on
them still open on their own guides, so never delete or redraw those; when a
set is redrawn again, move it there and give the new one a new name.
"""

import math
import os
import shutil
import sys

from PIL import Image, ImageChops, ImageDraw

W, H = 1600, 1200          # matches RotoProject.blankCanvasSize
SS = 2                     # supersample factor for smooth lines
FRAMES = 20
CLEAR = (0, 0, 0, 0)
LW = 15                    # outline width at final resolution
DW = 10                    # detail line width (faces, patterns)

INK = "4A4A68"
EYE = "2F3A55"
WHITE = "FFFFFF"
CREAM = "FBF1E0"
CHEEK = "F4A9A8"
RED = "EC6F5B"
ORANGE = "F79A4B"
YELLOW = "F8CF4F"
GREEN = "7CCB92"
LEAF = "5DB97D"
TEAL = "62C2AE"
BLUE = "6DB5E6"
PURPLE = "A98FDB"
PINK = "F3A0B6"
WOOD = "DDB886"
# scenery: pale, never outlined
SKY = "E3F1F6"
HILL = "D3EFD8"
GRASS = "B4E2BD"
SUN = "FBE3A0"
SAND = "F1E3C8"

OUT_ROOT = os.path.join(os.path.dirname(__file__), "..",
                        "RotoscopeiPad", "Presets")


# ---------------------------------------------------------------- geometry

def lerp(a, b, u):
    return a + (b - a) * u


def ease(u):
    u = min(max(u, 0.0), 1.0)
    return u * u * (3 - 2 * u)


def wave(t, cycles=1.0, phase=0.0):
    """Seamless loop helper: sin over the loop."""
    return math.sin(2 * math.pi * (t * cycles + phase))


def rotate(pts, deg, cx=0.0, cy=0.0):
    a = math.radians(deg)
    ca, sa = math.cos(a), math.sin(a)
    return [(cx + (x - cx) * ca - (y - cy) * sa,
             cy + (x - cx) * sa + (y - cy) * ca) for (x, y) in pts]


def move(pts, dx, dy):
    return [(x + dx, y + dy) for (x, y) in pts]


def scale(pts, sx, sy=None, cx=0.0, cy=0.0):
    sy = sx if sy is None else sy
    return [(cx + (x - cx) * sx, cy + (y - cy) * sy) for (x, y) in pts]


def mirror(pts):
    return [(-x, y) for (x, y) in pts]


def ellipse(cx, cy, rx, ry=None, start=0.0, end=360.0, n=None):
    ry = rx if ry is None else ry
    n = n or max(24, int(abs(end - start) / 360 * (rx + ry) * 0.5))
    return [(cx + rx * math.cos(math.radians(lerp(start, end, i / n))),
             cy + ry * math.sin(math.radians(lerp(start, end, i / n))))
            for i in range(n + 1)]


def spline(ctrl, closed=True, n=14):
    """Catmull-Rom curve through the control points."""
    p = list(ctrl)
    if closed:
        p = [p[-1]] + p + [p[0], p[1]]
    else:
        p = [p[0]] + p + [p[-1]]
    out = []
    for i in range(1, len(p) - 2):
        p0, p1, p2, p3 = p[i - 1], p[i], p[i + 1], p[i + 2]
        for k in range(n):
            u = k / n
            u2, u3 = u * u, u * u * u
            out.append(tuple(
                0.5 * (2 * p1[j] + (-p0[j] + p2[j]) * u
                       + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * u2
                       + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * u3)
                for j in (0, 1)))
    out.append(p[-2])
    return out


def bezier(p0, p1, p2, n=28):
    return [((1 - u) ** 2 * p0[0] + 2 * (1 - u) * u * p1[0] + u * u * p2[0],
             (1 - u) ** 2 * p0[1] + 2 * (1 - u) * u * p1[1] + u * u * p2[1])
            for u in (i / n for i in range(n + 1))]


def tube(center, w0, w1=None):
    """Closed outline around a centerline (ears, legs, stems) with round ends."""
    w1 = w0 if w1 is None else w1
    n = len(center)
    left, right = [], []
    for i, (x, y) in enumerate(center):
        a, b = center[max(i - 1, 0)], center[min(i + 1, n - 1)]
        dx, dy = b[0] - a[0], b[1] - a[1]
        ln = math.hypot(dx, dy) or 1
        nx, ny = -dy / ln, dx / ln
        r = lerp(w0, w1, i / (n - 1)) / 2
        left.append((x + nx * r, y + ny * r))
        right.append((x - nx * r, y - ny * r))
    # round caps
    def cap(c, r, toward):
        ang = math.degrees(math.atan2(toward[1], toward[0]))
        return ellipse(c[0], c[1], r, r, ang - 90, ang + 90, n=16)[1:-1]
    (x0, y0), (x1, y1) = center[0], center[-1]
    end = cap(center[-1], w1 / 2, (x1 - center[-2][0], y1 - center[-2][1]))
    start = cap(center[0], w0 / 2, (x0 - center[1][0], y0 - center[1][1]))
    return left + end[::-1] + right[::-1] + start[::-1]


def cloud(cx, cy, rx, ry, bumps=7, puff=0.16, phase=0.0):
    """Puffy scalloped outline (smoke, clouds)."""
    pts = []
    n = bumps * 18
    for i in range(n):
        a = 2 * math.pi * i / n
        k = 1 + puff * abs(math.sin(bumps / 2 * a + phase))
        pts.append((cx + rx * k * math.cos(a), cy + ry * k * math.sin(a)))
    return pts


# ---------------------------------------------------------------- drawing

def rgba(color):
    if isinstance(color, tuple):
        return color
    return tuple(int(color[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


def darker(color, k=0.13):
    """The second tone: the same paper, a step darker and cooler."""
    r, g, b, a = rgba(color)
    return (round(lerp(r, 96, k)), round(lerp(g, 84, k)), round(lerp(b, 122, k)), a)


class Pen:
    """Draws in 1600x1200 space through an optional transform `self.T`."""

    def __init__(self):
        self.img = Image.new("RGBA", (W * SS, H * SS), CLEAR)
        self.d = ImageDraw.Draw(self.img)
        self.T = None

    def _px(self, pts):
        if self.T:
            pts = self.T(pts)
        return [(x * SS, y * SS) for (x, y) in pts]

    def line(self, pts, w=DW, color=INK):
        """An ink line: something to trace."""
        p = self._px(pts)
        self.d.line(p, fill=rgba(color), width=round(w * SS), joint="curve")
        r = w * SS / 2
        for (x, y) in (p[0], p[-1]):
            self.d.ellipse([x - r, y - r, x + r, y + r], fill=rgba(color))

    def fill(self, pts, color):
        """A flat patch with no outline: scenery, cheeks, shine."""
        self.d.polygon(self._px(pts), fill=rgba(color))

    def shape(self, pts, color, w=LW, shade=(-10, -16), inside=()):
        """Paper cut-out: a flat color, a darker edge along the bottom,
        patches kept `inside` it [(points, color)], then the outline."""
        pts = list(pts)
        px = self._px(pts)
        x0 = max(int(min(x for x, _ in px)) - 2, 0)
        y0 = max(int(min(y for _, y in px)) - 2, 0)
        x1 = min(int(max(x for x, _ in px)) + 3, W * SS)
        y1 = min(int(max(y for _, y in px)) + 3, H * SS)
        self.d.polygon(px, fill=rgba(color))
        if (shade or inside) and x1 > x0 and y1 > y0:
            def mask(points):
                m = Image.new("L", (x1 - x0, y1 - y0), 0)
                ImageDraw.Draw(m).polygon([(x - x0, y - y0) for x, y in points], fill=255)
                return m
            body = mask(px)
            for patch, c in inside:
                self.img.paste(rgba(c), (x0, y0),
                               ImageChops.multiply(body, mask(self._px(patch))))
            if shade:
                lit = mask([(x + shade[0] * SS, y + shade[1] * SS) for x, y in px])
                edge = ImageChops.subtract(body, lit)
                part = self.img.crop((x0, y0, x1, y1))
                dark = Image.blend(part.convert("RGB"),
                                   Image.new("RGB", part.size, (96, 84, 122)), 0.16)
                self.img.paste(dark, (x0, y0), edge)
        if w:
            self.line(pts + pts[:2], w)

    # faces ------------------------------------------------------------

    def eye(self, cx, cy, r=20, blink=False):
        if blink:
            self.line(ellipse(cx, cy + r * 0.3, r, r * 0.75, 200, 340), DW)
            return
        self.fill(ellipse(cx, cy, r, r * 1.18), EYE)
        self.fill(ellipse(cx - r * 0.3, cy - r * 0.42, r * 0.36), WHITE)

    def face(self, cx, cy, gap, r=20, blink=False, mouth=26, cheek=True, nose=None):
        """The one face everybody shares: eyes, cheeks and a smile."""
        for side in (-1, 1):
            if cheek:
                self.fill(ellipse(cx + side * gap * 1.42, cy + r * 2.0, r * 1.35, r * 0.85), CHEEK)
            self.eye(cx + side * gap, cy, r, blink)
        if nose:
            self.fill(ellipse(cx, cy + r * 1.2, r * 0.8, r * 0.58), nose)
        self.line(ellipse(cx, cy + r * 1.75, mouth, mouth * 0.75, 20, 160), DW)

    # scenery ----------------------------------------------------------

    def sun(self, x, y, r):
        self.fill(ellipse(x, y, r * 1.5), "FDF3D2")
        self.fill(ellipse(x, y, r), SUN)

    def puff(self, x, y, s, color=SKY):
        for dx, dy, r in ((-70, 8, 44), (-20, -22, 60), (45, -8, 50), (90, 14, 34)):
            self.fill(ellipse(x + dx * s, y + dy * s, r * s), color)
        self.fill(ellipse(x + 8 * s, y + 26 * s, 118 * s, 30 * s), color)

    def meadow(self, y=960, grass=1010):
        self.fill(ellipse(420, y + 560, 1150, 620), HILL)
        self.fill(ellipse(1350, y + 590, 900, 600), "DDF3E0")
        self.fill([(0, grass), (W, grass), (W, H), (0, H)], GRASS)
        for x in (130, 330, 1260, 1480):
            for a in (-12, 0, 12):
                self.line([(x, grass + 70), (x + a * 1.4, grass + 70 - 34 + abs(a))], 7, "93CFA0")

    def shadow(self, x, y, r, color="96CDA2"):
        self.fill(ellipse(x, y, r, r * 0.16), color)

    def result(self):
        return self.img.resize((W, H), Image.LANCZOS)


def placed(dx, dy, sx=1.0, sy=1.0, deg=0.0):
    """Transform: scale, rotate, then move local coords to the canvas."""
    def T(pts):
        return move(rotate(scale(pts, sx, sy), deg), dx, dy)
    return T


def hop(f, first, last, top):
    """Height and speed (+1 up … -1 down) of a jump between two frames."""
    if not first <= f <= last:
        return 0.0, 0.0
    u = (f - first) / (last - first)
    return top * 4 * u * (1 - u), 1 - 2 * u


# ---------------------------------------------------------------- presets

def ball(p, t):
    """A smiling beach ball: squash on the floor, stretch in flight."""
    ground, R, top = 1060, 235, 480
    p.sun(1330, 210, 105)
    p.puff(300, 250, 1.1)
    p.meadow()
    h = top * (1 - (2 * t - 1) ** 2)
    v = abs(2 * t - 1)
    if t == 0:
        sx, sy = 1.2, 0.76
    else:
        sy = 1 + 0.1 * v ** 3
        sx = 1 / sy
    p.shadow(800, ground, 235 * (1 - 0.5 * h / top) * (1.15 if t == 0 else 1))
    p.T = placed(800, ground - h, sx, sy)
    tilt = 10 * wave(t)
    c = (0, -R)
    turn = lambda pts: rotate(pts, tilt, *c)
    side = lambda s: turn([(s * x, y) for x, y in
                           ellipse(0, -R, R * 0.62, R, -90, 90) + [(R * 1.2, 0), (R * 1.2, -2 * R)]])
    p.shape(ellipse(0, -R, R), CREAM, inside=[(side(-1), RED), (side(1), BLUE)])
    for s in (-1, 1):
        p.line(turn([(s * x, y) for x, y in ellipse(0, -R, R * 0.62, R, -90, 90)]), DW)
    p.shape(turn(ellipse(0, -R * 1.86, R * 0.24, R * 0.12)), YELLOW, w=DW, shade=None)
    p.T = placed(800, ground - h, sx, sy, 0)
    q = p.T
    p.T = lambda pts: q(turn(pts))
    p.face(0, -R * 1.08, 58, 21, blink=(t == 0), mouth=34)
    p.fill(ellipse(-R * 0.8, -R * 1.32, 17, 42), "F7B5A8")
    p.T = None


def bunny(p, t):
    """Bunny hugging a carrot, hopping; the ears lag behind the jump."""
    ground = 1085
    f = round(t * FRAMES)
    p.sun(260, 230, 105)
    p.puff(1330, 280, 1.1)
    p.meadow()
    h, vel = hop(f, 3, 17, 200)
    sy = {0: 0.88, 1: 0.86, 2: 0.94, 3: 1.05, 4: 1.04, 16: 1.04, 17: 0.88,
          18: 0.90, 19: 0.95}.get(f, 1.0)
    p.shadow(800, ground, 260 * (1 - 0.4 * h / 200))
    p.T = placed(800, ground - h, 1 / sy ** 0.6, sy)
    fur, inner = CREAM, "F5B9B6"
    droop = 26 * vel
    for s in (-1, 1):
        def ear(pts):
            bent = [(x + (y / 280) ** 2 * s * droop * 2.4, y) for x, y in pts]
            return move(rotate(bent, s * (9 + droop * 0.25)), s * 84, -560)
        p.shape(ear(spline([(-46, 30), (-62, -110), (-38, -235), (0, -270),
                            (38, -235), (62, -110), (46, 30)])), fur)
        p.fill(ear(spline([(-22, 0), (-30, -110), (0, -215), (30, -110), (22, 0)])), inner)
    # feet, body, tummy
    p.shape(spline([(0, -340), (118, -300), (172, -170), (150, -50), (0, -14),
                    (-150, -50), (-172, -170), (-118, -300)]), fur,
            inside=[(ellipse(0, -140, 104, 118), WHITE)])
    for s in (-1, 1):
        p.shape(ellipse(s * 104, -26, 88, 38), fur)
    # carrot in both paws
    for a in (-24, 0, 24):
        p.shape(move(rotate(spline([(-15, 6), (-19, -48), (0, -84), (19, -48), (15, 6)], n=8), a),
                     0, -232), LEAF, w=DW, shade=None)
    p.shape(spline([(-52, -226), (0, -246), (52, -226), (34, -140), (0, -66), (-34, -140)]), ORANGE)
    for y, a, b in ((-190, -30, -4), (-150, 2, 24)):
        p.line([(a, y), (b, y)], DW)
    for s in (-1, 1):
        p.shape(rotate(ellipse(s * 80, -178, 52, 34), s * -24, s * 80, -178), fur)
    # head
    p.shape(spline([(0, -642), (150, -606), (222, -486), (190, -360), (90, -302),
                    (0, -294), (-90, -302), (-190, -360), (-222, -486), (-150, -606)]), fur)
    p.face(0, -470, 90, 24, blink=(8 <= f <= 11), mouth=26, nose="EE8F94")
    p.T = None


def bird(p, t):
    """Round blue bird flapping in place, two wingbeats per loop."""
    flap = wave(t, 2, 0.05)
    p.sun(1360, 200, 95)
    for x, y, s in ((250, 300, 1.2), (1330, 760, 1.35), (240, 950, 1.0)):
        p.puff(x + 26 * wave(t), y, s)
    p.T = placed(790, 640 - 42 * flap, 1.5, 1.5, -3 * flap)
    up = 14 + 46 * flap

    def wing(deg, hinge):
        w = spline([(46, -40), (-70, -72), (-190, -52), (-246, -4),
                    (-176, 34), (-170, 46), (-92, 62), (30, 44)])
        return move(rotate(w, deg), *hinge)

    if flap > 0.1:
        p.shape(wing(up + 16, (-50, -70)), "4F9BD2")
    for a in (-22, 4):
        p.shape(move(rotate(spline([(0, -30), (95, -40), (150, 0), (95, 40), (0, 30)]),
                            180 + a), -150, 26), "4F9BD2")
    # tuft
    for a in (-20, 16):
        p.shape(move(rotate(spline([(-16, 10), (-20, -44), (0, -78), (20, -44), (16, 10)], n=8), a),
                     50, -186), BLUE, w=DW, shade=None)
    # feet tucked under
    for x in (-20, 48):
        p.line([(x, 138), (x - 14, 176)], LW, ORANGE)
    body = spline([(178, -56), (142, -156), (40, -200), (-80, -166), (-176, -60),
                   (-186, 46), (-104, 132), (22, 152), (136, 98), (182, 18)])
    p.shape(body, BLUE, inside=[(ellipse(86, 92, 140, 104), CREAM)])
    p.shape(spline([(150, -78), (214, -58), (236, -36), (206, -20), (150, -16)], n=8), YELLOW)
    p.fill(ellipse(76, -20, 30, 18), CHEEK)
    p.eye(104, -74, 21, blink=round(t * FRAMES) in (9, 10))
    w = wing(up, (-16, -8))
    p.shape(w, "8CC8EF")
    for q in (bezier((-100, -22), (-140, -20), (-178, -10)), bezier((-90, 14), (-120, 18), (-150, 18))):
        p.line(move(rotate(q, up), -16, -8), DW)
    p.T = None


def fish(p, t):
    """Clownfish swimming in place; tail wags, bubbles rise."""
    wag = wave(t, 2)
    # water, sand, weeds
    p.fill([(0, 0), (W, 0), (W, H), (0, H)], "E6F5FA")
    p.fill(ellipse(500, 1330, 1000, 260), SAND)
    p.fill(ellipse(1400, 1330, 620, 210), "F6ECD8")
    for x, ht, c in ((170, 420, "C2E8CF"), (250, 290, "D3EFD8"), (1450, 360, "C2E8CF"), (1370, 230, "D3EFD8")):
        mid = [(x + 9 * k * wave(t, 1, x / 1600 - k * 0.12), 1150 - ht * k / 5) for k in range(6)]
        p.fill(tube(spline(mid, closed=False, n=8), 46, 20), c)
    p.T = placed(740, 600 + 30 * wave(t), 1.45, 1.45, 4 * wave(t, 1, 0.25))
    tail = spline([(-160, -34), (-262, -150), (-338, -138), (-306, 0),
                   (-338, 138), (-262, 150), (-160, 34)])
    p.shape(rotate(scale(tail, 1 - 0.14 * abs(wag), 1, -170, 0), 16 * wag, -170, 0), "F7B04B")
    for y in (-1, 1):
        p.line(rotate([(-226, y * 38), (-282, y * 88)], 16 * wag, -170, 0), DW)
    p.shape(spline([(-116, -110), (-70, -206), (20, -232), (92, -196), (96, -116)]), "F7B04B")
    p.shape(spline([(-60, 118), (-34, 190), (40, 186), (56, 122)]), "F7B04B")
    body = spline([(252, 6), (214, -112), (70, -166), (-100, -136), (-198, -46),
                   (-198, 46), (-100, 136), (70, 166), (214, 118)])
    band = lambda x, w: spline([(x - w, -190), (x + w, -190), (x + w + 24, 0), (x + w, 190),
                                (x - w, 190), (x - w + 24, 0)])
    p.shape(body, ORANGE, inside=[(band(56, 34), WHITE), (band(-104, 26), WHITE)])
    for x, w, k in ((56, 34, 151), (-104, 26, 120)):
        for s in (-1, 1):
            top = k + (6 if (s > 0) == (x > 0) else -8) * (1 if x > 0 else -1.6)
            p.line(spline([(x + s * w, -top), (x + s * w + 22, 0), (x + s * w, top)], closed=False), DW)
    fin = rotate(spline([(-10, -24), (-78, -20), (-112, 22), (-70, 54), (-8, 30)]), 12 * wag)
    p.shape(move(fin, 34, 44), "F7B04B")
    p.fill(ellipse(168, 34, 28, 17), CHEEK)
    p.eye(172, -34, 25, blink=round(t * FRAMES) in (14, 15))
    p.line(ellipse(222, 26, 24, 20, 60, 170), DW)
    p.T = None
    for k, (bx, r) in enumerate(((1290, 30), (1210, 44), (1360, 58))):
        ph = (t + k / 3) % 1.0
        x, y = bx + 26 * wave(ph, 1, k * 0.3), 860 - 720 * ph
        p.shape(ellipse(x, y, r), "CDEBF7", w=DW, shade=None)
        p.fill(ellipse(x - r * 0.35, y - r * 0.35, r * 0.24), WHITE)


def flower(p, t):
    """In a pot, a sprout grows and opens into a smiling sunflower."""
    # in full bloom by the middle frame, which is the picture on the home card
    grow = ease(t / 0.32)
    bloom = ease((t - 0.28) / 0.22)
    late = max(0.0, t - 0.5) / 0.5
    sway = 7 * math.sin(2 * math.pi * late) * ease(late * 3)
    p.sun(270, 220, 105)
    p.puff(1330, 260, 1.1)
    p.fill(ellipse(800, 1190, 1150, 200), HILL)
    p.shadow(800, 1118, 270, "B4E2BD")
    root = (800, 860)
    height = 110 + 400 * grow
    top = (800 + sway * 5, root[1] - height)
    stem = spline([root, (800 - 26 * grow, root[1] - height * 0.5), top], closed=False, n=20)
    p.shape(tube(stem, 34, 26), LEAF, shade=None)
    for side, at, delay in ((-1, 0.30, 0.0), (1, 0.46, 0.15)):
        g = ease((grow - 0.25 - delay) / 0.4)
        if g <= 0:
            continue
        g = 0.4 + 0.75 * g
        x, y = stem[int(at * (len(stem) - 1))]
        place = lambda pts: move(rotate(scale(pts, g * side, g), side * -14 + sway * 0.5), x, y)
        p.shape(place(spline([(0, 0), (70, -58), (170, -62), (206, -40), (150, 14), (60, 24)], n=10)), GREEN)
        p.line(place([(34, -8), (150, -34)]), DW)
    # pot
    p.shape([(630, 880), (970, 880), (925, 1105), (905, 1120), (695, 1120), (675, 1105)], RED,
            inside=[([(600, 960), (1000, 960), (1000, 1010), (600, 1010)], "F6A08E")])
    p.shape(spline([(606, 838), (800, 832), (994, 838), (1000, 866), (994, 894), (800, 900),
                    (606, 894), (600, 866)], n=8), RED)
    hx, hy = top
    if bloom <= 0:
        k = 0.7 + 0.6 * grow
        bud = lambda pts: move(scale(pts, k), hx, hy)
        p.shape(bud(spline([(0, 20), (52, -20), (34, -84), (0, -120), (-34, -84), (-52, -20)])), YELLOW)
        p.shape(bud(spline([(0, 24), (56, -10), (48, -48), (22, -26), (0, -50), (-22, -26), (-48, -48),
                            (-56, -10)], n=8)), GREEN, w=DW, shade=None)
        return
    n = 10
    reach = lerp(70, 205, bloom)
    for ring in (0, 1):
        for i in range(ring, n, 2):
            petal = spline([(0, -40), (reach * 0.62, -58), (reach, -26), (reach * 1.05, 0),
                            (reach, 26), (reach * 0.62, 58), (0, 40)])
            p.shape(move(rotate(petal, i * 360 / n - 90 + tilt_of(sway)), hx, hy),
                    YELLOW if ring else "F6BC45", shade=(-5, -8))
    r = lerp(56, 116, bloom)
    p.shape(ellipse(hx, hy, r), "C98B57")
    if bloom > 0.4:
        p.T = placed(hx, hy, r / 116, r / 116, tilt_of(sway))
        p.face(0, -20, 42, 17, mouth=26, blink=t > 0.9)
        p.T = None


def tilt_of(sway):
    return sway * 1.4


def butterfly(p, t):
    """Butterfly fluttering along a gentle figure-eight over flowers."""
    p.sun(1360, 200, 95)
    p.puff(260, 240, 1.1)
    p.meadow(1010, 1070)
    for x, c in ((210, "F9D3DC"), (470, "FBE9B8"), (1180, "DDD2F2"), (1410, "F9D3DC")):
        p.line([(x, 1120), (x, 1050)], 9, "93CFA0")
        for k in range(5):
            a = math.radians(k * 72 - 90)
            p.fill(ellipse(x + 24 * math.cos(a), 1030 + 24 * math.sin(a), 19), c)
        p.fill(ellipse(x, 1030, 14), WHITE)
    cx, cy = 800 + 150 * wave(t), 560 + 60 * wave(t, 2)
    open_ = lerp(0.42, 1.0, 0.5 + 0.5 * math.cos(2 * math.pi * t * 2))
    p.T = placed(cx, cy, 1.55, 1.55, 7 * wave(t, 1, 0.25))
    upper = spline([(10, -34), (52, -150), (160, -214), (268, -196), (290, -110), (210, -22), (40, 12)])
    lower = spline([(12, 0), (140, 8), (222, 74), (206, 168), (112, 196), (34, 100)])
    for s in (-1, 1):
        w = lambda pts: [(s * x * open_, y) for x, y in pts]
        p.shape(w(lower), PINK, inside=[(w(ellipse(136, 104, 44, 42)), "FBD3DC")])
        p.shape(w(upper), PURPLE, inside=[(w(ellipse(188, -118, 58, 54)), YELLOW)])
        p.line(w(ellipse(188, -118, 58, 54)), DW)
        p.line(w(ellipse(136, 104, 44, 42)), DW)
    for s in (-1, 1):
        p.line(spline([(s * 14, -118), (s * 34, -190), (s * 82, -216)], closed=False), DW)
        p.shape(ellipse(s * 88, -218, 15), YELLOW, w=DW, shade=None)
    body = tube(spline([(0, -50), (0, 50), (0, 150)], closed=False, n=8), 62, 40)
    p.shape(body, YELLOW, inside=[([(-60, y), (60, y), (60, y + 28), (-60, y + 28)], "F2B24A")
                                  for y in (12, 66, 120)])
    p.shape(ellipse(0, -84, 64, 60), CREAM)
    p.face(0, -92, 25, 11, mouth=14, blink=round(t * FRAMES) in (6, 7))
    p.T = None


def bear_head(p, x, y, k, blink=False, fur="C99A6B"):
    """조물조물's bear, as a driver or an astronaut."""
    at = lambda pts: move(scale(pts, k), x, y)
    for s in (-1, 1):
        p.shape(at(ellipse(s * 62, -66, 32)), fur, w=DW, shade=None)
    p.shape(at(ellipse(0, 0, 100, 90)), fur, w=DW, shade=(-6, -9))
    p.fill(at(ellipse(0, 32, 46, 34)), CREAM)
    for s in (-1, 1):
        p.fill(at(ellipse(s * 66, 26, 19, 12)), CHEEK)
        if blink:
            p.line(at(ellipse(s * 38, -6, 13, 10, 200, 340)), DW * 0.8)
        else:
            p.eye(x + s * 38 * k, y - 8 * k, 13 * k)
    p.fill(at(ellipse(0, 16, 15, 11)), EYE)
    p.line(at(ellipse(0, 32, 14, 11, 20, 160)), DW * 0.7)


def car(p, t):
    """A bear drives a round little car; wheels roll, the road slides past."""
    ground, R = 1010, 118
    roll = 2 * math.pi * R
    f = round(t * FRAMES)
    p.sun(1350, 190, 95)
    p.puff(280, 210, 1.1)
    p.fill(ellipse(420, 1370, 1150, 520), HILL)
    p.fill(ellipse(1350, 1390, 900, 500), "DDF3E0")
    # trees slide by behind (one full page width per loop)
    for k, x0 in enumerate((180, 1000)):
        x = (x0 - t * 1800) % 1800 - 100
        p.fill([(x - 14, 780), (x + 14, 780), (x + 14, 960), (x - 14, 960)], "E8D5B5")
        p.fill(ellipse(x, 720, 88, 104), "BFE6C8" if k else "C9EBD0")
    p.fill([(0, ground - 60), (W, ground - 60), (W, H), (0, H)], "E4E2EC")
    x = -(t * roll) % (roll / 2) - roll / 2
    while x < W:
        p.fill(tube([(x, 1100), (x + 170, 1100)], 24), WHITE)
        x += roll / 2
    p.shadow(800, ground + 6, 560, "CFCBDD")
    # exhaust
    ph = (t * 2) % 1.0
    p.shape(cloud(190 - 60 * ph, 890 - 40 * ph, 34 + 26 * ph, 28 + 20 * ph, bumps=5, puff=0.2), WHITE, w=DW,
            shade=None)
    bob = 7 * wave(t, 4)
    p.T = placed(800, ground - R + bob, 1.32, 1.32, -1.0 * wave(t, 4, 0.25))
    # cabin, then the driver, then the shell in front
    roof = spline([(-262, -140), (-222, -290), (-120, -358), (60, -358), (152, -290), (206, -140)], n=12)
    p.shape(roof, "F28D7A")
    glass = spline([(-216, -146), (-188, -268), (-108, -318), (44, -318), (118, -268), (160, -146)], n=12)
    p.shape(glass, "DDF1FA", w=DW, shade=None)
    bear_head(p, 14, -214, 0.80, blink=f in (12, 13))
    p.line([(-104, -310), (-104, -140)], LW)
    p.shape(spline([(-392, -96), (-372, -146), (-200, -160), (160, -160), (330, -138), (396, -84),
                    (400, -10), (370, 26), (0, 30), (-370, 26), (-398, -20)], n=12), RED,
            inside=[([(-500, -52), (500, -52), (500, -18), (-500, -18)], CREAM)])
    p.line([(-104, -152), (-104, 18)], DW)
    p.line([(-62, -104), (-18, -104)], LW)
    p.shape(ellipse(348, -78, 32, 30), YELLOW, w=DW, shade=None)
    p.T = placed(800, ground - R)
    for wx in (-292, 292):
        p.shape(ellipse(wx, 0, R), "6B6B8A")
        p.shape(ellipse(wx, 0, 62), CREAM, w=DW, shade=None)
        for k in range(3):
            a = math.radians(360 * t + k * 120)
            p.line([(wx, 0), (wx + 40 * math.cos(a), 40 * math.sin(a))], DW)
    p.T = None


def rocket(p, t):
    """The bear's rocket rumbles on the pad, then blasts off to the moon."""
    f = round(t * FRAMES)
    pad = 940
    rumble = 1 - ease((t - 0.25) / 0.1)
    lift = ease((t - 0.25) / 0.75) ** 1.4 * 190
    shake = 6 * rumble * (1 if f % 2 else -1)
    p.fill([(0, 0), (W, 0), (W, H), (0, H)], "E9E6F7")
    p.fill(ellipse(1310, 250, 130), SUN)
    for x, y, r in ((1270, 220, 26), (1350, 290, 34), (1330, 190, 16)):
        p.fill(ellipse(x, y, r), "F5D78A")
    p.fill(ellipse(250, 330, 84), "F9D3DC")
    p.fill(rotate(ellipse(250, 330, 140, 22), -18, 250, 330), "D9C9F0")
    for i, (x, y, r) in enumerate(((470, 150, 26), (1110, 120, 22), (180, 640, 24), (1430, 640, 28), (330, 830, 18))):
        k = r * (0.75 + 0.25 * wave(t, 2, i * 0.37))
        p.fill([(x + (k if j % 2 == 0 else k * 0.36) * math.cos(math.radians(j * 45 - 90)),
                 y + (k if j % 2 == 0 else k * 0.36) * math.sin(math.radians(j * 45 - 90))) for j in range(8)],
               "F7D67A")
    p.fill(ellipse(800, 1290, 1150, 390), "D6D0EC")
    p.T = placed(800 + shake, pad - 206 - lift)
    fl = ease((t - 0.05) / 0.3) * (1 + 0.1 * wave(t, 5))
    if fl > 0.05:
        g = lambda pts: [(x, 196 + (y - 196) * fl) for x, y in pts]
        p.shape(g(spline([(-62, 190), (-78, 262), (-46, 334), (-22, 320), (0, 400), (22, 320), (46, 334),
                          (78, 262), (62, 190)], n=8)), ORANGE, shade=None)
        p.fill(g(spline([(-32, 196), (-34, 250), (0, 326), (34, 250), (32, 196)], n=8)), YELLOW)
    for s in (-1, 1):
        p.shape([(s * x, y) for x, y in
                 spline([(100, 0), (196, 84), (232, 196), (190, 204), (100, 150)], n=10)], BLUE)
    p.shape(spline([(-72, 166), (72, 166), (88, 206), (-88, 206)], n=4), "8D8BA8")
    body = spline([(0, -420), (92, -330), (150, -160), (150, 40), (104, 180), (-104, 180), (-150, 40),
                   (-150, -160), (-92, -330)], n=16)
    p.shape(body, WHITE, inside=[([(-200, -460), (200, -460), (200, -262), (-200, -262)], RED),
                                 ([(-200, 96), (200, 96), (200, 134), (-200, 134)], RED)])
    p.line(spline([(-118, -262), (0, -256), (118, -262)], closed=False), DW)
    p.shape(ellipse(0, -96, 118), YELLOW)
    p.shape(ellipse(0, -96, 94), "DDF1FA", w=DW, shade=None)
    bear_head(p, 0, -84, 0.74, blink=f in (4, 5))
    p.T = None
    # smoke billows at liftoff, then thins away
    k = ease(t / 0.45)
    if 0.05 < t < 0.85:
        for s in (-1, 1):
            for i, (ox, r) in enumerate(((120, 92), (290, 72))):
                rr = r * (0.4 + 0.8 * k) * (1 - ease((t - 0.6) / 0.25) * 0.6)
                p.shape(cloud(800 + s * (ox + 110 * k), pad + 30 - 24 * i, rr * 1.25, rr, bumps=6, puff=0.18,
                              phase=i + s), WHITE, w=DW)


def frog(p, t):
    """A frog leaps off its lily pad and lands again."""
    f = round(t * FRAMES)
    p.sun(1350, 200, 100)
    p.puff(270, 240, 1.1)
    p.fill([(0, 860), (W, 860), (W, H), (0, H)], "D5EEF7")
    for x, y, w in ((200, 950, 150), (1360, 930, 170), (340, 1130, 190), (1280, 1120, 150)):
        p.fill(ellipse(x, y, w, 9), WHITE)
    for x, ht in ((120, 330), (180, 250), (1490, 300)):
        p.line([(x, 900), (x + 8, 900 - ht)], 14, "BFE3C8")
        p.fill(ellipse(x + 8, 900 - ht, 20, 58), "E2C9A2")
    ground = 1010
    h, vel = hop(f, 4, 16, 290)
    reach = ease(min(1.0, h / 170))
    sy = {0: 0.88, 1: 0.84, 2: 0.86, 3: 0.95, 4: 1.06, 5: 1.04, 15: 1.03, 16: 0.90, 17: 0.84, 18: 0.88,
          19: 0.90}.get(f, 1.0)
    dip = 12 if f in (0, 1, 2, 17, 18, 19) else 0
    p.shape(ellipse(800, 1050 + dip, 440, 78), "8FD3A0")
    for a in (200, 250, 290, 340):
        p.line([(800 + 120 * math.cos(math.radians(a)), 1050 + dip + 22 * math.sin(math.radians(a))),
                (800 + 350 * math.cos(math.radians(a)), 1050 + dip + 60 * math.sin(math.radians(a)))], 8, "6FBE86")
    p.fill(ellipse(800, 1052 + dip, 240 * (1 - 0.35 * h / 290), 34), "6FBE86")
    p.T = placed(800, ground + 40 + dip - h, 1.18 / sy ** 0.6, 1.18 * sy)
    skin = "9ADB7E"
    for s in (-1, 1):
        hip = (s * 150, -110)
        knee = (s * lerp(262, 206, reach), lerp(-96, -20, reach))
        foot = (s * lerp(214, 178, reach), lerp(-24, 96, reach))
        p.shape(tube(spline([hip, knee, foot], closed=False, n=8), 108, 58), skin)
        p.shape(spline([(foot[0] + s * x, foot[1] + y) for x, y in
                        ((-50, 0), (-26, -22), (26, -22), (64, -10), (72, 14), (44, 10), (30, 26),
                         (6, 12), (-14, 26), (-34, 14))], n=6), "F7C35B", w=DW, shade=None)
    for s in (-1, 1):
        p.shape(ellipse(s * 116, -388, 78), skin)
    p.shape(spline([(0, -372), (164, -348), (250, -242), (222, -110), (124, -26), (0, -10), (-124, -26),
                    (-222, -110), (-250, -242), (-164, -348)], n=16), skin,
            inside=[(ellipse(0, -46, 150, 104), "EAF7D2")])
    for s in (-1, 1):
        p.fill(ellipse(s * 116, -392, 50), WHITE)
        p.line(ellipse(s * 116, -392, 50), DW)
        p.eye(s * 112, -388 - 8 * vel, 27, blink=False)
        p.fill(ellipse(s * 176, -226, 34, 20), CHEEK)
        p.fill(ellipse(s * 20, -292, 6), EYE)
        p.shape(rotate(ellipse(s * 92, -44, 50, 30), s * lerp(0, -30, reach), s * 92, -44), skin, w=DW)
    p.line(spline([(-112, -244), (-56, -204), (0, -194), (56, -204), (112, -244)], closed=False), DW)
    p.T = None


def pinwheel(p, t):
    """Four-color paper pinwheel, one full turn per loop."""
    cx, cy, R = 800, 480, 360
    p.sun(230, 210, 95)
    for x, y, s in ((1370, 250, 1.2), (250, 760, 1.1)):
        p.puff(x + 30 * wave(t), y, s)
    p.meadow(1010, 1080)
    p.shape(tube([(cx, cy), (cx + 4, 1130)], 40), WOOD)
    spin = 360 * t
    tones = ((RED, "F9B5A8"), (YELLOW, "FCE9A8"), (TEAL, "B5E5DA"), (PURPLE, "D9CCF2"))
    for i, (front, back) in enumerate(tones):
        at = lambda pts: move(rotate(pts, spin + i * 90), cx, cy)
        p.shape(at(spline([(0, 0), (R * 0.42, -20), (R * 0.94, -12), (R * 0.98, 20), (R * 0.72, 190),
                           (R * 0.56, 206), (R * 0.2, 110)], n=12)), front)
        p.shape(at(spline([(8, 14), (R * 0.42, 70), (R * 0.70, 186), (R * 0.56, 206), (R * 0.2, 110)], n=12)),
                back, w=DW, shade=None)
    p.shape(ellipse(cx, cy, 82), CREAM)
    p.T = placed(cx, cy)
    p.face(0, -12, 30, 13, mouth=19, blink=round(t * FRAMES) in (9, 10))
    p.T = None


PRESETS = [
    ("01_ball_2", ball),
    ("02_bunny_2", bunny),
    ("03_bird_2", bird),
    ("04_fish_2", fish),
    ("05_flower_2", flower),
    ("06_butterfly_2", butterfly),
    ("07_car_2", car),
    ("08_rocket_2", rocket),
    ("09_frog_2", frog),
    ("10_pinwheel_2", pinwheel),
]


def main():
    only = set(sys.argv[1:])
    root = os.path.abspath(OUT_ROOT)
    for name, fn in PRESETS:
        if only and name not in only:
            continue
        folder = os.path.join(root, name)
        shutil.rmtree(folder, ignore_errors=True)
        os.makedirs(folder)
        for f in range(FRAMES):
            pen = Pen()
            fn(pen, f / FRAMES)
            pen.result().save(os.path.join(folder, f"frame_{f:02d}.png"),
                              optimize=True)
        print(f"{name}: {FRAMES} frames")
    print(f"done → {root}")


if __name__ == "__main__":
    main()
