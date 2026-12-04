# 戦略の演出を戦闘の台本へ取り込み、下見・保存・持ち運び・実戦で確かめる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const CUT_TITLE := "水路に灯りがともる"
const SOURCE := "chapter.json"
const MAP := "cutscene_map.json"
const SCENARIO := "シナリオ.json"

var _passes := 0
var _fails := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var folder := ProjectSettings.globalize_path("user://battle-cutscene-%d" % Time.get_ticks_usec())
	var source := folder.path_join("source")
	DirAccess.make_dir_recursive_absolute(source)
	if _make_source(source):
		var path := await _import_into_map(folder, source)
		if not path.is_empty():
			var received := _package(folder, source, path)
			if not received.is_empty():
				_preview_portable_map(received)
				await _battle(received)
	root.get_node("Bridge").core = null
	_remove(folder)
	print("戦闘の戦略演出　成功 %d、失敗 %d" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)


# 作者の演出と、戦略作品から相対参照する自作の画像・動き・音を用意する。
func _make_source(folder: String) -> bool:
	var tile := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	tile.fill(Color.CORNFLOWER_BLUE)
	var frame_ok := tile.save_png(folder.path_join("frame.png")) == OK
	var audio := AudioStreamWAV.new()
	audio.mix_rate = 8000
	audio.format = AudioStreamWAV.FORMAT_8_BITS
	var samples := PackedByteArray()
	samples.resize(16000)
	audio.data = samples
	var audio_ok := audio.save_to_wav(folder.path_join("bell.wav")) == OK
	var unit: Dictionary = Loader.load_json("res://data/units.json").workshop_spearman
	var rig := Rig.load_file(unit.motion)
	for part: Dictionary in rig.parts:
		for key in ["image", "image_far"]:
			if not String(part.get(key, "")).is_empty():
				part[key] = Rig.image_path(unit.motion, part[key])
	rig.parts[0].image = "frame.png"
	for choice: Dictionary in rig.get("expressions", {}).values():
		for id: String in choice:
			choice[id] = Rig.image_path(unit.motion, choice[id])
	var rig_ok := Rig.save_file(folder.path_join("actor.json"), rig) == OK
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var track: Array = [
		{"id": "back", "kind": "background", "source": "frame.png", "start": 0.0, "end": 2.0,
			"keys": {"opacity": [[0.0, 0.25], [1.0, 0.75]]}},
		{"id": "actor", "kind": "portrait", "source": "actor.json", "start": 0.0, "end": 2.0},
		{"id": "bell", "kind": "audio", "source": "bell.wav", "start": 0.0, "end": 2.0},
		{"id": "caption", "kind": "caption", "start": 0.0, "end": 2.0, "properties": {"text": CUT_TITLE}},
	]
	data.intro_events = {}
	data.events = [{"id": "chapter", "name": "水路の章", "start": "opening", "nodes": [
		{"id": "opening", "kind": "shot", "title": CUT_TITLE, "shot": {"duration": 2.0, "tracks": track}, "next": "done"},
		{"id": "done", "kind": "end", "text": ""}]}]
	var doc := Editor.Document.new()
	doc.data = data
	return _check(frame_ok and rig_ok and audio_ok and doc.save(folder.path_join(SOURCE)) == OK, "相対素材を持つ戦略作品を保存した")


