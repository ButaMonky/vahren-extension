# レベルで覚える技（#2672）。兵種の欄 learn：[{"level": 10, "skill": 技ID}, {"level": 25, "skill": 技ID2, "replace": 技ID}]
#   そのレベルで持つ技 = classic_skills に、level <= 今のレベル の行を level の小さい順（同じなら書いた順）に当てたもの。
# ここは並びを決めるだけ。型を作る・替えるのは battle_sim.gd。
extends RefCounted

const Share := preload("res://scripts/classic_share.gd")


# 兵種の欄 learn を読み、使える行を level の小さい順に返す。
#   known：技ID → 原作式の技として使えるか。warn：飛ばした行の知らせ（呼ぶ側が同じ文を1回にまとめる）。
static func rows(unit_id: String, def: Dictionary, known: Callable, warn: Callable) -> Array:
	var out := []
	if not def.has("learn"):
		return out
	var list: Variant = def.learn
	if not list is Array:
		warn.call("兵種 %s の覚える技（learn）は一覧で書いてください。使いません。" % unit_id)
		return out
	for i in (list as Array).size():
		var row: Variant = list[i]
		var level: Variant = row.get("level") if row is Dictionary else null
		if not (level is int or level is float) or float(level) < 1.0 or float(level) != floorf(float(level)) \
				or not row.get("skill") is String or (row.has("replace") and not row.replace is String):
			warn.call("兵種 %s の覚える技（learn）の %d 行目の形が違うため飛ばします。" % [unit_id, i + 1])
		elif not known.call(row.skill):
			warn.call("兵種 %s の覚える技 %s は、原作式の技として見つからないため飛ばします。" % [unit_id, row.skill])
		else:
			out.append({"level": int(level), "skill": String(row.skill), "replace": String(row.get("replace", "")), "order": i})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.level < b.level or (a.level == b.level and a.order < b.order))
	return out


# ids（今の技の並び）に、level 以下の行を当てた並び。同じ技（ID の "__" より前が同じ）は重ねない。
static func apply(ids: Array, learn_rows: Array, level: int) -> Array:
	var out := ids.duplicate()
	for row: Dictionary in learn_rows:
		if int(row.level) > level:
			break
		var at := _find(out, row.replace)
		var held := _find(out, row.skill)
		if held >= 0 and held != at:
			# もう持っている。置き換える旧い技だけを外す。
			if at >= 0:
				out.remove_at(at)
		elif at >= 0:
			out[at] = row.skill
		elif held < 0 and out.size() < Share.MAX_SKILLS:
			out.append(row.skill)
	return out


static func _find(ids: Array, id: String) -> int:
	if id.is_empty():
		return -1
	var base := Share.base_id(id)
	for i in ids.size():
		if Share.base_id(String(ids[i])) == base:
			return i
	return -1
