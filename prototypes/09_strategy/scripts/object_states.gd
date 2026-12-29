extends RefCounted
# 物の状態ごとの姿と性質（定義の states）。戦闘の地図・絵と、「物を作る」の下見で同じ決まりを使う。
#   状態：normal（通常）・damaged（壊れかけ）・burning（燃える）・broken（壊れた）・burnt（燃え尽きた＝燃えながら壊れた）
#   定義の例：
#     "states": {"damaged": {"image": "objects/house_crack.png"},
#                "broken": {"image": "objects/house_ruin.png", "foot": [40, 50], "cells": [[0,0],[1,0]]},
#                "burnt": {"image": "objects/house_ash.png", "height": 2}}
#   書ける項目：image・foot（絵）、height・passable・walkable・cells・footing・move_cost（性質）、light など定義の項目。
#   壊れた姿は、前からある broken（性質だけ）を先に重ね、その上に states.broken、燃え尽きたなら states.burnt を重ねる。
#   燃え尽きたの指定が無ければ、壊れたと同じ姿。状態の絵が無ければ、決まった作り方（暗くする・瓦礫）で作る。
#   足せる状態（定義の custom_states、#3121）：作る人が名前を付けて足す状態。姿と性質は同じ states[id] に書く。
#     "custom_states": [{"id": "fallen", "name": "倒木", "when": "hp", "below": 30},
#                       {"id": "frozen", "name": "凍る", "when": "weather", "weather": "snow"},
#                       {"id": "melted", "name": "溶ける", "when": "season", "season": "summer"},
#                       {"id": "open", "name": "開く", "when": "event"}]
#     hp：体力の割合（%。damaged_at と同じ書き方）が below を下回ったら（壊れかけより低い割合なら、壊れかけより先にこちら）。燃える・壊れたが勝つ。
#     weather・season：その天気・季節の間（体力の状態が「通常」のときだけ。体力の無い物にも効く）。
#     event：イベントから変えるときだけ（戦闘の Lua の set_object_state(名前, "state", id)。#3120）。
#   削りきった瓦礫（#3117 の続き）：壊れた後も弾を止める瓦礫が削れきると、置いた物に rubble_cleared が付く。
#     描く姿だけを変える（view_state が "cleared"）：瓦礫の体力 rubble_hp と同じ所に cleared_image（と cleared_foot）があればその絵、
#     無ければ描かない（rubble_gone）。通り方・高さ・弾の値は壊れた姿のまま（art_state・props は変えない）。

const STATES := ["normal", "damaged", "burning", "broken", "burnt"]
const NAMES := {"normal": "通常", "damaged": "壊れかけ", "burning": "燃える", "broken": "壊れた", "burnt": "燃え尽きた"}
const SHAPE_KEYS := ["height", "passable", "walkable", "cells", "footing", "move_cost"]
const DEFAULT_BROKEN := {"passable": true, "walkable": false, "height": 0}
const CUSTOM_WHEN := ["hp", "weather", "season", "event"]
const CUSTOM_WHEN_NAMES := {"hp": "体力の割合", "weather": "天気", "season": "季節", "event": "イベントから"}


# 足せる状態の一覧（形の正しいものだけ。id は英数字と _、決まった状態の名前とは重ねない）
static func custom_states(def: Dictionary) -> Array:
	var out: Array = []
	var raw: Variant = def.get("custom_states")
	if not raw is Array: return out
	var seen := {}
	for v in raw:
		if not v is Dictionary: continue
		var id := String(v.get("id", ""))
		if not valid_custom_id(id) or seen.has(id): continue
		var when := String(v.get("when", "event"))
		if not when in CUSTOM_WHEN: continue
		seen[id] = true
		var c := {"id": id, "name": String(v.get("name", id)) if String(v.get("name", "")) != "" else id, "when": when}
		match when:
			"hp": c["below"] = clampf(float(v.get("below", 30)) if (v.get("below") is float or v.get("below") is int) else 30.0, 1.0, 99.0)
			"weather": c["weather"] = String(v.get("weather", ""))
			"season": c["season"] = String(v.get("season", ""))
		out.append(c)
	return out


