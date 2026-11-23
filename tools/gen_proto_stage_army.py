"""試作05用：大きい地図（128×80）と、部隊（隊長＋兵）の配置を作るスクリプト。
使い方: python tools/gen_proto_stage_army.py <data フォルダ>
  → <data>/maps/field_large.json（地図）
     <data>/stage.json（500体の大軍）
     <data>/stage_small.json（試作04の地図 maps/hill.json で、部隊を少しだけ）
"""
import json
import math
import os
import random
import sys

W, H = 128, 80
rnd = random.Random(2026)


def noise(x, y):
    return (math.sin(x * 0.11 + 1.7) * math.cos(y * 0.13 + 0.4) * 1.0
            + math.sin((x + y) * 0.07) * 0.8 + math.cos(x * 0.31 - y * 0.23) * 0.4)


ter = [["g"] * W for _ in range(H)]
hgt = [[2.0 + noise(x, y) * 2.0 for x in range(W)] for y in range(H)]

# 大きな丘を3つ（なだらか）
for cx, cy, top, slope in ((64, 40, 40, 4.0), (30, 18, 24, 3.2), (96, 62, 28, 3.4)):
    for y in range(H):
        for x in range(W):
            d = math.hypot(x - cx, (y - cy) * 1.2)
            hgt[y][x] = max(hgt[y][x], top - d * slope)
# 南北に流れる川（段差の岸）。浅瀬が2か所、橋が1か所
river = set()
for y in range(H):
    cx = 46 + int(round(4 * math.sin(y / 9.0)))
    for x in range(cx - 1, cx + 2):
        ter[y][x] = "w"
        hgt[y][x] = 0
        river.add((x, y))
for fy in (14, 15, 62, 63):
    for x in range(36, 58):
        if ter[fy][x] == "w":
            ter[fy][x] = "s"
for by in (39, 40):
    for x in range(36, 58):
        if ter[by][x] == "w":
            ter[by][x] = "d"
            hgt[by][x] = 3
        elif abs(x - 46) < 8 and ter[by][x] == "g":
            ter[by][x] = "d"

# 森・岩場・湿地
def blob(cx, cy, r, ch):
    for y in range(max(0, cy - r), min(H, cy + r + 1)):
        for x in range(max(0, cx - r), min(W, cx + r + 1)):
            if math.hypot(x - cx, y - cy) <= r + rnd.random() * 1.2 and ter[y][x] == "g":
                ter[y][x] = ch


for cx, cy, r in ((14, 60, 6), (24, 70, 4), (80, 14, 7), (110, 30, 5), (70, 70, 4), (8, 30, 3)):
    blob(cx, cy, r, "f")
for cx, cy, r in ((64, 40, 2), (30, 18, 2), (100, 72, 3)):
    blob(cx, cy, r, "r")
blob(20, 44, 4, "k")

# 東の砦（高さ20の岩場を城壁で囲む）
objects = []
for y in range(30, 50):
    for x in range(112, 124):
        ter[y][x] = "r"
        hgt[y][x] = 20
for i, x in enumerate(range(106, 112)):
    for y in (39, 40):
        ter[y][x] = "d"
        hgt[y][x] = 3 + i * 3
for x in range(112, 124):
    for y in (30, 49):
        objects.append({"id": "wall_stone", "x": x, "y": y})
for y in range(31, 49):
    for x in (112, 123):
        if x == 112 and y in (39, 40):
            continue
        objects.append({"id": "wall_stone", "x": x, "y": y})
# 西の村
for hx, hy in ((6, 8), (10, 12), (4, 14), (12, 6)):
    objects.append({"id": "house", "x": hx, "y": hy})

edge = [["1" if (x, y) in river else "0" for x in range(W)] for y in range(H)]
hrows = ["".join("%02x" % max(0, min(255, int(round(v)))) for v in row) for row in hgt]
mp = {
    "format": "vahren-map",
    "version": 1,
    "name": "試作：大きな平原と川",
    "size": [W, H],
    "terrain_palette": {"g": "grass", "d": "dirt", "f": "forest", "r": "rock", "w": "water",
                        "s": "shallow", "k": "marsh"},
    "terrain": ["".join(r) for r in ter],
    "height": hrows,
    "edge": ["".join(r) for r in edge],
    "objects": objects,
    "points": {"blue_start": [20, 40], "red_start": [100, 40]},
    "areas": {"fort": [[112, 30], [123, 49]]},
    "zones": [{"name": "砦の守り", "effect": "guard", "shape": "area", "area": "fort"}],
}


