# 複数の骨と項目のキーを選び、まとめた編集・履歴・保存を確かめる。
extends "res://tests/check_motion_maker.gd"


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
	_verify("複数のキーを扱う編集操作がある", maker.has_method("select_key_box"))
	if maker.has_method("select_key_box"):
		var prefix := "user://motion-key-select-%d" % Time.get_ticks_usec()
		var art := Image.create_empty(14, 18, false, Image.FORMAT_RGBA8)
		art.fill(Color("#fac1a9"))
		var image := prefix + ".png"
		if art.save_png(image) == OK:
			await _author(maker, prefix, image)
		else:
			_verify("試験用の独立した絵を保存する", false)
		_cleanup(prefix)
	editor.queue_free()
	await _settle()
	print("ボーンの複数キー編集　成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng != 0))


func _document(image: String) -> Dictionary:
	return {"format":"vahren-motion", "version":1, "name":"二本の骨の動き",
		"bones":[{"id":"root", "name":"体"}, {"id":"hand", "name":"手", "parent":"root", "x":20.0, "y":-12.0}],
		"parts":[{"id":"glove", "name":"手の絵", "bone":"hand", "image":image, "pivot":[7.0, 12.0]}],
		"clips":{"spear":{"duration":2.0, "loop":false, "tracks":{
			"root":{"x":[[0.25, 10.0, "curve", [0.25, 0.125, 0.75, 0.875]], [0.75, 20.0]],
				"rotation":[[0.375, -9.0, "in"], [1.5, -20.0]]},
			"hand":{"rotation":[[0.5, 15.0, "out"], [1.75, 18.0]]}},
			"spear":{"bone":"hand", "from":[0.0, 0.0], "to":[44.0, -8.0],
				"keys":[[0.25, 0.375]], "hit_start":0.5, "hit_end":1.5}}}}


# 実際の選択欄に、今開いている編集モードと動きも反映させる。
func _pick(picker: OptionButton, value: String) -> void:
	for index in picker.item_count:
		if picker.get_item_metadata(index) == value:
			picker.select(index)
			picker.item_selected.emit(index)
			return


func _author(maker: Maker, prefix: String, image: String) -> void:
	maker._set_document(_document(image), "", false)
	_pick(maker.find_child("MotionEditPhase", true, false) as OptionButton, "motion")
	_pick(maker.find_child("MotionClipChoice", true, false) as OptionButton, "spear")
	maker.select_handle("bone", "root")
	await _settle()
	var timeline: Timeline = maker._timeline
	if not await _select_with_pointer(maker, timeline):
		return
	var before: Dictionary = maker.draft.duplicate(true)
	_reject_bad_moves(maker, before)
	if not await _move_with_pointer(maker, timeline, before):
		return
	var moved: Dictionary = maker.draft.duplicate(true)
	if not _duplicate_and_delete(maker, moved):
		return
	_save_and_open(maker, prefix)


func _select_with_pointer(maker: Variant, timeline: Timeline) -> bool:
	_click_key(timeline, "x", 0.25)
	_click_key(timeline, "rotation", 0.375, true)
	_verify("Shiftクリックで同じ骨の別項目のキーを選択に加える",
		maker.key_is_selected("x", 0) and maker.key_is_selected("rotation", 0))
	_click_key(timeline, "rotation", 0.375, true)
	_verify("Shiftクリックを繰り返すと指定したキーだけを外す",
		maker.key_is_selected("x", 0) and not maker.key_is_selected("rotation", 0))
	var box_start := Vector2(timeline._x(0.10), _row_y("x") - 9.0)
	var box_end := Vector2(timeline._x(0.49), _row_y("rotation") + 9.0)
	_drag(timeline, box_start, box_end, true)
	_verify("Shiftドラッグの枠に入った二項目だけが選ばれる",
		maker.key_is_selected("x", 0) and maker.key_is_selected("rotation", 0)
		and not maker.key_is_selected("x", 1) and not maker.key_is_selected("rotation", 1))
	maker.select_handle("bone", "hand")
	_click_key(timeline, "rotation", 0.5, true)
	var hand_selected: bool = maker.key_is_selected("rotation", 0) and not maker.key_is_selected("rotation", 1)
	maker.select_handle("bone", "root")
	var group_selected: bool = hand_selected and maker.key_is_selected("x", 0) and maker.key_is_selected("rotation", 0)
	_verify("表示する骨を切り替えても選んだキーを保ち、別の骨から加えられる", group_selected)
	var capture := OS.get_environment("VAHREN_MOTION_KEYS_CAPTURE")
	if not capture.is_empty():
		await process_frame
		await RenderingServer.frame_post_draw
		_verify("複数キーを選んだ画面を記録する", root.get_texture().get_image().save_png(capture) == OK)
	return group_selected


# 一つのキーが引っかかっても、ほかのキーや履歴を変えない。
func _reject_bad_moves(maker: Variant, before: Dictionary) -> void:
	var history_size: int = maker._undo.size()
	for attempt: Array in [[0.5, "選ばれていないキーに重なる移動を断る"],
			[-0.375, "最初より前に出る移動を断る"], [1.625, "最後を超える移動を断る"]]:
		_verify(attempt[1], not maker.can_move_selected_keys(attempt[0]) and not maker.move_selected_keys(attempt[0])
			and maker.draft == before and maker._undo.size() == history_size)


func _move_with_pointer(maker: Variant, timeline: Timeline, before: Dictionary) -> bool:
	var start := _key_point(timeline, "x", 0.25)
	var shift := Vector2(timeline._x(0.375) - timeline._x(0.25), 0.0)
	_drag(timeline, start, start + shift)
	var expected := _move_expected(before, 0.125)
	var did_move: bool = _same_times_and_values(maker.draft.clips.spear.tracks, expected.clips.spear.tracks)
	_verify("選んだキーをドラッグすると別の骨まで同じ時間だけ動き、値と曲線は保つ", did_move)
	if not did_move:
		return false
	maker.undo()
	_verify("ドラッグ1回分を1回の操作で全部元に戻す", maker.draft == before)
	maker.redo()
	_verify("やり直しで三つのキーの時間をまとめて復元する",
		_same_times_and_values(maker.draft.clips.spear.tracks, expected.clips.spear.tracks))
	# 履歴を移動すると選択が解除されてもよいので、改めて選んで数値操作を確認する。
	_select_group(maker, 0, 0, 0)
	var delta := maker.find_child("MotionSelectedKeyDelta", true, false) as SpinBox
	var move := maker.find_child("MotionMoveSelectedKeys", true, false) as Button
	if delta == null or move == null:
		_verify("まとめた移動量の入力と移動ボタンがある", false)
		return false
	delta.value = 0.125
	move.pressed.emit()
	var result: bool = _same_times_and_values(maker.draft.clips.spear.tracks, _move_expected(before, 0.25).clips.spear.tracks)
	_verify("数値で指定した時間でも同じ三つのキーが動く", result)
	return result


func _duplicate_and_delete(maker: Variant, moved: Dictionary) -> bool:
	_select_group(maker, 0, 0, 0)
	maker.seek(0.75)
	_verify("先頭のコピーが既存キーに重なると複製全体を断る",
		not maker.duplicate_selected_keys() and maker.draft == moved)
	maker.seek(1.0)
	var duplicate := maker.find_child("MotionDuplicateSelectedKeys", true, false) as Button
	if duplicate == null:
		_verify("キーをまとめて複製するボタンがある", false)
		return false
	duplicate.pressed.emit()
	var expected := moved.duplicate(true)
	var tracks: Dictionary = expected.clips.spear.tracks
	tracks.root.x.append([1.0, 10.0, "curve", [0.25, 0.125, 0.75, 0.875]])
	tracks.root.rotation.insert(1, [1.125, -9.0, "in"])
	tracks.hand.rotation.insert(1, [1.25, 15.0, "out"])
	var duplicated: bool = _same_times_and_values(maker.draft.clips.spear.tracks, tracks)
	_verify("複製の先頭が再生位置に来て、キーの間隔・値・曲線を保つ", duplicated)
	if not duplicated:
		return false
	_select_group(maker, 2, 1, 1)
	maker.select_key("extension", 0, true)
	var before: Dictionary = maker.draft.duplicate(true)
	_verify("槍の伸びの最後のキーを含む削除を断り、ほかのキーも残す",
		not maker.delete_selected_keys() and maker.draft == before)
	maker.select_key("extension", 0, true)
	var delete := maker.find_child("MotionDeleteSelectedKeys", true, false) as Button
	if delete == null:
		_verify("キーをまとめて削除するボタンがある", false)
		return false
	delete.pressed.emit()
	var result: bool = _same_times_and_values(maker.draft.clips.spear.tracks, moved.clips.spear.tracks) \
		and maker.current_clip().spear.keys == moved.clips.spear.spear.keys
	_verify("選んだ複製キーだけをまとめて削除し、元と槍の伸びは残す", result)
	return result


func _save_and_open(maker: Maker, prefix: String) -> void:
	var before := maker.draft.duplicate(true)
	var path := prefix + ".json"
	maker._save_to(path)
	var reopened := Rig.load_file(path)
	_verify("保存した動きのデータに移動後のキーと画像がある", not reopened.is_empty()
		and _same_times_and_values(reopened.clips.spear.tracks, before.clips.spear.tracks)
		and FileAccess.file_exists(Rig.image_path(path, reopened.parts[0].image)))
	if reopened.is_empty():
		return
	maker._load_draft(path)
	_pick(maker.find_child("MotionEditPhase", true, false) as OptionButton, "motion")
	_pick(maker.find_child("MotionClipChoice", true, false) as OptionButton, "spear")
	maker.seek(0.5)
	var pose := maker.current_pose()
	_verify("編集画面で開き直すと指定時刻の位置と槍の伸びを再現する",
		pose.bones.has("root") and is_equal_approx(pose.bones.root.origin.x, 10.0)
		and is_equal_approx(float(pose.spear.get("extension", 0.0)), 0.375))


func _select_group(maker: Variant, x_index: int, rotation_index: int, hand_index: int) -> void:
	maker.select_handle("bone", "root")
	maker.select_key("x", x_index)
	maker.select_key("rotation", rotation_index, true)
	maker.select_handle("bone", "hand")
	maker.select_key("rotation", hand_index, true)


func _move_expected(document: Dictionary, delta: float) -> Dictionary:
	var result := document.duplicate(true)
	var tracks: Dictionary = result.clips.spear.tracks
	tracks.root.x[0][0] += delta
	tracks.root.rotation[0][0] += delta
	tracks.hand.rotation[0][0] += delta
	return result


# ドラッグ座標から戻した実数の誤差だけを許し、曲線や値はそのまま比較する。
func _same_times_and_values(actual: Dictionary, expected: Dictionary) -> bool:
	if actual.keys() != expected.keys():
		return false
	for bone: String in actual:
		if actual[bone].keys() != expected[bone].keys():
			return false
		for lane: String in actual[bone]:
			var keys: Array = actual[bone][lane]
			var wanted: Array = expected[bone][lane]
			if keys.size() != wanted.size():
				return false
			for i in keys.size():
				if absf(float(keys[i][0]) - float(wanted[i][0])) >= 0.0001 or keys[i].slice(1) != wanted[i].slice(1):
					return false
	return true


func _row_y(lane: String) -> float:
	return Timeline.RULER + Timeline.ROW * (Timeline.LANES.keys().find(lane) + 0.5)


func _key_point(timeline: Timeline, lane: String, at: float) -> Vector2:
	return Vector2(timeline._x(at), _row_y(lane))


func _click_key(timeline: Timeline, lane: String, at: float, shift := false) -> void:
	var point := _key_point(timeline, lane, at)
	_button_input(timeline, point, true, shift)
	_button_input(timeline, point, false, shift)


func _drag(timeline: Timeline, from: Vector2, to: Vector2, shift := false) -> void:
	_button_input(timeline, from, true, shift)
	var move := InputEventMouseMotion.new()
	move.position = to
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	move.shift_pressed = shift
	timeline._gui_input(move)
	_button_input(timeline, to, false, shift)


func _button_input(timeline: Timeline, point: Vector2, pressed: bool, shift: bool) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = point
	mouse.pressed = pressed
	mouse.shift_pressed = shift
	timeline._gui_input(mouse)


func _cleanup(prefix: String) -> void:
	var assets := prefix + "_parts"
	if DirAccess.dir_exists_absolute(assets):
		for saved in DirAccess.get_files_at(assets):
			DirAccess.remove_absolute(assets.path_join(saved))
		DirAccess.remove_absolute(assets)
	DirAccess.remove_absolute(prefix + ".json")
	DirAccess.remove_absolute(prefix + ".png")
