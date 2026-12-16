# モデル帯の参照先と座標系を編集する。読み込みと3D描画は別工程。
extends RefCounted


static func build(board: Control, track: Dictionary) -> void:
	var button := preload("cutscene_number_caption.gd").new()
	button.name = &"StoryModelFile"
	button.key.hide()
	button.text = "ファイル" if track.model_object.file.is_empty() else track.model_object.file.get_file()
	button.tooltip_text = track.model_object.file
	button.pressed.connect(_choose.bind(board, track, button))
	board._fields.add_child(button)
	var adjust := preload("cutscene_text_style.gd").TextOption.new()
	adjust.name = &"StoryModelAdjust"
	adjust.text = "座標系を調整"
	adjust.button_pressed = track.model_object.adjust
	adjust.toggled.connect(func(enabled: bool):
		if not _editable(board, track) or enabled == track.model_object.adjust:
			return
		var before: Dictionary = board._edit_view()
		track.model_object.adjust = enabled
		board._changed("座標系を調整", before))
	board._fields.add_child(adjust)


static func _editable(board: Control, track: Dictionary) -> bool:
	return is_same(board._current(), track) and not track.get("locked", false)


static func _choose(board: Control, track: Dictionary, button: Button) -> void:
	if not _editable(board, track):
		return
	var dialog := FileDialog.new()
	dialog.name = &"StoryModelDialog"
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.title = "モデルファイル"
	dialog.add_filter("*.obj", "モデルファイル")
	board.add_child(dialog)
	if not track.model_object.file.is_empty():
		dialog.current_path = track.model_object.file
	dialog.file_selected.connect(func(path: String):
		dialog.queue_free()
		if not _editable(board, track) or path.get_extension().to_lower() != "obj" or path == track.model_object.file:
			return
		var before: Dictionary = board._edit_view()
		track.model_object.file = path
		if is_instance_valid(button):
			button.text = path.get_file()
			button.tooltip_text = path
		board._inspector.master.tooltip_text = board.track_title(track)
		board._changed("モデルファイルを変更", before))
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered_ratio(0.65)
