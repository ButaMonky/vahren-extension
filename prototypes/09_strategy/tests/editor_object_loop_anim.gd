# ループする物（定義の anim）：地図の上でコマ送りの絵が繰り返し進み、物ごとに少しずれることを確かめる。
#   コマごとの表示時間（durations_ms）と区切り（tags）も確かめる
extends "res://tests/editor_split_overlays.gd"

const Clip := preload("res://scripts/map_anim_clip.gd")

func _initialize() -> void:
	await launch()
	ed.terrain_library_root = temp_dir.path_join("library")
	ed.replace_map(ed.BattleMap.blank_dict(16, 16), false)
	ed.set_mode("object")
	await settle()
	# 計算だけ：表示時間と区切り
	var clip := {"times": [0.1, 0.1, 0.3, 0.1], "tags": {"揺れ": [2, 3]}}
	check("表示時間：0.15秒は2コマ目", Clip.frame_at(clip, 0.15) == 1)
	check("表示時間：0.35秒は3コマ目（長いコマ）", Clip.frame_at(clip, 0.35) == 2)
	check("繰り返す：0.65秒は最初に戻る", Clip.frame_at(clip, 0.65) == 0)
	check("区切り：揺れ だけを繰り返す", Clip.frame_at(clip, 0.35, true, "揺れ") == 3 and Clip.frame_at(clip, 0.45, true, "揺れ") == 2)
	check("繰り返さないなら最後のコマで止まる", Clip.frame_at(clip, 9.0, false) == 3)
	# 地図の上：松明に既存の連番（毒沼の泡）をふだんの動きとして付ける
	var def: Dictionary = ed.map.object_defs["torch"]
	def["anim"] = "poison_bubbles"
	Clip.invalidate()
	ed.begin_edit()
	ed.place_object_line("torch", [Vector2i(4, 4), Vector2i(9, 6)] as Array[Vector2i], -1, 0)
	ed.end_edit("松明")
	ed.view.rebuild_batch()
	await settle()
	var a: Dictionary = ed.map.objects[0]
	var b: Dictionary = ed.map.objects[1]
	check("連番がアトラスに入る", ed.view._loop_clips.has("poison_bubbles") and ed.view.batch_has_all_objects())
	ed.view.anim_time = 0.0
	var k0: String = ed.view.ob_key(a)
	ed.view.anim_time = 0.25
	var k1: String = ed.view.ob_key(a)
	check("時間が進むとコマが変わる（%s → %s）" % [k0, k1], k0.begins_with("@anim/poison_bubbles/") and k0 != k1)
	var differ := false
	for i in 20:
		ed.view.anim_time = i * 0.05
		if ed.view.ob_key(a) != ed.view.ob_key(b): differ = true
	check("物ごとに少しずれる", differ)
	ed.view.anim_time = 0.0
	ed.view._advance_loops()
	ed.view.anim_time = 0.31
	check("コマが変わった刻みだけ描き直す", ed.view._advance_loops() and not ed.view._advance_loops())
	# 「物を作る」に欄がある
	var lib := temp_dir.path_join("objlib")
	DirAccess.make_dir_recursive_absolute(lib.path_join("共通"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://library/共通/library.json"), lib.path_join("共通/library.json"))
	ed.object_library_root = lib
	ed.set_mode("object_maker")
	await settle()
	ed.object_maker.select_object("torch")
	await settle()
	var loops: OptionButton = ed.object_maker.find_child("ObjectMakerLoopAnim", true, false)
	check("物を作る：ふだんの動きの欄", loops != null and loops.item_count > 1)
	def.erase("anim")
	finish("ループする物")
