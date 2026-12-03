# 接地を記録した歩きで、前後コマの表示と編集・保存の独立を確かめる。
extends "res://tests/editor_motion_foot_lock.gd"

const INSPECT_AT := 0.84
const FRAME := 1.0 / 30.0


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	await _settle()
	if is_instance_valid(editor.autosave.recovery):
		editor.autosave.recovery.get_ok_button().pressed.emit()
	editor.set_mode("motion_maker")
	await _settle()
	var prefix := "user://motion-onion-%d" % Time.get_ticks_usec()
	var image := Image.create_empty(5, 5, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	if image.save_png(prefix + ".png") == OK:
		await _check_onion(editor.motion_maker, prefix)
	else:
		_verify("試験の足の絵を準備する", false)
	editor.queue_free()
	await _settle()
	DirAccess.remove_absolute(prefix + ".png")
	DirAccess.remove_absolute(prefix + ".json")
	var assets := prefix + "_parts"
	if DirAccess.dir_exists_absolute(assets):
		for file in DirAccess.get_files_at(assets):
			DirAccess.remove_absolute(assets.path_join(file))
		DirAccess.remove_absolute(assets)
	print("前後のコマ：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng > 0))


func _check_onion(maker: Maker, prefix: String) -> void:
	var source := _document()
	source.parts = [{"id": "marker", "name": "足の絵", "bone": FOOT, "image": prefix + ".png", "pivot": [2, 2]}]
	maker._set_document(source, "", false)
	maker._phase.select(1)
	maker._phase.item_selected.emit(1)
	_choose_walk(maker)
	maker.select_handle("bone", FOOT)
	await _settle()
	var toggle := maker.find_child("MotionOnionEnabled", true, false) as CheckButton
	_verify("1920×1080の動き画面に前後コマの切り替えがあり、初期値はオフ",
		toggle != null and toggle.get_global_rect().end.x <= root.size.x and not toggle.button_pressed)
	if toggle == null:
		return
	var ik := maker.find_child("MotionIkEnabled", true, false) as CheckButton
	ik.button_pressed = true
	await _scrub(maker, CONTACT_START)
	_button(maker, "MotionRangeStart").pressed.emit()
	await _scrub(maker, CONTACT_END)
	_button(maker, "MotionRangeEnd").pressed.emit()
	_button(maker, "MotionFootLockApply").pressed.emit()
	_verify("区間中は接地し、終わりの後では足が運ばれる",
		_position(maker.draft, FOOT, 0.25).distance_to(_position(maker.draft, FOOT, 0.65)) < 0.3
		and _position(maker.draft, FOOT, INSPECT_AT).distance_to(_position(maker.draft, FOOT, 0.65)) > 8.0)
	await _scrub(maker, INSPECT_AT)
	var path := prefix + ".json"
	maker._save_to(path)
	var file_before := FileAccess.get_file_as_string(path)
	var original := maker.draft.duplicate(true)
	var selected := maker.bone_id
	var history_size := maker._undo.size()
	var pose := maker.current_pose()
	var canvas: Control = maker._canvas
	var previous_point := _foot_pixel(maker, INSPECT_AT - FRAME)
	var next_point := _foot_pixel(maker, INSPECT_AT + FRAME)
	var clean := await _picture(canvas)
	toggle.button_pressed = true
	var previous := _range(maker, "MotionOnionBefore")
	var next := _range(maker, "MotionOnionAfter")
	var opacity := _range(maker, "MotionOnionOpacity")
	_verify("前・後の枚数と不透明度を別々の欄で変更できる",
		previous != null and next != null and opacity != null and previous.is_visible_in_tree()
		and next.get_global_rect().end.x <= root.size.x and opacity.get_global_rect().end.x <= root.size.x)
	if previous == null or next == null or opacity == null:
		return
	var overlay := await _picture(canvas)
	var ahead_color := overlay.get_pixelv(next_point)
	var behind_color := overlay.get_pixelv(previous_point)
	_verify("前の足は青、後の足は桃色で、現在の絵はその上に残る",
		behind_color.b > behind_color.r + 0.04 and ahead_color.r > ahead_color.b + 0.04
		and overlay.get_pixelv(_foot_pixel(maker, INSPECT_AT)) == clean.get_pixelv(_foot_pixel(maker, INSPECT_AT)))
	_verify("通常のポーズや現在選んでいる骨は変わらない",
		maker.current_pose() == pose and maker.bone_id == selected and maker.draft == original)

	previous.value = 0
	var only_next := await _picture(canvas)
	_verify("前を0枚にすると前の足だけ消える", only_next.get_pixelv(previous_point) == clean.get_pixelv(previous_point)
		and only_next.get_pixelv(next_point) == ahead_color)
	previous.value = 2
	next.value = 0
	var only_previous := await _picture(canvas)
	_verify("前を2枚・後を0枚にしても別々に反映する", _samples(maker).size() == 2
		and only_previous.get_data() != clean.get_data() and only_previous.get_pixelv(next_point) == clean.get_pixelv(next_point))

	previous.value = 1
	next.value = 1
	var old_opacity := opacity.value
	opacity.value = old_opacity / 2.0
	var light := await _picture(canvas)
	_verify("不透明度を下げると前の足が背景に近づく", _rgb_difference(light.get_pixelv(previous_point), clean.get_pixelv(previous_point))
		< _rgb_difference(behind_color, clean.get_pixelv(previous_point)))
	opacity.value = 0
	_verify("不透明度0で通常の画面と画素が一致する", (await _picture(canvas)).get_data() == clean.get_data())
	opacity.value = old_opacity

	previous.value = 4
	next.value = 4
	maker.seek(0.5)
	var dense := _samples(maker)
	_verify("各4枚を出し、遠いコマほど薄くする", dense.size() == 8
		and dense.filter(func(s): return s.before).size() == 4 and dense[0].opacity < dense[-1].opacity)
	maker.seek(0.0)
	var from_start := _samples(maker)
	maker.seek(maker.length_seconds())
	var from_end := _samples(maker)
	_verify("クリップ端で範囲外の前後コマを回り込ませない",
		from_start.size() == 4 and from_start.all(func(s): return s.seconds > 0)
		and from_end.size() == 4 and from_end.all(func(s): return s.seconds < maker.length_seconds()))
	previous.value = 1
	next.value = 1
	await _scrub(maker, INSPECT_AT)
	_verify("終点から脚が離れる時刻に逆に戻すと前後の画素が一致",
		(await _picture(canvas)).get_data() == overlay.get_data())
	_verify("足の影をつかまず、現在のIKハンドルだけをつかむ",
		canvas._handle_at(Vector2(next_point)).is_empty()
		and canvas._handle_at(Vector2(_foot_pixel(maker, INSPECT_AT))).get("kind") == "ik")
	maker._save_to(path)
	_verify("表示設定は保存ファイルとキー、編集履歴に含まれない",
		not file_before.is_empty() and FileAccess.get_file_as_string(path) == file_before
		and maker.draft == original and maker._undo.size() == history_size)
	var capture := OS.get_environment("VAHREN_ONION_CAPTURE")
	if not capture.is_empty():
		_verify("前後コマが出た編集画面を1枚保存する", root.get_texture().get_image().save_png(capture) == OK)
	var current: Transform2D = pose.bones[FOOT]
	var view: Transform2D = canvas._view()
	var target := current.origin + Vector2(-2.0, 0.0)
	await _mouse(canvas, view * current.origin, view * target)
	var dragged: Transform2D = maker.current_pose().bones[FOOT]
	_verify("前後表示中も現在のIK目標をドラッグし、下見だけを動かせる",
		dragged.origin.distance_to(target) < 0.12 and maker.draft == original and maker._undo.size() == history_size)
	var active_playback := _play_sample(maker)
	toggle.button_pressed = false
	_verify("前後表示のオンとオフで通常の再生位置とポーズが一致する", _play_sample(maker) == active_playback)
	await _scrub(maker, INSPECT_AT)
	_verify("オフに戻すと元の表示と画素が一致する", (await _picture(canvas)).get_data() == clean.get_data())
	toggle.button_pressed = true
	previous.value = 4
	next.value = 4
	await _measure_seek(maker)


# 同じ経過秒を送り、描画の待ち時間で再生位置の比較がずれないようにする。
func _play_sample(maker: Maker) -> Dictionary:
	maker.seek(CONTACT_START)
	maker._toggle_play()
	maker.set_process(false)
	maker._process(0.35)
	maker.pause()
	return {"seconds": maker.playhead, "pose": maker.current_pose()}


# 実際の目盛りから再生位置を変え、次の画面描画が終わるまでを計る。
func _measure_seek(maker: Maker) -> void:
	var timeline: Control = maker._timeline
	var times := [0.37, 0.62, 0.79, 0.89, 0.73, 0.42, 0.31, 0.58, 0.76, 0.88, 0.53, 0.39]
	var elapsed: Array[float] = []
	for i in times.size() + 3:
		var input := InputEventMouseButton.new()
		input.button_index = MOUSE_BUTTON_LEFT
		input.position = Vector2(timeline._x(times[i % times.size()]), 9)
		input.pressed = true
		await RenderingServer.frame_post_draw
		var started := Time.get_ticks_usec()
		timeline._gui_input(input)
		input.pressed = false
		timeline._gui_input(input)
		await RenderingServer.frame_post_draw
		if i >= 3:
			elapsed.append((Time.get_ticks_usec() - started) / 1000.0)
	elapsed.sort()
	print("前後各4枚・1920×1080の目盛り操作 12 回　中央値 %.3f ms、最大 %.3f ms" %
		[(elapsed[5] + elapsed[6]) * 0.5, elapsed[-1]])


func _range(maker: Maker, id: String) -> Range:
	return maker.find_child(id, true, false) as Range


func _samples(maker: Maker) -> Array:
	return maker.call("onion_samples")


func _foot_pixel(maker: Maker, at: float) -> Vector2i:
	return Vector2i(maker._canvas._view() * _position(maker.draft, FOOT, at))


func _picture(canvas: Control) -> Image:
	await _settle()
	await RenderingServer.frame_post_draw
	var visible := Rect2i(canvas.get_global_rect()).intersection(Rect2i(Vector2i.ZERO, root.size))
	return root.get_texture().get_image().get_region(visible)


func _rgb_difference(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()
