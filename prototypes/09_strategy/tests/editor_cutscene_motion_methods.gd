extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Motion := preload("res://scripts/strategy/cutscene_motion.gd")
const Settings := preload("res://scripts/editor/editor_settings.gd")
const Terms := preload("res://scripts/editor/editor_terms.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")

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

	var path := "user://cutscene-motion-%d" % Time.get_ticks_usec()
	var previous := Terms.style()
	var settings := Settings.new()
	settings.storage_path = path + "-settings.json"
	root.add_child(settings)
	var styles: OptionButton = settings.find_child("EditorTermStyle", true, false)
	styles.select(0)
	styles.item_selected.emit(0)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var track := {"id": "weather", "kind": "caption", "start": 0.0, "end": 8.0,
		"properties": {"text": "灯りが回る夜"}, "keys": {"x": [[0.0, 450.0], [3.0, 700.0], [6.0, 500.0]]}}
	board.edit_shot({"duration": 8.0, "tracks": [track],
		"markers": [{"time": 2.0, "kind": "stop", "name": "灯りの合図", "preview_wait": 1.5}]})
	board.select_track(0)
	board.channel = "x"
	board.selected_key = 0
	board._rebuild()
	for id: String in Motion.METHODS:
		var picker := get_picker(board)
		var index := Motion.METHODS.find(id)
		check(picker.get_item_text(index) == Terms.text("motion." + id) and not picker.is_item_disabled(index),
			"最初の点に「%s」が表示される" % id)
		choose(picker, index)
		var field: String = {"rate": "rate", "random": "interval", "repeat": "period"}.get(id, "")
		if field != "":
			check(is_instance_valid(board.find_child("StoryMotion_" + field, true, false)), "方法ごとの数値欄 " + id)
		check(Cuts.validate(board.shot).is_empty() and board.shot.tracks[0].keys.x[0][2] == id, "移動方法を設定 " + id)

	check(board.undo_edit() and board.shot.tracks[0].keys.x[0][2] == "random", "移動方法を元に戻す")
	check(board.redo_edit() and board.shot.tracks[0].keys.x[0][2] == "repeat", "移動方法をやり直す")
	board.selected_key = 2
	board._rebuild()
	for index in Motion.METHODS.size():
		check(get_picker(board).is_item_disabled(index) == (Motion.METHODS[index] not in Motion.ENDLESS), "最後の点で選べる方法")
	choose(get_picker(board), Motion.METHODS.find("rate"))
	var rate: SpinBox = board.find_child("StoryMotion_rate", true, false)
	rate.value = 135.0
	check(board.shot.tracks[0].keys.x[2][3].rate == 135.0, "変化量を設定する")
	check(board.undo_edit() and board.shot.tracks[0].keys.x[2][3].rate == 90.0, "変化量を元に戻す")
	check(board.redo_edit() and board.shot.tracks[0].keys.x[2][3].rate == 135.0, "変化量をやり直す")

	board._settings_open = true
	board._rebuild()
	var run_check: CheckBox = board.find_child("StoryRunDuringWait", true, false)
	run_check.button_pressed = true
	check(board.shot.tracks[0].run_during_wait, "クリック待ち中のチェックを入れる")
	check(board.undo_edit() and not board.shot.tracks[0].get("run_during_wait", false), "帯のチェックを元に戻す")
	check(board.redo_edit() and board.shot.tracks[0].run_during_wait, "帯のチェックをやり直す")

	var doc := Document.new()
	doc.data = Loader.load_json("res://data/strategy/city_workshop.json")
	doc.data.intro_events = {}
	doc.data.events = [{"id": "motion_test", "name": "灯りの試遊", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "title": "灯り", "shot": board.shot, "next": "end"},
		{"id": "end", "kind": "end", "text": ""}]}]
	if check(doc.save(path + ".json") == OK and doc.open(path + ".json") == OK, "作品を保存して開き直す"):
		var restored: Dictionary = doc.data.events[0].nodes[0].shot
		check(restored.tracks[0].run_during_wait and restored.tracks[0].keys.x[2][3].rate == 135.0,
			"帯と移動方法の設定を保つ")
		board.edit_shot(restored)
		board.select_track(0)
		board.channel = "x"
		board.selected_key = 2
		board._settings_open = false
		board._rebuild()

	var capture := OS.get_environment("VAHREN_MOTION_METHODS_CAPTURE")
	if visible and not capture.is_empty():
		get_picker(board).grab_focus()
		await process_frame
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(capture + "-aviutl.png") == OK, "AviUtlの呼び名を画面に記録する")
	styles.select(1)
	styles.item_selected.emit(1)
	var marker: OptionButton = board.find_child("TimelineMarkerKind", true, false)
	check(get_picker(board).get_item_text(Motion.METHODS.find("rate")) == Terms.text("motion.rate") and "time" in Terms.text("motion.rate")
		and marker.get_item_text(1) == Terms.text("marker.stop"), "既に開いた画面の移動方法と目印の呼び名が切り替わる")
	if visible and not capture.is_empty():
		get_picker(board).grab_focus()
		await process_frame
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(capture + "-ae.png") == OK, "After Effectsの呼び名を画面に記録する")

	Terms.set_style(previous, settings.storage_path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings.storage_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".json"))
	board.free()
	settings.free()
	print("演出の移動方法の編集　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func get_picker(board: Control) -> OptionButton:
	return board.find_child("StoryMotionMethod", true, false)


func choose(picker: OptionButton, index: int) -> void:
	picker.select(index)
	picker.item_selected.emit(index)


func check(ok: bool, title: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + title)
	return ok
