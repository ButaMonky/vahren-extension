"""試作04用の地図（細かい高さ 0〜255）を作るスクリプト。
使い方: python tools/gen_proto_stage_slopes.py <data フォルダ>
  → <data>/maps/hill.json（地図ファイル）と <data>/stage.json（戦闘の設定）を書き出す

高さは1マス2文字の16進数（00〜ff）で並べる。1単位 = 画面上で 2px。
隣との差が rules.json の max_step（6）以下なら斜面として登れる。超えると崖。
"""
import json
import math
import random
import sys

W, H = 60, 34
rnd = random.Random(7)
ter = [["g"] * W for _ in range(H)]
hgt = [[0.0] * W for _ in range(H)]


def smooth_noise(x, y):
    return (math.sin(x * 0.45 + 1.3) * math.cos(y * 0.38 + 0.7) + math.sin((x + y) * 0.21)) * 1.5


# 全体にゆるい起伏
for y in range(H):
    for x in range(W):
        hgt[y][x] = 2 + smooth_noise(x, y)

# 中央のなだらかな丘（1マスあたり約5ずつ上がる＝登れる斜面）。東側だけ切り立った崖
for y in range(H):
    for x in range(26, 46):
        d = math.hypot((x - 36) * 0.95, (y - 18) * 1.1)
        h = 46 - d * 5.2
        if x >= 42:
            h = max(h, 30) if d < 8.5 else h
        if x >= 43:
            continue
        hgt[y][x] = max(hgt[y][x], h)

# 西の小さな丘
for y in range(H):
    for x in range(W):
        d = math.hypot(x - 8, y - 8)
        hgt[y][x] = max(hgt[y][x], 18 - d * 3.2)

# 北の高台（高さ28 → 14 → 地面）。間は崖
for y in range(0, 4):
    for x in range(12, 34):
        hgt[y][x] = max(hgt[y][x], 28)
for y in range(4, 7):
    for x in range(14, 32):
        hgt[y][x] = max(hgt[y][x], 14)
# 高台へ上る斜面の道（1マスごとに 5〜6 ずつ）
for y, h in ((3, 28), (4, 23), (5, 18), (6, 13), (7, 8), (8, 4)):
    for x in (15, 16):
        hgt[y][x] = h
        ter[y][x] = "d"

# 北の湖と、段を落ちる川
for y in range(0, 3):
    for x in range(19, 28):
        ter[y][x] = "w"
for y in range(H):
    cx = 23 + int(round(1.5 * math.sin(y / 4.0)))
    for x in range(cx - 1, cx + 2):
        ter[y][x] = "w"
# 水面は平ら：段ごとに同じ高さ
for y in range(H):
    for x in range(W):
        if ter[y][x] == "w":
            hgt[y][x] = 28 if y < 4 else 14 if y < 7 else 0
# 橋
for y in (16, 17):
    for x in range(19, 28):
        if ter[y][x] == "w":
            ter[y][x] = "d"
            hgt[y][x] = 3

# 東の砦（高さ32の岩場、崖で囲む）と、西側の斜面の道
for y in range(6, 13):
    for x in range(48, 57):
        hgt[y][x] = 32
        ter[y][x] = "r"
for i, x in enumerate((43, 44, 45, 46, 47)):
    for y in (9, 10):
        hgt[y][x] = 4 + i * 6
        ter[y][x] = "d"
# 塔（高さ64、登り口なし）
for y in (7, 8):
    for x in (53, 54):
        hgt[y][x] = 64

# 道：西から橋へ、丘の南を回って砦の坂へ
for x in range(1, 22):
    for y in (16, 17):
        if ter[y][x] == "g":
            ter[y][x] = "d"
for y in range(9, 18):
    for x in (44, 45):
        if ter[y][x] == "g":
            ter[y][x] = "d"
for x in range(28, 45):
    for y in (26, 27):
        if ter[y][x] == "g":
            ter[y][x] = "d"
for y in range(17, 27):
    for x in (28, 29):
        if ter[y][x] == "g":
            ter[y][x] = "d"


def blob(cx, cy, r, ch):
    for y in range(max(0, cy - r), min(H, cy + r + 1)):
        for x in range(max(0, cx - r), min(W, cx + r + 1)):
            if math.hypot(x - cx, y - cy) <= r + rnd.random() * 0.8 and ter[y][x] == "g":
                ter[y][x] = ch


for cx, cy, r in ((14, 26, 3), (8, 22, 2), (33, 6, 3), (50, 24, 3), (56, 28, 2), (17, 9, 2)):
    blob(cx, cy, r, "f")
for cx, cy, r in ((36, 18, 1), (40, 30, 2), (12, 30, 1)):
    blob(cx, cy, r, "r")

# ---- いろいろな地形 ----
# 北の高台は雪原
for y in range(0, 4):
    for x in range(12, 34):
        if ter[y][x] == "g":
            ter[y][x] = "n"
# 南の池：深い所は水、まわりは浅瀬、その外は砂浜（なだらかな岸）
pond = set()
for y in range(26, H):
    for x in range(15, 32):
        r = math.hypot((x - 23) / 7.0, (y - 33) / 5.5)
        if r < 0.6:
            ter[y][x] = "w"; hgt[y][x] = 0; pond.add((x, y))
        elif r < 0.85:
            ter[y][x] = "s"; hgt[y][x] = 0; pond.add((x, y))
        elif r < 1.15 and ter[y][x] != "w":
            ter[y][x] = "a"; hgt[y][x] = min(hgt[y][x], 1 + (r - 0.85) * 8)
