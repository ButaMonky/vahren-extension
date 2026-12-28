extends RefCounted
# 物に付ける子の物とエフェクト（定義の children）。煙突の煙、門の上の旗、家の窓の明かり、たき火の火の粉など。
#   "children": [
#     {"id": "smoke_puff", "dx": 0.25, "dy": -0.5, "lift": 20, "when": "always"},     ← 別の物を親の上に描く
#     {"effect": "smoke", "dx": 0.5, "dy": 0.0, "lift": 24, "when": "burning", "keep_on_break": true}   ← 粒の煙・火
#   ]
#   dx・dy：親の置き位置からのずれ（マス）。follow_dir（既定 true）なら親の向きに合わせて回す。lift：持ち上げる高さ（1 で 2px）
#   when：always（いつも）・night（暗いときだけ）・day（明るいときだけ）・burning（親が燃えている間）・broken（親が壊れた後）
#         working（親が動いている間。地図に置いた親の stopped が true なら出さない：止まった工場の煙など）
#   地図に置いた親の hide_children が true なら、その親の子は全部出さない（置いた物ごとの表示・非表示）
#   親が壊れると消える（keep_on_break: true なら残る。when が broken のときは壊れた後だけ出る）
#   子は見た目だけ（占めるマス・通り方・体力に効かない）。地図には保存しない（親の定義から毎回作る）。

const ObjectStates := preload("res://scripts/object_states.gd")
const WHEN := ["always", "night", "day", "burning", "broken", "working"]
const WHEN_NAMES := {"always": "いつも", "night": "暗いときだけ", "day": "明るいときだけ", "burning": "燃えている間", "broken": "壊れた後", "working": "動いている間"}
const ObjectEffects := preload("res://scripts/object_effects.gd")
const EFFECTS := ObjectEffects.EFFECTS   # 煙・火と煙・湯気（見た目の細かい値は object_effects.gd）
const NIGHT := 0.35   # これ以上暗いと「暗いとき」


static func specs(def: Dictionary) -> Array:
	var list: Variant = def.get("children")
	if not list is Array: return []
	return (list as Array).filter(func(s: Variant) -> bool: return s is Dictionary)


# 地図の子の一覧（map.child_objects：絵で描く子、map.child_effects：粒の子）を作り直す。
# 親の定義が変わらない限り、同じ子の辞書を使い続ける（明かり・描く係が持っている参照を保つ）
static func refresh(map) -> void:
	var drawn: Array = []
	var effects: Array = []
	for ob: Dictionary in map.objects:
		var list := specs(ob.def)
		if list.is_empty():
			ob.erase("_children")
			ob.erase("_children_def")
			ob.erase("_children_sig")
			continue
		var sig := hash(list)
		# 写した物は前の物の子を持っていることがあるので、子の親が自分でなければ作り直す
		var own: bool = ob.has("_children") and ((ob._children as Array).is_empty() or is_same((ob._children as Array)[0]._parent, ob))
		if not own or not is_same(ob.get("_children_def"), ob.def) or int(ob.get("_children_sig", 0)) != sig:
			var made: Array = []
			for spec: Dictionary in list:
				if spec.has("effect") or spec.has("preset"):
					var fx: String = ObjectEffects.settings(spec).effect
					if not spec.has("effect") or String(spec.effect) in EFFECTS: made.append({"_parent": ob, "_spec": spec, "_effect": fx})
					continue
				var id := String(spec.get("id", ""))
				if id == "" or id == String(ob.id) or not map.object_defs.has(id): continue
				var child_def: Dictionary = map.object_defs[id]
				if specs(child_def).size() > 0: continue   # 子の子は作らない
				made.append({"id": id, "def": child_def, "h": -1, "_parent": ob, "_spec": spec})
			ob["_children"] = made
			ob["_children_def"] = ob.def
			ob["_children_sig"] = sig
		for child: Dictionary in ob._children:
			place(child, ob)
			if child.has("_effect"): effects.append(child)
			else: drawn.append(child)
	map.child_objects = drawn
	map.child_effects = effects


static func _turn(v: Vector2, dir: int) -> Vector2:
	match posmod(dir, 4):
		1: return Vector2(-v.y, v.x)
		2: return -v
		3: return Vector2(v.y, -v.x)
	return v


# 親の今の位置・向き・土台に合わせる
static func place(child: Dictionary, parent: Dictionary) -> void:
	var spec: Dictionary = child._spec
	var follow := bool(spec.get("follow_dir", true))
	var off := Vector2(float(spec.get("dx", 0.0)), float(spec.get("dy", 0.0)))
	if follow: off = _turn(off, int(parent.get("dir", 0)))
	var pa: Array = parent.def.get("anchor", [0.5, 0.5])
	var ca: Array = child.def.get("anchor", [0.5, 0.5]) if child.has("def") else [0.5, 0.5]
	child["x"] = parent.x
	child["y"] = parent.y
	child["dx"] = float(parent.get("dx", 0.0)) + float(pa[0]) - float(ca[0]) + off.x
	child["dy"] = float(parent.get("dy", 0.0)) + float(pa[1]) - float(ca[1]) + off.y
	child["dir"] = int(parent.get("dir", 0)) if follow else int(spec.get("dir", 0))
	child["lift"] = int(spec.get("lift", 0)) + int(parent.get("lift", parent.def.get("lift", 0)))
	child["base"] = int(parent.get("base", 0))
	if parent.has("team"): child["team"] = parent.team


# 今、子を出すか（darkness：画面の暗さ 0〜1）
static func visible(child: Dictionary, darkness: float) -> bool:
	var parent: Dictionary = child._parent
	var spec: Dictionary = child._spec
	if bool(parent.get("hide_children", false)): return false
	var st := ObjectStates.art_state(parent)
	var broken := st == "broken" or st == "burnt"
	if broken and parent.def.get("scenery", false): return false   # 壊れた景観物は親ごと見えない
	var when := String(spec.get("when", "always"))
	if when == "broken": return broken
	if broken and not bool(spec.get("keep_on_break", false)): return false
	match when:
		"night": return darkness >= NIGHT
		"day": return darkness < NIGHT
		"burning": return st == "burning" or (broken and st == "burnt")
		"working": return not bool(parent.get("stopped", false))
	return true


# 「動いている間」の子を持つ定義か（地図の欄で「止めている」を出すため）
static func has_working(def: Dictionary) -> bool:
	return specs(def).any(func(s: Dictionary) -> bool: return String(s.get("when", "")) == "working")


# 下見・試験用：子の画面上のずれ（マス）と持ち上げ。parent_dir の向きで
static func offset_of(spec: Dictionary, parent_dir := 0) -> Vector2:
	var off := Vector2(float(spec.get("dx", 0.0)), float(spec.get("dy", 0.0)))
	return _turn(off, parent_dir) if bool(spec.get("follow_dir", true)) else off
