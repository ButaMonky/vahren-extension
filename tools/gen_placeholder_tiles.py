"""試作用の仮のタイル素材を作るスクリプト（自作・自由に使ってよい素材）。

使い方: python tools/gen_placeholder_tiles.py <出力先フォルダ> [--iso]
（--iso を付けるとクォータービュー用のひし形素材を作る。--iso --step 12 のように段の高さも選べる。説明は下の「クォータービュー」の所）

作るもの
- tiles/<地形>.png : 16枚形式（デュアルグリッド）のオートタイル。64x64（16px × 4×4）
    並べ方：番号 = 左上×1 + 右上×2 + 左下×4 + 右下×8 を、左上から横に 0,1,2,3 / 4,5,6,7 ...
    各タイルは「4つのマスの角が集まる点」を中心に描き、番号のビットが立っている角の
    マスがその地形になる。
- tiles/cliff.png     : 崖の面 64x16（単独・左端・中・右端）
- tiles/stairs.png    : 階段 16x16
- tiles/waterfall.png : 滝 4コマ 64x16
- deco/*.png          : 飾り（木・針葉樹・岩・花・草）
"""
import math
import os
import random
import sys

from PIL import Image

T = 16
rng = random.Random(20261123)


def hexc(s, a=255):
    s = s.lstrip("#")
    return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16), a)


# ---- 地形ごとの色（明るい・中・暗い・縁） ----
PAL = {
    "grass": ["#7cc75a", "#5fae46", "#4a9238", "#2f6b2a"],
    "dirt": ["#e2b47a", "#cf9b5f", "#b5814a", "#7d5532"],
    "rock": ["#a7a39c", "#8f8a83", "#77736d", "#4e4a46"],
    "water": ["#5ec8e8", "#3fa7d6", "#2f86c2", "#1f5e96"],
    "magma": ["#ffd25a", "#ff8a2a", "#d8461e", "#5a1a10"],
    "poison": ["#c79bff", "#8f5ad8", "#6a3aa8", "#2e1a4a"],
    "shallow": ["#a8eef2", "#7fd6e6", "#5fbcd6", "#3f8fb0"],
    "marsh": ["#7f9a52", "#62803f", "#4c6532", "#2f4022"],
    "sand": ["#f6e3a8", "#ead08a", "#d6b86e", "#a88a4a"],
    "snow": ["#ffffff", "#eef4fb", "#d6e2f0", "#9fb2c8"],
}


def noise2(x, y, seed):
    h = (x * 374761393 + y * 668265263 + seed * 2147483647) & 0xFFFFFFFF
    h = (h ^ (h >> 13)) * 1274126177 & 0xFFFFFFFF
    return (h ^ (h >> 16)) / 0xFFFFFFFF


def base_texture(kind, size=64):
    """地形の模様（つなぎ目が目立たないように 16px ごとに繰り返す）"""
    img = Image.new("RGBA", (size, size))
    p = [hexc(c) for c in PAL[kind]]
    for y in range(size):
        for x in range(size):
            tx, ty = x % T, y % T
            n = noise2(tx, ty, {"grass": 11, "dirt": 23, "rock": 37, "water": 41}[kind])
            if kind == "grass":
                c = p[1]
                if n > 0.86:
                    c = p[0]
                elif n < 0.10:
                    c = p[2]
            elif kind == "dirt":
                c = p[1]
                if n > 0.9:
                    c = p[0]
                elif n < 0.12:
                    c = p[2]
            elif kind == "rock":
                c = p[1]
                if (tx + ty * 3) % 7 == 0 and n > 0.4:
                    c = p[2]
                elif n > 0.88:
                    c = p[0]
            else:  # water
                c = p[1]
                wave = (ty + int(2 * math.sin(tx / 2.5))) % 8
                if wave == 0 and n > 0.3:
                    c = p[0]
                elif n < 0.08:
                    c = p[2]
            img.putpixel((x, y), c)
    return img


def corner_mask(bits):
    """16x16 のどこがこの地形か。タイルの四隅＝4つのマスの中心。双一次補間でなめらかにする"""
    tl, tr, bl, br = bits & 1, (bits >> 1) & 1, (bits >> 2) & 1, (bits >> 3) & 1
    m = [[False] * T for _ in range(T)]
    for y in range(T):
        for x in range(T):
            u = (x + 0.5) / T
            v = (y + 0.5) / T
            f = tl * (1 - u) * (1 - v) + tr * u * (1 - v) + bl * (1 - u) * v + br * u * v
            j = (noise2(x, y, 77) - 0.5) * 0.12
            m[y][x] = f + j > 0.5
    return m


