# ボーンの制作画面で、操作を押す位置と選んだ内容を確認する。
extends SceneTree

const Scene := preload("res://scenes/editor.tscn")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var size_text := OS.get_environment("VAHREN_BONE_TOOLBAR_SIZE").split("x", false)
	var window_size := Vector2i(1920, 1080)
	if size_text.size() == 2:
		window_size = Vector2i(int(size_text[0]), int(size_text[1]))
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
	root.size = window_size
	var editor := Scene.instantiate()
	root.add_child(editor)
	await _settle()
	editor.set_mode("motion_maker")
	await _settle()
	var maker = editor.motion_maker
	maker._phase.select(1)
	maker._phase.item_selected.emit(1)
	await _settle()
	_snap("VAHREN_BONE_TOOLBAR_BEFORE")
	var files := maker.find_child("MotionFileActions", true, false) as Control
	var choices := maker.find_child("MotionCreationActions", true, false) as Control
	var undo := maker.find_child("MotionToolbarUndo", true, false) as Button
	var redo := maker.find_child("MotionToolbarRedo", true, false) as Button
	var play := maker.find_child("MotionToolbarPlay", true, false) as Button
	var next := maker.find_child("MotionToolbarNextFrame", true, false) as Button
	var key := maker.find_child("MotionToolbarAddKey", true, false) as Button
	var range_start := maker.find_child("MotionRangeStart", true, false) as Button
	var onion := maker.find_child("MotionOnionEnabled", true, false) as CheckButton
	var batch := maker.find_child("MotionMoveSelectedKeys", true, false) as Button
	var graph := maker.find_child("MotionValueGraphButton", true, false) as Button
	var ready := files != null and choices != null and undo != null and redo != null and play != null and next != null and key != null
	_check(ready, "作品と編集の帯を分け、再生・一コマ・キー・履歴が見える")
	if ready:
		_check(files.global_position.y < choices.global_position.y, "作品の行から組み立ての操作を見分けられる")
		_check(undo.disabled and undo.tooltip_text.contains("履歴") and redo.disabled and redo.tooltip_text.contains("履歴"),
			"空の履歴で使えない理由と Ctrl+Z、Ctrl+Y が分かる")
		_check(batch.disabled and batch.tooltip_text.contains("キーを選ぶ"), "キーの操作が使えないときに選び方が分かる")
		maker.seek(maker.length_seconds())
		_check(range_start.disabled and range_start.tooltip_text.contains("終点より前"), "始点を置けない理由が分かる")
		maker.seek(0.25)
		var before: float = maker.playhead
		await _click(next)
		_check(is_equal_approx(maker.playhead, before + 1.0 / 30.0), "一コマボタンで再生位置が進む")
		await _click(play)
		_check(maker._playing and play.text.contains("一時停止"), "再生を始めるとその場で一時停止を選べる")
		await _click(play)
		_check(not maker._playing, "一時停止で止まる")
		maker.select_handle("bone", "root")
		maker.seek(0.4)
		var old_keys: int = maker.lane_keys(maker.property).size()
		await _click(key)
		_check(maker.lane_keys(maker.property).size() == old_keys + 1 and not undo.disabled and not batch.disabled,
			"再生位置のキーを追加すると履歴とキーの操作を使える")
		await _click(undo)
		_check(maker.lane_keys(maker.property).size() == old_keys and not redo.disabled, "元に戻すと追加したキーだけが消える")
		await _click(redo)
		_check(maker.lane_keys(maker.property).size() == old_keys + 1, "やり直しでキーが戻る")
		await _shortcut(KEY_Z, true)
		_check(maker.lane_keys(maker.property).size() == old_keys, "Ctrl+Z でも元に戻せる")
		await _shortcut(KEY_Y, true)
		_check(maker.lane_keys(maker.property).size() == old_keys + 1, "Ctrl+Y でもやり直せる")
		await _click(onion)
		var settings := maker.find_child("MotionOnionOpacity", true, false) as Control
		_check(onion.button_pressed and settings.is_visible_in_tree(), "前後コマは必要なときだけ詳細が見える")
		var right: float = maker.get_global_rect().end.x
		_check(graph.text == "グラフ…" and graph.get_global_rect().end.x < right
			and settings.get_global_rect().end.x <= right and batch.get_global_rect().end.x <= right
			and key.get_global_rect().end.x <= right and right <= root.get_visible_rect().end.x,
			"グラフ・キー・前後コマの詳細が画面内に収まる")
		_check(key.global_position.y < range_start.global_position.y
			and absf(key.global_position.y - batch.global_position.y) < 12.0
			and absf(range_start.global_position.y - onion.global_position.y) < 12.0,
			"再生とキー編集の下に、区間と前後コマの表示操作をまとめる")
		await _shortcut(KEY_SPACE)
		_check(maker._playing, "Space で再生できる")
		maker.pause()
		await _settle()
		_snap("VAHREN_BONE_TOOLBAR_AFTER")
	editor.queue_free()
	await process_frame
	print("ボーンの操作の帯　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _settle() -> void:
	for i in 4:
		await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw


func _click(button: BaseButton) -> void:
	if DisplayServer.get_name() == "headless":
		button.pressed.emit()
		if button is CheckButton:
			button.button_pressed = not button.button_pressed
	else:
		var at := button.get_global_rect().get_center()
		var move := InputEventMouseMotion.new()
		move.position = at
		move.global_position = at
		root.push_input(move, true)
		for pressed in [true, false]:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
			event.pressed = pressed
			event.position = at
			event.global_position = at
			root.push_input(event, true)
	await _settle()


# 文字入力やボタンのクリックから離れ、編集画面のショートカットを送る。
func _shortcut(keycode: Key, control := false) -> void:
	var focus := root.gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
	var event := InputEventKey.new()
	event.keycode = keycode
	event.ctrl_pressed = control
	event.pressed = true
	root.push_input(event, true)
	await _settle()


func _snap(env_name: String) -> void:
	var path := OS.get_environment(env_name)
	if not path.is_empty() and DisplayServer.get_name() != "headless":
		var image := root.get_texture().get_image()
		_check(image.get_size() == Vector2i(root.size) and image.save_png(path) == OK, "画面を記録 %s" % str(image.get_size()))


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