# 西の湿地と毒沼（毒沼は平らな液体）
for y in range(8, 18):
    for x in range(0, 8):
        d = math.hypot(x - 3.5, y - 12.5)
        if d < 1.8:
            ter[y][x] = "p"; hgt[y][x] = 1
        elif d < 4.3:
            ter[y][x] = "k"; hgt[y][x] = 2 + (d - 1.8) * 0.8
# 南東の火山：岩の山の頂上にマグマのたまった火口
for y in range(24, H):
    for x in range(48, W):
        d = math.hypot(x - 55, (y - 30) * 1.1)
        if d < 2.0:
            ter[y][x] = "m"; hgt[y][x] = 9
        elif d < 6.0:
            ter[y][x] = "r"; hgt[y][x] = max(hgt[y][x], 14 - (d - 2.0) * 2.8)

# 岸の形：川は段差を残す（1）、北の湖と南の池はなだらかな岸（0）
edge = [["0"] * W for _ in range(H)]
for y in range(4, H):
    for x in range(W):
        if ter[y][x] == "w" and (x, y) not in pond:
            edge[y][x] = "1"

# オブジェクト：砦のまわりの石の城壁（西の坂の所は門として空ける）、村の家と柵、木
objects = []
for x in range(48, 57):
    for y in (6, 12):
        if not (53 <= x <= 54 and y in (7, 8)):
            objects.append({"id": "wall_stone", "x": x, "y": y})
for y in range(7, 12):
    for x in (48, 56):
        if x == 48 and y in (9, 10):
            continue
        objects.append({"id": "wall_stone", "x": x, "y": y})
for hx, hy in ((4, 27), (8, 29), (3, 31)):
    objects.append({"id": "house", "x": hx, "y": hy})
for x in range(1, 12):
    if x not in (6, 7):
        objects.append({"id": "wall_wood", "x": x, "y": 25})
for tx, ty, dx, dy in ((10, 28, 0.2, -0.1), (6, 31, -0.2, 0.2), (11, 31, 0.1, 0.1)):
    objects.append({"id": "tree_round", "x": tx, "y": ty, "dx": dx, "dy": dy})
objects.append({"id": "tree_pine", "x": 2, "y": 28, "dx": 0.1, "dy": -0.2})

hrows = ["".join("%02x" % max(0, min(255, int(round(v)))) for v in row) for row in hgt]
mp = {
    "format": "vahren-map",
    "version": 1,
    "name": "試作：なだらかな丘と砦",
    "size": [W, H],
    "terrain_palette": {"g": "grass", "d": "dirt", "f": "forest", "r": "rock", "w": "water",
                        "m": "magma", "p": "poison", "s": "shallow", "k": "marsh", "a": "sand", "n": "snow"},
    "terrain": ["".join(r) for r in ter],
    "height": hrows,
    "edge": ["".join(r) for r in edge],
    "objects": objects,
    "points": {"blue_start": [14, 18], "red_start": [40, 24], "fort_gate": [47.5, 10]},
    "areas": {"fort": [[48, 6], [56, 12]], "village": [[1, 26], [12, 33]]},
    "zones": [
        {"name": "火山の熱気", "effect": "burn", "shape": "circle", "center": [55.5, 30.5], "radius": 6.5},
        {"name": "村の守り", "effect": "heal", "shape": "area", "area": "village"},
        {"name": "砦の守り", "effect": "guard", "shape": "area", "area": "fort"},
        {"name": "丘の霧", "effect": "blind", "shape": "rect", "rect": [[30, 22], [35, 27]]},
    ],
}
stage = {
    "id": "proto_slopes",
    "name": "試作：なだらかな丘と砦",
    "map": "maps/hill.json",
    "units": [],
}


def place(team, type_id, x, y):
    stage["units"].append({"team": team, "type": type_id, "x": x, "y": y})


for i in range(8):
    place(0, "soldier", 13 + (i % 2) * 2, 12 + i * 2.2)
for i in range(4):
    place(0, "archer", 9.5, 14 + i * 2.5)
place(0, "archer", 8, 8)
place(0, "griffin", 6, 20)
place(0, "griffin", 6, 24)
for i in range(6):
    place(1, "soldier", 41 + (i % 2) * 1.2 - 2, 20 + i * 1.8)
place(1, "archer", 36, 17)
place(1, "archer", 38, 19)
place(1, "archer", 53.5, 7.5)
place(1, "boss", 51, 22)

import os
data = sys.argv[1]
os.makedirs(os.path.join(data, "maps"), exist_ok=True)
with open(os.path.join(data, "maps", "hill.json"), "w", encoding="utf-8") as f:
    f.write("{\n")
    keys = list(mp.keys())
    for i, k in enumerate(keys):
        v = mp[k]
        end = ",\n" if i < len(keys) - 1 else "\n"
        if k in ("terrain", "height", "edge"):
            f.write(' "%s": [\n' % k + ",\n".join('  "%s"' % r for r in v) + "\n ]" + end)
        elif k in ("objects", "zones"):
            f.write(' "%s": [\n' % k + ",\n".join("  " + json.dumps(o, ensure_ascii=False) for o in v) + "\n ]" + end)
        else:
            f.write(' "%s": %s' % (k, json.dumps(v, ensure_ascii=False)) + end)
    f.write("}\n")
json.dump(stage, open(os.path.join(data, "stage.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("ok", data)
