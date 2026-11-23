"""素材ライブラリ「共通」の仮素材を作るスクリプト（すべて自作の絵。再配布してよい）。
使い方: python tools/gen_library.py <ライブラリのフォルダ>
  → <ライブラリ>/共通/atlas.png（物の絵を1枚に詰めた画像＝アトラス）
     <ライブラリ>/共通/library.json（何がどこにあるか・物の性質）
     <ライブラリ>/共通/anims/boulder.png（転がる岩のコマ送り）
     <ライブラリ>/共通/sounds/（tools/gen_placeholder_sounds.py の音をコピーして置く）

物の性質（library.json の objects）
  name 名前 / category 分類 / atlas アトラスの中の場所 [x, y, 幅, 高さ] / foot 絵の中で土台の中心に来る点
  cells 占めるマス / anchor 土台の中心（マス単位） / passable 地面を歩いて通れるか
  height 上の面の高さ（高さの単位） / walkable 上に乗れるか（足場） / adjustable 置くときに高さを変えられるか
  block があるものは絵を持たず、高さに合わせてその場で箱の絵を作る（城壁・塔・階段・足場・橋）
"""
import json
import math
import os
import random
import sys

from PIL import Image, ImageDraw

HW, HH = 16, 8          # ひし形の半分の幅・高さ（ピクセル）
rnd = random.Random(5)


def C(h, a=255):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def shade(c, k):
    return (max(0, min(255, int(c[0] * k))), max(0, min(255, int(c[1] * k))), max(0, min(255, int(c[2] * k))), c[3])


