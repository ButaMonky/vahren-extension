# 松明を振る演出を作り、先端から出た粒と参照切れを作者の画面と実戦で調べる。
extends "res://tests/editor_cutscene_particle_spaces.gd"

const Diagnostics := preload("res://scripts/strategy/cutscene_timeline_diagnostics.gd")
const FRESH_AT := 0.77
const TORCH_SITE := Vector2(900, 625)
const SOURCE_BONE := "flame_tip"
const LINK := {"portrait":"torch", "bone":SOURCE_BONE, "offset":[0,0]}
const SMOKE_COLOR := Color("#70e4ff")
var _watch := PackedVector3Array()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://bone-emitter-%d" % Time.get_ticks_usec())
	var source := folder.path_join("source")
	DirAccess.make_dir_recursive_absolute(source)
	if _make_source(source) and await _author_bone(source):
		var map := await _import_bone(folder, source)
		if not map.is_empty():
			var moved := _package(folder, source, map)
			if not moved.is_empty():
				await _portable_battle(moved)
	root.get_node("Bridge").battle_request = {}
	root.get_node("Bridge").core = null
	_remove(folder)
	print("骨から出る粒の画面　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


func _author_bone(source: String) -> bool:
	var doc := Editor.Document.new()
	if not _check(doc.open(source.path_join(SOURCE)) == OK, "戦略の演出を開く"):
		return false
	var rig := _torch_rig()
	var rig_path := source.path_join("torch.json")
	if not _check(_write_art(source) and Rig.save_file(rig_path, rig) == OK, "自作の松明と先端の骨を保存する"):
		return false
	var shot: Dictionary = doc.data.events[0].nodes[0].shot
	shot.tracks[0].erase("keys")
	shot.tracks[0].properties = {"opacity":0.0}
	shot.tracks[1].properties = {"opacity":0.0}
	shot.tracks[3].properties.text = "松明から離れた煙"
	shot.tracks.append({"id":"torch", "title":"松明", "kind":"portrait", "start":0.0, "end":2.0, "source":rig_path,
		"properties":{"x":TORCH_SITE.x, "y":TORCH_SITE.y, "scale":4.0, "clip":"swing"}})
	var smoke := _particle("smoke", Vector2(350, 460), SMOKE_COLOR)
	smoke.title = "松明の煙"
	smoke.emitter.merge({"continuous":true, "bursts":[], "rate":2, "lifetime":1.0, "speed":100,
		"angle":0.0, "spread":0.0}, true)
	shot.tracks.append(smoke)
	var ash := _particle("ash", Vector2.ZERO, Color("#d09efa"))
	ash.followup = {"parent":"smoke", "on":"death", "count":1}
	shot.tracks.append(ash)
	var edit := Workbench.new()
	root.add_child(edit)
	edit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	edit.edit_shot(shot)
	edit.select_track(Workbench.KeyTools.track_index(edit.shot, "smoke"))
	_open_bones(edit)
	if not _check(_pick_bone(edit, "StoryEmitterPortrait", "torch")
			and _pick_bone(edit, "StoryEmitterBone", SOURCE_BONE), "発生元の立ち絵の帯と松明の先端の骨を画面で選ぶ"):
		edit.queue_free()
		await process_frame
		return false
	_check(edit._current().get("bone_emitter") == LINK, "選んだ帯と骨のIDを残す")
	edit.select_track(Workbench.KeyTools.track_index(edit.shot, "torch"))
	var remove := edit.find_child("StoryTrackRemove", true, false) as Button
	_check(remove != null and remove.disabled, "使っている立ち絵を外す前に、発生元を変えるように案内")
	edit.select_track(Workbench.KeyTools.track_index(edit.shot, "smoke"))
	edit.seek(FRESH_AT)
	var screenshot := await _pixels()
	var points := _smoke(edit._canvas)
	_watch = points
	_check(points.size() == 2 and _near_born(points, 0, rig, 0.0, FRESH_AT)
		and _near_born(points, 1, rig, 0.5, FRESH_AT), "振った松明の二つの時刻から出た煙がそれぞれの軌道で残る")
	if _headed():
		_check(_smoke_pixels(screenshot, edit._canvas, points), "現在の松明から離れた二つの煙を画素で確認")
	var offset := edit.find_child("StoryEmitterBoneOffsetX", true, false) as SpinBox
	if _check(offset != null, "松明の先端から横にずらす入力欄がある"):
		offset.value = 8.0
		var shifted := _smoke(edit._canvas)
		var delta := Vector2(shifted[0].x, shifted[0].y) - Vector2(points[0].x, points[0].y) if shifted.size() == 2 else Vector2.ZERO
		_check(absf(delta.length() - 32.0) < 0.01 and is_equal_approx(edit.time, FRESH_AT)
			and not Cuts.channels_for(edit._current()).has("x"), "停止中も骨の倍率とずれを反映し、通常の位置キー欄は閉じる")
		_check(edit.undo_edit() and _smoke(edit._canvas) == points, "位置のずれを一回で元に戻す")
	edit.seek(1.17)
	var children := _particles(edit._canvas, "ash")
	_check(not children.is_empty() and _near_born(children, 0, rig, 0.0, 1.0), "煙が消えた場所から子粒が出る")
	edit.seek(0.13)
	edit.seek(FRESH_AT)
	var rewound := await _pixels()
	_check(_smoke(edit._canvas) == points, "再生位置を戻しても同じ時刻の煙が同じ位置に残る")
	if _headed():
		_check(_smoke_pixels(rewound, edit._canvas, points), "巻き戻しても同じ位置の煙を描く")
	var capture := OS.get_environment("VAHREN_BONE_EMITTER_CAPTURE")
	if _headed() and not capture.is_empty():
		_check(rewound.save_png(capture) == OK, "松明の作者画面を1920×1080で保存")
	var broken := rig.duplicate(true)
	broken.bones.pop_back()
	broken.parts.pop_back()
	_check(Rig.save_file(rig_path, broken) == OK, "骨を削除した動きファイルを保存")
	var issues := Diagnostics.inspect(edit.shot, {})
	_check(issues.any(func(issue: Dictionary) -> bool:
		return issue.track == Workbench.KeyTools.track_index(edit.shot, "smoke") and SOURCE_BONE in String(issue.message)), "検査で使用箇所の帯と消えた骨へ案内する")
	edit.edit_shot(edit.shot)
	edit.select_track(Workbench.KeyTools.track_index(edit.shot, "smoke"))
	_open_bones(edit)
	edit.seek(FRESH_AT)
	var note := edit.find_child("StoryEmitterBoneStatus", true, false) as Label
	_check(note != null and SOURCE_BONE in note.text and _smoke(edit._canvas).is_empty(),
		"作者の粒子欄でも消えた骨の案内が出て、無関係な座標に煙を出さない")
	_check(Rig.save_file(rig_path, rig) == OK, "移設用に先端の骨を戻す")
	doc.data.events[0].nodes[0].shot = edit.shot
	var saved := doc.save(source.path_join(SOURCE)) == OK
	edit.queue_free()
	await process_frame
	return _check(saved and doc.open(source.path_join(SOURCE)) == OK
		and doc.data.events[0].nodes[0].shot.tracks.any(func(track: Dictionary) -> bool:
			return track.id == "smoke" and track.get("bone_emitter", {}).get("bone") == SOURCE_BONE), "使用する骨を保存して開き直す")


func _import_bone(folder: String, source: String) -> String:
	change_scene_to_file("res://scenes/editor.tscn")
	await scene_changed
	var ed := current_scene
	ed.new_tab(24, 18)
	ed.set_mode("gimmick")
	var tool = ed.tools[ed._tool_numbers.tool_gimmick]
	tool.add_event()
	tool.set_event_start(0.0)
	var menu: PopupMenu = tool._add_track.get_popup()
	for index in menu.item_count:
		if menu.get_item_text(index).begins_with("戦略演出"):
			menu.id_pressed.emit(menu.get_item_id(index))
			break
	if not _check(_press(tool._props, "演出を読み込む…"), "ギミックで松明の演出を選択"):
		return ""
	var file := _last_window(ed._ui, "FileDialog") as FileDialog
	file.file_selected.emit(source.path_join(SOURCE))
	await process_frame
	await process_frame
	var choice := _last_window(ed._ui, "ConfirmationDialog") as ConfirmationDialog
	if not _check(choice != null, "保存した演出を読み込む"):
		return ""
	choice.confirmed.emit()
	await process_frame
	ed.split_view.set_enabled(true)
	tool.seek(1.13)
	tool.seek(FRESH_AT)
	_check(_visible(tool._gv) and _smoke(tool._gv._cutscene) == _watch, "真上と斜めの下見で戻しても同じ煙が出る")
	var path := folder.path_join(MAP)
	return path if _check(ed._export_map(path), "松明の骨と画像を参照する地図を書き出す") else ""


func _portable_battle(path: String) -> void:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage":{"map":path, "_attack_team":0, "_seed":711,
		"sides":{"0":{"role":"attack", "dir":"west"}, "1":{"role":"defend"}},
		"squads":[{"team":0, "leader":"soldier", "x":2, "y":4, "facing":[1,0], "troops":[]},
			{"team":1, "leader":"soldier", "x":20, "y":14, "facing":[-1,0], "troops":[]}]}}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle.paused = false
	_tick_to(battle, FRESH_AT)
	battle._process(0.0)
	var view = battle.gimmick_view
	var points := _smoke(view._cutscene) if _visible(view) else PackedVector3Array()
	if _check(points.size() == 2 and Vector2(points[0].x, points[0].y).distance_to(Vector2(_watch[0].x, _watch[0].y)) < 4.0,
			"元を退避した移設先の通常戦闘でも同じ骨から煙を放す"):
		if _headed():
			_check(_smoke_pixels(await _pixels(), view._cutscene, points), "移設先でも同じ画素に煙を描く")
	battle.queue_free()
	await process_frame


