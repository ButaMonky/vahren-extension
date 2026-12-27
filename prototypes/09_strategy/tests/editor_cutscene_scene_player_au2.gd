# シーン再生（AviUtl2 の「シーン再生」）を確かめる。
# 表示するシーンを選ぶ、別のシーンをこの面だけで再生する（再生速度・繰り返し）、参照シーンのフレーム移動に連動する、
# 画面の操作（押して再生、左ドラッグで表示フレーム、Ctrl＋ホイールで拡大率、右ドラッグでスクロール、
# Alt＋ダブルクリックでレイヤー編集を移す）、編集中のシーンを表示するときの再生速度と繰り返し。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
var failed := 0
var passed := 0


func _initialize() -> void:
	_run.call_deferred()


func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗 ", label)


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var child := {"duration": 3.0, "scene_name": "子シーン", "tracks": [
		{"id": "red", "kind": "frame_clip", "layer": 1, "start": 0.0, "end": 3.0, "figure": {"type": "四角形", "rounded": false},
			"properties": {"x": 960.0, "y": 540.0, "scale": 1.0, "figure_size": 4000.0, "color": "#ff0000ff"}}]}
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "inner", "kind": "composition", "layer": 1, "start": 2.0, "end": 6.0, "shot": child}]})
	board._panel_layout._set_open("player", true)
	await _settle()
	var player: Control = board._scene_player
	_check(player.is_visible_in_tree(), "シーン再生の面が開く")
	_check(not player.is_separate(), "初めは編集中のシーン")
	# 選べるシーン：編集中のシーンと、シーンの物の中身。
	var scenes: Array = player.scene_choices()
	var titles := scenes.map(func(item: Dictionary) -> String: return item.title)
	_check(scenes.size() == 2 and titles.has("子シーン"), "選べるシーン：%s" % [titles])
	# 編集中のシーンを表示している間は、再生速度・繰り返しは編集の下見と共有する。
	player.set_speed(2.0)
	_check(is_equal_approx(board.preview_speed, 2.0), "編集中のシーンの再生速度")
	player.set_speed(1.0)
	player._action(12)
	_check(board.preview_repeat, "編集中のシーンの繰り返し")
	player._action(12)
	# 子シーンを表示する（編集画面が持つ作品の中の子シーン）。
	child = board.shot.tracks[0].shot
	player.show_scene(child, "子シーン")
	await _settle()
	_check(player.is_separate() and player.title.text == "子シーン", "別のシーンを表示")
	_check(is_equal_approx(player.scrub.max_value, 3.0), "長さは子シーンの長さ")
	var shown := root.get_texture().get_image().get_pixelv(Vector2i(player.stage.get_global_rect().get_center()))
	_check(shown.r > 0.9 and shown.g < 0.1, "子シーンの絵を出す：%s" % shown)
	# 参照シーンの連動：編集を 3.5 秒へ動かすと、子の 1.5 秒（帯は 2 秒から）。
	board.seek(3.5)
	await _settle()
	_check(is_equal_approx(player.scrub.value, 1.5), "参照シーンの連動：%s" % player.scrub.value)
	# 帯の外では動かない。
	board.seek(7.0)
	await _settle()
	_check(is_equal_approx(player.scrub.value, 1.5), "帯の外では表示フレームのまま")
	player._action(13)
	_check(not player.follow_reference, "参照シーンの連動を外す")
	board.seek(2.5)
	await _settle()
	_check(is_equal_approx(player.scrub.value, 1.5), "連動を外すと動かない")
	player._action(13)
	# この面だけで再生する。編集の再生は始めない。
	player.scrub.value = 0.0
	player.set_speed(2.0)
	player._play()
	_check(player.own_playing and not board._playing, "別のシーンはこの面だけで再生")
	await create_timer(0.5).timeout
	_check(player.scrub.value > 0.6, "再生速度 2 倍で進む：%s" % player.scrub.value)
	_check(is_equal_approx(board.preview_speed, 1.0), "編集の再生速度は変えない")
	await create_timer(1.5).timeout
	_check(not player.own_playing and is_equal_approx(player.scrub.value, 3.0), "終わりで止まる")
	player._action(12)
	player.scrub.value = 2.5
	player._play()
	await create_timer(0.5).timeout
	_check(player.own_playing and player.scrub.value < 2.5, "繰り返しで頭へ戻る：%s" % player.scrub.value)
	player._stop()
	_check(not player.own_playing and player.scrub.value == 0.0, "停止で頭へ")
	# 画面の操作。
	var stage: Control = player.stage
	var middle := stage.size * 0.5
	_mouse(player, MOUSE_BUTTON_LEFT, middle, true)
	_mouse(player, MOUSE_BUTTON_LEFT, middle, false)
	_check(player.own_playing, "押して離すと再生")
	_mouse(player, MOUSE_BUTTON_LEFT, middle, true)
	_mouse(player, MOUSE_BUTTON_LEFT, middle, false)
	_check(not player.own_playing, "もう一度で一時停止")
	player.scrub.value = 1.0
	_mouse(player, MOUSE_BUTTON_LEFT, middle, true)
	_move(player, middle + Vector2(30, 0), MOUSE_BUTTON_MASK_LEFT)
	_mouse(player, MOUSE_BUTTON_LEFT, middle + Vector2(30, 0), false)
	_check(not player.own_playing and is_equal_approx(player.scrub.value, 1.0 + 30.0 / 60.0),
		"左ドラッグで表示フレーム：%s" % player.scrub.value)
	var before: float = player._actual_percent()
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.ctrl_pressed = true
	wheel.position = middle
	player._stage_input(wheel)
	await _settle()
	_check(player._actual_percent() > before * 1.05, "Ctrl＋ホイールで拡大：%s→%s" % [before, player._actual_percent()])
	var pan: Vector2 = player.surface.current_pan()
	_mouse(player, MOUSE_BUTTON_RIGHT, middle, true)
	_move(player, middle + Vector2(40, 20), MOUSE_BUTTON_MASK_RIGHT)
	_mouse(player, MOUSE_BUTTON_RIGHT, middle + Vector2(40, 20), false)
	await _settle()
	_check(player.surface.current_pan() != pan, "右ドラッグでスクロール")
	_check(board.find_child("StoryPanelMenu", true, false) == null, "右ドラッグではメニューを開かない")
	# Alt＋ダブルクリックでレイヤー編集をこのシーンへ。
	var twice := InputEventMouseButton.new()
	twice.button_index = MOUSE_BUTTON_LEFT
	twice.pressed = true
	twice.double_click = true
	twice.alt_pressed = true
	twice.position = middle
	player._stage_input(twice)
	await _settle()
	_check(is_same(board.shot, child), "Alt＋ダブルクリックでレイヤー編集を移す")
	_check(not player.is_separate(), "移した後は編集中のシーンとして表示")
	board.queue_free()
	await _settle()
	print("シーン再生 成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _mouse(player: Control, button: MouseButton, at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = down
	event.position = at
	event.button_mask = (MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT) if down else 0
	player._stage_input(event)


func _move(player: Control, at: Vector2, mask: int) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.button_mask = mask
	player._stage_input(event)
