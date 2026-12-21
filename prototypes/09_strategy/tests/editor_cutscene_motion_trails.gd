# 槍と跳ぶ魔物を制作画面に置き、過去の姿勢・重ね順・移設を確認する。
extends "res://tests/editor_cutscene_particle_spaces.gd"

const AT_TRAIL := 0.8
const SQUARE := Color("#ef553b")
const COVER := Color("#39e782")
const GHOST_Y := 270.0
const OLD := Vector2(360, GHOST_Y)
const COVERED := Vector2(520, GHOST_Y)
const YOUNG := Vector2(680, GHOST_Y)
const NOW := Vector2(840, GHOST_Y)
const GUARDIAN := "res://library/共通/motions/original_marsh_guardian/motion.json"
var _visual := PackedColorArray()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://motion-trails-%d" % Time.get_ticks_usec())
	var source := folder.path_join("source")
	DirAccess.make_dir_recursive_absolute(source)
	if _make_source(source) and await _author_trails(source):
		var map := await _import_trails(folder, source)
		if not map.is_empty():
			var moved := _package(folder, source, map)
			if not moved.is_empty():
				await _portable_battle(moved)
	root.get_node("Bridge").battle_request = {}
	root.get_node("Bridge").core = null
	_remove(folder)
	print("演出の残像の画面　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


func _author_trails(source: String) -> bool:
	var doc := Editor.Document.new()
	if not _check(doc.open(source.path_join(SOURCE)) == OK, "戦略演出の元の作品を開く"):
		return false
	var shot: Dictionary = doc.data.events[0].nodes[0].shot
	shot.tracks[0].erase("keys")
	shot.tracks[0].properties = {"opacity":0.0}
	shot.tracks[1].properties = {"opacity":0.0}
	shot.tracks[2].source = source.path_join("bell.wav")
	var hero_path := source.path_join("target.png")
	var cover_path := source.path_join("front.png")
	var hero := Image.create_empty(96, 96, false, Image.FORMAT_RGBA8)
	hero.fill(SQUARE)
	var cover := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	cover.fill(COVER)
	if not _check(hero.save_png(hero_path) == OK and cover.save_png(cover_path) == OK, "重なりの比較用の絵を保存"):
		return false
	var spear_path: String = Loader.load_json("res://data/units.json").workshop_spearman.motion
	var rig := Rig.load_file(spear_path)
	_check(rig.clips.has("spear"), "既存の自作の槍の動きを使う")
	# 一枚絵の立ち絵は AviUtl2 の画像ファイルと同じく X・Y が絵の中央。前に足元で置いていた所と
	# 同じ所に絵が来るよう、y は足元から「絵の高さ÷2」だけ上げる（96px の絵は 48、48px の絵は 24）。
	var hero_track := {"id":"target", "kind":"portrait", "start":0.0, "end":2.0, "source":hero_path,
		"properties":{"x":200.0, "y":320.0 - 48.0, "scale":1.0}, "keys":{"x":[[0.0, 200.0], [1.0, 1000.0]]},
		"mask":{"kind":"rectangle", "x":400.0, "y":190.0, "width":680.0, "height":220.0}}
	shot.tracks.append(hero_track)
	shot.tracks.append({"id":"front", "kind":"portrait", "start":0.0, "end":2.0, "source":cover_path,
		"properties":{"x":COVERED.x, "y":GHOST_Y + 18.0 - 24.0, "scale":1.0}})
	shot.tracks.append({"id":"spear", "kind":"portrait", "start":0.0, "end":2.0, "source":spear_path,
		"properties":{"x":1020.0, "y":840.0, "scale":4.0, "clip":"spear"}})
	var monster := {"id":"beast", "kind":"portrait", "start":0.0, "end":2.0, "source":GUARDIAN,
		"properties":{"x":1330.0, "y":815.0, "scale":2.0},
		"keys":{"x":[[0.0, 1150.0], [1.1, 1610.0]], "y":[[0.0, 850.0, "out"], [0.55, 575.0, "in"], [1.1, 850.0]]},
		"trail":{"count":1,"interval":0.2,"opacity":0.3}}
	var child := {"duration":2.0, "tracks":[monster, {"id":"child_sound", "kind":"audio", "start":0.0, "end":2.0, "source":source.path_join("bell.wav")}]}
	shot.tracks.append({"id":"jump", "kind":"composition", "start":0.0, "end":2.0, "shot":child,
		"mask":{"kind":"rectangle", "x":1050, "y":210, "width":825, "height":685}})
	shot.tracks.append({"id":"offstage", "kind":"portrait", "start":0.0, "end":2.0, "source":hero_path,
		"properties":{"x":-60.0, "y":750.0 - 48.0, "scale":1.0},
		"keys":{"x":[[0.0, -60.0], [0.2, -60.0], [0.4, -540.0], [0.8, -540.0]]},
		"trail":{"count":3, "interval":0.2, "opacity":0.65}})
	var edit := Workbench.new()
	root.add_child(edit)
	edit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	edit.edit_shot(shot)
	edit.seek(AT_TRAIL)
	var legacy := await _pixels()
	if not _check(_trail_controls(edit, "target", 3, 0.2, 65), "制作画面で立ち絵の本数・間隔・濃さを設定する"):
		edit.queue_free()
		await process_frame
		return false
	var authored: Dictionary = edit._current().trail
	_check(int(authored.count) == 3 and is_equal_approx(authored.interval, 0.2)
		and is_equal_approx(authored.opacity, 0.65), "残像の時刻設定だけが作品に追加される")
	_check(_trail_controls(edit, "spear", 2, 0.12, 45), "槍の帯にも過去の姿勢を設定")
	_check(_trail_controls(edit, "jump", 2, 0.18, 55), "跳ぶ魔物は入れ子の残像を設定")
	await process_frame
	edit._canvas.seek(AT_TRAIL, true)
	_check(edit._canvas._playing.size() == 2, "現在の音だけ鳴り、子の残像へ音を複製しない")
	edit.seek(AT_TRAIL)
	_check(_layers(edit._canvas), "立ち絵は古い順に後ろへ、入れ子は現在の子と別に描く")
	var later := await _pixels()
	if _headed():
		_visual = _points(later, edit._canvas)
		_check(_visual_matches(_visual), "薄さ・手前の絵・切り抜いた古い位置を実際の画素で確認")
		_check(_points(legacy, edit._canvas)[2] != _visual[2], "旧描画から増えた画素がある")
		var outside := _stage_at(edit._canvas, Vector2(-60, 705))
		_check(outside.x > edit._canvas.global_position.x and _at(later, outside).r < 0.3,
			"画面外にある残像を舞台の外の余白に描かない")
	_scrub_trails(edit._timeline, AT_TRAIL, 0.3)
	_scrub_trails(edit._timeline, 0.3, 1.4)
	_scrub_trails(edit._timeline, 1.4, AT_TRAIL)
	_check(is_equal_approx(edit.time, AT_TRAIL), "再生線を左右へドラッグして同じ時刻に戻る")
	var returned := await _pixels()
	if _headed():
		_check(_points(returned, edit._canvas) == _visual, "再生位置を前後に動かしても同じ残像の画素へ戻る")
	var capture := OS.get_environment("VAHREN_MOTION_TRAIL_CAPTURE")
	if _headed() and not capture.is_empty():
		_check(returned.save_png(capture) == OK, "1920×1080で制作画面を記録")
	doc.data.events[0].nodes[0].shot = edit.shot
	var saved := doc.save(source.path_join(SOURCE)) == OK
	edit.queue_free()
	await process_frame
	return _check(saved and doc.open(source.path_join(SOURCE)) == OK
		and doc.data.events[0].nodes[0].shot.tracks.any(func(track: Dictionary) -> bool:
			return track.id == "jump" and int(track.get("trail", {}).get("count", 0)) == 2), "保存して開き直すと入れ子の設定も復元する")


func _trail_controls(edit: Control, id: String, count: int, interval: float, opacity: float) -> bool:
	edit.select_track(Workbench.KeyTools.track_index(edit.shot, id))
	var field := edit.find_child("StoryTrailCount", true, false) as SpinBox
	if field == null:
		for button: Button in edit._fields.find_children("*", "Button", true, false):
			if button.text.contains("素材と時間"):
				button.pressed.emit()
				break
		field = edit.find_child("StoryTrailCount", true, false) as SpinBox
	if field == null:
		return false
	var delay := edit.find_child("StoryTrailInterval", true, false) as SpinBox
	var ink := edit.find_child("StoryTrailOpacity", true, false) as SpinBox
	if delay == null or ink == null:
		return false
	field.value = count
	delay.value = interval
	ink.value = opacity
	return true


func _layers(canvas: Control) -> bool:
	var target: Dictionary = canvas._portrait_outputs.get("target", {})
	var oldest: Dictionary = canvas._portrait_outputs.get(["target", 3], {})
	var youngest: Dictionary = canvas._portrait_outputs.get(["target", 1], {})
	if target.is_empty() or oldest.is_empty() or youngest.is_empty():
		return false
	var recent: SubViewport = canvas._compositions.get(["jump", 1])
	var present: SubViewport = canvas._compositions.get("jump")
	if recent == null or present == null:
		return false
	return (oldest.layer.get_index() < youngest.layer.get_index() and youngest.layer.get_index() < target.layer.get_index()
		and recent.get_child(0)._pose.portraits.size() == 1 and present.get_child(0)._pose.portraits.size() == 2
		and canvas._portrait_outputs.has(["spear", 1]))


func _points(image: Image, canvas: Control) -> PackedColorArray:
	var out := PackedColorArray()
	for p: Vector2 in [OLD, COVERED, YOUNG, NOW]:
		out.append(_at(image, _stage_at(canvas, p)))
	return out


func _visual_matches(points: PackedColorArray) -> bool:
	return (points[0].r < 0.3 and points[1].g > 0.75 and points[1].r < 0.4
		and points[2].r > 0.45 and points[2].r < points[3].r - 0.12 and points[3].r > 0.85)


func _import_trails(folder: String, source: String) -> String:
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
	if not _check(_press(tool._props, "演出を読み込む…"), "マップギミックに編集した演出を取り込む"):
		return ""
	var file := _last_window(ed._ui, "FileDialog") as FileDialog
	file.file_selected.emit(source.path_join(SOURCE))
	await process_frame
	await process_frame
	var choice := _last_window(ed._ui, "ConfirmationDialog") as ConfirmationDialog
	if not _check(choice != null, "保存した残像の演出の一覧が開く"):
		return ""
	choice.confirmed.emit()
	await process_frame
	ed.split_view.set_enabled(true)
	tool.seek(1.4)
	tool.seek(AT_TRAIL)
	_check(_visible(tool._gv) and _layers(tool._gv._cutscene), "真上と斜めの下見で巻き戻しても描画順を保つ")
	var moved_step: bool = _press(ed, "1コマ ▶") and tool.time > AT_TRAIL
	var returned_step: bool = _press(ed, "◀ 1コマ") and is_equal_approx(tool.time, AT_TRAIL)
	_check(moved_step and returned_step and _layers(tool._gv._cutscene), "1コマ進めて戻しても同じ座標へ戻る")
	var path := folder.path_join(MAP)
	return path if _check(ed._export_map(path), "残像を付けた地図を書き出す") else ""


# ドラッグは時間軸へのマウス入力で確かめ、OSの共有ポインターは動かさない。
func _scrub_trails(line: Control, before: float, after: float) -> void:
	var button := InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_LEFT
	button.pressed = true
	button.position = Vector2(line.pixel(before), 10.0)
	line._gui_input(button)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(line.pixel(after), 10.0)
	line._gui_input(motion)
	button.pressed = false
	button.position = motion.position
	line._gui_input(button)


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
	_tick_to(battle, AT_TRAIL)
	battle._process(0.0)
	var view = battle.gimmick_view
	if _check(_visible(view) and _layers(view._cutscene), "作品を移して元の素材を外しても通常戦闘の残像を出す"):
		if _headed():
			var screen := await _pixels()
			_check(_visual_matches(_points(screen, view._cutscene)), "移設した通常戦闘でも切り抜きと薄さを保つ")
	battle.queue_free()
	await process_frame
