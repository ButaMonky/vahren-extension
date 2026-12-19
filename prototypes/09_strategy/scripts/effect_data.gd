# 効果・地形のデータを読みやすい形（v2）にそろえる道具（D-01 の 2〜4 章）。
# 古い形（v1）のファイルも読み込める。全部 static 関数で、状態を持たない。
#   effects_v2(生のJSON)   → 効果の名前 → 定義（足りない項目は初期値で埋める）
#   terrains_v2(生のJSON)  → 地形の名前 → 定義（cost / tags / effects。古い passable / move_cost も入れておく）
#   apply_overrides(地形, 上書き) → 地図ごとの上書き（terrain_overrides）を当てた写し
#   overrides_from_scripts(古い terrain_scripts) → 上書きに直す（「通行 可/不可」だけ。ほかは捨てて警告）
#   move_types(生のJSON)   → 動き方の名前 → 定義（name / fly / max_step / tags）
extends RefCounted

# 効果を編集する二つの画面で使う表示名、範囲、刻み。
const ID_RULE := "^[a-z][a-z0-9_]*$"
const NUMBERS := {
	"max_stacks": ["重なりの上限", 1, 99, 1],
	"duration_sec": ["続く秒（0 = かかっている間だけ）", 0, 3600, 0.1],
	"period_sec": ["間隔（秒）", 0.1, 60, 0.1],
	"hp_per_period": ["間隔ごとの体力（1重あたり。負 = ダメージ）", -9999, 9999, 0.5],
	"speed_mul": ["速さの倍率", 0, 10, 0.05],
	"atk_mul": ["攻撃の倍率", 0, 10, 0.05],
	"cooldown_mul": ["攻撃の間隔の倍率", 0, 10, 0.05],
	"def_add": ["守りに足す", -999, 999, 0.5],
	"range_add": ["射程に足す", -99, 99, 0.1],
}
const STACKS := ["add", "max", "refresh"]
const STACK_NAMES := ["足す（add）", "強い方（max）", "時間を戻す（refresh）"]

const EFFECT_DEFAULTS := {
	"name": "", "color": "#ffffff", "stack": "refresh", "max_stacks": 1, "duration_sec": 0.0, "period_sec": 1.0,
	"hp_per_period": 0.0, "speed_mul": 1.0, "atk_mul": 1.0, "cooldown_mul": 1.0, "def_add": 0.0, "range_add": 0.0,
	"resist": "", "fly_immune": false, "period_lua": "",
}


# 作品単位で新しく作る効果のID。共通の効果のIDと同じ規則を使う。
static func valid_effect_id(id: String) -> bool:
	return RegEx.create_from_string(ID_RULE).search(id) != null