func _open_bones(edit: Control) -> void:
	if edit.find_child("StoryEmitterPortrait", true, false) != null:
		return
	for button: Button in edit._fields.find_children("*", "Button", true, false):
		if button.text.contains("素材と時間"):
			button.pressed.emit()
			return


func _pick_bone(edit: Control, name: String, id: String) -> bool:
	var choice := edit.find_child(name, true, false) as OptionButton
	if choice == null:
		return false
	for i in choice.item_count:
		if choice.get_item_metadata(i) == id:
			choice.select(i)
			choice.item_selected.emit(i)
			return true
	return false


func _torch_rig() -> Dictionary:
	return {"format":"vahren-motion", "version":1, "name":"手持ちの松明", "bones":[{"id":"body"},
		{"id":"hand","parent":"body","x":10.0,"y":-11.0}, {"id":SOURCE_BONE,"parent":"hand","x":27.0}],
		"parts":[{"id":"body","bone":"body","image":"torch_body.png","pivot":[14,22]},
			{"id":"wood","bone":"hand","image":"torch_wood.png","pivot":[0,4]},
			{"id":"fire","bone":SOURCE_BONE,"image":"torch_glow.png","pivot":[5,6]}],
		"clips":{"swing":{"duration":1.4,"loop":false,
			"tracks":{"hand":{"rotation":[[0.0,15.0], [0.65,-105.0], [1.35,5.0,"inout"]]}}}}}


