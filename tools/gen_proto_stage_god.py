"""試作08用：戦闘中のマップ切り替えを試す地図2枚と戦闘の設定を作るスクリプト。
使い方: python tools/gen_proto_stage_god.py <data フォルダ>
  → <data>/maps/shrine.json（丘の上の神殿）
     <data>/maps/god_castle.json（神の城。同じ 64×48 マス）
     <data>/stage_god.json（神との戦い。神の体力が半分を切ると、白い光とともに神の城へ移る。位置はそのまま）
     <data>/stage_god_arrive.json（同じ戦いで、移るときに「到着区域」へ並べ直す版）
部隊の位置は書かず、地図の配置区域に自動で並べる。
"""
import json
import math
import os
import random
import sys

W, H = 64, 48
rnd = random.Random(11)


def blank(fill, h):
    return [[fill] * W for _ in range(H)], [[float(h)] * W for _ in range(H)], [["0"] * W for _ in range(H)]


def to_map(name, palette, ter, hgt, edge, objects, deploy, points, areas):
    hint = [[max(0, min(255, int(round(v)))) for v in row] for row in hgt]
    return {
        "format": "vahren-map", "version": 1, "name": name, "size": [W, H],
        "terrain_palette": palette,
        "terrain": ["".join(r) for r in ter],
        "height": ["".join("%02x" % v for v in row) for row in hint],
        "edge": ["".join(r) for r in edge],
        "objects": objects, "points": points, "areas": areas, "zones": [], "deploy": deploy, "gimmicks": [],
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
            elif k in ("objects", "zones", "deploy") and v:
                f.write(' "%s": [\n' % k + ",\n".join("  " + json.dumps(o, ensure_ascii=False) for o in v) + "\n ]" + end)
            else:
                f.write(' "%s": %s' % (k, json.dumps(v, ensure_ascii=False)) + end)
        f.write("}\n")


def rect(x0, y0, x1, y1):
    return [[x0, y0], [x1, y1]]


# ---- 1枚目：丘の上の神殿 ----
ter, hgt, edge = blank("g", 4)
for y in range(H):
    for x in range(W):
        hgt[y][x] = 4 + math.sin(x * 0.2) * math.cos(y * 0.17) * 0.8
        d = math.hypot(x - 46, (y - 24) * 1.1)
        hgt[y][x] = max(hgt[y][x], 22 - d * 1.6)
        if d < 3.5:
            ter[y][x] = "r"
        elif 10 < d < 14 and rnd.random() < 0.5:
            ter[y][x] = "f"
# 小川
for y in range(H):
    cx = 22 + int(round(2 * math.sin(y / 6.0)))
    for x in (cx, cx + 1):
        ter[y][x] = "s"
        hgt[y][x] = 3
objects = [{"id": "wall_stone", "x": 46 + dx, "y": 24 + dy} for dx, dy in ((-3, -3), (3, -3), (-3, 3), (3, 3))]
shrine = to_map("試作：丘の上の神殿", {"g": "grass", "r": "rock", "f": "forest", "s": "shallow"}, ter, hgt, edge, objects,
                [{"name": "西からの攻め口", "role": "attack", "dir": "west", "rect": rect(2, 10, 9, 37)},
                 {"name": "神殿の守り", "role": "defend", "rect": rect(40, 17, 52, 31)}],
                {"神殿": [46.5, 24.5]}, {})

# ---- 2枚目：神の城（白い石の床・堀・高い台） ----
ter, hgt, edge = blank("n", 6)
for y in range(H):
    for x in range(W):
        # 中央の高い台（段差を残す縁）
        if 36 <= x <= 56 and 14 <= y <= 34:
            hgt[y][x] = 16
            edge[y][x] = "1"
            if x in (36, 56) or y in (14, 34):
                ter[y][x] = "r"
        # 台への坂道（西側、ゆるやか）
        if 26 <= x < 36 and 22 <= y <= 26:
            hgt[y][x] = 6 + (x - 26) + 0.5
            ter[y][x] = "r"
            edge[y][x] = "0"
# 堀（台のまわり）。坂道の所は橋
for y in range(10, 39):
    for x in range(32, 61):
        inner = 35 <= x <= 57 and 13 <= y <= 35
        if not inner and not (26 <= x < 36 and 22 <= y <= 26):
            ter[y][x] = "w"
            hgt[y][x] = 2
            edge[y][x] = "1"
# 柱のような城壁
objects = []
for x in range(38, 56, 4):
    objects.append({"id": "wall_stone", "x": x, "y": 15})
    objects.append({"id": "wall_stone", "x": x, "y": 33})
castle = to_map("試作：神の城", {"n": "snow", "r": "rock", "w": "water"}, ter, hgt, edge, objects,
                [{"name": "青の到着", "role": "arrive", "team": 0, "rect": rect(4, 12, 14, 36)},
                 {"name": "赤の到着", "role": "arrive", "team": 1, "rect": rect(40, 18, 52, 30)}],
                {"玉座": [50.5, 24.5]}, {})


# ---- 戦闘の設定 ----
def squad(team, leader, troops):
    return {"team": team, "leader": leader, "troops": troops}


squads = [squad(1, "boss", [])]            # 部隊の番号 0 = 神（イベントが番号で呼ぶ）
for i in range(5):
    squads.append(squad(1, "knight", [{"type": "soldier", "count": 9}]))
for i in range(8):
    squads.append(squad(0, "knight", [{"type": "soldier", "count": 11}]))
for i in range(4):
    squads.append(squad(0, "knight", [{"type": "archer", "count": 11}]))
squads.append(squad(0, "griffin", [{"type": "griffin", "count": 4}]))


def stage(mode, sid, name):
    return {
        "id": sid, "name": name, "map": "maps/shrine.json",
        "sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
        "events": [{"name": "神の城へ", "when": {"type": "squad_hp_below", "squad": 0, "ratio": 0.5},
                    "do": [{"type": "switch_map", "map": "maps/god_castle.json", "mode": mode, "delay": 1.2, "effect": "white"}]}],
        "squads": squads,
    }


def write_stage(path, st):
    with open(path, "w", encoding="utf-8") as f:
        f.write("{\n")
        for k in ("id", "name", "map", "sides", "events"):
            f.write(' "%s": %s,\n' % (k, json.dumps(st[k], ensure_ascii=False)))
        f.write(' "squads": [\n' + ",\n".join("  " + json.dumps(s, ensure_ascii=False) for s in st["squads"]) + "\n ]\n}\n")


data = sys.argv[1]
write_map(os.path.join(data, "maps", "shrine.json"), shrine)
write_map(os.path.join(data, "maps", "god_castle.json"), castle)
write_stage(os.path.join(data, "stage_god.json"), stage("keep", "proto_god", "試作：神との戦い（位置そのまま）"))
write_stage(os.path.join(data, "stage_god_arrive.json"), stage("arrive", "proto_god_arrive", "試作：神との戦い（到着区域へ）"))
print("ok", sum(1 + sum(t["count"] for t in s["troops"]) for s in squads), "units")
