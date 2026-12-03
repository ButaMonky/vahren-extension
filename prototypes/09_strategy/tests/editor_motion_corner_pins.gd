# 四隅の操作、変形された絵、イージング、保存をボーン編集の画面で確かめる。
extends "res://tests/check_motion_maker.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	var editor = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	await _settle()
	editor.set_mode("motion_maker")
	await _settle()
	var maker: Maker = editor.motion_maker
	maker._new_draft()
	maker.add_bone()
	var pin_bone := maker.bone_id
	var pin_x: float = maker._record(maker.draft.bones, pin_bone).x
	maker.bone_id = "root"

	var prefix := "user://corner-studio-%d" % Time.get_ticks_usec()
	var image := Image.create(48, 34, false, Image.FORMAT_RGBA8)
	image.fill(Color("#3fbf96"))
	image.fill_rect(Rect2i(5, 5, 38, 3), Color("#edeba4"))
	image.fill_rect(Rect2i(5, 26, 38, 3), Color("#294f64"))
	image.save_png(prefix + ".png")
	maker.add_part(prefix + ".png")
	var id := maker.part_id
	var canvas: Control = maker._canvas
	var plain := _points(maker)
	var toggle := maker.find_child("MotionWarpEnabled", true, false) as CheckButton
	_verify("初期状態では変形を使わない", toggle != null and not toggle.button_pressed)
	if toggle == null:
		editor.queue_free()
		DirAccess.remove_absolute(prefix + ".png")
		quit(1)
		return
	toggle.button_pressed = true
	await _settle()
	_verify("四隅をオンにしても元の四角を保つ", _points(maker) == plain)
	var corner := maker.find_child("MotionWarpCorner", true, false) as OptionButton
	corner.select(1)
	corner.item_selected.emit(1)
	var bone := maker.find_child("MotionWarpBone", true, false) as OptionButton
	for i in bone.item_count:
		if bone.get_item_metadata(i) == pin_bone:
			bone.select(i)
			bone.item_selected.emit(i)
			break
	_verify("右上だけ別の骨へ結ぶ", maker.draft.parts[0].corner_bones == ["", pin_bone, "", ""])
	var untouched := _points(maker)
	_verify("基準の姿勢で骨を結んでも角が飛ばない", untouched == plain)
	await _settle()
	var view: Transform2D = canvas._view()
	var from: Vector2 = view * untouched[1]
	var to: Vector2 = from + Vector2(192, -60)
	await _mouse(canvas, from, to)
	var pulled := _points(maker)
	_verify("実際の角をドラッグで正確に置く", (view * pulled[1]).distance_to(to) < 0.6)
	_verify("右上を置くと他の三隅は同じ位置に残る",
		pulled[0] == untouched[0] and pulled[2] == untouched[2] and pulled[3] == untouched[3])
	await RenderingServer.frame_post_draw
	var pixel := _pixel(canvas, view * (pulled[1] * 0.75 + pulled[0] * 0.15 + pulled[2] * 0.10))
	_verify("元の四角より外にも実際のPNGを描く", pixel.g > 0.60 and pixel.g > pixel.r + 0.2)
	maker.undo()
	_verify("角を動かすドラッグは一回で元に戻る", _points(maker) == untouched)
	maker.redo()
	_verify("やり直しで置いた角を復元", _points(maker) == pulled)
	var field := maker.find_child("MotionWarpOffsetX", true, false) as SpinBox
	_verify("角のずれを数字でも確かめられる", field != null and field.value > 0.0)
	if field != null:
		var value: float = field.value
		field.value = value + 10.0
		_verify("画像幅10%の入力で角が4.8 px進む", is_equal_approx(_points(maker)[1].x - pulled[1].x, 4.8))
		maker.undo()

	var clip := maker.current_clip()
	clip.tracks[pin_bone] = {"x": [[0.0, pin_x, "linear"], [1.0, pin_x + 20.0, "linear"]]}
	maker._change_phase("motion")
	maker._select_clip("idle")
	await _settle()
	var timeline: Timeline = maker._timeline
	await _mouse(timeline, Vector2(timeline._x(0), 10), Vector2(timeline._x(0.5), 10))
	_verify("タイムラインをドラッグすると結んだ右上だけ移動",
		is_equal_approx(_points(maker)[1].x - pulled[1].x, 10.0) and _points(maker)[0] == pulled[0])
	maker.part_id = ""
	maker.bone_id = pin_bone
	maker._rebuild()
	maker.select_key("x", 0)
	maker.begin_edit()
	maker._change_ease("step", [], clip.tracks[pin_bone].x[0])
	maker.end_edit()
	_verify("瞬時に切り替える補間では中間の角が元の位置", _points(maker) == pulled)
	maker.seek(1.0)
	_verify("キーに到達すると補間後の角へ動く", is_equal_approx(_points(maker)[1].x - pulled[1].x, 20.0))

	maker._change_phase("setup")
	maker._remove_selected()
	_verify("隅につないだ骨は付け替えるまで消えない", not maker._record(maker.draft.bones, pin_bone).is_empty())
	maker.part_id = id
	maker._rebuild()
	await _settle()
	var capture := OS.get_environment("VAHREN_STUDIO_PINS_CAPTURE")
	if not capture.is_empty():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture)
	var path := prefix + ".json"
	maker._save_to(path)
	var saved := Rig.load_file(path)
	_verify("PNG・骨のつながり・ずれを保存して読み直す", not saved.is_empty()
		and saved.parts[0].corner_bones[1] == pin_bone and saved.parts[0].corner_offsets[1][0] > 0.0
		and FileAccess.file_exists(Rig.image_path(path, saved.parts[0].image)))
	if not saved.is_empty():
		var copy := Rig.image_path(path, saved.parts[0].image)
		DirAccess.remove_absolute(copy)
		DirAccess.remove_absolute(copy.get_base_dir())
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(prefix + ".png")
	editor.queue_free()
	await _settle()
	print("スタジオの四隅：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng > 0))


func _points(maker: Maker) -> PackedVector2Array:
	var sampled: Dictionary = maker.current_pose().parts[0]
	return Rig.corner_positions(sampled, Vector2(48, 34))


func _pixel(canvas: Control, point: Vector2) -> Color:
	var at := Vector2i((canvas.get_global_rect().position + point).round())
	return root.get_texture().get_image().get_pixelv(at)
