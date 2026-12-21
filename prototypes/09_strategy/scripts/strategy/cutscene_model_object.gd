# モデル帯の参照先と座標系を編集する。読み込みと3D描画は別工程。
# MMD のモデル（PMX/PMD）を選んだときは、動き（VMD）と物理（髪・服の揺れ）も選べる（#683・#1652）。
# MMD のモデルの 3D の描き方は cutscene_mmd_object.gd、置き方の計算は cutscene_mmd_place.gd。
extends RefCounted

const Place := preload("cutscene_mmd_place.gd")
const MODEL_FILTER := "*.obj, *.pmx, *.pmd"
const MOTION_FILTER := "*.vmd"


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
	if Place.is_mmd_file(String(track.model_object.file)):
		_build_mmd(board, track)


# MMD のモデルだけの設定：動き（VMD）・動きを外す・物理。
static func _build_mmd(board: Control, track: Dictionary) -> void:
	var motion := String(track.model_object.get("motion", ""))
	var button := preload("cutscene_number_caption.gd").new()
	button.name = &"StoryModelMotion"
	button.key.hide()
	button.text = "動き（VMD）" if motion.is_empty() else motion.get_file()
	button.tooltip_text = motion
	button.pressed.connect(_choose_motion.bind(board, track, button))
	board._fields.add_child(button)
	if not motion.is_empty():
		var clear := Button.new()
		clear.name = &"StoryModelMotionClear"
		clear.text = "動きを外す"
		clear.pressed.connect(_clear_motion.bind(board, track))
		board._fields.add_child(clear)
	var physics := preload("cutscene_text_style.gd").TextOption.new()
	physics.name = &"StoryModelPhysics"
	physics.text = "物理（髪・服の揺れ）"
	physics.button_pressed = bool(track.model_object.get("physics", true))
	physics.toggled.connect(_set_physics.bind(board, track))
	board._fields.add_child(physics)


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
	dialog.add_filter(MODEL_FILTER, "モデルファイル")
	board.add_child(dialog)
	if not track.model_object.file.is_empty():
		dialog.current_path = track.model_object.file
	dialog.file_selected.connect(_model_selected.bind(board, track, button, dialog))
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered_ratio(0.65)


static func _model_selected(path: String, board: Control, track: Dictionary, button: Button, dialog: FileDialog) -> void:
	dialog.queue_free()
	if not _editable(board, track) or path.get_extension().to_lower() not in ["obj"] + Place.MODEL_EXTENSIONS \
			or path == track.model_object.file:
		return
	var before: Dictionary = board._edit_view()
	var was_mmd := Place.is_mmd_file(String(track.model_object.file))
	track.model_object.file = path
	if not Place.is_mmd_file(path):
		# .obj には動き・物理が無い。
		track.model_object.erase("motion")
		track.model_object.erase("physics")
	if is_instance_valid(button):
		button.text = path.get_file()
		button.tooltip_text = path
	board._inspector.master.tooltip_text = board.track_title(track)
	board._changed("モデルファイルを変更", before)
	if was_mmd != Place.is_mmd_file(path):
		board._rebuild_fields.call_deferred()


static func _choose_motion(board: Control, track: Dictionary, button: Button) -> void:
	if not _editable(board, track):
		return
	var dialog := FileDialog.new()
	dialog.name = &"StoryModelMotionDialog"
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.title = "モデルの動き"
	dialog.add_filter(MOTION_FILTER, "MMD の動き")
	board.add_child(dialog)
	var motion := String(track.model_object.get("motion", ""))
	if not motion.is_empty():
		dialog.current_path = motion
	elif not track.model_object.file.is_empty():
		dialog.current_dir = String(track.model_object.file).get_base_dir()
	dialog.file_selected.connect(_motion_selected.bind(board, track, button, dialog))
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered_ratio(0.65)


static func _motion_selected(path: String, board: Control, track: Dictionary, button: Button, dialog: FileDialog) -> void:
	dialog.queue_free()
	if not _editable(board, track) or not Place.is_motion_file(path) or path == track.model_object.get("motion", ""):
		return
	var before: Dictionary = board._edit_view()
	var had := not String(track.model_object.get("motion", "")).is_empty()
	track.model_object.motion = path
	if is_instance_valid(button):
		button.text = path.get_file()
		button.tooltip_text = path
	board._changed("モデルの動きを変更", before)
	if not had:
		board._rebuild_fields.call_deferred()


static func _clear_motion(board: Control, track: Dictionary) -> void:
	if not _editable(board, track) or String(track.model_object.get("motion", "")).is_empty():
		return
	var before: Dictionary = board._edit_view()
	track.model_object.erase("motion")
	board._changed("モデルの動きを外す", before)
	board._rebuild_fields.call_deferred()


static func _set_physics(enabled: bool, board: Control, track: Dictionary) -> void:
	if not _editable(board, track) or enabled == bool(track.model_object.get("physics", true)):
		return
	var before: Dictionary = board._edit_view()
	# 既定（入り）は保存に書かない。切ったときだけ physics: false を残す。
	if enabled:
		track.model_object.erase("physics")
	else:
		track.model_object.physics = false
	board._changed("モデルの物理を変更", before)
