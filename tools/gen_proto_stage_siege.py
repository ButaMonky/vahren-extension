"""試作08用：攻城戦を試す地図と戦闘の設定を作るスクリプト。
使い方: python tools/gen_proto_stage_siege.py <data フォルダ>
  → <data>/maps/castle.json（石の城：城壁・塔・内側の階段・門・堀と橋・町）
     <data>/stage_siege.json（西から攻める。守り側の弓兵は城壁の上に並ぶ）
城壁・塔・階段・橋は「足場の物」（上に乗れる高さを持つ物）。素材ライブラリ「共通」の物を使う。
"""
import json
import math
import os
import random
import sys

W, H = 72, 52
rnd = random.Random(3)
ter = [["g"] * W for _ in range(H)]
hgt = [[4] * W for _ in range(H)]
edge = [["0"] * W for _ in range(H)]
objects = []


def obj(id_, x, y, h=None, d=None, team=None):
    o = {"id": id_, "x": x, "y": y}
    if team is not None:
        o["team"] = team
    if h is not None:
        o["h"] = h
    if d:
        o["dir"] = d
    objects.append(o)


# 城の範囲（内側）
X0, Y0, X1, Y1 = 40, 14, 62, 38
WALL_H, TOWER_H = 18, 26
# 堀（城壁の1マス外を囲む）
for y in range(Y0 - 3, Y1 + 4):
    for x in range(X0 - 3, X1 + 4):
        ring = (x in (X0 - 3, X0 - 2) or x in (X1 + 2, X1 + 3) or y in (Y0 - 3, Y0 - 2) or y in (Y1 + 2, Y1 + 3))
        if ring and X0 - 3 <= x <= X1 + 3 and Y0 - 3 <= y <= Y1 + 3:
            ter[y][x] = "w"
            hgt[y][x] = 1
            edge[y][x] = "1"
# 城の中は石畳っぽく（土の道）
for y in range(Y0 - 1, Y1 + 2):
    for x in range(X0 - 1, X1 + 2):
        ter[y][x] = "d"
# 城壁（ふち）と四隅の塔。西の真ん中は門
GATE_Y = (Y0 + Y1) // 2
for x in range(X0 - 1, X1 + 2):
    for y in (Y0 - 1, Y1 + 1):
        obj("wall_stone", x, y, WALL_H)
for y in range(Y0, Y1 + 1):
    for x in (X0 - 1, X1 + 1):
        if x == X0 - 1 and GATE_Y - 1 <= y <= GATE_Y + 1:
            continue
        obj("wall_stone", x, y, WALL_H)
# 塔は城壁の上に積む（城壁の上の面から +8）
for (x, y) in ((X0 - 1, Y0 - 1), (X1 + 1, Y0 - 1), (X0 - 1, Y1 + 1), (X1 + 1, Y1 + 1), (X0 - 1, GATE_Y - 2), (X0 - 1, GATE_Y + 2)):
    obj("wall_tower", x, y, TOWER_H - WALL_H)
# 門と、堀にかかる橋
for y in range(GATE_Y - 1, GATE_Y + 2):
    obj("gate_wood", X0 - 1, y, team=1)   # 守り側の城門（攻め手が自分から狙う）
    for x in (X0 - 3, X0 - 2):
        obj("bridge_wood", x, y, 2)
# 内側の階段（西の城壁に登る。北と南に1か所ずつ。上る向き：西 = 2）
for sy in (Y0 + 2, Y1 - 2):
    for k, x in enumerate((X0 + 2, X0 + 1, X0)):
        obj("stairs_stone", x, sy, 6 * (k + 1), 2)
# 町（家・天幕・小物）
for (id_, x, y) in (("house", 50, 18), ("house_long", 54, 30), ("house_small", 58, 22), ("house_small", 47, 33),
                   ("well", 52, 25), ("statue", 56, 26), ("barrel", 46, 20), ("crates", 46, 21), ("cart", 49, 28),
                   ("haystack", 60, 34), ("torch", 44, 24), ("torch", 44, 28), ("flag_red", 60, 16)):
    obj(id_, x, y)
# 城壁の上に松明と旗（物の上に物を積む）
for (id_, x, y) in (("torch", X0 - 1, Y0 + 4), ("torch", X0 - 1, Y1 - 4), ("flag_red", X1 + 1, GATE_Y)):
    obj(id_, x, y)
# 攻め側の陣（西）
for (id_, x, y) in (("tent_blue", 6, 16), ("tent_blue", 8, 34), ("flag_blue", 9, 25), ("campfire", 7, 25), ("cannon", 14, 22), ("cannon", 14, 29)):
    obj(id_, x, y)