def write_map(path, m):
    with open(path, "w", encoding="utf-8") as f:
        f.write("{\n")
        keys = list(m.keys())
        for i, k in enumerate(keys):
            v = m[k]
            end = ",\n" if i < len(keys) - 1 else "\n"
            if k in ("terrain", "height", "edge"):
                f.write(' "%s": [\n' % k + ",\n".join('  "%s"' % r for r in v) + "\n ]" + end)
            elif k in ("objects", "zones"):
                f.write(' "%s": [\n' % k + ",\n".join("  " + json.dumps(o, ensure_ascii=False) for o in v) + "\n ]" + end)
            else:
                f.write(' "%s": %s' % (k, json.dumps(v, ensure_ascii=False)) + end)
        f.write("}\n")


# ---- 部隊：隊長1人＋兵。x, y は隊長の位置、facing は向き ----
def squad(team, leader, troops, x, y, facing):
    return {"team": team, "leader": leader, "troops": troops, "x": x, "y": y, "facing": facing}


def army(team, x0, facing):
    out = []
    # 前列：歩兵の部隊（隊長＋歩兵11）を縦に並べる
    for i in range(14):
        out.append(squad(team, "knight", [{"type": "soldier", "count": 11}], x0, 6 + i * 5.0, facing))
    # 後列：弓兵の部隊（隊長＋弓兵11）
    xb = x0 - 7 * facing[0]
    for i in range(8):
        out.append(squad(team, "knight", [{"type": "archer", "count": 11}], xb, 10 + i * 8.0, facing))
    # 側面：グリフォンの部隊（グリフォンだけ）
    xs = x0 - 3 * facing[0]
    for i, yy in enumerate((3, 76)):
        out.append(squad(team, "griffin", [{"type": "griffin", "count": 4}], xs, yy, facing))
    return out


stage = {"id": "proto_army", "name": "試作：大軍のぶつかり合い", "map": "maps/field_large.json",
         "squads": army(0, 28, [1, 0]) + army(1, 100, [-1, 0])}
stage["squads"].append(squad(1, "boss", [], 108, 40, [-1, 0]))

# 小さい戦い（試作04の地図）
small = {"id": "proto_army_small", "name": "試作：小さな部隊戦", "map": "maps/hill.json", "squads": [
    squad(0, "knight", [{"type": "soldier", "count": 7}], 14, 14, [1, 0]),
    squad(0, "knight", [{"type": "soldier", "count": 7}], 14, 21, [1, 0]),
    squad(0, "knight", [{"type": "archer", "count": 7}], 9, 17.5, [1, 0]),
    squad(0, "griffin", [{"type": "griffin", "count": 2}], 7, 25, [1, 0]),
    squad(1, "knight", [{"type": "soldier", "count": 7}], 40, 19, [-1, 0]),
    squad(1, "knight", [{"type": "soldier", "count": 7}], 40, 26, [-1, 0]),
    squad(1, "knight", [{"type": "archer", "count": 7}], 36, 15, [-1, 0]),
    squad(1, "boss", [], 51, 22, [-1, 0]),
]}

data = sys.argv[1]
os.makedirs(os.path.join(data, "maps"), exist_ok=True)
write_map(os.path.join(data, "maps", "field_large.json"), mp)
for name, st in (("stage.json", stage), ("stage_small.json", small)):
    with open(os.path.join(data, name), "w", encoding="utf-8") as f:
        f.write("{\n")
        f.write(' "id": %s,\n "name": %s,\n "map": %s,\n "squads": [\n' % (
            json.dumps(st["id"]), json.dumps(st["name"], ensure_ascii=False), json.dumps(st["map"])))
        f.write(",\n".join("  " + json.dumps(s, ensure_ascii=False) for s in st["squads"]))
        f.write("\n ]\n}\n")
n = sum(1 + sum(t["count"] for t in s["troops"]) for s in stage["squads"])
print("ok", data, "units in stage.json:", n)