# 移動した作品や手書きの定義も、数値を計算に渡す前に確かめる。省略欄は共通の初期値を使う。
static func private_effect_problem(raw: Variant, stock: Dictionary) -> String:
	if not raw is Dictionary:
		return "この作品の効果一覧が正しくありません。"
	for id in raw:
		if not id is String or not valid_effect_id(id) or stock.has(id):
			return "効果ID「%s」を確認してください。本体と同じIDは使えません。" % str(id)
		if not raw[id] is Dictionary:
			return "効果「%s」の定義が正しくありません。" % id
		var definition: Dictionary = raw[id]
		var display_name: Variant = definition.get("name", id)
		var color: Variant = definition.get("color", EFFECT_DEFAULTS.color)
		if not display_name is String or display_name.strip_edges().is_empty() or not color is String or not Color.html_is_valid(color):
			return "効果「%s」の名前と表示色を確認してください。" % id
		if not STACKS.has(definition.get("stack", EFFECT_DEFAULTS.stack)) or not definition.get("resist", "") is String or not definition.get("fly_immune", false) is bool:
			return "効果「%s」の重なり方・耐性名・飛行時の設定を確認してください。" % id
		# 踏みとどまる（#1539 段階 H3）：倒れる代わりに体力1で残り、この状態が1重減る。省略は false（既定の欄には足さない）。
		if not definition.get("endure", false) is bool:
			return "効果「%s」の「踏みとどまる」は true か false で指定してください。" % id
		# 狙われない（BATTLE-SUMMON-SKILLS §3、段階 S4）：相手の陣営の狙い・対象選びに入らない。省略は false（既定の欄には足さない）。
		if not definition.get("untargetable", false) is bool:
			return "効果「%s」の「狙われない」は true か false で指定してください。" % id
		# 状態異常の働き（動けない・魔力の技が撃てない・味方を殴る）と見た目。省略は無し（既定の欄には足さない）。
		for flag: String in ["stun", "silence", "confuse"]:
			if not definition.get(flag, false) is bool:
				return "効果「%s」の「%s」は true か false で指定してください。" % [id, flag]
		if not definition.get("visual", "") is String:
			return "効果「%s」の「visual」（見た目の種類名）は文字で指定してください。" % id
		# 召喚の上限を足す（BATTLE-SUMMON-SKILLS §1.4 C）。省略は無し（既定の欄には足さない）。
		if definition.has("summon_limit") and not summon_limit_problem(definition.summon_limit).is_empty():
			return "効果「%s」の「召喚の上限を足す」：%s" % [id, summon_limit_problem(definition.summon_limit)]
		for key: String in NUMBERS:
			var value: Variant = definition.get(key, EFFECT_DEFAULTS[key])
			var field: Array = NUMBERS[key]
			if not (value is float or value is int) or not is_finite(float(value)) or float(value) < field[1] or float(value) > field[2]:
				return "効果「%s」の「%s」の範囲を確認してください。" % [id, field[0]]
		var source: Variant = definition.get("period_lua", "")
		if not source is String or source.to_utf8_buffer().size() > 65536:
			return "効果「%s」の周期Luaを確認してください（64 KiBまで）。" % id
		var stacks := float(definition.get("max_stacks", EFFECT_DEFAULTS.max_stacks))
		if stacks != floorf(stacks):
			return "効果「%s」の重なりの上限は整数で指定してください。" % id
	return ""


# 状態の欄 summon_limit（§1.4 C）：[{"add": -99〜99, "what": 省略＝どれでも, "skill": 技ID 省略＝どれでも}]、4件まで。
static func summon_limit_problem(value: Variant) -> String:
	if not value is Array or value.size() > 4:
		return "4件までの配列で書いてください"
	for row: Variant in value:
		if not row is Dictionary:
			return "行は {\"add\": 数} の表です"
		for key: Variant in row:
			if not ["add", "what", "skill"].has(key):
				return "知らない欄 %s があります" % str(key)
		var add: Variant = row.get("add")
		if not (add is int or add is float) or float(add) != floorf(float(add)) or float(add) < -99.0 or float(add) > 99.0:
			return "add は -99〜99 の整数です"
		if row.has("what") and not ["uses", "spawned", "alive"].has(row.what):
			return "what は uses・spawned・alive のどれかです"
		if row.has("skill") and (not row.skill is String or row.skill.is_empty()):
			return "skill は技IDです"
	return ""


# 効果のファイル（v1 でも v2 でも）を、名前 → 定義（全部の項目つき）にする
static func effects_v2(raw) -> Dictionary:
	var out := {}
	if not raw is Dictionary:
		return out
	var header: Variant = raw.get("format")
	var src: Dictionary = raw["effects"] if header is String and header == "vahren-effects" and raw.get("effects") is Dictionary else raw
	for id in src:
		if not src[id] is Dictionary:
			continue
		var d: Dictionary = EFFECT_DEFAULTS.duplicate()
		for k in src[id]:
			d[k] = src[id][k]
		if String(d["name"]) == "":
			d["name"] = String(id)
		out[String(id)] = d
	return out


# 地形のファイル（v1 でも v2 でも）を、名前 → 定義にする。
# cost（null = 普通には入れない）、tags（印の配列）、effects（{"id","stacks"} の配列）にそろえ、
# ほかの所がまだ使う passable / move_cost も入れておく
static func terrains_v2(raw) -> Dictionary:
	var out := {}
	if not raw is Dictionary:
		return out
	var v2 := String(raw.get("format", "")) == "vahren-terrains"
	var src: Dictionary = raw["terrains"] if v2 and raw.get("terrains") is Dictionary else raw
	for id in src:
		if not src[id] is Dictionary:
			continue
		var s: Dictionary = src[id]
		var d: Dictionary = s.duplicate(true)
		if not v2 or not s.has("cost"):
			d["cost"] = int(s.get("move_cost", 10)) if bool(s.get("passable", true)) else null
		d["tags"] = (s.get("tags", []) as Array).duplicate() if s.get("tags") is Array else []
		d["effects"] = normalize_applies(s.get("effects", []))
		finish_terrain(d)
		out[String(id)] = d
	return out


