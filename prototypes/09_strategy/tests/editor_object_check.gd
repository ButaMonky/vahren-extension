# 地図の検査：物の重なり・はみ出し・浮き・空白・門の勢力
extends "res://tests/editor_split_overlays.gd"

const MapCheck := preload("res://scripts/map_check.gd")

func _kinds(res: Array) -> Dictionary:
	var d := {}
	for r in res: d[r.kind] = r
	return d

func _put(id: String, c: Vector2i, extra := {}) -> void:
	var ob: Dictionary = ed.make_object(id, c, -1, 0)
	for k in extra: ob[k] = extra[k]
	ed.map.objects.append(ob)

func _initialize() -> void:
	await launch()
	ed.terrain_library_root = temp_dir.path_join("library")
	ed.replace_map(ed.BattleMap.blank_dict(20, 20), false)
	await settle()
	var map = ed.map
	map.objects.clear()
	map.rebuild_objects()
	check("何も置かなければ物の注意は出ない", not _kinds(MapCheck.run(map)).has("object_overlap"))
	# 正しく積んだ物は注意しない：城壁の上に弓兵の代わりの旗
	_put("wall_stone", Vector2i(2, 2))
	_put("tree_round", Vector2i(2, 2))
	map.rebuild_objects()
	var k1 := _kinds(MapCheck.run(map))
	check("城壁の上に載せた物は重なりではない", not k1.has("object_overlap"))
	# 重なり：同じマスに木を2本
	_put("tree_round", Vector2i(5, 5))
	_put("tree_round", Vector2i(5, 5))
	# はみ出し：2×2 の家の片側だけ城壁の上
	_put("wall_stone", Vector2i(10, 10))
	_put("town_house_red", Vector2i(10, 10))
	# 地図の外
	_put("town_house_blue", Vector2i(19, 19))
	# 門の勢力なし
	_put("gate_wood", Vector2i(15, 3))
	# 浮かせた物は重なってもよい
	_put("ad_balloon", Vector2i(12, 2))
	_put("tree_round", Vector2i(12, 2))
	map.rebuild_objects()
	var res := MapCheck.run(map)
	var k := _kinds(res)
	check("重なりを見つける", k.has("object_overlap") and k.object_overlap.objects.size() == 2)
	check("足場からのはみ出しを見つける", k.has("object_hanging"))
	check("地図の外を見つける", k.has("object_outside"))
	check("勢力のない門を見つける", k.has("gate_no_team"))
	check("浮かせた物の重なりは注意しない", k.has("object_overlap") and not k.object_overlap.objects.has(map.objects.size() - 2))
	# 結果を押すと、その物を選ぶ
	var mp = ed._map_panel
	if mp == null:
		mp = preload("res://scripts/editor/panel_map.gd").new()
		mp.editor = ed
	mp.focus(k.object_overlap)
	await settle()
	var t = ed.tools[ed.tool_i]
	check("結果を押すと物の道具で選ぶ", ed.mode == "object" and t.object_selection.selected.size() == 2)
	finish("物の検査")
