"""試作07用：川の谷の地図（96×64）・部隊の配置・災害ギミックの台本を作るスクリプト。
使い方: python tools/gen_proto_stage_disaster.py <data フォルダ>
  → <data>/maps/valley.json（地図）
     <data>/stage.json（部隊の配置。ギミックの台本を指す）
     <data>/gimmicks/storm.json（嵐の台本：雨 → 川の氾濫 → 土砂崩れ）
台本は手で書き直してよい。土砂崩れのマスの変化だけは計算が面倒なので、このスクリプトで作る。
"""
import json
import math
import os
import random
import sys

W, H = 96, 64
rnd = random.Random(7)


def noise(x, y):
    return (math.sin(x * 0.17 + 0.3) * math.cos(y * 0.21 + 1.1) * 0.6
            + math.sin((x - y) * 0.09) * 0.4)


ter = [["g"] * W for _ in range(H)]
hgt = [[4.0 + noise(x, y) for x in range(W)] for y in range(H)]
edge = [["0"] * W for _ in range(H)]

# 川（北から南へ）。岸は段差を残す
river_x = [52 + int(round(3 * math.sin(y / 8.0))) for y in range(H)]
# 東の低い河原（氾濫で水につかる所）。川から離れるほど少しずつ高くなる
for y in range(H):
    for x in range(river_x[y] + 2, min(W, river_x[y] + 22)):
        d = x - river_x[y]
        hgt[y][x] = 1.0 + d * 0.16 + noise(x, y) * 0.3
        if 6 < d < 12 and (x * 7 + y * 3) % 5 == 0:
            ter[y][x] = "k"   # ところどころ湿地
# 西の丘（土砂崩れが起きる東向きの斜面に林）
HX, HY = 22, 32
for y in range(H):
    for x in range(W):
        d = math.hypot(x - HX, (y - HY) * 1.15)
        hgt[y][x] = max(hgt[y][x], 40 - d * 3.4)
for y in range(H):
    for x in range(W):
        d = math.hypot(x - HX, (y - HY) * 1.15)
        if 3 < d < 10 and x > HX - 2 and rnd.random() < 0.85:
            ter[y][x] = "f"
        elif d <= 3:
            ter[y][x] = "r"
# 丘のふもとを南北に通る道と、橋へ向かう東西の道
for y in range(H):
    for x in (34, 35):
        ter[y][x] = "d"
for y in (31, 32):
    for x in range(34, W):
        if ter[y][x] != "w":
            ter[y][x] = "d"
# 川（水・高さ0・段差の岸）
for y in range(H):
    for x in range(river_x[y] - 1, river_x[y] + 2):
        ter[y][x] = "w"
        hgt[y][x] = 0
        edge[y][x] = "1"
# 浅瀬（北と南）と橋（真ん中）
for fy in (9, 10, 53, 54):
    for x in range(river_x[fy] - 1, river_x[fy] + 2):
        ter[fy][x] = "s"
for by in (31, 32):
    for x in range(river_x[by] - 1, river_x[by] + 2):
        ter[by][x] = "d"
        hgt[by][x] = 4
        edge[by][x] = "0"
# 東の森
for cx, cy, r in ((84, 14, 5), (88, 50, 4)):
    for y in range(max(0, cy - r), min(H, cy + r + 1)):
        for x in range(max(0, cx - r), min(W, cx + r + 1)):
            if math.hypot(x - cx, y - cy) <= r + rnd.random() and ter[y][x] == "g":
                ter[y][x] = "f"