# 効果の並び（v1 の名前の配列でも、v2 の {"id","stacks"} の配列でも）を v2 にする
static func normalize_applies(list) -> Array:
	var out: Array = []
	if not list is Array:
		return out
	for e in list:
		if e is String or e is StringName:
			out.append({"id": String(e), "stacks": 1})
		elif e is Dictionary and e.has("id"):
			out.append({"id": String(e["id"]), "stacks": int(e.get("stacks", 1))})
	return out


# cost から、まだ使われている passable / move_cost を作る
static func finish_terrain(d: Dictionary) -> void:
	var c = d.get("cost")
	d["passable"] = c != null
	d["move_cost"] = int(c) if c != null else 10


# 地図ごとの上書きを当てた写しを返す（書いた項目だけ丸ごと入れ替える）
static func apply_overrides(terrains: Dictionary, overrides: Dictionary) -> Dictionary:
	var out := terrains.duplicate()
	for id in overrides:
		if not out.has(id) or not overrides[id] is Dictionary:
			continue
		var d: Dictionary = (out[id] as Dictionary).duplicate(true)
		var o: Dictionary = overrides[id]
		for k in o:
			if k == "effects":
				d["effects"] = normalize_applies(o[k])
			elif k == "tags":
				d["tags"] = (o[k] as Array).duplicate() if o[k] is Array else []
			else:
				d[k] = o[k]
		finish_terrain(d)
		out[id] = d
	return out


# 古い terrain_scripts（Codex の小さな言語）を上書きに直す。「通行 可 / 不可」だけ移し、ほかの行は捨てて警告する
static func overrides_from_scripts(scripts) -> Dictionary:
	var out := {}
	if not scripts is Dictionary:
		return out
	for id in scripts:
		if not scripts[id] is String:
			continue
		for raw in String(scripts[id]).split("\n"):
			var line := raw.get_slice("#", 0).replace("　", " ").strip_edges()
			if line.is_empty():
				continue
			var words := line.split(" ", false)
			if words.size() == 2 and words[0] == "通行" and words[1] in ["可", "不可"]:
				out[String(id)] = {"cost": 10 if words[1] == "可" else null}
			else:
				push_warning("地形の小さな言語はもう使えません（%s：%s）。効果は terrain_overrides で指定してください" % [id, line])
	return out


# 動き方のファイルを、名前 → 定義にする。max_step は省略なら -1（rules.json の値を使う）。
# tags の中は、印ごとに {"enter": null / true / false, "cost_mul", "speed_mul"} にそろえる
static func move_types(raw) -> Dictionary:
	var out := {}
	if not raw is Dictionary:
		return out
	var src: Dictionary = raw["move_types"] if raw.get("move_types") is Dictionary else raw
	for id in src:
		if not src[id] is Dictionary:
			continue
		var s: Dictionary = src[id]
		var d := {"name": String(s.get("name", id)), "fly": bool(s.get("fly", false)), "max_step": int(s.get("max_step", -1)), "max_drop": int(s.get("max_drop",-1)), "tags": {}}
		# even（#1940）：地形の重さ（move_cost）で遅くしない。どの地形も重さ 10・速さ 1 から始め、tags・terrains だけを掛ける。
		if bool(s.get("even", false)):
			d["even"] = true
		for key in ["tags", "terrains"]:
			if not s.get(key) is Dictionary:
				continue
			if key == "terrains":
				d["terrains"] = {}
			for tg in s[key]:
				var r = s[key][tg]
				if not r is Dictionary:
					continue
				d[key][String(tg)] = {"enter": r.get("enter", null), "cost_mul": float(r.get("cost_mul", 1.0)), "speed_mul": float(r.get("speed_mul", 1.0))}
		out[String(id)] = d
	return out
