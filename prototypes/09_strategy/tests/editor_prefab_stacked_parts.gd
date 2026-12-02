extends "res://tests/editor_split_overlays.gd"

const Prefab := preload("res://scripts/editor/object_prefab.gd")


func _initialize() -> void:
	await launch()
	ed.terrain_library_root = temp_dir.path_join("library")
	ed.replace_map(ed.BattleMap.blank_dict(40, 32), false)
	ed.set_mode("object")
	await settle()
	var source := Vector2i(6, 6)
	var prefab := Prefab.new()
	prefab.sync(ed)
	ed.place_lift = 0
	check("屋根のある民家を置ける", ed.place_object("town_house_red", source))
	ed.place_lift = 18
	check("同じ座標に旗を浮かせられる", ed.place_object("flag_blue", source))
	var flag: Dictionary = ed.map.objects.back()
	flag.dx = 0.125
	flag.event_name = "通りの旗"
	var house := prefab.make_from(ed, [1, 0], "青い旗の家", false)
	check("置いた順に家と旗を組み物にする", house != "" and prefab.prefabs[house].objects.size() == 2)
	prefab.reload()
	prefab.choose(house)
	ed.place_lift = 0
	var target := Vector2i(18, 12)
	var r := prefab.place(ed, target)
	check("通常の高さを選択中でも、組み物の浮いた旗を家に重ねられる", r == [2, 0])
	if r == [2, 0]:
		var placed: Dictionary = ed.map.objects.back()
		check("浮かせる高さ・小数位置を保ち、イベント名は複製しない",
			placed.id == "flag_blue" and placed.lift == 18 and is_equal_approx(placed.dx, 0.125)
			and not placed.has("event_name"))
		ed.undo()
		check("家と旗をまとめて取り消す", ed.map.objects.size() == 2)
		ed.redo()
		var game_path: String = temp_dir.path_join("flags.json")
		check("組んだ物をゲーム用の地図に書き出す", ed._export_map(game_path))
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(game_path))
		var map = ed.BattleMap.new()
		map.setup(raw, ed.map.common_terrain_defs, ed.map.rules, ed.map.object_defs)
		check("戦闘用の地図で家と旗の配置を読み直す", map.objects.size() == 4
			and map.objects.back().id == "flag_blue" and map.objects.back().lift == 18)
		ed.undo()
	# 既存の地図から、同じ基準マスの旗のうち手前にある方だけを記録する。
	var other := flag.duplicate()
	other.lift = 24
	other.dx = -0.125
	ed.map.objects.append(other)
	var one := prefab.make_from(ed, [2], "高い旗", false)
	check("選んだ方の旗の位置と高さだけを保存",
		one != "" and prefab.prefabs[one].objects.size() == 1
		and prefab.prefabs[one].objects[0].lift == 24 and prefab.prefabs[one].objects[0].dx == -0.125)
	prefab.remove(house)
	prefab.remove(one)
	DirAccess.remove_absolute(prefab.path())
	DirAccess.remove_absolute(prefab.path().get_base_dir())
	DirAccess.remove_absolute(ed.terrain_library_root)
	finish("重なる部品の組み物")
