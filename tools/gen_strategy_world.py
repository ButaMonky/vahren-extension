# 試作09 の戦略マップ（1枚絵）とシナリオのデータを作る。絵は自作（手続きで描く）
#   使い方: python3 tools/gen_strategy_world.py prototypes/09_strategy/data
import json, math, os, random, sys
from PIL import Image, ImageDraw

data = sys.argv[1]
out = os.path.join(data, "strategy")
os.makedirs(out, exist_ok=True)
S = 3                      # 1ドット = 3画素（整数倍で拡大）
W, H = 500, 360            # 元の小さな絵の大きさ → 1500×1080

# ---------- 拠点（1500×1080 の座標） ----------
BASES = [
    # id, 名前, x, y, 種類, 地方, 収入
    ("b01", "アルデン城", 300, 230, "castle", "north", 140),
    ("b02", "ノルト村", 160, 380, "town", "north", 60),
    ("b03", "白樺の砦", 450, 380, "fort", "north", 70),
    ("b15", "雪原の砦", 760, 170, "fort", "north", 70),
    ("b04", "カルム城", 1230, 250, "castle", "east", 140),
    ("b05", "鉄の町", 1050, 390, "town", "east", 110),
    ("b06", "東の港", 1360, 500, "town", "east", 100),
    ("b16", "浜の村", 1150, 700, "town", "east", 60),
    ("b07", "リーフ城", 780, 900, "castle", "south", 140),
    ("b08", "麦の町", 560, 790, "town", "south", 110),
    ("b09", "湖畔の町", 990, 860, "town", "south", 90),
    ("b10", "夜霧城", 210, 820, "castle", "west", 130),
    ("b11", "沼の村", 360, 640, "town", "west", 60),
    ("b12", "世界樹の森", 760, 560, "forest", "center", 50),
    ("b13", "峠の関所", 600, 420, "fort", "center", 70),
    ("b14", "古城跡", 920, 520, "ruin", "center", 40),
]
ROADS = [("b01", "b02"), ("b01", "b03"), ("b01", "b15"), ("b02", "b11"), ("b03", "b13"), ("b15", "b13"), ("b15", "b05"),
         ("b04", "b05"), ("b04", "b06"), ("b05", "b14"), ("b06", "b16"), ("b05", "b16"),
         ("b07", "b08"), ("b07", "b09"), ("b09", "b16"), ("b08", "b11"), ("b08", "b12"), ("b12", "b13"), ("b12", "b14"),
         ("b12", "b09"), ("b10", "b11"), ("b10", "b08"), ("b11", "b13"), ("b14", "b16")]

# ---------- 地面の絵 ----------
rnd = random.Random(7)
def noise_grid(n, seed):
    r = random.Random(seed)
    return [[r.random() for _ in range(n + 1)] for _ in range(n + 1)]
grids = [(noise_grid(6, 1), 6, 1.0), (noise_grid(12, 2), 12, 0.5), (noise_grid(24, 3), 24, 0.25), (noise_grid(48, 4), 48, 0.12)]
def smooth(t): return t * t * (3 - 2 * t)
def value(gx, gy, g, n):
    x, y = gx * n, gy * n
    x0, y0 = int(x), int(y)
    fx, fy = smooth(x - x0), smooth(y - y0)
    x1, y1 = min(x0 + 1, n), min(y0 + 1, n)
    a = g[y0][x0] * (1 - fx) + g[y0][x1] * fx
    b = g[y1][x0] * (1 - fx) + g[y1][x1] * fx
    return a * (1 - fy) + b * fy
def raw(px, py):
    u, v = px / W, py / H
    return sum(value(u, v, g, n) * a for g, n, a in grids) / 1.87
def height(px, py):
    u, v = px / W, py / H
    h = raw(px, py)
    # 拠点のまわりは陸地にする
    for b in BASES:
        d = math.hypot(px - b[2] / S, py - b[3] / S)
        h += 0.35 * math.exp(-(d / 38) ** 2)
    # 端は海
    edge = min(u, v, 1 - u, 1 - v)
    h -= max(0, 0.08 - edge) * 5
    return h
