# 「物を作る」の当たりと置き場所：なぞってマスを塗る・進む重さ・置ける場所・傾き・透かし方・射線。
# 地図エディターで置ける場所の決まりに合わない所へは置けないことも確かめる。
extends "res://tests/editor_split_overlays.gd"


func _initialize() -> void:
	await launch()
	var lib := temp_dir.path_join("objlib_cells")
	DirAccess.make_dir_recursive_absolute(lib.path_join("共通"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://library/共通/library.json"), lib.path_join("共通/library.json"))
	ed.object_library_root = lib
	ed.set_mode("object_maker")
	await settle()
	var maker = ed.object_maker
	maker.select_object("snowman")
	await settle()
	check("マスの表は 8×8", maker.find_child("Cell_7_7", true, false) != null)
	# なぞって塗る：最初のマスで「占める」が決まり、通ったマスも占める
	var start: Button = maker.find_child("Cell_2_2", true, false)
	start.button_down.emit()
	start.button_pressed = true
	for x in [3, 4]:
		var b: Button = maker.find_child("Cell_%d_2" % x, true, false)
		maker.paint_at(b.get_global_rect().get_center())
	check("なぞったマスが占めるマスに入る", _has(maker.draft.cells, 2, 2) and _has(maker.draft.cells, 3, 2) and _has(maker.draft.cells, 4, 2))
	maker.paint_at((maker.find_child("Cell_3_2", true, false) as Button).get_global_rect().get_center())
	check("同じ一筆で同じマスを二度塗らない", _has(maker.draft.cells, 3, 2))
	# 外す一筆
	start.button_down.emit()
	start.button_pressed = false
	maker.paint_at((maker.find_child("Cell_3_2", true, false) as Button).get_global_rect().get_center())
	check("占めたマスから始めると、なぞったマスを外す", not _has(maker.draft.cells, 2, 2) and not _has(maker.draft.cells, 3, 2) and _has(maker.draft.cells, 4, 2))
	# 足場の道具でなぞる
	var tool: OptionButton = maker.find_child("ObjectMakerCellTool", true, false)
	tool.select(2)
	tool.item_selected.emit(2)
	var b5: Button = maker.find_child("Cell_5_2", true, false)
	b5.button_down.emit()
	b5.button_pressed = not b5.button_pressed
	maker.paint_at((maker.find_child("Cell_6_2", true, false) as Button).get_global_rect().get_center())
	var footing: Dictionary = maker.draft.get("footing", {})
	check("「通れなくする」でなぞったマスは通れない", footing.get("5,2") == "block" and footing.get("6,2") == "block" and _has(maker.draft.cells, 6, 2))
	check("塗ったマスの文字", (maker.find_child("Cell_6_2", true, false) as Button).text == "×")
	tool.select(0)
	tool.item_selected.emit(0)
	# 欄
	var weight: Range = maker.find_child("ObjectMakerMoveCost", true, false)
	weight.value = 40
	check("進む重さが入る", int(maker.draft.get("move_cost", 0)) == 40)
	weight.value = 0
	check("0 で進む重さを消す", not maker.draft.has("move_cost"))
	var place: OptionButton = maker.find_child("ObjectMakerPlaceOn", true, false)
	place.select(2)
	place.item_selected.emit(2)
	check("水の上だけ", maker.draft.get("place_on") == "water")
	place.select(0)
	place.item_selected.emit(0)
	check("どこでもに戻すと消える", not maker.draft.has("place_on"))
	var slope: Range = maker.find_child("ObjectMakerMaxSlope", true, false)
	slope.value = 3
	check("置ける傾き", int(maker.draft.get("max_slope", -1)) == 3)
	slope.value = 99
	check("99 で傾きを調べない", not maker.draft.has("max_slope"))
	var reveal: OptionButton = maker.find_child("ObjectMakerReveal", true, false)
	reveal.select(2)
	reveal.item_selected.emit(2)
	check("透かさない", maker.draft.get("reveal") == false)
	reveal.select(0)
	reveal.item_selected.emit(0)
	check("自動に戻すと reveal を消す", not maker.draft.has("reveal"))
	var shots: CheckBox = maker.find_child("ObjectMakerBlocksShots", true, false)
	shots.button_pressed = true
	check("射線は記録され、検査で「まだ効かない」とは出ない（戦闘で効く、#3117）", maker.draft.get("blocks_shots") == true and not maker.current_problems().any(func(p): return String(p.text).contains("射線") and String(p.text).contains("まだゲームでは効きません")))
	shots.button_pressed = false
	check("元に戻せる（同じ欄の続けての変更は一つにまとまる）", maker.undo() and not maker.draft.has("blocks_shots"))
	# 地図エディター：置ける場所の決まり
	ed.set_mode("terrain")
	await settle()
	ed.map.object_defs["test_boat"] = {"name": "舟", "cells": [[0, 0]], "place_on": "water"}
	ed.map.object_defs["test_rock"] = {"name": "岩", "cells": [[0, 0]], "place_on": "land"}
	var land := Vector2i(2, 2)
	check("陸に舟は置けない", not ed.place_object("test_boat", land))
	check("陸に岩は置ける", ed.place_object("test_rock", land + Vector2i(1, 0)))
	await finish("物の当たりと置き場所")


func _has(cells: Array, x: int, y: int) -> bool:
	for c in cells:
		if int(c[0]) == x and int(c[1]) == y: return true
	return false
