# 条件を満たした物の定義を入れ替える。置いた位置・向き・所属・名前は同じ辞書に残す。
extends RefCounted


static func replacement(map, ob: Dictionary, state: String) -> String:
	var transitions = ob.def.get("transitions")
	if not transitions is Dictionary:
		return ""
	var id := String(transitions.get(state, ""))
	if id.is_empty() or id == ob.id or not map.object_defs.has(id):
		return ""
	return id


static func replace(map, ob: Dictionary, id: String) -> void:
	if not ob.has("_initial_id"):
		ob["_initial_id"] = ob.id
	ob.id = id
	ob.def = map.object_defs[id]
	# 変更後は移り先の通常の絵・高さ・通行を使う。戦闘側の体力と状態は呼び出し元が保持する。
	ob.erase("state")