SEA = 0.5
img = Image.new("RGB", (W, H))
px = img.load()
hm = [[height(x, y) for x in range(W)] for y in range(H)]
rm = [[raw(x, y) for x in range(W)] for y in range(H)]
for y in range(H):
    for x in range(W):
        h = hm[y][x]
        lat = y / H
        if h < SEA - 0.06:
            c = (38, 74, 128)
        elif h < SEA:
            c = (58, 104, 160)
        elif h < SEA + 0.025:
            c = (214, 200, 150)                       # 砂浜
        elif rm[y][x] > 0.66 and min(math.hypot(x - b[2] / S, y - b[3] / S) for b in BASES) > 14:
            c = (236, 240, 246) if rm[y][x] > 0.71 else (128, 118, 104)   # 山（雪をかぶる）
        else:
            snow = lat + (value(x / W, y / H, grids[2][0], 24) - 0.5) * 0.12 < 0.2
            c = (196, 214, 210) if snow else (112, 158, 80)
            if value(x / W, y / H, grids[3][0], 48) > 0.62 and h < 0.7:
                c = (170, 190, 186) if snow else (62, 110, 58)   # 森
        # 少しだけ明るさのむら
        k = 1.0 + (rnd.random() - 0.5) * 0.06
        px[x, y] = tuple(max(0, min(255, int(v * k))) for v in c)
d = ImageDraw.Draw(img)
# 世界樹の森（真ん中の大きな木）
cx, cy = 760 // S, 560 // S
for r in range(14, 0, -2):
    d.ellipse([cx - r, cy - r - 6, cx + r, cy + r - 6], fill=(40 + r * 3, 100 + r * 4, 46))
d.rectangle([cx - 1, cy - 2, cx + 1, cy + 4], fill=(96, 66, 40))
# 川（東の山から南の湖へ）
pts = [(1000, 340), (1000, 470), (960, 600), (1040, 720), (1070, 860)]
for i in range(len(pts) - 1):
    a, b = pts[i], pts[i + 1]
    d.line([(a[0] / S, a[1] / S), (b[0] / S, b[1] / S)], fill=(70, 120, 176), width=2)
