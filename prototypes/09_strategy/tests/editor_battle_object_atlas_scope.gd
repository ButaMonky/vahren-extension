# 戦闘側が参照する物と画像だけを登録しても、途中の状態差し替えを描ける。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Tileset := preload("res://scripts/tileset.gd")
const View := preload("res://scripts/battle_view.gd")
const Transition := preload("res://scripts/object_transitions.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var data := Loader.load_all()
	var defs: Dictionary = data.objects.duplicate(true)
	var ordinary: Dictionary = defs.campfire.duplicate(true)
	ordinary.erase("anim")
	ordinary.erase("break_anim")
	defs["atlas_intact"] = ordinary.merged({"transitions": {"burning": "atlas_burnt", "unused": 7}}, true)
	defs["atlas_burnt"] = ordinary.merged({"transitions": {"broken": "atlas_rubble"}, "break_anim": "snowman_crush"}, true)
	defs["atlas_rubble"] = defs.campfire.duplicate(true)
	defs["atlas_future"] = ordinary
	defs["atlas_unused"] = ordinary
	defs["atlas_script"] = defs.wall_stone.duplicate(true)
	defs["atlas_script"].erase("hp")
	var terrain: Dictionary = data.terrains.duplicate(true)
	var effective: Dictionary = terrain.grass.duplicate(true)
	effective["auto_objects"] = {"types": [{"id": "atlas_future", "weight": 1}], "density": 0.15}
	terrain["grass"] = effective
	var raw := Map.blank_dict(24, 18)
	raw.objects = [{"id": "atlas_intact", "x": 8, "y": 6, "event_name": "最初の物", "h": 23, "dir": 2}]
	var map := Map.new()
	map.setup(raw, terrain, data.rules, defs)
	var sim := Sim.new()
	sim.setup(map, {"squads": [
		{"team": 0, "leader": "soldier", "x": 2, "y": 3, "facing": [1, 0], "troops": []},
		{"team": 1, "leader": "soldier", "x": 19, "y": 12, "facing": [-1, 0], "troops": []},
	]}, data.units, data.rules, 930, [{
		"name": "条件付きの差し替え", "trigger": {"lua": "return false"},
		"tracks": [{"type": "object_change", "object": "最初の物", "to": "atlas_script", "at": 0}],
	}])
	var ts := Tileset.new()
	ts.setup(data.tileset)
	var view := View.new()
	view.set("restrict_object_atlas", true)
	root.add_child(view)
	view.setup(sim, ts)
	_check(view._obj_slot.has("atlas_intact") and view.batch_has_all_objects(), "未使用の不正な差し替え値があっても配置済みの物を登録")
	_check(not view._obj_slot.has("atlas_unused"), "戦場で参照しない物はアトラスに入れない")
	_check(map.auto_placement == null and map.objects.any(func(item: Dictionary) -> bool: return item.id == "atlas_future")
		and view._obj_slot.has("atlas_future"), "開戦時に実体化した自動配置の画像が揃う")
	_check(view._obj_slot.has(view.obj_key("atlas_script", defs.atlas_script, defs.atlas_script.height, 0)), "Lua条件がまだ成立していない台本の差し替え先も含める")
	_check(view._obj_slot.has("atlas_burnt") and view._obj_slot.has("atlas_rubble")
		and view._loop_clips.has("campfire_loop"), "二段の差し替え先とループアニメを事前に登録")
	var before: ImageTexture = view._atlas
	var ob: Dictionary = map.objects[0]
	Transition.replace(map, ob, "atlas_burnt")
	view.on_object_state(ob, "burning")
	_check(view.batch_has_all_objects() and view._atlas == before, "燃焼で差し替わってもアトラスを再生成しない")
	var previous: Dictionary = ob.def
	Transition.replace(map, ob, "atlas_rubble")
	view.on_object_state(ob, "broken", previous)
	_check(view.batch_has_all_objects() and view._atlas == before and view.ob_key(ob).begins_with("@break/snowman_crush/"),
		"二段目の差し替えでもアトラスを再生成せず、前の物の破壊コマを使う")
	view._advance_breaks(10.0)
	_check(view.ob_key(ob).begins_with("@anim/") and view.batch_has_all_objects(), "破壊コマから差し替え先のループへ移る")
	sim.gimmicks.setup(sim, [{"tracks": [
		{"type": "object_change", "object": "最初の物", "to": "atlas_script", "at": 0},
	]}])
	sim.gimmicks.step(1)
	_check(sim.gimmicks.object_track_changed and not view.batch_has_all_objects(), "台本で標準と異なる高さ・向きの箱へ差し替える")
	view.terrain_changed(sim.gimmicks.changed)
	view._apply_terrain_changes()
	_check(view.batch_has_all_objects() and view._obj_slot.has(view.ob_key(ob)) and view._atlas != before,
		"台本の箱の高さと向きに合う画像を、地形更新時に補う")
	view.queue_free()
	await process_frame
	var editor_view := View.new()
	root.add_child(editor_view)
	editor_view.setup(sim, ts)
	_check(editor_view._obj_slot.has("atlas_unused"), "編集用の一覧には後から置ける物も入る")
	editor_view.queue_free()
	await process_frame
	print("戦闘の物アトラス範囲 成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + label)