class Canvas:
    """地図の座標（マス x, y, 高さ z（ピクセル））で描くための小さな道具"""

    def __init__(self, w_cells, h_cells, up_px, pad=2):
        self.wc, self.hc = w_cells, h_cells
        self.W = int((w_cells + h_cells) * HW) + pad * 2
        self.H = int((w_cells + h_cells) * HH + up_px) + pad * 2
        self.ox = h_cells * HW + pad
        self.oy = up_px + pad
        self.img = Image.new("RGBA", (self.W, self.H), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)

    def P(self, x, y, z=0.0):
        return (self.ox + (x - y) * HW, self.oy + (x + y) * HH - z)

    def poly(self, pts, fill, outline=None):
        self.d.polygon([self.P(*p) for p in pts], fill=fill, outline=outline)

    def box(self, x0, y0, x1, y1, z0, z1, top, left, right, outline=None):
        """箱（x0..x1, y0..y1 の土台、高さ z0..z1 ピクセル）"""
        self.poly([(x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1)], left, outline)
        self.poly([(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)], right, outline)
        self.poly([(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], top, outline)

    def foot(self, ax, ay):
        p = self.P(ax, ay, 0)
        return [int(round(p[0])), int(round(p[1]))]

    def speckle(self, color, n, seed, region=None):
        r = random.Random(seed)
        px = self.img.load()
        for _ in range(n):
            x, y = r.randrange(self.W), r.randrange(self.H)
            if px[x, y][3] > 0:
                px[x, y] = color

    def outline(self, col=(30, 22, 18, 255)):
        """絵のまわりに1ピクセルの縁を付ける（ドット絵らしく）"""
        src = self.img.copy()
        sp = src.load()
        px = self.img.load()
        for y in range(self.H):
            for x in range(self.W):
                if sp[x, y][3] > 0:
                    continue
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < self.W and 0 <= ny < self.H and sp[nx, ny][3] > 128:
                        px[x, y] = col
                        break


def cyl(cv, cx, cy, r, z0, z1, side, top, n=14):
    """円柱（樽・井戸・柱）。cx, cy はマスの中の中心"""
    pts_b = [(cx + math.cos(a) * r, cy + math.sin(a) * r) for a in [i * 2 * math.pi / n for i in range(n)]]
    # 側面：手前の半分を、縦の帯で描く
    for i in range(n):
        a = pts_b[i]
        b = pts_b[(i + 1) % n]
        ang = (i + 0.5) * 2 * math.pi / n
        k = 0.75 + 0.35 * math.cos(ang - 2.6)
        cv.poly([(a[0], a[1], z0), (b[0], b[1], z0), (b[0], b[1], z1), (a[0], a[1], z1)], shade(side, k))
    cv.poly([(p[0], p[1], z1) for p in pts_b], top)


# ---------------- 物の絵 ----------------
def obj_palisade():
    cv = Canvas(1, 1, 30)
    wood = C("#9a6a38")
    for i in range(6):
        t = (i + 0.5) / 6
        x, y = 0.15 + t * 0.7, 0.85 - 0.0
        cyl(cv, 0.15 + t * 0.7, 0.5, 0.075, 0, 24 + (i % 2) * 3, wood, shade(wood, 1.15), 8)
        cv.poly([(0.15 + t * 0.7 - 0.07, 0.5, 24 + (i % 2) * 3), (0.15 + t * 0.7 + 0.07, 0.5, 24 + (i % 2) * 3), (0.15 + t * 0.7, 0.5, 29 + (i % 2) * 3)], shade(wood, 1.2))
    cv.outline()
    return cv.img, cv.foot(0.5, 0.5), {"cells": [[0, 0]], "passable": False, "height": 12}


def obj_gate():
    cv = Canvas(1, 1, 44)
    wood, dark = C("#8a5a30"), C("#5a3a1c")
    for x in (0.08, 0.92):
        cv.box(x - 0.06, 0.44, x + 0.06, 0.56, 0, 38, shade(wood, 1.2), wood, shade(wood, 0.8))
    cv.box(0.02, 0.42, 0.98, 0.58, 34, 42, shade(wood, 1.25), shade(wood, 0.95), shade(wood, 0.75))
    # 開いた扉
    cv.poly([(0.14, 0.5, 0), (0.14, 0.15, 0), (0.14, 0.15, 30), (0.14, 0.5, 30)], dark)
    cv.poly([(0.86, 0.5, 0), (0.86, 0.85, 0), (0.86, 0.85, 30), (0.86, 0.5, 30)], shade(dark, 1.2))
    cv.outline()
    return cv.img, cv.foot(0.5, 0.5), {"cells": [[0, 0]], "passable": True}


def obj_house(w, h, wall, roof_h, wall_c, roof_c):
    cv = Canvas(w, h, wall + roof_h + 4)
    cv.box(0.05, 0.05, w - 0.05, h - 0.05, 0, wall, wall_c, shade(wall_c, 0.92), shade(wall_c, 0.75))
    # 窓と扉
    for i in range(w):
        cv.poly([(i + 0.35, h - 0.05, wall * 0.45), (i + 0.65, h - 0.05, wall * 0.45), (i + 0.65, h - 0.05, wall * 0.75), (i + 0.35, h - 0.05, wall * 0.75)], C("#3a4a63"))
    cv.poly([(w - 0.05, h - 0.75, 0), (w - 0.05, h - 0.35, 0), (w - 0.05, h - 0.35, wall * 0.7), (w - 0.05, h - 0.75, wall * 0.7)], C("#5a3a1c"))
    # 切妻屋根（棟は x の向き）
    m = h / 2
    e = 0.12
    cv.poly([(-e, -e, wall), (w + e, -e, wall), (w + e, m, wall + roof_h), (-e, m, wall + roof_h)], shade(roof_c, 0.85))
    cv.poly([(-e, m, wall + roof_h), (w + e, m, wall + roof_h), (w + e, h + e, wall), (-e, h + e, wall)], roof_c)
    cv.poly([(w + e, -e, wall), (w + e, h + e, wall), (w + e, m, wall + roof_h)], shade(wall_c, 0.7))
    cv.speckle(shade(roof_c, 0.7), 18 * w * h, w * 7 + h)
    cv.outline()
    cells = [[x, y] for y in range(h) for x in range(w)]
    return cv.img, cv.foot(w / 2, h / 2), {"cells": cells, "anchor": [w / 2, h / 2], "passable": False, "height": wall}


def obj_tent(col):
    cv = Canvas(1, 1, 26)
    c = C(col)
    cv.poly([(0.1, 0.1, 0), (0.9, 0.1, 0), (0.5, 0.5, 22)], shade(c, 0.8))
    cv.poly([(0.9, 0.1, 0), (0.9, 0.9, 0), (0.5, 0.5, 22)], shade(c, 0.7))
    cv.poly([(0.1, 0.9, 0), (0.9, 0.9, 0), (0.5, 0.5, 22)], c)
    cv.poly([(0.1, 0.1, 0), (0.1, 0.9, 0), (0.5, 0.5, 22)], shade(c, 1.1))
    cv.poly([(0.42, 0.9, 0), (0.58, 0.9, 0), (0.5, 0.7, 10)], C("#2a1e16"))
    cv.outline()
    return cv.img, cv.foot(0.5, 0.5), {"cells": [[0, 0]], "passable": False, "height": 10}


def obj_barrel():
    cv = Canvas(1, 1, 16)
    cyl(cv, 0.5, 0.5, 0.18, 0, 11, C("#9a6236"), C("#b88050"))
    cv.poly([(0.32, 0.5, 4), (0.68, 0.5, 4), (0.68, 0.5, 5), (0.32, 0.5, 5)], C("#4a3a30"))
    cv.outline()
    return cv.img, cv.foot(0.5, 0.5), {"cells": [[0, 0]], "passable": True}


def obj_crates():
    cv = Canvas(1, 1, 22)
    w = C("#b8894e")
    cv.box(0.15, 0.4, 0.55, 0.8, 0, 9, shade(w, 1.15), w, shade(w, 0.8), C("#5a3d20"))
    cv.box(0.5, 0.2, 0.85, 0.55, 0, 8, shade(w, 1.15), w, shade(w, 0.8), C("#5a3d20"))
    cv.box(0.3, 0.3, 0.6, 0.6, 9, 16, shade(w, 1.15), w, shade(w, 0.8), C("#5a3d20"))
    cv.outline()
    return cv.img, cv.foot(0.5, 0.5), {"cells": [[0, 0]], "passable": True}


def obj_haystack():
    cv = Canvas(1, 1, 18)
    y = C("#d8b850")
    for i, r in enumerate((0.32, 0.26, 0.17)):
        cyl(cv, 0.5, 0.5, r, i * 5, i * 5 + 6, y, shade(y, 1.1))
    cv.speckle(C("#a88a30"), 30, 3)
    cv.outline()
    return cv.img, cv.foot(0.5, 0.5), {"cells": [[0, 0]], "passable": True}


def obj_well():
    cv = Canvas(1, 1, 30)
    st = C("#a8a49a")
    cyl(cv, 0.5, 0.5, 0.3, 0, 8, st, C("#3a5a7a"))
    for x in (0.25, 0.75):
        cv.box(x - 0.04, 0.48, x + 0.04, 0.52, 8, 24, C("#8a5a30"), C("#6a4422"), C("#5a3a1c"))
    cv.poly([(0.18, 0.5, 22), (0.82, 0.5, 22), (0.82, 0.5, 26), (0.18, 0.5, 26)], C("#b05a3a"))
    cv.outline()
    return cv.img, cv.foot(0.5, 0.5), {"cells": [[0, 0]], "passable": False, "height": 8}


def obj_torch():
    cv = Canvas(1, 1, 30)
    cv.box(0.47, 0.47, 0.53, 0.53, 0, 18, C("#7a5030"), C("#5a3a1c"), C("#4a2e16"))
    cv.poly([(0.44, 0.5, 18), (0.56, 0.5, 18), (0.5, 0.5, 28)], C("#ffb030"))
    cv.poly([(0.47, 0.5, 18), (0.53, 0.5, 18), (0.5, 0.5, 24)], C("#fff0a0"))
    cv.outline()
    return cv.img, cv.foot(0.5, 0.5), {"cells": [[0, 0]], "passable": True}


def obj_flag(col):
    cv = Canvas(1, 1, 40)
    cv.box(0.48, 0.48, 0.52, 0.52, 0, 34, C("#d0c8b8"), C("#a09888"), C("#807868"))
    c = C(col)
    cv.poly([(0.5, 0.5, 33), (0.5, 0.1, 31), (0.5, 0.15, 23), (0.5, 0.5, 25)], c)
    cv.poly([(0.5, 0.3, 30), (0.5, 0.22, 29), (0.5, 0.25, 26)], shade(c, 1.4))
    cv.outline()
    return cv.img, cv.foot(0.5, 0.5), {"cells": [[0, 0]], "passable": True}


def obj_statue():
    cv = Canvas(1, 1, 44)
    st = C("#c8c4ba")
    cv.box(0.2, 0.2, 0.8, 0.8, 0, 8, shade(st, 1.1), st, shade(st, 0.78))
    cyl(cv, 0.5, 0.5, 0.12, 8, 30, st, shade(st, 1.1))
    cyl(cv, 0.5, 0.5, 0.09, 30, 38, st, shade(st, 1.15))
    cv.outline()
    return cv.img, cv.foot(0.5, 0.5), {"cells": [[0, 0]], "passable": False, "height": 8}


def obj_cannon():
    cv = Canvas(1, 1, 20)
    wood, iron = C("#7a5030"), C("#4a4c52")
    cv.box(0.3, 0.35, 0.7, 0.65, 2, 7, shade(wood, 1.15), wood, shade(wood, 0.8))
    cyl(cv, 0.32, 0.5, 0.09, 2, 4, C("#3a2a1a"), C("#5a4a3a"), 8)
    cyl(cv, 0.68, 0.5, 0.09, 2, 4, C("#3a2a1a"), C("#5a4a3a"), 8)
    # 砲身（手前右へ向く）
    cv.poly([(0.4, 0.45, 9), (0.95, 0.4, 12), (0.95, 0.6, 12), (0.4, 0.55, 9)], shade(iron, 1.2))
    cv.poly([(0.4, 0.55, 9), (0.95, 0.6, 12), (0.95, 0.6, 7), (0.4, 0.55, 5)], iron)
    cv.outline()
    return cv.img, cv.foot(0.5, 0.5), {"cells": [[0, 0]], "passable": True}


def obj_cart():
    cv = Canvas(1, 1, 22)
    w = C("#a8743e")
    cv.box(0.15, 0.3, 0.85, 0.7, 5, 12, shade(w, 1.15), w, shade(w, 0.78))
    for x in (0.25, 0.75):
        cyl(cv, x, 0.72, 0.13, 0, 1.5, C("#4a3020"), C("#6a4a30"), 10)
    cv.outline()
    return cv.img, cv.foot(0.5, 0.5), {"cells": [[0, 0]], "passable": False, "height": 8}


def obj_campfire():
    cv = Canvas(1, 1, 16)
    for a in range(5):
        ang = a * 2 * math.pi / 5
        cv.box(0.5 + math.cos(ang) * 0.22 - 0.05, 0.5 + math.sin(ang) * 0.22 - 0.05, 0.5 + math.cos(ang) * 0.22 + 0.05, 0.5 + math.sin(ang) * 0.22 + 0.05, 0, 3, C("#9a968c"), C("#7a766c"), C("#5a564c"))
    cv.poly([(0.38, 0.5, 0), (0.62, 0.5, 0), (0.5, 0.5, 12)], C("#ff8a20"))
    cv.poly([(0.44, 0.5, 0), (0.56, 0.5, 0), (0.5, 0.5, 7)], C("#ffe080"))
    cv.outline()
    return cv.img, cv.foot(0.5, 0.5), {"cells": [[0, 0]], "passable": True}


def obj_rock_big():
    cv = Canvas(1, 1, 22)
    st = C("#8e8a82")
    cv.poly([(0.1, 0.5, 0), (0.5, 0.1, 0), (0.9, 0.5, 0), (0.5, 0.9, 0), (0.45, 0.6, 16), (0.3, 0.45, 18)], shade(st, 0.85))
    cv.poly([(0.5, 0.9, 0), (0.9, 0.5, 0), (0.6, 0.4, 14), (0.45, 0.6, 16)], shade(st, 0.7))
    cv.poly([(0.3, 0.45, 18), (0.45, 0.6, 16), (0.6, 0.4, 14), (0.5, 0.25, 15)], shade(st, 1.15))
    cv.outline()
    return cv.img, cv.foot(0.5, 0.5), {"cells": [[0, 0]], "passable": False, "height": 8}


def obj_pillar():
    cv = Canvas(1, 1, 46)
    st = C("#d8d2c4")
    cv.box(0.25, 0.25, 0.75, 0.75, 0, 5, shade(st, 1.1), st, shade(st, 0.78))
    cyl(cv, 0.5, 0.5, 0.15, 5, 34, st, shade(st, 1.1))
    cv.poly([(0.4, 0.45, 34), (0.6, 0.45, 34), (0.62, 0.5, 40), (0.38, 0.55, 37)], shade(st, 0.9))
    cv.outline()
    return cv.img, cv.foot(0.5, 0.5), {"cells": [[0, 0]], "passable": False, "height": 5}


def obj_tree_dead():
    cv = Canvas(1, 1, 40)
    br = C("#6a5442")
    cv.box(0.46, 0.46, 0.54, 0.54, 0, 26, br, shade(br, 0.9), shade(br, 0.7))
    for (a, z, l) in ((0.4, 16, 0.3), (2.4, 20, 0.28), (4.0, 24, 0.22), (5.4, 13, 0.25)):
        ex, ey = 0.5 + math.cos(a) * l, 0.5 + math.sin(a) * l
        cv.d.line([cv.P(0.5, 0.5, z), cv.P(ex, ey, z + 8)], fill=br, width=2)
    cv.outline()
    return cv.img, cv.foot(0.5, 0.5), {"cells": [[0, 0]], "passable": True}


def obj_bush():
    cv = Canvas(1, 1, 14)
    g = C("#4f8a3a")
    for (x, y, r) in ((0.4, 0.55, 0.2), (0.62, 0.48, 0.18), (0.5, 0.4, 0.16)):
        cyl(cv, x, y, r, 0, 6, g, shade(g, 1.15), 10)
    cv.speckle(C("#7ab858"), 14, 9)
    cv.outline()
    return cv.img, cv.foot(0.5, 0.5), {"cells": [[0, 0]], "passable": True}


def obj_sign():
    cv = Canvas(1, 1, 26)
    w = C("#a8743e")
    cv.box(0.48, 0.48, 0.52, 0.52, 0, 18, w, shade(w, 0.85), shade(w, 0.7))
    cv.poly([(0.5, 0.25, 14), (0.5, 0.75, 14), (0.5, 0.75, 22), (0.5, 0.25, 22)], shade(w, 1.1))
    cv.outline()
    return cv.img, cv.foot(0.5, 0.5), {"cells": [[0, 0]], "passable": True}


def obj_world_tree():
    """世界樹（3×3 マスの巨大な木）"""
    cv = Canvas(3, 3, 150)
    bark = C("#7a5a3c")
    # 根
    for a in range(7):
        ang = a * 2 * math.pi / 7 + 0.3
        cv.d.line([cv.P(1.5, 1.5, 4), cv.P(1.5 + math.cos(ang) * 1.3, 1.5 + math.sin(ang) * 1.3, 0)], fill=shade(bark, 0.8), width=4)
    cyl(cv, 1.5, 1.5, 0.55, 0, 70, bark, shade(bark, 1.1), 18)
    cyl(cv, 1.5, 1.5, 0.42, 70, 95, bark, shade(bark, 1.1), 16)
    r = random.Random(42)
    greens = [C("#2f6b2a"), C("#3f8a36"), C("#55a845"), C("#79c25e")]
    blobs = []
    for i in range(70):
        ang = r.random() * 2 * math.pi
        rad = r.random() ** 0.6 * 1.6
        z = 85 + r.random() * 55 - rad * 12
        blobs.append((1.5 + math.cos(ang) * rad, 1.5 + math.sin(ang) * rad, z, 9 + r.random() * 10))
    blobs.sort(key=lambda b: (b[0] + b[1]) * 8 - b[2] * 0.2)
    for (x, y, z, rr) in blobs:
        px, py = cv.P(x, y, z)
        k = min(3, max(0, int((z - 80) / 18) + (1 if x < 1.5 else 0)))
        cv.d.ellipse([px - rr, py - rr * 0.8, px + rr, py + rr * 0.8], fill=greens[k])
    cv.speckle(C("#a8e08a"), 120, 7)
    cv.speckle(C("#f0f8c0"), 25, 8)
    cv.outline()
    return cv.img, cv.foot(1.5, 1.5), {"cells": [[x, y] for y in range(3) for x in range(3)], "anchor": [1.5, 1.5], "passable": False}


def obj_snowman():
    cv = Canvas(1, 1, 30)
    w = C("#eef3fb")
    cyl(cv, 0.5, 0.5, 0.26, 0, 9, w, shade(w, 1.02), 14)
    cv.poly([(0.24, 0.5, 9), (0.76, 0.5, 9), (0.66, 0.5, 13), (0.34, 0.5, 13)], w)
    cyl(cv, 0.5, 0.5, 0.17, 12, 20, w, shade(w, 1.02), 12)
    cv.box(0.38, 0.4, 0.62, 0.6, 21, 27, C("#2a2a30"), C("#1a1a20"), C("#101014"))
    px, py = cv.P(0.5, 0.62, 17)
    cv.d.point([(px - 2, py - 1), (px + 2, py - 1)], fill=C("#101014"))
    cv.d.point([(px, py + 1)], fill=C("#ff8a30"))
    cv.outline((90, 100, 120, 255))
    return cv.img, cv.foot(0.5, 0.5), {"cells": [[0, 0]], "passable": False}


def obj_tree(kind, seed):
    """丸い木・針葉樹（gen_placeholder_tiles の木を使う）"""
    import gen_placeholder_tiles as g
    img = g.tree_round(seed) if kind == "round" else g.tree_pine(seed)
    return img, [img.width // 2, img.height - 3], {"cells": [[0, 0]], "passable": True}


# 高さに合わせてその場で作る箱の物（城壁・塔・階段・足場・橋）
BLOCKS = {
    "wall_stone": {"name": "石の城壁", "category": "城", "height": 18, "adjustable": True, "walkable": True,
                   "block": {"top": "#b8b2a6", "side": "#9a948a", "pattern": "brick", "crenel": True}},
    "wall_tower": {"name": "石の塔", "category": "城", "height": 28, "adjustable": True, "walkable": True,
                   "block": {"top": "#c4beb2", "side": "#a49e92", "pattern": "brick", "crenel": True, "inset": 0.0}},
    "stairs_stone": {"name": "石の階段", "category": "城", "height": 6, "adjustable": True, "walkable": True, "directional": True,
                     "block": {"top": "#c8c2b6", "side": "#9a948a", "pattern": "steps"}},
    "platform_wood": {"name": "木の足場", "category": "城", "height": 12, "adjustable": True, "walkable": True,
                      "block": {"top": "#b8894e", "side": "#7a5530", "pattern": "planks", "legs": True}},
    "bridge_wood": {"name": "木の橋", "category": "道", "height": 2, "adjustable": True, "walkable": True,
                    "block": {"top": "#a8743e", "side": "#6a4422", "pattern": "planks"}},
    "block_dirt": {"name": "土の盛り土", "category": "地形", "height": 6, "adjustable": True, "walkable": True,
                   "block": {"top": "#8a6a44", "side": "#6a4e30", "pattern": "plain"}},
}


def pack(items, width=512):
    """棚の詰め方：高さの高い順に左から並べ、はみ出たら次の段へ"""
    order = sorted(range(len(items)), key=lambda i: -items[i].height)
    x = y = row_h = 0
    pos = [None] * len(items)
    for i in order:
        im = items[i]
        if x + im.width > width:
            x = 0
            y += row_h + 1
            row_h = 0
        pos[i] = (x, y)
        x += im.width + 1
        row_h = max(row_h, im.height)
    total_h = y + row_h
    sheet = Image.new("RGBA", (width, total_h), (0, 0, 0, 0))
    for i, im in enumerate(items):
        sheet.paste(im, pos[i])
    return sheet, pos


def boulder_sheet():
    n, sz = 8, 24
    img = Image.new("RGBA", (sz * n, sz), (0, 0, 0, 0))
    px = img.load()
    base = (125, 110, 96)
    for f in range(n):
        ang = f / n * 2 * math.pi
        for y in range(sz):
            for x in range(sz):
                fx, fy = x + 0.5 - sz / 2, y + 0.5 - sz / 2
                d = math.hypot(fx, fy) / (sz / 2 - 1)
                bump = 0.08 * math.sin(math.atan2(fy, fx) * 5 + 1.3)
                if d > 0.95 + bump:
                    continue
                rx = fx * math.cos(ang) - fy * math.sin(ang)
                ry = fx * math.sin(ang) + fy * math.cos(ang)
                spot = math.sin(rx * 0.9) * math.cos(ry * 0.7) + math.sin((rx + ry) * 0.5)
                light = max(0.0, min(1.0, 0.5 - (fx + fy) / (sz * 1.2)))
                c = tuple(int(v + (255 - v) * light * 0.35) for v in base)
                if spot > 0.9:
                    c = tuple(int(v * 0.75) for v in c)
                if d > 0.82 + bump:
                    c = tuple(int(v * 0.5) for v in base)
                px[f * sz + x, y] = c + (255,)
    return img


def main(lib):
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    out = os.path.join(lib, "共通")
    os.makedirs(os.path.join(out, "anims"), exist_ok=True)
    os.makedirs(os.path.join(out, "sounds"), exist_ok=True)
    sprites = [
        ("wall_wood", "木の柵", "城", obj_palisade),
        ("gate_wood", "木の門", "城", obj_gate),
        ("house", "家", "町", lambda: obj_house(2, 2, 16, 14, C("#efe2c6"), C("#c4583e"))),
        ("house_small", "小さな家", "町", lambda: obj_house(1, 1, 12, 9, C("#e8dcc0"), C("#5a7aa8"))),
        ("house_long", "長い家", "町", lambda: obj_house(2, 1, 13, 10, C("#ddd0b0"), C("#7a8a4a"))),
        ("tent_blue", "青い天幕", "陣", lambda: obj_tent("#5a7ac8")),
        ("tent_red", "赤い天幕", "陣", lambda: obj_tent("#c85a5a")),
        ("barrel", "樽", "小物", obj_barrel),
        ("crates", "木箱", "小物", obj_crates),
        ("haystack", "干し草", "小物", obj_haystack),
        ("well", "井戸", "町", obj_well),
        ("torch", "松明", "小物", obj_torch),
        ("flag_blue", "青い旗", "陣", lambda: obj_flag("#3a6ad8")),
        ("flag_red", "赤い旗", "陣", lambda: obj_flag("#d83a3a")),
        ("statue", "石像", "町", obj_statue),
        ("cannon", "大砲（飾り）", "陣", obj_cannon),
        ("cart", "荷車", "小物", obj_cart),
        ("campfire", "たき火", "陣", obj_campfire),
        ("rock_big", "大きな岩", "自然", obj_rock_big),
        ("pillar", "石の柱", "遺跡", obj_pillar),
        ("tree_round", "丸い木", "自然", lambda: obj_tree("round", 1)),
        ("tree_round2", "丸い木（大）", "自然", lambda: obj_tree("round", 7)),
        ("tree_pine", "針葉樹", "自然", lambda: obj_tree("pine", 3)),
        ("tree_dead", "枯れ木", "自然", obj_tree_dead),
        ("bush", "茂み", "自然", obj_bush),
        ("sign", "立て札", "小物", obj_sign),
        ("world_tree", "世界樹", "自然", obj_world_tree),
        ("snowman", "雪だるま", "小物", obj_snowman),
    ]
    imgs, metas = [], []
    for sid, name, cat, fn in sprites:
        img, foot, extra = fn()
        imgs.append(img)
        metas.append((sid, name, cat, foot, extra))
    sheet, pos = pack(imgs)
    sheet.save(os.path.join(out, "atlas.png"))
    objects = {}
    for (sid, name, cat, foot, extra), im, p in zip(metas, imgs, pos):
        d = {"name": name, "category": cat, "atlas": [p[0], p[1], im.width, im.height], "foot": foot}
        d.update(extra)
        objects[sid] = d
    for sid, d in BLOCKS.items():
        objects[sid] = dict(d, cells=[[0, 0]], passable=False)
    # 体力（壊れる物）。burnable = 燃える、siege_target = 敵が自分から狙う、broken = 壊れた後の性質
    RUBBLE = {"passable": True, "walkable": True, "height": 3}
    CHARRED = {"passable": True, "walkable": False, "height": 0}
    hp = {
        "wall_stone": (1200, 6, False, False, RUBBLE), "wall_tower": (2000, 8, False, False, dict(RUBBLE, height=4)),
        "platform_wood": (300, 2, True, False, CHARRED), "wall_wood": (300, 3, True, False, CHARRED),
        "gate_wood": (700, 4, True, True, CHARRED),
        "house": (500, 3, True, False, CHARRED), "house_small": (300, 3, True, False, CHARRED), "house_long": (400, 3, True, False, CHARRED),
        "tent_blue": (120, 1, True, False, CHARRED), "tent_red": (120, 1, True, False, CHARRED),
        "barrel": (40, 0, True, False, CHARRED), "crates": (40, 0, True, False, CHARRED), "haystack": (30, 0, True, False, CHARRED),
        "cart": (80, 1, True, False, CHARRED), "statue": (600, 6, False, False, CHARRED), "pillar": (500, 6, False, False, CHARRED),
        "world_tree": (5000, 4, True, False, {"passable": False, "walkable": False, "height": 0}),
        "snowman": (60, 0, False, False, CHARRED),
    }
    for sid, (h, arm, burn, siege, broken) in hp.items():
        o = objects[sid]
        o["hp"] = h
        o["armor"] = arm
        if burn:
            o["burnable"] = True
        if siege:
            o["siege_target"] = True
        o["broken"] = broken
    objects["snowman"]["rubble_color"] = "#eef3fb"
    boulder_sheet().save(os.path.join(out, "anims", "boulder.png"))
    lib_json = {
        "format": "vahren-library", "version": 1, "world": "共通",
        "comment": "素材ライブラリ。atlas.png に物の絵を詰めてある。block の物は高さに合わせてその場で絵を作る",
        "atlas": "atlas.png",
        "objects": objects,
        "anims": {"boulder": {"name": "転がる岩", "image": "anims/boulder.png", "frames": 8, "fps": 14, "foot": [12, 22]}},
        "sounds": {},
    }
    snd = os.path.join(out, "sounds")
    for f in sorted(os.listdir(snd)) if os.path.isdir(snd) else []:
        if f.endswith((".wav", ".ogg")):
            lib_json["sounds"][os.path.splitext(f)[0]] = {"name": os.path.splitext(f)[0], "file": "sounds/" + f}
    with open(os.path.join(out, "library.json"), "w", encoding="utf-8") as fp:
        fp.write("{\n")
        keys = list(lib_json.keys())
        for i, k in enumerate(keys):
            end = ",\n" if i < len(keys) - 1 else "\n"
            v = lib_json[k]
            if isinstance(v, dict) and k in ("objects", "anims", "sounds"):
                rows = [' "%s": %s' % (kk, json.dumps(vv, ensure_ascii=False)) for kk, vv in v.items()]
                fp.write(' "%s": {\n ' % k + ",\n ".join(rows) + "\n }" + end)
            else:
                fp.write(' "%s": %s' % (k, json.dumps(v, ensure_ascii=False)) + end)
        fp.write("}\n")
    print("ok", out, "物", len(objects), "アトラス", sheet.size)


if __name__ == "__main__":
    main(sys.argv[1])
