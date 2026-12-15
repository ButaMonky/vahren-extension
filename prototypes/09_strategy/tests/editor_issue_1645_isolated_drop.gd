# 非アクティブな隔離デスクトップで実マウスを移動せず素材を落とす。
# 窓の通知から取り込む既存試験と、レイヤー編集への位置指定を分けて確認する。
extends "res://tests/editor_cutscene_media_drop.gd"


# OSの座標を参照しない描画領域に入力を渡し、元の窓の通知をそのまま使う。
func _point_at_editor(editor: Control) -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1920, 1080)
	root.add_child(view)
	editor.reparent(view, false)
	editor.tree_exited.connect(view.queue_free, CONNECT_ONE_SHOT)
	await process_frame
	var point := editor.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	view.push_input(motion, true)
	await process_frame
	_check(editor.get_window() == root and editor.get_global_mouse_position().is_equal_approx(point), "編集面中央で窓の通知を受ける")


# 元試験が素材を移設する前に同じ音声付き動画を使う。
func _verify_portable(folder: String, shot: Dictionary, gif: String, video: String) -> bool:
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		await _timeline_drop(extent, video)
	return await super._verify_portable(folder, shot, gif, video)


# 素材一覧からのドロップ受付後にポインターが動いても、離した位置に置く。
func _timeline_drop(extent: Vector2i, video: String) -> void:
	var view := SubViewport.new()
	view.size = extent
	root.add_child(view)
	var board := Workbench.new()
	view.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	await process_frame
	await process_frame
	var line := board._timeline
	# 2帯の配置を検証するため分離を明示する。
	line.separate_video_audio = true
	line.set_scale_level(18, 0.0)
	line.scroll_to_time(0.0)
	await process_frame
	var point := Vector2(line.pixel(2.005), line.HEADER + line.row_height * 1.5)
	var data := {"cutscene_files": PackedStringArray([video])}
	_check(line._can_drop_data(point, data), "素材一覧の動画を受け付ける")
	line._drop_data(point, data)
	_check(board._media_import_thread != null, "動画取り込みを開始")
	var move := InputEventMouseMotion.new()
	move.position = line.global_position + point + Vector2(60, 32)
	move.global_position = move.position
	view.push_input(move, true)
	if await _wait_import(board) and _check(board.shot.tracks.size() == 2, "分離した映像と音を配置"):
		var picture: Dictionary = board.shot.tracks[0]
		var sound: Dictionary = board.shot.tracks[1]
		print(extent, " 映像 ", picture.layer, " 音声 ", sound.layer, " 開始 ", picture.start, " / ", sound.start)
		_check(picture.kind == Cuts.FRAME_CLIP and picture.layer == 2 and sound.kind == "audio" and sound.layer == 3, "指定段と直下の音声")
		_check(is_equal_approx(picture.start, 2.0) and is_equal_approx(sound.start, 2.0), "両方とも離した120コマ位置")
		_check(board._current().id == picture.id and Cuts.validate(board.shot).is_empty(), "映像を選択")
		_check(board.undo_edit() and board.shot.tracks.is_empty(), "1回で両方を取り消す")
	view.queue_free()
	await process_frame
