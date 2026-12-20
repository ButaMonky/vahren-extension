# 区域（名前つきの四角）を作る道具。イベントの判定（「ここに入ったら」）などが名前で呼ぶ。
# 地図ファイルでは areas に {名前: [[x0,y0],[x1,y1]]} で入る。この道具では「名前の一覧」を物として扱う
extends "res://scripts/editor/tool_region.gd"

const PERSON_AREA_ORDERS := ["person_march", "person_arrival", "person_skill_area"]

var _pending := Rect2i()


func _init() -> void:
	title = "区域"
	hint = "[左ドラッグ] 四角を引いて区域を作る　[右クリック] その場所の区域を選ぶ"
	key = KEY_R


func build_options(box: VBoxContainer) -> void:
	build_common(box, "区域は名前つきの四角です。「この区域に入ったら」のようにイベントが名前で呼びます。効果はありません")


func items() -> Array:
	var names: Array = editor.map.areas.keys()
	names.sort()
	return names


func item_name(it) -> String:
	return String(it)


func item_rect(it) -> Rect2i:
	return editor.map.areas.get(String(it), Rect2i())


func set_item_rect(it, rect: Rect2i) -> void:
	editor.map.areas[String(it)] = rect


func item_label(it) -> String:
	var r := item_rect(it)
	return "%s（%d×%d）" % [String(it), r.size.x, r.size.y]


func make_item(rect: Rect2i, _c: Vector2, _r: float):
	_pending = rect
	return ""


func name_new_item(_it, n: String):
	editor.map.areas[n] = _pending
	return n


func duplicate_named_item(it, n: String):
	editor.map.areas[n] = item_rect(it)
	return n


func add_item(it) -> int:
	return items().find(it)


func remove_item(i: int) -> void:
	editor.map.areas.erase(items()[i])


func set_item_name(it, n: String) -> void:
	var old := String(it)
	var r: Rect2i = editor.map.areas[old]
	editor.map.areas.erase(old)
	editor.map.areas[n] = r
	# The region tool already records both the map and its scripts in the same edit.
	for record: Dictionary in editor.gimmick_docs:
		var trigger = record.data.get("trigger")
		if trigger is Dictionary and trigger.get("area") == old:
			trigger.area = n
		var tracks: Variant = record.data.get("tracks")
		if not tracks is Array:
			continue
		for track: Variant in tracks:
			if (track is Dictionary and track.get("type") in PERSON_AREA_ORDERS
					and track.get("area") is String and track.area == old):
				track.area = n
