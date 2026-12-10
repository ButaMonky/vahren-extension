# 参照する演出の繰り返しを設定し、逆ドラッグとクリック待ちを画面と試遊で確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/cutscene_editor.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const ORIGIN := {"event": "test_event", "node": "parent"}

var passed := 0
var failed := 0
var latest := {}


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
	var parent := {"duration": 8.0, "markers": [{"time": 2.0, "kind": "stop", "name": "門の合図", "preview_wait": 5.0}],
		"tracks": [{"id": "bell", "title": "灯りの繰り返し", "kind": "composition", "start": 1.0, "end": 8.0,
			"shot_ref": {"event": "test_event", "node": "child"}}]}
	var child := {"duration": 4.0, "tracks": [{"id": "title", "kind": "caption", "start": 0.0, "end": 4.0,
		"properties": {"text": "門番の灯り", "x": 480.0, "y": 550.0},
		"keys": {"x": [[0.0, 480.0], [4.0, 1280.0]]}}]}
	var event := {"id": ORIGIN.event, "name": "門の合図", "start": "parent", "nodes": [
		{"id": "parent", "kind": "shot", "title": "門の外", "shot": parent, "next": "end"},
		{"id": "child", "kind": "shot", "title": "門番の灯り", "shot": child, "next": "end"},
		{"id": "end", "kind": "end", "text": "続く"}]}
	var doc := Document.new()
	doc.data = Loader.load_json("res://data/strategy/city_workshop.json")
	doc.data.intro_events = {}
	doc.data.events = [event]
	var board := Editor.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot(parent, doc.data, ORIGIN.event, ORIGIN.node)
	board.select_track(0)
	open_settings(board)
	var source_in: SpinBox = board.find_child("StoryCompositionSourceIn", true, false)
	var loop: CheckBox = board.find_child("StoryCompositionLoop", true, false)
	if check(source_in != null and loop != null, "参照帯の読み始めと繰り返しを操作できる"):
		source_in.value = 1.0
		loop.button_pressed = true
		var finish: SpinBox = board.find_child("StoryCompositionLoopEnd", true, false)
		finish.value = 3.0
		var run_loop: CheckBox = board.find_child("StoryRunDuringWait", true, false)
		run_loop.button_pressed = true
		check(board.undo_edit() and not board.shot.tracks[0].get("run_during_wait", false), "待ち中の繰り返しを元に戻す")
		check(board.redo_edit() and board.shot.tracks[0].run_during_wait, "待ち中の繰り返しをやり直す")
		event.nodes[0].shot = board.shot
		parent = board.shot

	var path := "user://composition-loop-%d.json" % Time.get_ticks_usec()
	if check(doc.save(path) == OK and doc.open(path) == OK, "設定した参照と繰り返しを作品で保存し直す"):
		event = doc.data.events[0]
		parent = event.nodes[0].shot
		board.edit_shot(parent, doc.data, ORIGIN.event, ORIGIN.node)
		board.select_track(0)
		open_settings(board)
		check(parent.tracks[0].source_in == 1.0 and parent.tracks[0].loop_end == 3.0
			and parent.tracks[0].loop and parent.tracks[0].run_during_wait, "再読込した範囲と待ち中の設定")
		await process_frame
		scrub(board._timeline, 6.0, 1.5)
		check(is_equal_approx(board.time, 1.5) and is_equal_approx(child_seconds(board._canvas), 1.5), "逆向きドラッグで同時に子の絵を戻す")
		scrub(board._timeline, 1.5, 6.5)
		check(is_equal_approx(board.time, 6.5) and is_equal_approx(child_seconds(board._canvas), 1.5),
			"先に進めた下見にも指定秒数の待ちと繰り返しが反映される")
		board.seek(0.0)
		board._toggle()
		board.set_process(false)
		board._process(6.75)
		check(board._preview_clock.waiting and board.time == 2.0 and is_equal_approx(child_seconds(board._canvas), 2.75),
			"下見で親の時間を止めながら子の位置を更新")
		var capture := OS.get_environment("VAHREN_COMPOSITION_LOOP_CAPTURE")
		if visible and not capture.is_empty():
			await process_frame
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png(capture) == OK, "1920×1080で帯と設定を撮影")
		board.pause()
		var player := open_player(event)
		if player != null:
			player._process(6.75)
			check(player._stop_state.waiting and is_equal_approx(child_seconds(player._canvas), 2.75), "試遊で同じ待ち位置を再生")
			var state := latest.duplicate(true)
			player.free()
			player = open_player(event, state)
			if player != null:
				check(is_equal_approx(child_seconds(player._canvas), 2.75), "待っている所から読み直しても同じ絵")
				player._continue_shot()
				player._process(0.5)
				check(player._clock == 2.5 and is_equal_approx(child_seconds(player._canvas), 1.25), "待ちを解いて折り返しても位相を保つ")
				player.free()

		var broken := doc.data.duplicate(true)
		var broken_shot: Dictionary = broken.events[0].nodes[0].shot
		broken_shot.tracks[0].shot_ref.node = "unavailable"
		board.edit_shot(broken_shot, broken, ORIGIN.event, ORIGIN.node)
		board.select_track(0)
		check(board._composition_status.text.contains("unavailable") and open_settings(board), "参照がなくても作者の画面と設定を開ける")
		broken_shot.tracks[0].shot_ref.node = ORIGIN.node
		board.edit_shot(broken_shot, broken, ORIGIN.event, ORIGIN.node)
		check(board._composition_status.text.contains("循環"), "循環は下見で案内して止める")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	board.free()
	print("入れ子の繰り返しを編集して試遊　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func open_settings(board: Control) -> bool:
	if board.find_child("StoryCompositionLoop", true, false) != null:
		return true
	for control in board._fields.get_children():
		if control is Button and control.text.ends_with("素材と時間"):
			control.pressed.emit()
			return board.find_child("StoryCompositionLoop", true, false) != null
	return false


func open_player(event: Dictionary, previous := {}) -> Control:
	var player := Player.new()
	root.add_child(player)
	player.changed.connect(func(state: Dictionary): latest = state)
	if not check(player.begin(event, {}, previous), "試遊を開く"):
		player.free()
		return null
	player.set_process(false)
	return player


func child_seconds(canvas: Control) -> float:
	var viewport: SubViewport = canvas._compositions.get("bell")
	return float(viewport.get_child(0).seconds) if viewport != null else -1.0


func scrub(timeline: Control, start: float, finish: float) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(timeline.pixel(start), 10)
	timeline._gui_input(press)
	var move := InputEventMouseMotion.new()
	move.position = Vector2(timeline.pixel(finish), 10)
	timeline._gui_input(move)
	press.pressed = false
	press.position = move.position
	timeline._gui_input(press)


func check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok
