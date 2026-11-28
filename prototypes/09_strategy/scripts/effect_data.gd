# 効果・地形のデータを読みやすい形（v2）にそろえる道具（D-01 の 2〜4 章）。
# 古い形（v1）のファイルも読み込める。全部 static 関数で、状態を持たない。
#   effects_v2(生のJSON)   → 効果の名前 → 定義（足りない項目は初期値で埋める）
#   terrains_v2(生のJSON)  → 地形の名前 → 定義（cost / tags / effects。古い passable / move_cost も入れておく）
#   apply_overrides(地形, 上書き) → 地図ごとの上書き（terrain_overrides）を当てた写し
#   overrides_from_scripts(古い terrain_scripts) → 上書きに直す（「通行 可/不可」だけ。ほかは捨てて警告）
#   move_types(生のJSON)   → 動き方の名前 → 定義（name / fly / max_step / tags）
extends RefCounted

const EFFECT_DEFAULTS := {
	"name": "", "color": "#ffffff", "stack": "refresh", "max_stacks": 1, "duration_sec": 0.0, "period_sec": 1.0,
	"hp_per_period": 0.0, "speed_mul": 1.0, "atk_mul": 1.0, "cooldown_mul": 1.0, "def_add": 0.0, "range_add": 0.0,
	"resist": "", "fly_immune": false,
}


# 効果のファイル（v1 でも v2 でも）を、名前 → 定義（全部の項目つき）にする
static func effects_v2(raw) -> Dictionary:
	var out := {}
	if not raw is Dictionary:
		return out
	var src: Dictionary = raw["effects"] if String(raw.get("format", "")) == "vahren-effects" and raw.get("effects") is Dictionary else raw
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
		if s.get("tags") is Dictionary:
			for tg in s["tags"]:
				var r = s["tags"][tg]
				if not r is Dictionary:
					continue
				d["tags"][String(tg)] = {"enter": r.get("enter", null), "cost_mul": float(r.get("cost_mul", 1.0)), "speed_mul": float(r.get("speed_mul", 1.0))}
		out[String(id)] = d
	return out
