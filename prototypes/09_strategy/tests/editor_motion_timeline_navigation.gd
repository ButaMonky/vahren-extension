# 長い動きの時間軸と区間再生を、実際の編集画面から確認する。
# ホイールやキーの操作にはタイムライン上のマウス入力を送る。
extends "res://tests/editor_motion_key_select.gd"


# 実際の編集画面に時間表示と区間操作がそろうことを確かめる。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	await _settle()
	if is_instance_valid(editor.autosave.recovery):
		editor.autosave.recovery.get_ok_button().pressed.emit()
	editor.set_mode("motion_maker")
	await _settle()
	var maker: Maker = editor.motion_maker
	var controls := {}
	for id: String in ["MotionTimelineZoomIn", "MotionTimelineZoomOut", "MotionTimelineFit",
			"MotionTimelinePanLeft", "MotionTimelinePanRight", "MotionRangeStart", "MotionRangeEnd", "MotionRangeLoop"]:
		var button := maker.find_child(id, true, false) as Button
		_verify("編集画面の操作がある " + id, button != null)
		controls[id] = button
	_verify("長い動きで時間表示を拡大できる", maker._timeline.has_method("visible_interval"))
	if ng == 0:
		var prefix := "user://motion-timeline-%d" % Time.get_ticks_usec()
		await _check_navigation(maker, controls, prefix)
		_cleanup(prefix)
	editor.queue_free()
	await _settle()
	print("長い動きの時間軸　成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng != 0))


# 見本の槍兵を複製し、後半に複数の項目のキーがある32秒の動きを作る。
func _check_navigation(maker: Variant, controls: Dictionary, prefix: String) -> void:
	var doc: Dictionary = maker.draft.duplicate(true)
	doc.clips.spear.duration = 32.0
	doc.clips.spear.tracks.root = {"x": [[1.0, 0], [18.0, 2], [22.0, 0]],
		"y": [[18.5, -2], [28.0, 0]]}
	maker._set_document(doc, maker.document_path, false)
	_pick(maker.find_child("MotionEditPhase", true, false), "motion")
	var clips: OptionButton = maker.find_child("MotionClipChoice", true, false)
	_pick(clips, "spear")
	maker.select_handle("bone", "root")
	await _settle()
	var timeline: Variant = maker._timeline
	var path := prefix + ".json"
	maker._save_to(path)
	var baseline := FileAccess.get_file_as_bytes(path)
	_verify("比較用の動きを保存できる", not baseline.is_empty())
	var unedited: Dictionary = maker.draft.duplicate(true)
	var history: int = maker._undo.size()
	_check_view(maker, timeline, controls)
	_check_transport(maker, controls)
	_verify("表示と再生の操作で文書・履歴が変わらない",
		maker.draft == unedited and maker._undo.size() == history and maker._redo.is_empty())
	# 1回目の試験用JSONを消し、2回目の保存に失敗した場合も検知する。
	if not baseline.is_empty():
		_verify("試験用の初回保存を取り除く", DirAccess.remove_absolute(path) == OK)
	maker._save_to(path)
	_verify("表示と再生の操作後も保存ファイルが同一", not baseline.is_empty()
		and FileAccess.file_exists(path) and FileAccess.get_file_as_bytes(path) == baseline)
	await _check_keys(maker, timeline)
	_pick(clips, "walk")
	_check_reset(maker, timeline, "クリップの切り替え")
	maker.seek(maker.length_seconds() - 0.125)
	maker._play_button.pressed.emit()
	maker._process(0.25)
	_verify("通常の歩きは動き全体を繰り返す", maker._playing and is_equal_approx(maker.playhead, 0.125))
	maker.pause()
	controls.MotionTimelineZoomIn.pressed.emit()
	_set_bounds(maker, controls, 0.125, 0.25)
	_loop(controls.MotionRangeLoop, true)
	maker._load_draft(path)
	_check_reset(maker, timeline, "保存した文書の再読込")


# 画面上の割合から指す時刻を求め、実装の時刻変換と独立に照合する。
func _check_view(maker: Variant, timeline: Variant, controls: Dictionary) -> void:
	_verify("初期状態は32秒全体", timeline.visible_interval().is_equal_approx(Vector2(0, 32)))
	var left := Timeline.LABEL_SPACE
	var width: float = timeline._width()
	_wheel(timeline, MOUSE_BUTTON_WHEEL_UP, left + width * 0.25, true)
	var zoomed: Vector2 = timeline.visible_interval()
	_verify("ポインター位置の8秒を保ったまま拡大", zoomed.y - zoomed.x < 32 and is_equal_approx(lerpf(zoomed.x, zoomed.y, 0.25), 8.0))
	_wheel(timeline, MOUSE_BUTTON_WHEEL_DOWN, left + width * 0.25, false)
	var panned: Vector2 = timeline.visible_interval()
	_verify("ホイールで拡大率を保ったまま時間を送る", panned.x > zoomed.x and is_equal_approx(panned.y - panned.x, zoomed.y - zoomed.x))
	for i in 5:
		controls.MotionTimelinePanLeft.pressed.emit()
	var first: Vector2 = timeline.visible_interval()
	_verify("左端で移動を止める", is_zero_approx(first.x) and is_equal_approx(first.y, zoomed.y - zoomed.x))
	for i in 5:
		controls.MotionTimelinePanRight.pressed.emit()
	var last: Vector2 = timeline.visible_interval()
	_verify("右端で移動を止める", is_equal_approx(last.y, 32.0) and is_equal_approx(last.y - last.x, first.y))
	controls.MotionTimelineFit.pressed.emit()
	controls.MotionTimelineZoomIn.pressed.emit()
	controls.MotionTimelineZoomOut.pressed.emit()
	_verify("縮小で全体に戻る", timeline.visible_interval().is_equal_approx(Vector2(0, 32)))
	controls.MotionTimelineZoomIn.pressed.emit()
	controls.MotionTimelineZoomIn.pressed.emit()
	controls.MotionTimelinePanRight.pressed.emit()
	_verify("2回拡大して後半へ送り、16～24秒を表示", timeline.visible_interval().is_equal_approx(Vector2(16, 24)))
	var pointer := Vector2(left + width * 0.375, Timeline.RULER * 0.5)
	_button_input(timeline, pointer, true, false)
	_button_input(timeline, pointer, false, false)
	_verify("拡大中の目盛りを押すと19秒の姿勢を表示", is_equal_approx(maker.playhead, 19.0))
	for child: Button in maker._bottom.find_children("*", "Button", true, false):
		if child.text == "1コマ ▶":
			child.pressed.emit()
	_verify("拡大中も1コマ送りは1/30秒", is_equal_approx(maker.playhead, 19.0 + 1.0 / 30.0))
	for child: Button in maker._bottom.find_children("*", "Button", true, false):
		if child.text == "◀ 1コマ":
			child.pressed.emit()
	_verify("1コマ戻ると元の時刻", is_equal_approx(maker.playhead, 19.0))


# ホイール操作をタイムラインが通常受け取るイベントとして送る。
func _wheel(timeline: Variant, index: MouseButton, at_x: float, control: bool) -> void:
	var wheel := InputEventMouseButton.new()
	wheel.button_index = index
	wheel.position = Vector2(at_x, 12)
	wheel.ctrl_pressed = control
	wheel.pressed = true
	timeline._gui_input(wheel)


# ボタンを押す直前に実際の再生位置を両端に合わせる。
func _set_bounds(maker: Variant, controls: Dictionary, start: float, finish: float) -> void:
	maker.seek(start)
	controls.MotionRangeStart.pressed.emit()
	maker.seek(finish)
	controls.MotionRangeEnd.pressed.emit()


# トグル操作はボタンの状態と押下通知を通常の操作と同じ順で変える。
func _loop(button: Button, enabled: bool) -> void:
	button.button_pressed = enabled
	button.pressed.emit()


# ループしない槍突きの一部だけを、数周分の経過時間も含めて再生する。
func _check_transport(maker: Variant, controls: Dictionary) -> void:
	_set_bounds(maker, controls, 18, 20)
	_verify("終点を始点に重ねる操作を無効にする", controls.MotionRangeStart.disabled)
	maker.seek(17)
	_verify("始点より前に終点を置く操作を無効にする", controls.MotionRangeEnd.disabled)
	_loop(controls.MotionRangeLoop, true)
	maker.seek(24)
	maker._play_button.pressed.emit()
	_verify("区間の外から再生すると18秒に入る", maker._playing and is_equal_approx(maker.playhead, 18.0))
	maker._process(7.5)
	_verify("3周を超える経過時間の余りを残す", maker._playing and is_equal_approx(maker.playhead, 19.5))
	maker._process(0.5)
	_verify("終点に一致したら始点に戻る", maker._playing and is_equal_approx(maker.playhead, 18.0))
	maker.pause()
	_loop(controls.MotionRangeLoop, false)
	maker.seek(31.875)
	maker._play_button.pressed.emit()
	maker._process(0.25)
	_verify("区間を解除した槍突きは従来通り末尾で止まる", not maker._playing and is_equal_approx(maker.playhead, 32.0))
	_loop(controls.MotionRangeLoop, true)
	maker.seek(19)


# 表示上の座標から二つのキーを選び、ドラッグでも同じ時間の差が使われることを確かめる。
func _check_keys(maker: Variant, timeline: Variant) -> void:
	var left := Timeline.LABEL_SPACE
	var width: float = timeline._width()
	var x_key := Vector2(left + width * 0.25, _row_y("x"))
	var y_key := Vector2(left + width * 0.3125, _row_y("y"))
	var box_start := x_key - Vector2(width * 0.03, 4)
	var box_end := y_key + Vector2(width * 0.03, 4)
	_drag(timeline, box_start, box_end, true)
	_verify("後半の拡大表示で枠に入った2キーだけを選ぶ",
		maker.key_is_selected("x", 1) and maker.key_is_selected("y", 0)
		and not maker.key_is_selected("x", 0) and not maker.key_is_selected("x", 2) and not maker.key_is_selected("y", 1))
	maker._clear_selected_keys()
	_button_input(timeline, x_key, true, false)
	_button_input(timeline, x_key, false, false)
	_button_input(timeline, y_key, true, true)
	_button_input(timeline, y_key, false, true)
	_verify("後半の2キーをクリックとShiftクリックで選ぶ",
		maker.key_is_selected("x", 1) and maker.key_is_selected("y", 0) and not maker.key_is_selected("x", 0))
	var capture := OS.get_environment("VAHREN_MOTION_TIMELINE_CAPTURE")
	if not capture.is_empty():
		await process_frame
		await RenderingServer.frame_post_draw
		_verify("長い動きの後半と区間を表示した画面を記録", root.get_texture().get_image().save_png(capture) == OK)
	var before: Dictionary = maker.draft.duplicate(true)
	_drag(timeline, x_key, x_key + Vector2(width * 0.125, 0))
	var keys: Dictionary = maker.current_clip().tracks.root
	_verify("8秒の表示幅の1/8だけ動かすと選んだ2キーだけが1秒動く",
		is_equal_approx(keys.x[1][0], 19.0) and is_equal_approx(keys.y[0][0], 19.5)
		and keys.x[0] == [1.0, 0] and keys.x[2] == [22.0, 0] and keys.y[1] == [28.0, 0])
	maker.undo()
	_verify("複数キーの移動を一度で戻す", maker.draft == before)


# 別の動きを開いたときに前の目盛りと再生区間を持ち越さない。
func _check_reset(maker: Variant, timeline: Variant, caption: String) -> void:
	var expected := Vector2(0.0, maker.length_seconds())
	_verify(caption + "で全体表示に戻る", timeline.visible_interval().is_equal_approx(expected))
	_verify(caption + "で区間と再生を初期化", is_zero_approx(maker.preview_start)
		and is_equal_approx(maker.preview_end, expected.y) and not maker.preview_loop
		and is_zero_approx(maker.playhead) and not maker._playing)