func _import_into_map(folder: String, source: String) -> String:
	change_scene_to_file("res://scenes/editor.tscn")
	await scene_changed
	var ed := current_scene
	ed.new_tab(24, 18)
	ed.set_mode("gimmick")
	var tool = ed.tools[ed._tool_numbers.tool_gimmick]
	tool.add_event()
	tool.set_event_start(1.0)
	tool.seek(0.2)
	var menu: PopupMenu = tool._add_track.get_popup()
	var added := false
	for i in menu.item_count:
		if menu.get_item_text(i).begins_with("戦略演出"):
			menu.id_pressed.emit(menu.get_item_id(i))
			added = true
			break
	if not _check(added and _press(tool._props, "演出を読み込む…"), "戦闘のトラックから戦略作品を開く"):
		return ""
	var file := _last_window(ed._ui, "FileDialog") as FileDialog
	file.file_selected.emit(source.path_join(SOURCE))
	await process_frame
	await process_frame
	var choose := _last_window(ed._ui, "ConfirmationDialog") as ConfirmationDialog
	if not _check(choose != null and choose.find_child("BattleCutsceneChoice", true, false).get_item_text(0).contains(CUT_TITLE),
			"保存してあった章の演出を選べる"):
		return ""
	choose.confirmed.emit()
	await process_frame
	var track: Dictionary = tool.tracks()[0]
	_check(track.shot.tracks[0].source == source.path_join("frame.png")
		and track.shot.tracks[1].source == source.path_join("actor.json"), "相対参照を元の作品の位置から開く")
	tool.seek(0.1)
	_check(not _visible(tool._gv), "演出の開始前に下見を覆わない")
	tool.seek(0.7)
	var preview = tool._gv
	if not _check(_matches(preview, 0.5), "タイムラインを動かすと、指定した時点の絵と字幕を描く"):
		return ""
	_check(preview._cutscene.get_global_rect().is_equal_approx(ed.split_view.space.get_global_rect()),
		"演出の下見を地図の表示範囲に収める")
	tool.seek(0.1)
	_check(not _visible(tool._gv), "巻き戻すと地図の表示に戻る")
	tool.set_ensemble_preview(true)
	tool.seek(1.7)
	_check(_matches(tool._gv, 0.5), "戦闘全体の下見でも台本とトラックの時刻を足す")
	tool.set_ensemble_preview(false)
	tool.set_event_start(0.0)
	tool.set_event_trigger("", "", "return battle_seconds() >= 1.0")
	var exported := folder.path_join(MAP)
	if not _check(ed._export_map(exported), "演出を入れた地図をゲーム用に書き出す"):
		return ""
	ed.close_tab(ed.doc_i, true)
	_check(ed.open_tab(exported) >= 0 and ed.gimmick_docs[0].data.tracks[0].shot.tracks[0].source.ends_with("/frame.png"),
		"地図を保存し直して開いても演出が入っている")
	return exported


func _package(folder: String, source: String, map_path: String) -> String:
	var doc := Editor.Document.new()
	doc.data = Loader.load_json("res://data/strategy/city_workshop.json")
	doc.get_base("workshop_city").maps.default = map_path
	var box := folder.path_join("exported")
	if not _check(doc.export_portable(box) == OK, "台本の画像・動き・音と一緒に作品を書き出す：" + doc.problem):
		return ""
	var received := folder.path_join("受け取った作品")
	if not _check(DirAccess.rename_absolute(box, received) == OK
			and DirAccess.rename_absolute(source, folder.path_join("offline")) == OK
			and DirAccess.rename_absolute(map_path, folder.path_join("old-map.json")) == OK,
			"作品を移し、元の地図と素材を読めなくする"):
		return ""
	var loaded := Editor.Document.new()
	if not _check(loaded.open(received.path_join(SCENARIO)) == OK, "移した作品を開く：" + loaded.problem):
		return ""
	var portable: String = loaded.get_base("workshop_city").maps.default
	var nested: Dictionary = Loader.load_json(portable).gimmick_scripts.values()[0].tracks[0].shot
	_check(nested.tracks[0].source.begins_with("./") and nested.tracks[1].source.begins_with("./")
		and nested.tracks[2].source.begins_with("./"), "同梱した地図は画像・動き・音を相対参照する")
	var external := portable.get_base_dir().path_join(nested.tracks[0].source.get_file())
	var offline := external + ".offline"
	if _check(DirAccess.rename_absolute(external, offline) == OK, "同梱素材が欠ける場合を準備する"):
		_check(loaded.open(received.path_join(SCENARIO)) != OK and loaded.problem.contains("戦闘の演出素材"),
			"同梱素材が足りなければ作品を開くときに案内する")
		DirAccess.rename_absolute(offline, external)
	return portable


