# 段・項目の操作を実際の時間軸に送り、保存しても順番・名前・鍵が残ることを調べる。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Loader := preload("res://scripts/data_loader.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var visible := DisplayServer.get_name() != "headless"
	if visible:
		root.mode = Window.MODE_WINDOWED
		root.borderless = true
		root.position = DisplayServer.screen_get_position()
		root.size = Vector2i(1920, 1080)
		await process_frame
	var fixture := {"duration": 6.0, "layer_order": "free", "tracks": [
		band("sky", "background", "res://data/strategy/art/watergate-night.png"),
		band("letter", "text", ""),
		band("bell", "audio", "res://assets/sounds/rain_loop.wav"),
		band("tint", "effect", "")]}
	fixture.tracks[1].properties = {"text": "水門の合図"}
	fixture.tracks[1].keys = {"x": [[0.5, 560.0], [2.0, 930.0]]}
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot(fixture)
	var timeline: Control = board._timeline
	var split: VSplitContainer = board.find_child("StoryTimelineSplit", true, false)
	split.split_offset = -270
	await process_frame
	check(timeline.rows.size() >= 6 and range(4).map(timeline.rows.at).all(func(r: Dictionary) -> bool: return r.members.size() == 1)
		and range(4, timeline.rows.size()).map(timeline.rows.at).all(func(r: Dictionary) -> bool: return r.members.is_empty()), "古い演出は1本ずつ別の段、下に空いた段")
	await capture("closed")
	choose_layer(timeline, "letter", "設定項目を開く")
	choose_layer(timeline, "bell", "設定項目を開く")
	check(row(timeline, "letter", "x") >= 0 and row(timeline, "bell", "pan") >= 0, "2つの段の項目を同時に開く")
	var first := point(timeline, "letter", timeline.pixel(0.5), "x")
	var after := point(timeline, "letter", timeline.pixel(0.75), "x")
	drag(timeline, first, after)
	check(board.channel == "x" and is_equal_approx(float(board.shot.tracks[1].keys.x[0][0]), 0.75), "項目行で中間点を選んで移動")
	check(board.undo_edit() and board.shot.tracks[1].keys.x[0][0] == 0.5, "中間点の移動を取り消せる")
	await capture("expanded")
	click(timeline, point(timeline, "letter", timeline.pixel(3.0)))
	var to := Vector2(timeline.pixel(3.0), timeline.HEADER + (timeline.layer_slot(5) + 0.5) * timeline.ROW)
	drag(timeline, point(timeline, "letter", timeline.pixel(3.0)), to)
	check(ids(board) == ["sky", "bell", "tint", "letter"] and board._current().id == "letter" and board.shot.tracks[3].layer == 5,
		"物を縦にドラッグして空いた段へ移し、選択とIDを保つ")
	check(board.undo_edit() and ids(board) == ["sky", "letter", "bell", "tint"], "ドラッグを取り消せる")
	drag(timeline, point(timeline, "letter", timeline.pixel(3.0)), point(timeline, "bell", timeline.pixel(3.0)))
	check(ids(board) == ["sky", "letter", "bell", "tint"] and int(board.shot.tracks[1].get("layer", 2)) == 2, "ほかの物と重なる段へは移らない")
	click(timeline, point(timeline, "letter", timeline.pixel(3.0)))
	var shortcut := InputEventKey.new()
	shortcut.keycode = KEY_DOWN
	shortcut.ctrl_pressed = true
	shortcut.pressed = true
	timeline._gui_input(shortcut)
	check(ids(board) == ["sky", "bell", "letter", "tint"], "Ctrl＋下で手前へ移す")
	check(board.undo_edit(), "Ctrl＋下を取り消せる")
	button(timeline, point(timeline, "letter", 48.0), true, MOUSE_BUTTON_RIGHT)
	button(timeline, point(timeline, "letter", 48.0), false, MOUSE_BUTTON_RIGHT)
	var menu := board._panel_layout.get_child(-1) as PopupMenu
	if check(menu != null, "段の右クリックメニューを開く"):
		menu.id_pressed.emit(3)
		menu.hide()
		check(ids(board).back() == "letter", "メニューで一番手前へ移す")
		board.undo_edit()

	choose_layer(timeline, "letter", "レイヤーの表示")
	check(board._preview_hidden_ids.has("letter") and board._canvas._pose.texts.is_empty(), "表示ボタンは下見だけから帯を外す")
	choose_layer(timeline, "letter", "レイヤーの表示")
	choose_layer(timeline, "bell", "音声の再生")
	choose_layer(timeline, "bell", "単独で表示")
	check(board._preview_muted_ids.has("bell") and board._preview_solo_id == "bell", "音と単独試聴の下見ボタンが働く")
	board._reset_track_preview()
	choose_layer(timeline, "letter", "レイヤー名を変更")
	var name_field: LineEdit = board.find_child("StoryLayerName", true, false)
	if check(name_field != null, "段の名前を右クリックメニューから開く"):
		name_field.text = "台詞"
		name_field.text_submitted.emit(name_field.text)
		check(Board.Layers.title(board.shot, 2) == "台詞" and not board.shot.tracks[1].has("name"), "段名は帯の名前と独立する")
		await process_frame
		board._rename_object(board.shot.tracks[1])
		name_field = board.find_child("StoryLayerName", true, false)
		name_field.text = "合図の字幕"
		name_field.text_submitted.emit(name_field.text)
		check(board.shot.tracks[1].name == "合図の字幕", "作者の名前を保存する")
	choose_layer(timeline, "letter", "レイヤーのロック")
	var locked_at: float = board.shot.tracks[1].keys.x[0][0]
	drag(timeline, point(timeline, "letter", timeline.pixel(0.5), "x"), point(timeline, "letter", timeline.pixel(1.0), "x"))
	check(board.shot.tracks[1].locked and board.shot.tracks[1].keys.x[0][0] == locked_at
		and board._current().get("id") != "letter", "鍵をかけた段は選択・キーの移動ができない")
	check(timeline._band_hit(point(timeline, "letter", timeline.pixel(1.1))) == 0, "鍵をかけた帯もドラッグ対象外")
	await capture("locked")

	var path := "user://layer-rows-%d.json" % Time.get_ticks_usec()
	var doc := Document.new()
	doc.data = Loader.load_json("res://data/strategy/city_workshop.json")
	doc.data.intro_events = {}
	doc.data.events = [{"id": "layer_test", "name": "水門の合図", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "title": "水門", "shot": board.shot, "next": "end"},
		{"id": "end", "kind": "end", "text": "終わり"}]}]
	if check(doc.save(path) == OK and doc.open(path) == OK, "編集した段を保存して開き直せる"):
		var reopened: Dictionary = doc.data.events[0].nodes[0].shot
		check(Board.Layers.title(reopened, 2) == "台詞", "段名を読み直す")
		check(reopened.layer_order == "free" and reopened.tracks[1].locked and reopened.tracks[1].name == "合図の字幕",
			"重ね順の形式・鍵・名前を読み直す")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	board.free()
	print("演出のレイヤーの編集　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func band(id: String, kind: String, source: String) -> Dictionary:
	return {"id": id, "kind": kind, "source": source, "start": 0.0, "end": 6.0}


func row(timeline: Control, id: String, prop := "") -> int:
	for index in timeline.rows.size():
		var item: Dictionary = timeline.rows.at(index)
		if int(item.track) >= 0 and timeline.workbench.shot.tracks[item.track].id == id and item.prop == prop:
			return index
	return -1


func point(timeline: Control, id: String, x: float, prop := "") -> Vector2:
	return Vector2(x, timeline.HEADER + (row(timeline, id, prop) + 0.5) * timeline.ROW)


func click(timeline: Control, at: Vector2, ctrl := false) -> void:
	button(timeline, at, true, MOUSE_BUTTON_LEFT, false, ctrl)
	button(timeline, at, false, MOUSE_BUTTON_LEFT, false, ctrl)


func button(timeline: Control, at: Vector2, pressed: bool, which: int, double := false, ctrl := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = which
	event.position = at
	event.pressed = pressed
	event.double_click = double
	event.ctrl_pressed = ctrl
	timeline._gui_input(event)


func drag(timeline: Control, from: Vector2, to: Vector2) -> void:
	button(timeline, from, true, MOUSE_BUTTON_LEFT)
	var motion := InputEventMouseMotion.new()
	motion.position = to
	timeline._gui_input(motion)
	button(timeline, to, false, MOUSE_BUTTON_LEFT)


func ids(board: Control) -> Array:
	return board.shot.tracks.map(func(track: Dictionary) -> String: return track.id)


func capture(id: String) -> void:
	var prefix := OS.get_environment("VAHREN_LAYER_ROWS_CAPTURE")
	if prefix.is_empty() or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(prefix + id + ".png") == OK, "時間軸を撮影 " + id)


func check(ok: bool, title: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + title)
	return ok


# 同じフレームで開き直したときは、解放待ちの古いメニューを選ばない。
func choose_layer(timeline: Control, id: String, label: String) -> void:
	button(timeline, point(timeline, id, 48.0), true, MOUSE_BUTTON_RIGHT)
	button(timeline, point(timeline, id, 48.0), false, MOUSE_BUTTON_RIGHT)
	var menu := timeline.workbench._panel_layout.get_child(-1) as PopupMenu
	if not check(menu != null and menu.visible, "段名のメニュー " + label):
		return
	for i in menu.item_count:
		if menu.get_item_text(i) == label and not menu.is_item_disabled(i):
			menu.id_pressed.emit(menu.get_item_id(i))
			menu.hide()
			return
	menu.hide()
	check(false, "項目がない " + label)