hint = [[max(0, min(255, int(round(v)))) for v in row] for row in hgt]
mp = {
    "format": "vahren-map",
    "version": 1,
    "name": "試作：嵐の谷",
    "size": [W, H],
    "terrain_palette": {"g": "grass", "d": "dirt", "f": "forest", "r": "rock", "w": "water",
                        "s": "shallow", "k": "marsh"},
    "terrain": ["".join(r) for r in ter],
    "height": ["".join("%02x" % v for v in row) for row in hint],
    "edge": ["".join(r) for r in edge],
    "objects": [],
    "points": {"blue_start": [14, 32], "red_start": [80, 32]},
    "areas": {"flood_plain": [[river_x[0] - 2, 0], [river_x[0] + 22, H - 1]]},
    "zones": [],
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
                f.write(' "%s": [' % k + ",".join("\n  " + json.dumps(o, ensure_ascii=False) for o in v) + ("\n ]" if v else "]") + end)
            else:
                f.write(' "%s": %s' % (k, json.dumps(v, ensure_ascii=False)) + end)
        f.write("}\n")


# ---- 土砂崩れ：丘の東の斜面が削れて、ふもとの道に土砂が積もる ----
SLIDE_Y0, SLIDE_Y1 = 26, 38
slide = []          # [x, y, 高さの変化, 変わった後の地形, 遅れ（秒）]
for y in range(SLIDE_Y0, SLIDE_Y1 + 1):
    w = math.sin((y - SLIDE_Y0 + 0.5) / (SLIDE_Y1 - SLIDE_Y0 + 1) * math.pi)   # 真ん中ほど大きく崩れる
    for x in range(24, 41):
        src = math.exp(-((x - 28.5) / 2.6) ** 2) * 11 * w          # 削れる量
        dep = math.exp(-((x - 35.5) / 2.8) ** 2) * 7 * w           # 積もる量
        dh = int(round(dep - src))
        if abs(dh) < 1:
            continue
        new_h = max(0, hint[y][x] + dh)
        dh = new_h - hint[y][x]
        t = "d" if abs(dh) >= 2 else ""
        if dh >= 4 and (x + y) % 3 == 0:
            t = "r"   # 大きな岩の混じった所
        delay = round(max(0.0, (x - 24) * 0.11 + abs(y - 32) * 0.04), 2)
        slide.append([x, y, dh, mp["terrain_palette"].get(t, "") if t else "", delay])

# ---- 部隊 ----
def squad(team, leader, troops, x, y, facing):
    return {"team": team, "leader": leader, "troops": troops, "x": x, "y": y, "facing": facing}


squads = []
for i in range(9):
    squads.append(squad(0, "knight", [{"type": "soldier", "count": 11}], 14, 12 + i * 5.0, [1, 0]))
for i in range(5):
    squads.append(squad(0, "knight", [{"type": "archer", "count": 11}], 8, 18 + i * 7.0, [1, 0]))
squads.append(squad(0, "griffin", [{"type": "griffin", "count": 4}], 10, 6, [1, 0]))
for i in range(9):
    squads.append(squad(1, "knight", [{"type": "soldier", "count": 11}], 80, 12 + i * 5.0, [-1, 0]))
for i in range(5):
    squads.append(squad(1, "knight", [{"type": "archer", "count": 11}], 86, 18 + i * 7.0, [-1, 0]))
squads.append(squad(1, "boss", [], 88, 32, [-1, 0]))

stage = {"id": "proto_storm", "name": "試作：嵐の谷の戦い", "map": "maps/valley.json",
         "gimmicks": ["gimmicks/storm.json"], "squads": squads}

# ---- 嵐の台本 ----
# 時間はすべて「ギミックが始まってからの秒」。keys は [秒, 値, つなぎ方] の並び（つなぎ方はその点から次の点まで）
#   つなぎ方：linear（まっすぐ）/ in（ゆっくり始まる）/ out（ゆっくり終わる）/ inout / step（次の点で急に変わる）
SL = 26.0   # 土砂崩れの始まり
storm = {
    "format": "vahren-gimmick",
    "version": 1,
    "name": "嵐：川の氾濫と土砂崩れ",
    "start": {"type": "time", "t": 0},
    "tracks": [
        {"type": "rain", "comment": "雨の強さ（0〜1）", "keys": [[3, 0, "in"], [9, 1, "linear"], [48, 1, "out"], [62, 0.3]]},
        {"type": "screen", "comment": "画面の暗さと色合い", "darken": [[3, 0, "inout"], [9, 0.38, "linear"], [48, 0.38, "inout"], [62, 0.2]],
         "tint": [[3, "#ffffff", "inout"], [9, "#b8c8e8"]]},
        {"type": "lightning", "at": [12.0, 19.5, 24.8, 33.0, 41.0]},
        {"type": "sound", "at": 3, "sound": "rain_loop", "loop": True, "volume": [[3, -40, "out"], [9, -8, "linear"], [48, -8, "inout"], [62, -18]]},
        {"type": "sound_each_lightning", "sound": "thunder", "delay": 0.6, "volume": -2},
        {"type": "flood", "comment": "川の水位が上がり、つながった低い土地が浅瀬になる",
         "t0": 14, "t1": 40, "ease": "inout", "area": [[30, 0], [80, H - 1]], "rise": 3,
         "terrain": "shallow", "splash": True},
        {"type": "sound", "at": 14, "sound": "water_rush", "loop": True, "volume": [[14, -40, "out"], [22, -10, "linear"], [40, -10, "inout"], [55, -24]]},
        {"type": "sound", "at": SL - 0.6, "sound": "rumble", "volume": [[SL - 0.6, 0]]},
        {"type": "shake", "keys": [[SL - 0.4, 0, "out"], [SL + 0.3, 6, "in"], [SL + 4.5, 0]]},
        {"type": "terrain", "comment": "土砂崩れ。cells は [x, y, 高さの変化, 変わった後の地形（空なら変えない）, 遅れ（秒）]",
         "t0": SL, "duration": 2.2, "ease": "in", "cells": slide},
        {"type": "particles", "preset": "dust", "t0": SL, "t1": SL + 6, "area": [[25, SLIDE_Y0], [39, SLIDE_Y1]], "rate": [[SL, 0, "out"], [SL + 0.8, 1, "linear"], [SL + 3, 1, "in"], [SL + 6, 0]]},
        {"type": "particles", "preset": "debris", "t0": SL, "t1": SL + 3.2, "area": [[26, SLIDE_Y0 + 2], [33, SLIDE_Y1 - 2]], "rate": [[SL, 1, "linear"], [SL + 3.2, 0]]},
        {"type": "sprite", "comment": "転がり落ちる岩（コマ送りの絵）。path は [秒, x, y] の並び", "anim": "boulder", "fps": 14,
         "paths": [[[SL + 0.2, 27, 30], [SL + 1.6, 33, 30.5], [SL + 2.6, 38, 31]],
                   [[SL + 0.5, 28, 34], [SL + 1.8, 34, 34.4], [SL + 2.9, 39.5, 34]],
                   [[SL + 0.9, 28, 27.5], [SL + 2.1, 33.5, 28], [SL + 3.0, 37, 28.3]]]},
        {"type": "hazard", "comment": "土砂に巻き込まれる範囲（手で置いた大まかな四角）", "t0": SL + 0.6, "t1": SL + 3.4,
         "shape": "rect", "rect": [[29, SLIDE_Y0 + 1], [39, SLIDE_Y1 - 1]], "dps": 30, "push": [2.4, 0]},
    ],
}

data = sys.argv[1]
os.makedirs(os.path.join(data, "maps"), exist_ok=True)
os.makedirs(os.path.join(data, "gimmicks"), exist_ok=True)
write_map(os.path.join(data, "maps", "valley.json"), mp)
with open(os.path.join(data, "stage.json"), "w", encoding="utf-8") as f:
    f.write("{\n")
    for k in ("id", "name", "map", "gimmicks"):
        f.write(' "%s": %s,\n' % (k, json.dumps(stage[k], ensure_ascii=False)))
    f.write(' "squads": [\n' + ",\n".join("  " + json.dumps(s, ensure_ascii=False) for s in stage["squads"]) + "\n ]\n}\n")
with open(os.path.join(data, "gimmicks", "storm.json"), "w", encoding="utf-8") as f:
    f.write("{\n")
    for k in ("format", "version", "name", "start"):
        f.write(' "%s": %s,\n' % (k, json.dumps(storm[k], ensure_ascii=False)))
    parts = []
    for tr in storm["tracks"]:
        if tr["type"] == "terrain":
            body = dict(tr)
            cells = body.pop("cells")
            s = json.dumps(body, ensure_ascii=False)[:-1]
            s += ', "cells": [\n' + ",\n".join("    " + json.dumps(c, ensure_ascii=False) for c in cells) + "\n  ]}"
            parts.append("  " + s)
        else:
            parts.append("  " + json.dumps(tr, ensure_ascii=False))
    f.write(' "tracks": [\n' + ",\n".join(parts) + "\n ]\n}\n")
n = sum(1 + sum(t["count"] for t in s["troops"]) for s in squads)
print("ok", data, "units:", n, "slide cells:", len(slide))