def dual_sheet(kind, rim_outside=None):
    tex = base_texture(kind, T)
    p = [hexc(c) for c in PAL[kind]]
    sheet = Image.new("RGBA", (T * 4, T * 4), (0, 0, 0, 0))
    for bits in range(16):
        tile = Image.new("RGBA", (T, T), (0, 0, 0, 0))
        if bits == 0:
            pass
        else:
            m = corner_mask(bits)
            for y in range(T):
                for x in range(T):
                    inside = m[y][x]
                    if inside:
                        edge = any(
                            0 <= x + dx < T and 0 <= y + dy < T and not m[y + dy][x + dx]
                            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
                        )
                        if edge:
                            tile.putpixel((x, y), p[3])
                        else:
                            near = any(
                                0 <= x + dx < T and 0 <= y + dy < T and not m[y + dy][x + dx]
                                for dx, dy in ((2, 0), (-2, 0), (0, 2), (0, -2), (1, 1), (-1, -1))
                            )
                            c = tex.getpixel((x, y))
                            tile.putpixel((x, y), p[2] if near and kind != "water" and y % 2 == 0 else c)
                    elif rim_outside:
                        touch = any(
                            0 <= x + dx < T and 0 <= y + dy < T and m[y + dy][x + dx]
                            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
                        )
                        if touch:
                            tile.putpixel((x, y), rim_outside)
        sheet.paste(tile, ((bits % 4) * T, (bits // 4) * T))
    return sheet


def cliff_sheet():
    """崖の面：単独・左端・中・右端。土の地層の縞と、上の縁の明るい線"""
    base = [hexc(c) for c in ["#c08a55", "#a0703f", "#7f5530", "#5a3a20"]]
    img = Image.new("RGBA", (T * 4, T), (0, 0, 0, 0))
    for k in range(4):
        left = k in (0, 1)
        right = k in (0, 3)
        for y in range(T):
            for x in range(T):
                c = base[1]
                if y in (5, 11):
                    c = base[2]
                if (x + (y // 6) * 3) % 6 == 0:
                    c = base[2]
                if y == 0:
                    c = base[0]
                if y == T - 1:
                    c = base[3]
                if left and x == 0 or right and x == T - 1:
                    c = base[3]
                elif left and x == 1 or right and x == T - 2:
                    c = base[2]
                img.putpixel((k * T + x, y), c)
    return img


def stairs_tile():
    st = [hexc(c) for c in ["#d9d2c3", "#b8b0a0", "#8a8273", "#5d564b"]]
    img = Image.new("RGBA", (T, T))
    for y in range(T):
        for x in range(T):
            step = y % 4
            c = st[0] if step == 0 else st[1] if step == 1 else st[2]
            if step == 3:
                c = st[3]
            if x in (0, T - 1):
                c = st[3]
            img.putpixel((x, y), c)
    return img


def waterfall_sheet(frames=4):
    w = [hexc(c) for c in PAL["water"]]
    white = hexc("#e8fbff")
    img = Image.new("RGBA", (T * frames, T))
    for f in range(frames):
        for y in range(T):
            for x in range(T):
                n = noise2(x, (y - f * 4) % T, 5)
                c = w[1]
                if (x * 3 + (y - f * 4) // 2) % 5 == 0:
                    c = w[0]
                if n > 0.85:
                    c = white
                if x in (0, T - 1):
                    c = w[3]
                img.putpixel((f * T + x, y), c)
    return img


def tree_round(seed):
    r = random.Random(seed)
    W, H = 32, 40
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    leaf = [hexc(c) for c in ["#8fd468", "#5fae46", "#3f8a35", "#245a26"]]
    trunk = [hexc(c) for c in ["#9a6a3c", "#6e4a2a", "#4a311c"]]
    # 幹
    for y in range(26, 38):
        for x in range(13, 19):
            c = trunk[1]
            if x == 13:
                c = trunk[2]
            if x == 17:
                c = trunk[0]
            img.putpixel((x, y), c)
    for x in range(10, 22):
        img.putpixel((x, 38), trunk[2])
    # 葉（円をいくつか重ねる）
    blobs = [(16, 14, 12), (9, 18, 7), (23, 18, 7), (16, 8, 8)]
    for y in range(H):
        for x in range(W):
            best = None
            for cx, cy, rr in blobs:
                d = math.hypot(x - cx, (y - cy) * 1.1)
                if d < rr:
                    best = (d / rr, cx, cy)
                    break
            if best:
                t, cx, cy = best
                shade = (x - cx) * 0.4 + (y - cy) * 0.6 + (noise2(x, y, seed) - 0.5) * 6
                c = leaf[1]
                if shade < -3:
                    c = leaf[0]
                elif shade > 3:
                    c = leaf[2]
                if t > 0.88:
                    c = leaf[3]
                img.putpixel((x, y), c)
    return img


def tree_pine(seed):
    W, H = 24, 40
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    leaf = [hexc(c) for c in ["#6fbf6a", "#3f9a4f", "#2c7440", "#1a4a2c"]]
    for y in range(30, 39):
        for x in range(10, 14):
            img.putpixel((x, y), hexc("#5a3a20") if x == 10 else hexc("#7b522c"))
    for y in range(2, 33):
        layer = (y - 2) % 10
        half = 2 + layer + (y - 2) // 10 * 2
        half = min(half, 11)
        for x in range(12 - half, 12 + half):
            c = leaf[1]
            if x < 12 - half + 2:
                c = leaf[2]
            if x > 12 + half - 3:
                c = leaf[0]
            if layer == 9:
                c = leaf[3]
            img.putpixel((x, y), c)
    return img


def rock_deco():
    img = Image.new("RGBA", (14, 11), (0, 0, 0, 0))
    p = [hexc(c) for c in ["#c9c4bb", "#9e9890", "#76716a", "#4a4642"]]
    for y in range(11):
        for x in range(14):
            d = ((x - 7) / 7) ** 2 + ((y - 6) / 5) ** 2
            if d < 1:
                c = p[1]
                if y < 4 or x < 4:
                    c = p[0]
                if y > 8 or x > 10:
                    c = p[2]
                if d > 0.8:
                    c = p[3]
                img.putpixel((x, y), c)
    return img


def flower_deco():
    img = Image.new("RGBA", (10, 8), (0, 0, 0, 0))
    g = hexc("#3f8a35")
    for (x, y, c) in [(2, 2, "#ffffff"), (6, 1, "#ffe066"), (4, 4, "#ffffff"), (8, 4, "#ff8fb0")]:
        img.putpixel((x, y), hexc(c))
        img.putpixel((x, y + 1), hexc("#f2c94c"))
        img.putpixel((x, y + 2), g)
    return img


def grass_deco():
    img = Image.new("RGBA", (10, 8), (0, 0, 0, 0))
    for x, h in [(1, 4), (3, 6), (5, 5), (7, 7), (8, 3)]:
        for y in range(8 - h, 8):
            img.putpixel((x, y), hexc("#3f8a35") if y > 8 - h + 1 else hexc("#8fd468"))
    return img


def main(out):
    os.makedirs(os.path.join(out, "tiles"), exist_ok=True)
    os.makedirs(os.path.join(out, "deco"), exist_ok=True)
    # 水は一番下の層。草の縁の外側に白い泡を描く（草は水の上にしか乗らないので）
    dual_sheet("water").save(os.path.join(out, "tiles", "water.png"))
    dual_sheet("grass", rim_outside=hexc("#d8f6ff", 220)).save(os.path.join(out, "tiles", "grass.png"))
    dual_sheet("dirt").save(os.path.join(out, "tiles", "dirt.png"))
    dual_sheet("rock").save(os.path.join(out, "tiles", "rock.png"))
    cliff_sheet().save(os.path.join(out, "tiles", "cliff.png"))
    stairs_tile().save(os.path.join(out, "tiles", "stairs.png"))
    waterfall_sheet().save(os.path.join(out, "tiles", "waterfall.png"))
    tree_round(1).save(os.path.join(out, "deco", "tree_round.png"))
    tree_round(2).save(os.path.join(out, "deco", "tree_round2.png"))
    tree_pine(3).save(os.path.join(out, "deco", "tree_pine.png"))
    rock_deco().save(os.path.join(out, "deco", "rock.png"))
    flower_deco().save(os.path.join(out, "deco", "flower.png"))
    grass_deco().save(os.path.join(out, "deco", "grass.png"))
    print("written to", out)


# ======================================================================
# クォータービュー（ひし形）用
#   ひし形のタイル：横32 × 縦16。マス1つ分。
#   16枚形式の並べ方は四角と同じ（番号 = 左上×1 + 右上×2 + 左下×4 + 右下×8）。
#   ここでいう「左上」などは地図のマスの向き（画面ではなく地図の x・y）で、
#   画面では 左上=上、右上=右、左下=左、右下=下 の位置のマスになる。
#   各タイルは「4つのマスの角が集まる点」を中心に描く（四角の16枚形式と同じ考え方）。
#   崖などの面：1段 = 高さ8px。左の面（手前左）と右の面（手前右）を横に並べる。
# ======================================================================
IW, IH, ISTEP = 32, 16, 8


def iso_cell_coords(px, py):
    """ひし形タイルの画面上の点 → タイル中心（マスの角）からの地図座標 (a,b)。範囲 -0.5〜0.5"""
    sx = (px + 0.5 - IW / 2) / (IW / 2)   # -1..1
    sy = (py + 0.5 - IH / 2) / (IH / 2)   # -1..1
    a = (sx + sy) / 2   # 地図の x 方向
    b = (sy - sx) / 2   # 地図の y 方向
    return a, b


def iso_inside_diamond(px, py):
    a, b = iso_cell_coords(px, py)
    return abs(a) <= 0.5 and abs(b) <= 0.5


def iso_tex_color(kind, px, py):
    p = [hexc(c) for c in PAL[kind]]
    n = noise2(px, py, {"grass": 11, "dirt": 23, "rock": 37, "water": 41, "magma": 53, "poison": 59,
                        "shallow": 61, "marsh": 67, "sand": 71, "snow": 73}[kind])
    if kind == "grass":
        return p[0] if n > 0.86 else p[2] if n < 0.10 else p[1]
    if kind == "dirt":
        return p[0] if n > 0.9 else p[2] if n < 0.12 else p[1]
    if kind == "rock":
        if (px + py * 2) % 7 == 0 and n > 0.4:
            return p[2]
        return p[0] if n > 0.88 else p[1]
    if kind == "magma":
        crack = (px + py * 3 + int(3 * math.sin(py / 2.0))) % 9
        return p[0] if crack == 0 else p[3] if n < 0.12 else p[2] if n < 0.35 else p[1]
    if kind == "poison":
        if n > 0.93:
            return p[0]
        return p[3] if n < 0.06 else p[2] if (px + py) % 6 == 0 else p[1]
    if kind == "shallow":
        if noise2(px // 2, py, 63) > 0.8:
            return hexc("#e8d9a0")
        wave = (py * 2 + int(2 * math.sin(px / 3.0))) % 8
        return p[0] if wave == 0 else p[1]
    if kind == "marsh":
        if noise2(px // 3, py // 2, 69) > 0.78:
            return hexc("#4f7f8f")
        return p[0] if n > 0.88 else p[2] if n < 0.2 else p[1]
    if kind == "sand":
        return p[0] if n > 0.85 else p[2] if n < 0.1 else p[1]
    if kind == "snow":
        return p[2] if n < 0.08 else p[0] if n > 0.6 else p[1]
    wave = (py * 2 + int(2 * math.sin(px / 3.0))) % 8
    return p[0] if wave == 0 and n > 0.3 else p[2] if n < 0.08 else p[1]


def iso_dual_sheet(kind, rim_outside=None):
    p = [hexc(c) for c in PAL[kind]]
    sheet = Image.new("RGBA", (IW * 4, IH * 4), (0, 0, 0, 0))
    for bits in range(16):
        tl, tr, bl, br = bits & 1, (bits >> 1) & 1, (bits >> 2) & 1, (bits >> 3) & 1
        on = [[False] * IW for _ in range(IH)]
        valid = [[False] * IW for _ in range(IH)]
        for py in range(IH):
            for px in range(IW):
                if not iso_inside_diamond(px, py):
                    continue
                valid[py][px] = True
                a, b = iso_cell_coords(px, py)
                u, v = a + 0.5, b + 0.5
                f = tl * (1 - u) * (1 - v) + tr * u * (1 - v) + bl * (1 - u) * v + br * u * v
                j = (noise2(px, py, 77) - 0.5) * 0.12
                on[py][px] = bits != 0 and f + j > 0.5
        tile = Image.new("RGBA", (IW, IH), (0, 0, 0, 0))
        for py in range(IH):
            for px in range(IW):
                if not valid[py][px]:
                    continue
                def is_on(x, y):
                    return 0 <= x < IW and 0 <= y < IH and valid[y][x] and on[y][x]
                def is_off(x, y):
                    return 0 <= x < IW and 0 <= y < IH and valid[y][x] and not on[y][x]
                if on[py][px]:
                    edge = any(is_off(px + dx, py + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
                    tile.putpixel((px, py), p[3] if edge else iso_tex_color(kind, px, py))
                elif rim_outside and any(is_on(px + dx, py + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                    tile.putpixel((px, py), rim_outside)
        sheet.paste(tile, ((bits % 4) * IW, (bits // 4) * IH))
    return sheet


def iso_face(side, painter):
    """崖などの面1段ぶん。side='L'（手前左の面）/'R'（手前右の面）。横16 × 縦(8+段の高さ) の中の平行四辺形"""
    img = Image.new("RGBA", (16, 8 + ISTEP), (0, 0, 0, 0))
    for x in range(16):
        top = x // 2 if side == "L" else 8 - (x + 1) // 2
        for k in range(ISTEP):
            y = top + k
            c = painter(x, k, y)
            if c is not None:
                img.putpixel((x, y), c)
    return img


def iso_faces_sheet(painter_l, painter_r, frames=1, painter_frames=None):
    img = Image.new("RGBA", (32 * frames, 8 + ISTEP), (0, 0, 0, 0))
    for f in range(frames):
        pl = painter_frames(f, "L") if painter_frames else painter_l
        pr = painter_frames(f, "R") if painter_frames else painter_r
        img.paste(iso_face("L", pl), (f * 32, 0))
        img.paste(iso_face("R", pr), (f * 32 + 16, 0))
    return img


def chip_soldier(team, archer=False, leader=False):
    """仮のキャラチップ 32x32（正面向き・右向きの1枚）。leader=True は隊長（金のかぶと・羽飾り・マント）"""
    tc = [hexc(c) for c in (["#5b9bff", "#3d7be0", "#1d3f7a"] if team == 0 else ["#ff7a6e", "#d8453b", "#7a1f1a"])]
    skin, hair, metal, dark = hexc("#f2d0a8"), hexc("#5a3a20"), hexc("#c9d1d9"), hexc("#20242a")
    img = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    def px(x, y, c):
        img.putpixel((x, y), c)
    if leader:
        metal = hexc("#f0c040")
        cape = hexc("#b02828") if team == 0 else hexc("#3a2a6a")
        for y in range(16, 29):
            for x in range(9, 13):
                px(x, y, cape)
    # 足
    for y in range(26, 31):
        for x in (13, 14, 17, 18):
            px(x, y, dark if y > 28 else tc[2])
    # 体
    for y in range(17, 27):
        for x in range(11, 21):
            c = tc[1]
            if x == 11 or y == 26:
                c = tc[2]
            if x == 19 and y < 24:
                c = tc[0]
            px(x, y, c)
    for x in range(11, 21):
        px(x, 22, hexc("#8a5a2a"))   # ベルト
    # 頭
    for y in range(8, 17):
        for x in range(12, 20):
            d = ((x - 15.5) / 4) ** 2 + ((y - 12.5) / 4.5) ** 2
            if d < 1:
                px(x, y, skin)
    for x in range(12, 20):
        for y in range(7, 11):
            if ((x - 15.5) / 4.2) ** 2 + ((y - 11) / 4) ** 2 < 1:
                px(x, y, metal if not archer else hair)
    px(14, 13, dark); px(17, 13, dark)
    if leader:
        for y in range(2, 8):
            px(16 + (1 if y < 4 else 0), y, hexc("#ffffff") if y < 5 else hexc("#e04040"))
    if archer:
        for y in range(14, 30):
            px(24 + (1 if 18 < y < 26 else 0), y, hexc("#8a5a2a"))
        for y in range(15, 29):
            px(23, y, hexc("#e8e0d0"))
        for y in range(18, 24):
            px(21, y, skin); px(22, y, skin)
    else:
        for y in range(6, 24):
            px(23, y, metal)
        px(22, 23, hexc("#8a5a2a")); px(24, 23, hexc("#8a5a2a"))
        for y in range(18, 27):
            for x in range(7, 11):
                px(x, y, tc[0] if x < 9 else tc[2])
    # 外側の縁取り
    out = img.copy()
    for y in range(32):
        for x in range(32):
            if img.getpixel((x, y))[3] == 0 and any(
                0 <= x + dx < 32 and 0 <= y + dy < 32 and img.getpixel((x + dx, y + dy))[3] > 0
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                out.putpixel((x, y), hexc("#101418", 200))
    return out


def _outline(img):
    W, H = img.size
    out = img.copy()
    for y in range(H):
        for x in range(W):
            if img.getpixel((x, y))[3] == 0 and any(
                0 <= x + dx < W and 0 <= y + dy < H and img.getpixel((x + dx, y + dy))[3] > 0
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                out.putpixel((x, y), hexc("#101418", 200))
    return out


def chip_griffin(team):
    """仮のグリフォン 40x36（翼を広げた鳥＋獅子）"""
    tc = [hexc(c) for c in (["#8fc0ff", "#5b9bff", "#2d5fae"] if team == 0 else ["#ffa090", "#e0605a", "#902a24"])]
    body, beak = hexc("#c8a060"), hexc("#f0c040")
    img = Image.new("RGBA", (40, 36), (0, 0, 0, 0))
    for y in range(36):
        for x in range(40):
            # 翼（左右の三角）
            if 4 <= y <= 18 and abs(x - 20) >= 3 and (y - 4) >= abs(x - 20) * 0.55 - 2 and abs(x - 20) <= 19:
                img.putpixel((x, y), tc[0] if (x + y) % 5 else tc[2])
            # 胴体
            if ((x - 20) / 7.0) ** 2 + ((y - 20) / 5.0) ** 2 < 1:
                img.putpixel((x, y), body)
            # 頭
            if ((x - 27) / 3.5) ** 2 + ((y - 14) / 3.5) ** 2 < 1:
                img.putpixel((x, y), hexc("#f4f0e8"))
    for x in range(30, 34):
        img.putpixel((x, 15), beak)
    img.putpixel((28, 13), hexc("#20242a"))
    for y in range(24, 34):
        for x in (16, 17, 23, 24):
            img.putpixel((x, y), hexc("#8a6a3a") if y < 32 else hexc("#20242a"))
    return _outline(img)


def chip_boss(team):
    """仮の巨人のボス 112x120"""
    tc = [hexc(c) for c in (["#7aa8ff", "#4a78d0", "#22406a"] if team == 0 else ["#ff8a7a", "#c8463c", "#6a1e18"])]
    skin, metal, dark = hexc("#d8b090"), hexc("#c9d1d9"), hexc("#20242a")
    img = Image.new("RGBA", (112, 120), (0, 0, 0, 0))
    for y in range(120):
        for x in range(112):
            c = None
            if 98 <= y <= 117 and (34 <= x <= 48 or 62 <= x <= 76):
                c = dark if y > 112 else tc[2]                    # 足
            elif 46 <= y < 100 and 26 <= x <= 86:
                c = tc[1] if (x - 26) > 6 else tc[2]              # 胴
                if y in (78, 79):
                    c = hexc("#8a5a2a")
            elif 50 <= y < 90 and (14 <= x < 26 or 86 < x <= 98):
                c = skin                                          # 腕
            elif ((x - 56) / 18.0) ** 2 + ((y - 32) / 18.0) ** 2 < 1:
                c = skin                                          # 頭
            if c:
                img.putpixel((x, y), c)
    for x in range(40, 73):
        for y in range(12, 22):
            if ((x - 56) / 18.0) ** 2 + ((y - 24) / 12.0) ** 2 < 1:
                img.putpixel((x, y), metal)
    for dx in (-1, 1):                                            # 角
        for k in range(12):
            img.putpixel((56 + dx * (14 + k // 2), 14 - k), hexc("#f0c040"))
            img.putpixel((56 + dx * (15 + k // 2), 14 - k), hexc("#f0c040"))
    img.putpixel((50, 32), dark); img.putpixel((62, 32), dark)
    for y in range(30, 100):                                      # 大きな剣
        for x in (102, 103, 104):
            img.putpixel((x, y), metal if y > 46 else hexc("#8a5a2a"))
    return _outline(img)


# ---- オブジェクト（地図の上に置く物）の仮画像 ----
# 占めるマスが 横w × 奥h のひし形の土台に、高さ wall_h の壁を立てた箱を描く。
# 返り値: (画像, 足元の点) 足元の点 = 土台の中心が画像のどこに来るか（objects.json の foot）
def _in_poly(x, y, poly):
    inside = False
    n = len(poly)
    for i in range(n):
        x1, y1 = poly[i]
        x2, y2 = poly[(i + 1) % n]
        if (y1 > y) != (y2 > y):
            if x < x1 + (y - y1) * (x2 - x1) / (y2 - y1):
                inside = not inside
    return inside


def iso_box(w, h, wall_h, roof_h, paint_top, paint_left, paint_right, paint_roof=None):
    W = (w + h) * 16
    top_pad = roof_h + 1
    H = (w + h) * 8 + wall_h + top_pad + 1
    ox, oy = h * 16, wall_h + top_pad
    def P(mx, my, z=0):
        return (ox + (mx - my) * 16, oy + (mx + my) * 8 - z)
    base = [P(0, 0), P(w, 0), P(w, h), P(0, h)]
    top = [P(0, 0, wall_h), P(w, 0, wall_h), P(w, h, wall_h), P(0, h, wall_h)]
    left = [P(0, h, wall_h), P(w, h, wall_h), P(w, h), P(0, h)]
    right = [P(w, h, wall_h), P(w, 0, wall_h), P(w, 0), P(w, h)]
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    peak = P(w / 2, h / 2, wall_h + roof_h)
    for y in range(H):
        for x in range(W):
            cx, cy = x + 0.5, y + 0.5
            c = None
            if _in_poly(cx, cy, left):
                c = paint_left(x, y, cy - top[3][1] - (x - top[3][0]) * 0.5)
            elif _in_poly(cx, cy, right):
                c = paint_right(x, y, cy - top[2][1] + (x - top[2][0]) * 0.5)
            if roof_h > 0 and paint_roof:
                for k, (a, b) in enumerate(zip(top, top[1:] + top[:1])):
                    if _in_poly(cx, cy, [a, b, peak]):
                        c = paint_roof(x, y, k)
            elif _in_poly(cx, cy, top):
                c = paint_top(x, y)
            if c:
                img.putpixel((x, y), c)
    foot = P(w / 2, h / 2)
    return img, [int(foot[0]), int(foot[1])]


def obj_wall_stone():
    st = [hexc(c) for c in ["#d6d2c8", "#b4afa4", "#8f8a80", "#625e57"]]
    def face(dark):
        def f(x, y, k):
            row = int(k) // 5
            if int(k) % 5 == 0:
                return st[3]
            if (x + row * 4) % 8 == 0:
                return st[3]
            return st[1 + dark] if noise2(x, y, 31) < 0.85 else st[2 + dark]
        return f
    def top(x, y):
        return st[0] if (x // 4 + y // 2) % 2 == 0 else st[1]
    return iso_box(1, 1, 22, 0, top, face(0), face(1))


def obj_wall_wood():
    wd = [hexc(c) for c in ["#c99a62", "#a8783f", "#83592b", "#573a1c"]]
    def face(dark):
        def f(x, y, k):
            if x % 3 == 0:
                return wd[3]
            if int(k) < 2:
                return wd[0]
            return wd[1 + dark] if noise2(x, y, 41) < 0.8 else wd[2 + dark]
        return f
    def top(x, y):
        return wd[2] if x % 3 else wd[3]
    return iso_box(1, 1, 14, 0, top, face(0), face(1))


def obj_house():
    wl = [hexc(c) for c in ["#f2e6cc", "#d9c9a6", "#b8a682"]]
    rf = [hexc(c) for c in ["#d0644a", "#ad4c36", "#8a3828", "#6a281c"]]
    wood = hexc("#6b4526")
    win = hexc("#3a4a63")
    def face(dark, door):
        def f(x, y, k):
            if int(k) < 1:
                return wood
            if 7 <= int(k) <= 11 and (x % 12) in (4, 5, 6, 7):
                return win
            if door and 9 <= int(k) and (x % 32) in range(14, 20):
                return wood
            return wl[dark] if noise2(x, y, 51) < 0.9 else wl[dark + 1]
        return f
    def roof(x, y, k):
        # k: 0=奥右 1=手前右 2=手前左 3=奥左（光は左から）
        base = {0: 1, 1: 2, 2: 1, 3: 0}[k]
        if (y + x // 2) % 4 == 0:
            base = min(3, base + 1)
        return rf[base]
    return iso_box(2, 2, 16, 18, None, face(0, True), face(1, False), roof)


def iso_main(out):
    t = os.path.join(out, "tiles_iso")
    os.makedirs(t, exist_ok=True)
    os.makedirs(os.path.join(out, "deco"), exist_ok=True)
    iso_dual_sheet("water").save(os.path.join(t, "water.png"))
    iso_dual_sheet("grass", rim_outside=hexc("#d8f6ff", 220)).save(os.path.join(t, "grass.png"))
    iso_dual_sheet("dirt").save(os.path.join(t, "dirt.png"))
    iso_dual_sheet("rock").save(os.path.join(t, "rock.png"))
    for k in ("magma", "poison", "shallow", "marsh", "sand", "snow"):
        iso_dual_sheet(k).save(os.path.join(t, k + ".png"))

    cl = [hexc(c) for c in ["#c08a55", "#a0703f", "#7f5530", "#5a3a20"]]
    def cliff_painter(dark):
        def f(x, k, y):
            c = cl[1 + dark]
            if k == 0:
                c = cl[0] if not dark else cl[1]
            elif k == ISTEP - 1:
                c = cl[3]
            elif k % 4 == 2 or (x + k * 2) % 7 == 0:
                c = cl[2 + dark] if dark < 1 else cl[3]
            return c
        return f
    iso_faces_sheet(cliff_painter(0), cliff_painter(1)).save(os.path.join(t, "cliff.png"))

    st = [hexc(c) for c in ["#e2dccd", "#c2baa9", "#948b7b", "#5d564b"]]
    def stairs_painter(dark):
        def f(x, k, y):
            if k % 4 == 0:
                return st[0 + dark]
            if k % 4 == 3:
                return st[3]
            return st[1 + dark]
        return f
    iso_faces_sheet(stairs_painter(0), stairs_painter(1)).save(os.path.join(t, "stairs.png"))

    w = [hexc(c) for c in PAL["water"]]
    white = hexc("#e8fbff")
    def wf(frame, side):
        def f(x, k, y):
            n = noise2(x, (k - frame * 2) % ISTEP, 5 + (side == "R"))
            c = w[1] if side == "L" else w[2]
            if (x * 3 + (k - frame * 2) // 2) % 5 == 0:
                c = w[0]
            if n > 0.85:
                c = white
            return c
        return f
    iso_faces_sheet(None, None, frames=4, painter_frames=wf).save(os.path.join(t, "waterfall.png"))

    tree_round(1).save(os.path.join(out, "deco", "tree_round.png"))
    tree_round(2).save(os.path.join(out, "deco", "tree_round2.png"))
    tree_pine(3).save(os.path.join(out, "deco", "tree_pine.png"))
    rock_deco().save(os.path.join(out, "deco", "rock.png"))
    flower_deco().save(os.path.join(out, "deco", "flower.png"))
    grass_deco().save(os.path.join(out, "deco", "grass.png"))
    # 斜面の崖などに貼る、くり返せる四角い模様（16x16）
    cl2 = [hexc(c) for c in ["#c08a55", "#a0703f", "#7f5530", "#5a3a20"]]
    pat = Image.new("RGBA", (16, 16))
    for y in range(16):
        for x in range(16):
            c = cl2[1]
            if y % 6 == 2:
                c = cl2[2]
            elif (x * 3 + y) % 11 == 0:
                c = cl2[3]
            elif noise2(x, y, 9) > 0.85:
                c = cl2[0]
            pat.putpixel((x, y), c)
    pat.save(os.path.join(t, "cliff_pattern.png"))
    os.makedirs(os.path.join(out, "objects"), exist_ok=True)
    feet = {}
    for name, fn in (("wall_stone", obj_wall_stone), ("wall_wood", obj_wall_wood), ("house", obj_house)):
        img, foot = fn()
        img.save(os.path.join(out, "objects", name + ".png"))
        feet[name] = foot
    print("objects foot:", feet)
    os.makedirs(os.path.join(out, "chips"), exist_ok=True)
    for team in (0, 1):
        chip_soldier(team).save(os.path.join(out, "chips", "soldier_%d.png" % team))
        chip_soldier(team, archer=True).save(os.path.join(out, "chips", "archer_%d.png" % team))
        chip_soldier(team, leader=True).save(os.path.join(out, "chips", "knight_%d.png" % team))
        chip_griffin(team).save(os.path.join(out, "chips", "griffin_%d.png" % team))
        chip_boss(team).save(os.path.join(out, "chips", "boss_%d.png" % team))
    print("written (iso, step %d) to" % ISTEP, out)


if __name__ == "__main__":
    if len(sys.argv) > 2 and sys.argv[2] == "--iso":
        if len(sys.argv) > 4 and sys.argv[3] == "--step":
            ISTEP = int(sys.argv[4])
        iso_main(sys.argv[1])
    else:
        main(sys.argv[1])
