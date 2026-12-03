# 実際の編集画面で副骨の割合を設定し、曲がる布を保存して開く。
extends "res://tests/check_motion_maker.gd"

const FABRIC := Vector2(66, 42)
const BEND_TRAVEL := 24.0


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
	maker.draft.name = "風よけの布"
	maker.add_bone()
	var moving_bone := maker.bone_id
	var movement := maker._record(maker.draft.bones, moving_bone)
	movement.name = "布の先"
	var rest_y: float = movement.y
	maker.bone_id = "root"
	var prefix := "user://mesh-weights-%d" % Time.get_ticks_usec()
	_fabric().save_png(prefix + ".png")
	maker.add_part(prefix + ".png")
	maker.draft.parts[0].name = "波模様の布"
	var mesh := maker.find_child("MotionMeshEnabled", true, false) as CheckButton
	mesh.button_pressed = true
	await _settle()
	var enabled := maker.find_child("MotionMeshBlendEnabled", true, false) as CheckButton
	var exists := enabled != null and not enabled.button_pressed and not _center(maker).has("blend")
	_verify("副骨の選択欄があり、従来の格子では初期オフ", exists)
	if exists:
		await _exercise(maker, moving_bone, rest_y, prefix)
	DirAccess.remove_absolute(prefix + ".png")
	editor.queue_free()
	await _settle()
	print("メッシュの影響度の制作：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng > 0))


func _exercise(maker: Maker, moving_bone: String, rest_y: float, prefix: String) -> void:
	var initial := _points(maker)
	var enabled := maker.find_child("MotionMeshBlendEnabled", true, false) as CheckButton
	enabled.button_pressed = true
	var second := maker.find_child("MotionMeshSecondaryBone", true, false) as OptionButton
	_verify("副骨と初期値50%を選び、組み立て中の形を保つ", second != null
		and second.get_selected_metadata() == moving_bone and is_equal_approx(_center(maker).blend.weight, 0.5)
		and _points(maker) == initial)
	for button: Button in maker._inspector.find_children("*", "Button", true, false):
		if button.text == "右列":
			button.pressed.emit()
			break
	var mesh: Array = maker.draft.parts[0].mesh
	_verify("右列へ副骨と影響度をまとめて適用", mesh[2].blend == mesh[5].blend and mesh[8].blend == _center(maker).blend
		and not mesh[0].has("blend"))
	maker.current_clip().tracks[moving_bone] = {"y":[[0.0, rest_y, "linear"],[1.0, rest_y - BEND_TRAVEL]]}
	_pick_phase(maker, "motion")
	maker.seek(1.0)
	await _settle()
	var at := _points(maker)
	_verify("副骨の24pxの動きが半分だけ反映され、左のピンが固定される",
		is_equal_approx(at[4].y, initial[4].y - BEND_TRAVEL * 0.5) and at[0] == initial[0] and at[6] == initial[6])
	var rate := maker.find_child("MotionMeshWeight", true, false) as SpinBox
	var slider := maker.find_child("MotionMeshWeightSlider", true, false) as HSlider
	_verify("動きの下見にも影響度の数値欄と横棒を表示", rate != null and slider != null)
	if rate == null or slider == null:
		return
	rate.value = 25.0
	_verify("25%にすると同じ再生位置で6px動き、横棒も同期する",
		is_equal_approx(_points(maker)[4].y, initial[4].y - BEND_TRAVEL * 0.25) and is_equal_approx(slider.value, 25.0))
	await _settle()
	await _drag_weight(slider)
	var changed: float = _center(maker).blend.weight
	_verify("横棒のドラッグ後、数値欄・動き・保存する割合が一致する",
		changed > 0.65 and changed < 0.85 and is_equal_approx(rate.value, changed * 100.0)
		and is_equal_approx(_points(maker)[4].y, initial[4].y - changed * BEND_TRAVEL))
	maker.undo()
	_verify("元に戻す1回でドラッグ前の25%に戻る", is_equal_approx(_center(maker).blend.weight, 0.25))
	maker.redo()
	_verify("やり直しでドラッグ後の割合が戻る", is_equal_approx(_center(maker).blend.weight, changed))
	var live := maker.find_child("MotionMeshWeightSlider", true, false) as HSlider
	live.drag_started.emit()
	live.value = 98.0
	maker.undo()
	_verify("つかんだまま元に戻しても、中断したドラッグだけが消える", is_equal_approx(_center(maker).blend.weight, changed))
	maker.seek(0.0)
	_verify("時刻を戻すと重みを保ったまま元の形に戻る", _points(maker) == initial)
	maker.seek(1.0)
	await _settle()

	var capture := OS.get_environment("VAHREN_MESH_WEIGHTS_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_verify("影響度を操作する画面を撮影", root.get_texture().get_image().save_png(capture) == OK)

	var path := prefix + ".json"
	maker._save_to(path)
	var saved := Rig.load_file(path)
	_verify("同梱PNGと2本の骨の設定を読み直す", not saved.is_empty()
		and saved.parts[0].mesh[4].blend.bone == moving_bone
		and is_equal_approx(saved.parts[0].mesh[4].blend.weight, changed))
	if not saved.is_empty():
		var asset := Rig.image_path(path, saved.parts[0].image)
		DirAccess.remove_absolute(asset)
		DirAccess.remove_absolute(asset.get_base_dir())
	DirAccess.remove_absolute(path)

	_pick_phase(maker, "setup")
	maker.part_id = ""
	maker.bone_id = moving_bone
	maker._remove_selected()
	_verify("副骨に使っている間は骨の参照を削除しない", not maker._record(maker.draft.bones, moving_bone).is_empty())


# 実際の切り替え欄と同じ操作で、表示名も「動き」に合わせる。
func _pick_phase(maker: Maker, desired: String) -> void:
	var picker: OptionButton = maker._phase
	for index in picker.item_count:
		if picker.get_item_metadata(index) == desired:
			picker.select(index)
			picker.item_selected.emit(index)
			return


# ウィンドウに入力を送り、組み込みの横棒の処理とドラッグ信号を通す。
func _drag_weight(slider: HSlider) -> void:
	var rect := slider.get_global_rect()
	var start := rect.position + Vector2(rect.size.x * 0.25, rect.size.y * 0.5)
	var finish := rect.position + Vector2(rect.size.x * 0.73, rect.size.y * 0.5)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	press.pressed = true
	press.position = start
	root.push_input(press, true)
	await process_frame
	var move := InputEventMouseMotion.new()
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	move.position = finish
	move.relative = finish - start
	root.push_input(move, true)
	await process_frame
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = finish
	root.push_input(release, true)
	await _settle()


func _points(maker: Maker) -> PackedVector2Array:
	return Rig.mesh_positions(maker.current_pose().parts[0], FABRIC)


func _center(maker: Maker) -> Dictionary:
	return maker.draft.parts[0].mesh[4]


# 先端と中央のずれを見比べられる小さな旗。
func _fabric() -> Image:
	var art := Image.create(int(FABRIC.x), int(FABRIC.y), false, Image.FORMAT_RGBA8)
	for y in art.get_height():
		for x in art.get_width():
			var taper := int(maxf(0.0, x - 52) * 0.6)
			if y < taper or y >= art.get_height() - taper:
				continue
			var dye := Color("#4376ba") if x % 16 < 8 else Color("#325486")
			if x < 4 or y < taper + 3 or y >= art.get_height() - taper - 3:
				dye = Color("#e1b155")
			elif absf(y - 22.0 - sin(float(x) * 0.19) * 4.0) < 1.5:
				dye = Color("#cbeae1")
			art.set_pixel(x, y, dye)
	return art