# 作品から地図だけを開き直しても、台本の素材には同じ場所を使う。
func _preview_portable_map(path: String) -> void:
	var ed := current_scene
	if not _check(ed.open_tab(path) >= 0, "受け取った地図を地図エディターでも開く"):
		return
	ed.set_mode("gimmick")
	ed.split_view.set_enabled(true)
	var tool = ed.tools[ed._tool_numbers.tool_gimmick]
	tool.select_event(0)
	tool.seek(0.7)
	_check(_matches(tool._gv, 0.5) and tool._gv._cutscene.get_global_rect().is_equal_approx(ed.split_view.space.get_global_rect()),
		"真上と斜めを並べても、地図の範囲で受け取った演出を下見できる")


func _battle(path: String) -> void:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": {"map": path, "_attack_team": 0, "_seed": 711,
		"sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
		"squads": [{"team": 0, "leader": "soldier", "x": 2, "y": 4, "facing": [1, 0], "troops": []},
			{"team": 1, "leader": "soldier", "x": 20, "y": 14, "facing": [-1, 0], "troops": []}]}}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.paused = true
	var view = battle.gimmick_view
	_tick_to(battle, 1.1)
	battle._process(0.0)
	_check(not _visible(view), "実戦でもLuaが発動してから指定の時刻を待つ")
	_tick_to(battle, 1.7)
	battle.paused = false
	battle._process(0.0)
	_check(_matches(view, 0.5), "移した作品の実戦で同じ時点の絵と字幕を描く")
	if _visible(view):
		var canvas = view._cutscene
		var playing: AudioStreamPlayer = canvas._playing.get("bell")
		_check(playing != null and playing.stream != null and canvas._rig(canvas._pose.portraits[0].source).has("parts"),
			"移した作品から演出の音と動きも再生する")
		var item: int = view._cutscene_item
		_tick_to(battle, 1.8)
		battle._process(0.0)
		_check(view._cutscene_item == item and view._cutscene == canvas, "発動中の演出を毎フレーム始め直さない")
	battle.paused = true
	_tick_to(battle, 4.0)
	battle._process(0.0)
	_check(not _visible(view) and view._cutscene != null and view._cutscene._playing.is_empty()
		and view._items.filter(func(item: Dictionary): return item.tr.type == "cutscene").size() == 1,
		"演出が一回終わると戦場へ戻り、音も止まる")
	bridge.battle_request = {}
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed


func _tick_to(battle: Node, time: float) -> void:
	var sim = battle.sim
	var limit := roundi(time / sim.dt)
	for i in range(sim.tick, limit):
		if sim.winner != -1:
			break
		sim.step()


func _visible(view) -> bool:
	return view != null and view._cutscene != null and view._cutscene.visible


func _matches(view, time: float) -> bool:
	if not _visible(view):
		return false
	var canvas = view._cutscene
	return is_equal_approx(canvas.seconds, time) and is_equal_approx(float(canvas._pose.backgrounds[0].pose.opacity), 0.5) \
		and canvas._pose.captions[0].pose.text == CUT_TITLE and canvas._texture(canvas._pose.backgrounds[0].source) != null


func _press(parent: Node, label: String) -> bool:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == label:
			button.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, label)


func _last_window(parent: Node, kind: String) -> Window:
	for child in parent.get_children():
		if child.is_class(kind):
			return child
	return null


func _remove(folder: String) -> void:
	for child in DirAccess.get_directories_at(folder):
		_remove(folder.path_join(child))
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)


func _check(ok: bool, message: String) -> bool:
	if ok:
		_passes += 1
	else:
		_fails += 1
		print("NG: " + message)
	return ok
