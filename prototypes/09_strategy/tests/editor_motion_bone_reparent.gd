# 骨の親を編集画面で付け替え、基準姿勢・履歴・保存と不正な付け替えを確かめる。
extends "res://tests/check_motion_maker.gd"

const FRAME_SIZE := Vector2i(1920, 1080)
const OLD_PARENT := "old_parent"
const NEW_PARENT := "new_parent"
const SKEW_PARENT := "skew_parent"
const CHILD := "child"
const GRANDCHILD := "grandchild"
const INK := Color("#f579d0")


func _run() -> void:
	var folder := ProjectSettings.globalize_path("user://motion-reparent-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var art_path := folder.path_join("飾り.png")
	var art := Image.create_empty(17, 11, false, Image.FORMAT_RGBA8)
	art.fill(INK)
	if art.save_png(art_path) == OK:
		await _exercise(folder, art_path)
	else:
		_verify("手元で作った試験用の飾りを保存する", false)
	_remove_fixture(folder)
	print("骨の親の付け替え　成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng > 0))


func _exercise(folder: String, art_path: String) -> void:
	# デスクトップの大きさによらず、モーション編集画面を一定の解像度で確かめる。
	var viewport := SubViewport.new()
	viewport.size = FRAME_SIZE
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	viewport.add_child(editor)
	await _settle()
	if not editor.has_method("set_mode"):
		_verify("エディター本体を読み込む", false)
		viewport.queue_free()
		return
	if is_instance_valid(editor.autosave.recovery):
		editor.autosave.recovery.get_ok_button().pressed.emit()
	editor.set_mode("motion_maker")
	await _settle()
	var maker: Maker = editor.motion_maker
	if not is_instance_valid(maker):
		_verify("モーションの編集画面を開く", false)
		viewport.queue_free()
		return
	maker._set_document(_document(art_path), "", false)
	maker.select_handle("bone", CHILD)
	var keep := maker.find_child("MotionBoneKeepRest", true, false) as CheckButton
	var picker := _parent_picker(maker)
	var available := keep != null and picker != null and not keep.button_pressed and not keep.disabled
	_verify("組み立てで姿勢保持と親の選択欄を表示し、初期状態はオフ", available)
	if available:
		await _reparent(maker, folder)
	viewport.queue_free()
	await _settle()


func _reparent(maker: Maker, folder: String) -> void:
	var unchanged := maker.draft.duplicate(true)
	var rest := maker.current_pose()
	var source: Variant = _parent_picker(maker).get_selected_metadata()
	_verify("変更前は従来の親を表示する", source == OLD_PARENT and Rig.validate(unchanged).is_empty())
	var can_draw := DisplayServer.get_name() != "headless"
	var paint_before: PackedVector2Array
	if can_draw:
		paint_before = await _art_pixels(maker)
		_verify("変更前の子孫に付けた絵が実際に描かれている", paint_before.size() == 3)
	_enable_keep_rest(maker)
	var selected := _choose_parent(maker, NEW_PARENT)
	var changed := maker.draft.duplicate(true)
	var new_parent := _parent_of(maker)
	var old_local := maker._record(unchanged.bones, CHILD)
	var new_local := maker._record(changed.bones, CHILD)
	_verify("回転した別の骨へ付け替え、基準の局所座標を調整する",
		selected and new_parent == NEW_PARENT and new_local.x != old_local.x and new_local.rotation != old_local.rotation)
	_verify("子・孫・孫に付けた絵の基準位置、角度、拡大率が一致する",
		_same_rest(rest, maker.current_pose()) and changed.parts == unchanged.parts and changed.clips == unchanged.clips)
	_verify("成功した付け替えを一度の操作として履歴に積む", maker._undo.size() == 1 and maker._redo.is_empty())
	if can_draw:
		var paint_after := await _art_pixels(maker)
		_verify("付け替え後も編集画面の同じ画素に絵が留まる", not paint_before.is_empty() and paint_before == paint_after)
		_capture(maker)
	if not selected or new_parent != NEW_PARENT:
		return
	maker.undo()
	_verify("取り消し一回で元の親と文書を戻し、元の基準姿勢を保つ",
		_parent_of(maker) == OLD_PARENT and maker.draft == unchanged and _same_rest(rest, maker.current_pose()))
	_rejected_parent(maker, GRANDCHILD, ["循環", "子孫"], "子孫を親にする指定")
	maker.redo()
	_verify("拒否の後もやり直しが使え、親と局所座標をまとめて復元する",
		maker.draft == changed and _parent_of(maker) == NEW_PARENT and _same_rest(rest, maker.current_pose()))
	_rejected_parent(maker, SKEW_PARENT, ["変形", "傾き", "せん断", "剪断"], "基準姿勢を保つと斜めにゆがむ親への指定")
	var path := folder.path_join("付け替え.json")
	maker._save_to(path)
	var saved := Rig.load_file(path)
	var reopened := not saved.is_empty() and FileAccess.file_exists(Rig.image_path(path, saved.parts[0].image))
	_verify("通常の保存で付け替えた文書と画像を保存できる", reopened)
	if reopened:
		maker._new_draft()
		maker._load_draft(path)
		_verify("通常の読込後も新しい親と子・孫・絵の基準姿勢が一致する",
			maker.document_path == path and _parent_of(maker) == NEW_PARENT and _same_rest(rest, maker.current_pose()))
		_check_direct_change(maker, rest)


func _check_direct_change(maker: Maker, rest: Dictionary) -> void:
	maker.select_handle("bone", CHILD)
	var keep := maker.find_child("MotionBoneKeepRest", true, false) as CheckButton
	keep.button_pressed = false
	var local := maker._record(maker.draft.bones, CHILD).duplicate(true)
	local.parent = OLD_PARENT
	_verify("姿勢保持をオフにすると従来通り局所座標をそのまま使って親を変える",
		_choose_parent(maker, OLD_PARENT) and maker._record(maker.draft.bones, CHILD) == local
		and not _same_rest(rest, maker.current_pose()))


func _rejected_parent(maker: Maker, candidate: String, reasons: Array[String], label_text: String) -> void:
	_enable_keep_rest(maker)
	var unchanged := maker.draft.duplicate(true)
	var undo := maker._undo.duplicate(true)
	var redo := maker._redo.duplicate(true)
	var prior_parent := _parent_of(maker)
	var chose := _choose_parent(maker, candidate)
	var reason := maker._status.text
	var has_reason := reasons.any(func(word: String) -> bool: return reason.contains(word))
	_verify(label_text + "を理由付きで拒否し、欄と文書と履歴を保つ",
		chose and has_reason and _parent_picker(maker).get_selected_metadata() == prior_parent
		and maker.draft == unchanged and maker._undo == undo and maker._redo == redo and maker._before.is_empty())


func _enable_keep_rest(maker: Maker) -> void:
	var keep := maker.find_child("MotionBoneKeepRest", true, false) as CheckButton
	if keep != null and not keep.button_pressed:
		keep.button_pressed = true


func _parent_picker(maker: Maker) -> OptionButton:
	return maker.find_child("MotionBoneParent", true, false) as OptionButton


func _parent_of(maker: Maker) -> String:
	return str(maker._record(maker.draft.bones, CHILD).get("parent", ""))


func _choose_parent(maker: Maker, id: String) -> bool:
	var picker := _parent_picker(maker)
	if picker == null:
		return false
	for row in picker.item_count:
		if picker.get_item_metadata(row) == id:
			picker.select(row)
			picker.item_selected.emit(row)
			return true
	return false


func _same_rest(before: Dictionary, after: Dictionary) -> bool:
	if after.parts.size() != 1 or not after.bones.has(CHILD) or not after.bones.has(GRANDCHILD):
		return false
	for id: String in [CHILD, GRANDCHILD]:
		var basis: Transform2D = before.bones[id]
		if not basis.is_equal_approx(after.bones[id]):
			return false
	var art: Transform2D = before.parts[0].transform
	return art.is_equal_approx(after.parts[0].transform)


# 絵の中の離れた3点が、サブビューポートの同じ場所に描かれることを確かめる。
func _art_pixels(maker: Maker) -> PackedVector2Array:
	await _settle()
	await RenderingServer.frame_post_draw
	var canvas: Control = maker._canvas
	var image := canvas.get_viewport().get_texture().get_image()
	var paint := PackedVector2Array()
	if image == null or image.get_size() != FRAME_SIZE:
		return paint
	var pose := maker.current_pose()
	if pose.parts.size() != 1:
		return paint
	var art: Transform2D = canvas.get_global_transform() * canvas._view() * pose.parts[0].transform
	var bounds := Rect2i(Vector2i.ZERO, image.get_size())
	for offset: Vector2 in [Vector2(-4, -2), Vector2(3, 1), Vector2(1, 3)]:
		var pixel := Vector2i((art * offset).round())
		if bounds.has_point(pixel) and image.get_pixelv(pixel).is_equal_approx(INK):
			paint.append(Vector2(pixel))
	return paint


func _capture(maker: Maker) -> void:
	var capture := OS.get_environment("VAHREN_MOTION_REPARENT_CAPTURE")
	if not capture.is_empty():
		var image := maker.get_viewport().get_texture().get_image()
		_verify("付け替えた編集画面を1920×1080で記録する",
			image != null and image.get_size() == FRAME_SIZE and image.save_png(capture) == OK)


func _document(art_path: String) -> Dictionary:
	return {"format": "vahren-motion", "version": 1, "name": "祭りの飾り",
		"bones": [
			{"id": "root", "name": "足元"},
			{"id": OLD_PARENT, "name": "元の親", "parent": "root", "x": -21, "y": -25,
				"rotation": -25, "scale_x": 1.15, "scale_y": 1.15},
			{"id": NEW_PARENT, "name": "回転した親", "parent": "root", "x": 20, "y": -27,
				"rotation": 35, "scale_x": 0.8, "scale_y": 0.8},
			{"id": SKEW_PARENT, "name": "縦横が異なる親", "parent": "root", "x": 23, "y": -7,
				"rotation": 31, "scale_x": 2.0, "scale_y": 0.75},
			{"id": CHILD, "name": "付け替える骨", "parent": OLD_PARENT, "x": 16, "y": -9,
				"rotation": 17, "scale_x": 1.1, "scale_y": 0.9},
			{"id": GRANDCHILD, "name": "孫の骨", "parent": CHILD, "x": 12, "y": -4, "rotation": -18},
		],
		"parts": [{"id": "ornament", "name": "飾り", "bone": GRANDCHILD, "image": art_path,
			"x": 12, "y": 3, "rotation": 18, "pivot": [8.5, 5.5]}],
		"clips": {"idle": {"duration": 1.0, "loop": false, "tracks": {
			CHILD: {"rotation": [[0.0, 17.0], [1.0, 24.0]]},
		}}},
	}


func _remove_fixture(folder: String) -> void:
	for directory: String in DirAccess.get_directories_at(folder):
		var assets := folder.path_join(directory)
		for file: String in DirAccess.get_files_at(assets):
			DirAccess.remove_absolute(assets.path_join(file))
		DirAccess.remove_absolute(assets)
	for file: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
