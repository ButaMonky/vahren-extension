# 固定した布の端と動く中央を、ボーン編集の画面で制作して保存する。
extends "res://tests/check_motion_maker.gd"

const CLOTH_SIZE := Vector2(70, 45)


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
	var bend := maker.bone_id
	var rest_y: float = maker._record(maker.draft.bones, bend).y
	maker.bone_id = "root"

	var prefix := "user://mesh-studio-%d" % Time.get_ticks_usec()
	_pennant().save_png(prefix + ".png")
	maker.add_part(prefix + ".png")
	var id := maker.part_id
	var toggle := maker.find_child("MotionMeshEnabled", true, false) as CheckButton
	_verify("画像パーツに格子で変形する設定が初期オフである", toggle != null and not toggle.button_pressed)
	if toggle != null:
		await _make_cloth(maker, id, bend, rest_y, prefix)
	DirAccess.remove_absolute(prefix + ".png")
	editor.queue_free()
	await _settle()
	print("布のメッシュの制作：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng > 0))


# 1つの骨を中心と右列へ追加し、左列だけを元のパーツに残す。
func _make_cloth(maker: Maker, id: String, bend: String, rest_y: float, prefix: String) -> void:
	var toggle := maker.find_child("MotionMeshEnabled", true, false) as CheckButton
	toggle.button_pressed = true
	await _settle()
	var flat := _mesh_points(maker)
	_verify("3×3の9点を作り、元の四角を保つ", flat.size() == 9
		and (flat[2] - flat[0]).is_equal_approx(Vector2(CLOTH_SIZE.x, 0))
		and (flat[6] - flat[0]).is_equal_approx(Vector2(0, CLOTH_SIZE.y)))
	if flat.size() != 9:
		return
	var index := maker.find_child("MotionMeshPin", true, false) as OptionButton
	index.select(4)
	index.item_selected.emit(4)
	var pin_bone := maker.find_child("MotionMeshBone", true, false) as OptionButton
	for i in pin_bone.item_count:
		if pin_bone.get_item_metadata(i) == bend:
			pin_bone.select(i)
			pin_bone.item_selected.emit(i)
			break
	for button: Button in maker._inspector.find_children("*", "Button", true, false):
		if button.text == "右列":
			button.pressed.emit()
			break
	var points: Array = maker.draft.parts[0].mesh
	_verify("中央と右列だけ別の骨へ結ぶ", points[4].bone == bend and points[2].bone == bend
		and points[5].bone == bend and points[8].bone == bend and points[0].bone.is_empty()
		and points[3].bone.is_empty() and points[6].bone.is_empty())
	_verify("基準の姿勢では骨を結んでも飛ばない", _mesh_points(maker) == flat)

	await _settle()
	var canvas: Control = maker._canvas
	var view: Transform2D = canvas._view()
	var from: Vector2 = view * flat[4]
	var to := from + Vector2(41, -56)
	await _mouse(canvas, from, to)
	var pulled := _mesh_points(maker)
	_verify("中央のピンを直接ドラッグし、固定した端は動かない", (view * pulled[4]).distance_to(to) < 0.75
		and pulled[0] == flat[0] and pulled[3] == flat[3] and pulled[6] == flat[6])
	maker.undo()
	_verify("元に戻す1回でピンを元の位置に戻す", _mesh_points(maker) == flat)
	maker.redo()
	_verify("やり直すと動かしたピンを復元する", _mesh_points(maker) == pulled)
	var y_field := maker.find_child("MotionMeshOffsetY", true, false) as SpinBox
	_verify("ドラッグ後のずれを数値欄に反映する", y_field != null and y_field.value < 0)

	var clip := maker.current_clip()
	clip.tracks[bend] = {"y": [[0.0, rest_y, "inout"], [1.0, rest_y - 22.0]]}
	maker._change_phase("motion")
	maker._select_clip("idle")
	await _settle()
	var timeline: Timeline = maker._timeline
	await _mouse(timeline, Vector2(timeline._x(0.0), 10), Vector2(timeline._x(0.5), 10))
	var at_middle := _mesh_points(maker)
	_verify("タイムラインで中央と右がたわみ、左端は固定される",
		is_equal_approx(at_middle[4].y, pulled[4].y - 11.0)
		and is_equal_approx(at_middle[5].y, pulled[5].y - 11.0)
		and at_middle[0] == pulled[0] and at_middle[3] == pulled[3] and at_middle[6] == pulled[6])
	await _mouse(timeline, Vector2(timeline._x(0.5), 10), Vector2(timeline._x(0.0), 10))
	_verify("逆にドラッグすると同じ元の形に戻る", _mesh_points(maker) == pulled)

	var capture := OS.get_environment("VAHREN_MESH_STUDIO_CAPTURE")
	maker._change_phase("setup")
	maker.part_id = id
	maker._rebuild()
	await _settle()
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_verify("格子の編集画面を撮影する", root.get_texture().get_image().save_png(capture) == OK)

	var path := prefix + ".json"
	maker._save_to(path)
	var saved := Rig.load_file(path)
	_verify("ピンの接続・ずれ・PNGを保存して開ける", not saved.is_empty()
		and saved.parts[0].mesh[4].bone == bend and saved.parts[0].mesh[4].offset[1] < 0
		and FileAccess.file_exists(Rig.image_path(path, saved.parts[0].image)))
	if not saved.is_empty():
		var asset := Rig.image_path(path, saved.parts[0].image)
		DirAccess.remove_absolute(asset)
		DirAccess.remove_absolute(asset.get_base_dir())
	DirAccess.remove_absolute(path)

	var corners := maker.find_child("MotionWarpEnabled", true, false) as CheckButton
	if corners != null:
		corners.button_pressed = true
		_verify("四隅に切り替えると格子と重複せず四隅の接続を引き継ぐ",
			not maker.has_mesh(id) and maker.draft.parts[0].corner_bones == ["", bend, bend, ""])
		maker.undo()
		_verify("格子からの切り替えも元に戻る", maker.has_mesh(id))


func _mesh_points(maker: Maker) -> PackedVector2Array:
	return Rig.mesh_positions(maker.current_pose().parts[0], CLOTH_SIZE)


# 曲がり方が見える、自作の波模様の旗。
func _pennant() -> Image:
	var art := Image.create(int(CLOTH_SIZE.x), int(CLOTH_SIZE.y), false, Image.FORMAT_RGBA8)
	for y in art.get_height():
		for x in art.get_width():
			var edge := int(maxf(0, x - 51) * 0.65)
			if y < edge or y >= art.get_height() - edge:
				continue
			var color := Color("#259690") if x % 14 < 7 else Color("#176d74")
			if y < edge + 3 or y >= art.get_height() - edge - 3 or x < 4:
				color = Color("#e4bb75")
			elif absf(y - 22.0 - sin(float(x) * 0.16) * 4.0) < 2.0:
				color = Color("#dcf1d3")
			art.set_pixel(x, y, color)
	return art
