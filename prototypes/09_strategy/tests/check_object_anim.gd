# 物の動き：再生の仕方（繰り返す・一回だけ・行って戻る）、コマごとのずれ、壊れる動きの何コマ目で占めるマスを変えるか（footprint_change_index）、
# コマ送りの編集窓の「前のコマを薄く重ねる」「ずれ」「再生の仕方」。
extends SceneTree

const Clip := preload("res://scripts/map_anim_clip.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const Data := preload("res://scripts/data_loader.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Structures := preload("res://scripts/structures.gd")
const Library := preload("res://scripts/library.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	var clip := {"times": [0.1, 0.1, 0.1, 0.1], "tags": {}}
	_check([0.05, 0.15, 0.35, 0.45].map(func(t): return Clip.frame_at(clip, t, true, "", "loop")) == [0, 1, 3, 0], "繰り返す")
	_check([0.05, 0.35, 0.9].map(func(t): return Clip.frame_at(clip, t, true, "", "once")) == [0, 3, 3], "一回だけは最後で止まる")
	_check([0.05, 0.35, 0.45, 0.55, 0.65].map(func(t): return Clip.frame_at(clip, t, true, "", "pingpong")) == [0, 3, 2, 1, 0], "行って戻る（端は一度ずつ）")
	_check(Clip.frame_at(clip, 0.45) == 0, "前からの呼び方は今までどおり")
	var art := {"_img": Image.create_empty(40, 10, false, Image.FORMAT_RGBA8), "frames": 4, "foot": [5, 9], "offsets": [[0, 0], [2, -1]]}
	var made := Clip.from_art(art)
	_check(Clip.foot_of(made, 1) == Vector2(3, 10) and Clip.foot_of(made, 3) == Vector2(5, 9), "コマごとのずれは足元を逆にずらす")
	# 占めるマスが変わるコマ
	var data := Data.load_all()
	var defs: Dictionary = data.objects.duplicate()
	defs.test_gate = {"name": "壊れる門", "cells": [[0, 0]], "passable": false, "hp": 100, "break_anim": "bridge_collapse", "footprint_change_index": 6,
		"broken": {"passable": true, "height": 0}}
	_check(absf(Structures.shape_delay(defs.test_gate) - 6.0 / 16.0) < 0.001, "16 コマ毎秒の 6 コマ目は 0.375 秒")
	_check(Structures.shape_delay({"footprint_change_index": 3}) == 0.0, "壊れる動きが無ければすぐ")
	var raw := BattleMap.blank_dict(12, 10)
	raw.objects = [{"id": "test_gate", "x": 6, "y": 4, "team": 1}]
	var map := BattleMap.new()
	map.setup(raw, data.terrains, data.rules, defs)
	var stage := {"squads": [
		{"team": 0, "leader": "soldier", "x": 1, "y": 8, "facing": [1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "soldier", "x": 10, "y": 8, "facing": [-1, 0], "troops": [], "hold": true},
	]}
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 2, [], data.effects, data.move_types)
	var s: Dictionary = sim.structures.list[0]
	sim.native.adjust_unit_hp(s.unit, -1000.0)
	sim.step()
	sim.step()
	var i := map.idx(Vector2i(6, 4))
	_check(String(s.state) == "broken" and map.blocked[i] == 1, "壊れた直後は、まだ通れない")
	var rate := int(data.rules.tick_rate)
	for k in ceili(0.375 * rate) + 2: sim.step()
	_check(map.blocked[i] == 0 and not map.objects[0].has("_shape_pending"), "6 コマ目のころに通れるようになる")
	# 編集窓
	var entry: Dictionary = Library.load_world("共通").anims.bridge_collapse
	var opened := Library._read_anim(entry, "共通", Library.root_dir(), true)
	var saved := {}
	var window := preload("res://scripts/editor/frame_clip_editor.gd").new()
	root.add_child(window)
	window.setup("bridge_collapse", opened, func(changes: Dictionary) -> String:
		saved.merge(changes, true)
		return "", func(_c: Dictionary) -> String: return "")
	await process_frame
	window._select_frame(2)
	(window.find_child("FrameClipOnionSkin", true, false) as CheckBox).button_pressed = true
	_check(window._onion.visible and window._onion.texture == window._textures[1], "前のコマを薄く重ねる")
	(window.find_child("FrameClipOffsetX", true, false) as SpinBox).value = 3
	(window.find_child("FrameClipOffsetY", true, false) as SpinBox).value = -2
	var mode: OptionButton = window.find_child("FrameClipMode", true, false)
	mode.select(2)
	mode.item_selected.emit(2)
	window._save(false)
	_check(saved.get("offsets", [])[2] == [3, -2] and saved.get("mode") == "pingpong", "ずれと再生の仕方を保存する %s" % str(saved.keys()))
	await process_frame
	print("物の動きの設定 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, label: String) -> bool:
	if ok: passed += 1
	else:
		failed += 1
		print("NG ", label)
	return ok