# 世界樹（どちらのものでもない。マップギミックの「燃える範囲」で燃えて焦げる）と雪だるま
obj("world_tree", 22, 40)
for (x, y) in ((18, 6), (21, 5), (24, 7)):
    obj("snowman", x, y)
# 木・岩
for _ in range(60):
    x, y = rnd.randrange(W), rnd.randrange(H)
    if ter[y][x] == "g" and not (X0 - 5 <= x <= X1 + 5 and Y0 - 5 <= y <= Y1 + 5) and x > 16:
        obj(rnd.choice(["tree_round", "tree_round2", "tree_pine", "bush", "rock_big"]), x, y)

mp = {
    "format": "vahren-map", "version": 1, "name": "試作：石の城", "size": [W, H],
    "terrain_palette": {"g": "grass", "d": "dirt", "w": "water"},
    "terrain": ["".join(r) for r in ter],
    "height": ["".join("%02x" % v for v in row) for row in hgt],
    "edge": ["".join(r) for r in edge],
    "objects": objects,
    "points": {"門": [X0 - 0.5, GATE_Y + 0.5], "天守": [52.5, 26.5]},
    "areas": {"城の中": [[X0, Y0], [X1, Y1]]},
    "zones": [],
    "deploy": [
        {"name": "西からの攻め口", "role": "attack", "dir": "west", "rect": [[3, 12], [12, 40]]},
        {"name": "西の城壁の上（弓兵）", "role": "defend", "rect": [[X0 - 1, Y0], [X0 - 1, Y1]], "formation": "line", "hold": True},
        {"name": "城の中", "role": "defend", "rect": [[X0 + 3, Y0 + 3], [X1 - 3, Y1 - 3]]},
    ],
    "gimmicks": ["gimmicks/castle_fire.json"],
}

squads = []
# 守り側：弓兵は城壁の上（配置区域の1つ目）、歩兵は城の中（2つ目）。区域には順番に振り分けられるので、交互に並べる
for i in range(4):
    squads.append({"team": 1, "leader": "knight", "troops": [{"type": "archer", "count": 5}]})
    squads.append({"team": 1, "leader": "knight", "troops": [{"type": "soldier", "count": 9}]})
for i in range(9):
    squads.append({"team": 0, "leader": "knight", "troops": [{"type": "soldier", "count": 11}]})
for i in range(4):
    squads.append({"team": 0, "leader": "knight", "troops": [{"type": "archer", "count": 11}]})
squads.append({"team": 0, "leader": "griffin", "troops": [{"type": "griffin", "count": 4}]})
stage = {"id": "proto_siege", "name": "試作：攻城戦", "map": "maps/castle.json",
         "sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}}, "squads": squads}


def write_map(path, m):
    with open(path, "w", encoding="utf-8") as f:
        f.write("{\n")
        keys = list(m.keys())
        for i, k in enumerate(keys):
            v = m[k]
            end = ",\n" if i < len(keys) - 1 else "\n"
            if k in ("terrain", "height", "edge"):
                f.write(' "%s": [\n' % k + ",\n".join('  "%s"' % r for r in v) + "\n ]" + end)
            elif k in ("objects", "deploy") and v:
                f.write(' "%s": [\n' % k + ",\n".join("  " + json.dumps(o, ensure_ascii=False) for o in v) + "\n ]" + end)
            else:
                f.write(' "%s": %s' % (k, json.dumps(v, ensure_ascii=False)) + end)
        f.write("}\n")


fire = {"format": "vahren-gimmick", "version": 1, "name": "世界樹が燃える（試し）", "start": {"type": "time", "t": 0},
        "tracks": [{"type": "hazard", "comment": "世界樹に火がつく（毎秒のダメージ）", "t0": 2, "t1": 80, "shape": "circle",
                    "center": [23.5, 41.5], "radius": 1.6, "dps": 140}]}

data = sys.argv[1]
with open(os.path.join(data, "gimmicks", "castle_fire.json"), "w", encoding="utf-8") as f:
    json.dump(fire, f, ensure_ascii=False, indent=1)
write_map(os.path.join(data, "maps", "castle.json"), mp)
with open(os.path.join(data, "stage_siege.json"), "w", encoding="utf-8") as f:
    f.write("{\n")
    for k in ("id", "name", "map", "sides"):
        f.write(' "%s": %s,\n' % (k, json.dumps(stage[k], ensure_ascii=False)))
    f.write(' "squads": [\n' + ",\n".join("  " + json.dumps(s, ensure_ascii=False) for s in squads) + "\n ]\n}\n")
print("ok 物", len(objects))