d.ellipse([1030 / S, 850 / S, 1130 / S, 910 / S], fill=(70, 120, 176))
# 海辺の縁取り
img2 = img.copy()
p2 = img2.load()
for y in range(1, H - 1):
    for x in range(1, W - 1):
        if hm[y][x] >= SEA and any(hm[y + dy][x + dx] < SEA for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
            p2[x, y] = (88, 78, 60)
img2 = img2.resize((W * S, H * S), Image.NEAREST)
img2.save(os.path.join(out, "world.png"))

# ---------- シナリオ ----------
MAPS = {
    "castle": {"default": "maps/st_castle.json", "winter": "maps/st_castle_winter.json"},
    "fort": {"default": "maps/st_castle.json", "winter": "maps/st_castle_winter.json"},
    "town": {"default": "maps/st_field.json", "winter": "maps/st_field_winter.json"},
    "forest": {"default": "maps/st_field.json", "winter": "maps/st_field_winter.json"},
    "ruin": {"default": "maps/st_field.json", "winter": "maps/st_field_winter.json"},
}
TAGS = {"b01": ["school"], "b04": ["school"], "b07": ["school"], "b10": ["school"], "b12": ["griffin_nest"], "b14": ["ruins"]}
bases = []
for (bid, name, x, y, kind, region, inc) in BASES:
    bases.append({"id": bid, "name": name, "x": x, "y": y, "kind": kind, "region": region, "income": inc,
                  "tags": TAGS.get(bid, []), "maps": MAPS[kind]})
factions = [
    {"id": "blue", "name": "アルデン王国", "color": "#3b6fd8", "initiative": 62, "money": 600, "player": True, "capital": "b01"},
    {"id": "red", "name": "カルム帝国", "color": "#d84a3b", "initiative": 70, "money": 600, "capital": "b04"},
    {"id": "green", "name": "リーフ同盟", "color": "#3fa64a", "initiative": 55, "money": 600, "capital": "b07"},
    {"id": "purple", "name": "夜霧の国", "color": "#8a4fc8", "initiative": 66, "money": 500, "capital": "b10"},
    {"id": "wild", "name": "魔物", "color": "#7a7a7a", "neutral": True, "money": 0},
]
OWN = {"b01": "blue", "b02": "blue", "b03": "blue", "b04": "red", "b05": "red", "b06": "red",
       "b07": "green", "b08": "green", "b09": "green", "b10": "purple", "b11": "purple",
       "b12": "wild", "b14": "wild", "b15": "wild", "b13": "", "b16": ""}
for b in bases:
    b["owner"] = OWN[b["id"]]
pn = random.Random(11)
SYL = ["ア", "ル", "カ", "ミ", "ラ", "ノ", "ト", "セ", "リ", "オ", "ヴ", "エ", "ク", "ナ", "ロ", "ス", "ハ", "イ", "ユ", "ジ"]
def pname():
    return "".join(pn.choice(SYL) for _ in range(pn.randint(2, 4)))
persons = []
def add(pid, name, faction, base, troop, count, level=1, skills=None, leader="knight", cost=0):
    persons.append({"id": pid, "name": name, "faction": faction, "base": base, "leader": leader, "troop": troop,
                    "troops": count, "level": level, "skills": skills or [], "cost": cost})
k = 0
for f in factions[:4]:
    caps = [b["id"] for b in bases if b["owner"] == f["id"]]
    for i in range(6):
        k += 1
        base = caps[i % len(caps)]
        troop = "archer" if i % 3 == 2 else "soldier"
        skills = ["archery"] if troop == "archer" else []
        if i == 0:
            skills.append("command")
        add("p%02d" % k, pname(), f["id"], base, troop, 8 if i else 10, 2 if i == 0 else 1, skills)
# 魔物（どの勢力にも入らない。自分からは攻めない）
add("m01", "グリフォンの群れ", "wild", "b12", "griffin", 8, 2, [], "griffin")
add("m02", "森の番人", "wild", "b12", "griffin", 6, 1, [], "griffin")
add("m03", "古城の巨人", "wild", "b14", "soldier", 0, 3, [], "boss")
add("m04", "雪原の狼騎兵", "wild", "b15", "soldier", 10, 2, [], "knight")
# 在野の人材（拠点を取ると雇える）
for (base, troop, sk) in (("b13", "soldier", []), ("b13", "archer", ["archery"]), ("b16", "soldier", ["command"]), ("b06", "archer", ["archery"]), ("b09", "soldier", ["beast_tamer"])):
    k += 1
    add("p%02d" % k, pname(), "", base, troop, 0, 1, sk, cost=150)
scenario = {
    "format": "vahren-strategy", "version": 1, "name": "試作：四つの国",
    "map_image": "strategy/world.png", "start": {"year": 1, "month": 3},
    "bases": bases, "roads": [list(r) for r in ROADS], "factions": factions, "persons": persons,
}
with open(os.path.join(out, "scenario.json"), "w", encoding="utf-8") as f:
    json.dump(scenario, f, ensure_ascii=False, indent=1)

# ---------- 戦略のルール（季節・天気・兵の値段など） ----------
rules = {
    "months_per_round": 1,
    "seasons": [
        {"id": "spring", "name": "春", "months": [3, 4, 5]},
        {"id": "summer", "name": "夏", "months": [6, 7, 8]},
        {"id": "autumn", "name": "秋", "months": [9, 10, 11]},
        {"id": "winter", "name": "冬", "months": [12, 1, 2]},
    ],
    "initiative_jitter": 20,
    "weathers": {
        "clear": {"name": "晴れ", "color": "#f0c040", "gimmicks": []},
        "rain": {"name": "雨", "color": "#5a8ad8", "gimmicks": ["gimmicks/weather_rain.json"]},
        "storm": {"name": "嵐", "color": "#404a70", "gimmicks": ["gimmicks/weather_storm.json"]},
        "snow": {"name": "雪", "color": "#e8f0ff", "gimmicks": ["gimmicks/weather_snow.json"]},
    },
    "weather_table": {
        "default": {"spring": {"clear": 6, "rain": 3, "storm": 1}, "summer": {"clear": 6, "rain": 2, "storm": 2},
                    "autumn": {"clear": 6, "rain": 3, "storm": 1}, "winter": {"clear": 5, "snow": 4, "rain": 1}},
        "north": {"winter": {"snow": 7, "clear": 3}, "autumn": {"clear": 5, "rain": 3, "snow": 2}},
        "south": {"winter": {"clear": 6, "rain": 4}},
    },
    "troops": {
        "soldier": {"cost": 10},
        "archer": {"cost": 14, "requires_skill": "archery"},
        "griffin": {"cost": 40, "special": True},
    },
    "max_troops": {"base": 8, "per_level": 1, "skill_bonus": {"command": 4}},
    "defend_bonus": {"castle": 1.5, "fort": 1.3, "default": 1.1},
    "exp_per_win": 1, "exp_per_level": 3,
}
with open(os.path.join(out, "rules.json"), "w", encoding="utf-8") as f:
    json.dump(rules, f, ensure_ascii=False, indent=1)
skills = {
    "archery": {"name": "弓術", "help": "弓兵を雇える"},
    "command": {"name": "統率", "help": "率いる兵が4人多い"},
    "beast_tamer": {"name": "獣使い", "help": "グリフォンの巣でグリフォンを雇える"},
}
with open(os.path.join(out, "skills.json"), "w", encoding="utf-8") as f:
    json.dump(skills, f, ensure_ascii=False, indent=1)
# 内政のコマンド（ユーザーが足せる）
domestic = [
    {"id": "learn_archery", "name": "弓術を学ぶ", "target": "person", "cost": 150, "uses_action": True,
     "requires": [{"type": "base_tag", "tag": "school"}, {"type": "not_skill", "skill": "archery"}],
     "effects": [{"op": "add_skill", "skill": "archery"}, {"op": "log", "text": "{person} は弓術を身につけた"}],
     "help": "学校のある拠点で、弓術を学ぶ。弓兵を雇えるようになる"},
    {"id": "learn_command", "name": "統率を学ぶ", "target": "person", "cost": 250, "uses_action": True,
     "requires": [{"type": "base_tag", "tag": "school"}, {"type": "not_skill", "skill": "command"}, {"type": "min_level", "value": 2}],
     "effects": [{"op": "add_skill", "skill": "command"}, {"op": "log", "text": "{person} は統率を身につけた"}],
     "help": "レベル2以上。率いる兵が増える"},
    {"id": "learn_beast", "name": "獣使いに弟子入り", "target": "person", "cost": 300, "uses_action": True,
     "requires": [{"type": "base_tag", "tag": "griffin_nest"}, {"type": "not_skill", "skill": "beast_tamer"}],
     "effects": [{"op": "add_skill", "skill": "beast_tamer"}, {"op": "log", "text": "{person} は獣使いの技を覚えた"}],
     "help": "グリフォンの巣のある拠点で、獣使いの技を覚える"},
    {"id": "hire_griffin", "name": "グリフォン傭兵を雇う", "target": "person", "cost": 0, "uses_action": True,
     "requires": [{"type": "base_tag", "tag": "griffin_nest"}, {"type": "skill", "skill": "beast_tamer"}],
     "effects": [{"op": "set_troops", "type": "griffin", "count": "max"}, {"op": "log", "text": "{person} はグリフォンの傭兵を率いた"}],
     "price_per_troop": "griffin",
     "help": "特別な傭兵。獣使いの技が要る。値段は1頭ごと"},
    {"id": "hire_ruin_guard", "name": "古城の亡霊兵を雇う", "target": "person", "cost": 200, "uses_action": True,
     "requires": [{"type": "base_tag", "tag": "ruins"}],
     "effects": [{"op": "set_troops", "type": "soldier", "count": "max"}, {"op": "add_level", "value": 1}, {"op": "log", "text": "{person} は古城の亡霊兵を従えた（レベルが上がった）"}],
     "help": "古城跡でだけ雇える特別な兵。率いる者のレベルも上がる"},
    {"id": "develop", "name": "開発", "target": "base", "cost": 300, "uses_action": False, "once_per_turn": True,
     "requires": [],
     "effects": [{"op": "add_base", "key": "income", "value": 15}, {"op": "log", "text": "{base} を開発した（収入 +15）"}],
     "help": "拠点の収入を増やす（1ターンに1回）"},
    {"id": "build_school", "name": "学校を建てる", "target": "base", "cost": 500, "uses_action": False,
     "requires": [{"type": "not_base_tag", "tag": "school"}],
     "effects": [{"op": "add_tag", "tag": "school"}, {"op": "log", "text": "{base} に学校を建てた"}],
     "help": "技を学べるようになる"},
]
with open(os.path.join(out, "domestic.json"), "w", encoding="utf-8") as f:
    json.dump(domestic, f, ensure_ascii=False, indent=1)

# ---------- 戦略から使う戦闘の地図（試作08 の地図から作る。冬は草を雪に） ----------
maps = os.path.join(data, "maps")
def derive(src, dst, winter):
    m = json.load(open(os.path.join(maps, src), encoding="utf-8"))
    m["gimmicks"] = []
    m["name"] = m.get("name", "") + ("（冬）" if winter else "")
    if winter:
        for k, v in list(m["terrain_palette"].items()):
            if v in ("grass", "forest"):
                m["terrain_palette"][k] = "snow"
            if v == "water":
                m["terrain_palette"][k] = "shallow"
    json.dump(m, open(os.path.join(maps, dst), "w", encoding="utf-8"), ensure_ascii=False)
derive("castle.json", "st_castle.json", False)
derive("castle.json", "st_castle_winter.json", True)
derive("valley.json", "st_field.json", False)
derive("valley.json", "st_field_winter.json", True)

# ---------- 天気のマップギミック ----------
g = os.path.join(data, "gimmicks")
def gim(name, tracks):
    return {"format": "vahren-gimmick", "version": 1, "name": name, "start": {"type": "time", "t": 0}, "tracks": tracks}
json.dump(gim("天気：雨", [
    {"type": "rain", "keys": [[0, 0.6]]},
    {"type": "screen", "darken": [[0, 0.22]], "tint": [[0, "#c8d4ec"]]},
    {"type": "sound", "at": 0, "loop": True, "sound": "rain_loop", "volume": [[0, -14]]},
]), open(os.path.join(g, "weather_rain.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
json.dump(gim("天気：嵐", [
    {"type": "rain", "keys": [[0, 1.0]]},
    {"type": "screen", "darken": [[0, 0.36]], "tint": [[0, "#b8c8e8"]]},
    {"type": "lightning", "at": [6, 17, 29, 41, 55, 70, 88, 104]},
    {"type": "sound", "at": 0, "loop": True, "sound": "rain_loop", "volume": [[0, -8]]},
    {"type": "sound_each_lightning", "sound": "thunder", "delay": 0.6, "volume": -2},
]), open(os.path.join(g, "weather_storm.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
json.dump(gim("天気：雪", [
    {"type": "rain", "kind": "snow", "keys": [[0, 0.7]]},
    {"type": "screen", "darken": [[0, 0.08]], "tint": [[0, "#e4ecff"]]},
]), open(os.path.join(g, "weather_snow.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("ok 拠点", len(bases), "人材", len(persons))