static func valid_custom_id(id: String) -> bool:
	if id == "" or id in STATES or id.length() > 32: return false
	for ch in id:
		if not (ch == "_" or (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9")): return false
	return true


# 状態の表示の名前（決まった状態か、足せる状態の名前）
static func name_of(def: Dictionary, st: String) -> String:
	if NAMES.has(st): return NAMES[st]
	for c in custom_states(def):
		if c.id == st: return c.name
	return st


# 保存・巻き戻しで読んでよい状態の名前か（決まった状態か、その物の足せる状態）
static func known_state(def: Dictionary, st: String) -> bool:
	if st == "" or st in STATES: return true
	return custom_states(def).any(func(c: Dictionary) -> bool: return c.id == st)


# 体力の割合で決まる状態：今の状態（normal・damaged）より低い割合の足せる状態があれば、いちばん低い割合のもの
static func hp_state(def: Dictionary, ratio: float, st: String, damaged_at: float) -> String:
	if st != "normal" and st != "damaged": return st
	var best := st
	var best_at := damaged_at if st == "damaged" else 2.0
	for c in custom_states(def):
		if c.when != "hp": continue
		var at: float = float(c.below) / 100.0
		if ratio < at and at < best_at:
			best = c.id
			best_at = at
	return best


# 天気・季節で決まる状態（無ければ ""）。並べた順に最初に合うもの
static func env_state(def: Dictionary, weather: String, season: String) -> String:
	for c in custom_states(def):
		if c.when == "weather" and String(c.weather) != "" and c.weather == weather: return c.id
		if c.when == "season" and String(c.season) != "" and c.season == season: return c.id
	return ""


# 天気・季節で決まる足せる状態を持つ物か（体力の無い物も戦闘中に見る）
static func has_env_states(def: Dictionary) -> bool:
	return custom_states(def).any(func(c: Dictionary) -> bool: return c.when == "weather" or c.when == "season")


# 置いた物の今の姿の名前（燃えながら壊れた物は burnt）
static func art_state(ob: Dictionary) -> String:
	var st := String(ob.get("state", ""))
	if st == "": return "normal"
	if st == "broken" and bool(ob.get("_burnt", false)): return "burnt"
	return st


# 削りきった瓦礫の絵（瓦礫の体力 rubble_hp と同じ所に cleared_image・cleared_foot。#3117 の続き）：[Image, 足元] か空。
#   見る順は瓦礫の体力と同じ重ね方の逆（燃え尽きた states.burnt → states.broken → broken）。足元が無ければ絵の下の真ん中。
static func cleared_art(def: Dictionary, burnt: bool) -> Array:
	var places: Array = [extra(def, "burnt")] if burnt else []
	places.append(extra(def, "broken"))
	places.append(def.get("broken") if def.get("broken") is Dictionary else {})
	for e: Dictionary in places:
		if not e.has("_cleared_img"): continue
		var img: Image = e["_cleared_img"]
		var f: Variant = e.get("cleared_foot")
		if f is Array and (f as Array).size() >= 2: return [img, Vector2(float(f[0]), float(f[1]))]
		return [img, Vector2(img.get_width() * 0.5, img.get_height() - 2)]
	return []


# 削りきった瓦礫（rubble_cleared）で、削りきった絵が無い物：もう描かない（削れて無くなった）
static func rubble_gone(ob: Dictionary) -> bool:
	return bool(ob.get("rubble_cleared", false)) and cleared_art(ob.def, bool(ob.get("_burnt", false))).is_empty()


# 描く姿の名前（表示だけが使う）：art_state と同じ。削りきった瓦礫に絵があれば "cleared"
#   （性質 props・弾の値などは art_state のまま。削りきっても通り方・高さは壊れた姿と同じ）
static func view_state(ob: Dictionary) -> String:
	if bool(ob.get("rubble_cleared", false)) and not cleared_art(ob.def, bool(ob.get("_burnt", false))).is_empty(): return "cleared"
	return art_state(ob)


static func extra(def: Dictionary, state: String) -> Dictionary:
	var all: Variant = def.get("states")
	if not all is Dictionary: return {}
	var v: Variant = (all as Dictionary).get(state)
	return v if v is Dictionary else {}


# 状態 state のときの定義（通常ならそのまま返す。変えるときだけ写しを作る）
static func props(def: Dictionary, state: String) -> Dictionary:
	if state == "" or state == "normal": return def
	if state == "broken" or state == "burnt":
		var p := def.duplicate()
		# マスごとの足場は壊れる前の形。壊れた後は書いた所に footing が無ければ物全体の性質だけにする
		p.erase("footing")
		var b: Variant = def.get("broken", DEFAULT_BROKEN)
		if b is Dictionary:
			for k in b: p[k] = b[k]
		for k in extra(def, "broken"): p[k] = extra(def, "broken")[k]
		if state == "burnt":
			for k in extra(def, "burnt"): p[k] = extra(def, "burnt")[k]
		return p
	var e := extra(def, state)
	if e.is_empty(): return def
	var q := def.duplicate()
	if e.has("cells") and not e.has("footing"): q.erase("footing")
	for k in e: q[k] = e[k]
	return q


# 状態が変わると占めるマス・通り方・高さが変わるか（地図を作り直す必要があるか）
static func changes_shape(def: Dictionary, state: String) -> bool:
	if state == "broken" or state == "burnt": return true
	var e := extra(def, state)
	for k in SHAPE_KEYS:
		if e.has(k): return true
	return false


# 状態の絵：[Image, 足元] か、書いていなければ空。燃え尽きたの絵が無ければ壊れたの絵
static func art(def: Dictionary, state: String) -> Array:
	var e := extra(def, state)
	if not e.has("_img") and state == "burnt": e = extra(def, "broken")
	if not e.has("_img"): return []
	var f: Array = e.get("foot", def.get("foot", [0, 0]))
	return [e["_img"], Vector2(float(f[0]), float(f[1]))]


# 向きごとの絵と占めるマス（定義の dirs。"1"〜"3" の向きに image・foot・cells。向き 0 は定義そのもの）
static func dir_extra(def: Dictionary, dir: int) -> Dictionary:
	var d := posmod(dir, 4)
	if d == 0: return {}
	var all: Variant = def.get("dirs")
	if not all is Dictionary: return {}
	var v: Variant = (all as Dictionary).get(str(d))
	return v if v is Dictionary else {}


# 今の姿の動き（台帳の anims の id）。状態の動き（states[st].anim）→ 向きの動き（dirs[k].anim）→ ふだんの動き（anim）。
#   状態や向きに絵だけあって動きが無ければ止まった絵（""）。燃え尽きた絵が無い物は、壊れた姿の動きを使う
static func anim_for(def: Dictionary, state: String, dir: int) -> String:
	if state != "" and state != "normal":
		var e := extra(def, state)
		if e.get("anim") is String and String(e.anim) != "": return String(e.anim)
		if state == "burnt" and not e.has("image"):
			var b := extra(def, "broken")
			if b.get("anim") is String: return String(b.anim)
		return ""
	if posmod(dir, 4) != 0:
		var de := dir_extra(def, dir)
		if de.get("anim") is String and String(de.anim) != "": return String(de.anim)
		if de.has("image"): return ""
	return String(def.get("anim", "")) if def.get("anim") is String else ""


# 定義が使う動きの id（ふだん・状態・向き）。重なりは一つ
static func anim_ids(def: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if def.get("anim") is String and String(def.anim) != "": out.append(String(def.anim))
	for group in ["states", "dirs"]:
		var all: Variant = def.get(group)
		if not all is Dictionary: continue
		for k: Variant in all:
			var e: Variant = (all as Dictionary)[k]
			if e is Dictionary and (e as Dictionary).get("anim") is String:
				var a := String(e.anim)
				if a != "" and not a in out: out.append(a)
	return out


# 向きの絵：[Image, 足元] か空
static func dir_art(def: Dictionary, dir: int) -> Array:
	var e := dir_extra(def, dir)
	if not e.has("_img"): return []
	var f: Array = e.get("foot", def.get("foot", [0, 0]))
	return [e["_img"], Vector2(float(f[0]), float(f[1]))]


# 季節・時間・天気ごとの見た目（定義の looks）。強い順：天気（嵐は無ければ雨）→ 夜（夕方）→ 季節。絵だけを変える
#   "looks": {"night": {"image": ...}, "rain": {...}, "snow": {...}, "storm": {...}, "spring"/"summer"/"autumn"/"winter": {...}}
#   見た目ごとに壊れた絵も置ける："winter": {"image": ..., "broken": {"image": ..., "foot": [...]}}（燃え尽きたも、無ければこれ）
const LOOKS := ["evening", "night", "rain", "snow", "storm", "spring", "summer", "autumn", "winter"]
const LOOK_NAMES := {"evening": "夕方", "night": "夜", "rain": "雨", "snow": "雪", "storm": "嵐", "spring": "春", "summer": "夏", "autumn": "秋", "winter": "冬"}
const EVENING := 0.15   # 画面の暗さがこれ以上で夜（0.35）より明るいと夕方


# 今の天気・暗さ・季節で使う見た目の名前（無ければ空）
static func look_of(def: Dictionary, weather: String, night: bool, season: String, evening := false) -> String:
	var all: Variant = def.get("looks")
	if not all is Dictionary or (all as Dictionary).is_empty(): return ""
	var order: Array = [weather]
	if weather == "storm": order.append("rain")
	if night: order.append("night")
	elif evening: order.append("evening")
	order.append(season)
	for k in order:
		if k != "" and (all as Dictionary).get(k) is Dictionary: return String(k)
	return ""


static func look_art(def: Dictionary, look: String) -> Array:
	if look == "": return []
	var e: Variant = (def.get("looks", {}) as Dictionary).get(look)
	if not e is Dictionary or not (e as Dictionary).has("_img"): return []
	var f: Array = e.get("foot", def.get("foot", [0, 0]))
	return [e["_img"], Vector2(float(f[0]), float(f[1]))]


# 見た目ごとの壊れた絵：[Image, 足元] か空（燃え尽きたは broken を使う）
static func look_state_art(def: Dictionary, look: String, state: String) -> Array:
	if look == "" or not state in ["broken", "burnt"]: return []
	var e: Variant = (def.get("looks", {}) as Dictionary).get(look) if def.get("looks") is Dictionary else null
	if not e is Dictionary: return []
	var b: Variant = (e as Dictionary).get("broken")
	if not b is Dictionary or not (b as Dictionary).has("_img"): return []
	var f: Array = b.get("foot", e.get("foot", def.get("foot", [0, 0])))
	return [b["_img"], Vector2(float(f[0]), float(f[1]))]


# 定義を読むときに、状態・向き・見た目の絵を読み込んでおく（folder：世界のフォルダ）
static func load_images(def: Dictionary, folder: String, loader: Callable) -> void:
	for field in ["states", "dirs", "looks"]:
		_load_group(def.get(field), folder, loader)
	if def.get("looks") is Dictionary:
		for k in def.looks:
			if def.looks[k] is Dictionary and def.looks[k].get("broken") is Dictionary:
				_load_group({"broken": def.looks[k].broken}, folder, loader)
	# 削りきった瓦礫の絵（cleared_image）：broken・states.broken・states.burnt の中
	var groups: Array = [def.get("broken")]
	if def.get("states") is Dictionary:
		groups.append(def.states.get("broken"))
		groups.append(def.states.get("burnt"))
	for e: Variant in groups:
		if not e is Dictionary or not (e as Dictionary).get("cleared_image") is String: continue
		var path := String(e.cleared_image)
		if not path.begins_with("res://") and not path.is_absolute_path(): path = folder.path_join(path)
		if not FileAccess.file_exists(path): continue
		var img: Image = loader.call(path)
		if img != null and not img.is_empty(): e["_cleared_img"] = img


static func _load_group(all: Variant, folder: String, loader: Callable) -> void:
	if not all is Dictionary: return
	for st in all:
		var e: Variant = all[st]
		if not e is Dictionary or not (e as Dictionary).has("image"): continue
		var path := String(e.image)
		if not path.begins_with("res://") and not path.is_absolute_path(): path = folder.path_join(path)
		if not FileAccess.file_exists(path): continue
		var img: Image = loader.call(path)
		if img != null and not img.is_empty(): e["_img"] = img