func _write_art(source: String) -> bool:
	var body := Image.create_empty(28, 29, false, Image.FORMAT_RGBA8)
	body.fill_rect(Rect2i(7, 8, 15, 18), Color("#2c7590"))
	body.fill_rect(Rect2i(9, 1, 11, 11), Color("#c6adb6"))
	body.fill_rect(Rect2i(20, 11, 6, 5), Color("#dfb496"))
	var wood := Image.create_empty(29, 8, false, Image.FORMAT_RGBA8)
	wood.fill_rect(Rect2i(0, 2, 27, 4), Color("#a66d48"))
	wood.fill_rect(Rect2i(22, 1, 7, 6), Color("#966157"))
	var fire := Image.create_empty(12, 13, false, Image.FORMAT_RGBA8)
	fire.fill_rect(Rect2i(2, 4, 8, 7), Color("#ff8029"))
	fire.fill_rect(Rect2i(4, 1, 5, 8), Color("#ffca55"))
	fire.fill_rect(Rect2i(5, 5, 4, 5), Color("#fff0b3"))
	return body.save_png(source.path_join("torch_body.png")) == OK 		and wood.save_png(source.path_join("torch_wood.png")) == OK 		and fire.save_png(source.path_join("torch_glow.png")) == OK


func _smoke(canvas: Control) -> PackedVector3Array:
	return _particles(canvas, "smoke")


func _particles(canvas: Control, id: String) -> PackedVector3Array:
	for frame: Dictionary in canvas._pose.get("particles", []):
		if frame.id == id:
			return Cuts.particle_points(frame)
	return PackedVector3Array()


func _near_born(points: PackedVector3Array, index: int, rig: Dictionary, birth: float, now: float) -> bool:
	if index >= points.size():
		return false
	var tip: Transform2D = Rig.sample(rig, "swing", birth).bones[SOURCE_BONE]
	var expected := TORCH_SITE + tip.origin * 4.0 + Vector2.UP * (100.0 * (now - birth))
	return expected.distance_to(Vector2(points[index].x, points[index].y)) < 0.03


func _smoke_pixels(image: Image, canvas: Control, points: PackedVector3Array) -> bool:
	if points.size() != 2:
		return false
	for point in points:
		var pixel := _at(image, _stage_at(canvas, Vector2(point.x, point.y)))
		if pixel.b < 0.7 or pixel.g < 0.65 or pixel.r > 0.65:
			return false
	return true
