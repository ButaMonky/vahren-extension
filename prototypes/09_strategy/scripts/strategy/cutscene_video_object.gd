# 空白メニューの動画用設定。コマ送り素材の通常のライブラリ選択とは分ける。
extends RefCounted

const Media := preload("cutscene_media_import.gd")
const VideoSlider := preload("cutscene_track_bar.gd")
const Caption := preload("cutscene_number_caption.gd")
const STREAM_KEYS := ["stream", "width", "height", "fps", "alpha"]


static func initialize(track: Dictionary, center: Vector2) -> void:
	track.video = {"file":"", "position":0.0, "speed":100.0, "loop":false, "audio":false}
	track.properties = {"x":center.x,"y":center.y,"scale":1.0}


static func build(board: Control, track: Dictionary) -> void:
	var video: Dictionary = track.video
	# 動画の長さまで指定できる（未指定の間は30秒まで）。
	_number(board, track, "再生位置", "position", 0.0, maxf(float(video.get("duration", 0.0)) if video.get("duration", 0.0) > 0.0 else 30.0, video.position), 0.001)
	_number(board, track, "再生速度", "speed", 1.0, 400.0, 0.01)
	var file := Caption.new()
	file.key.hide()
	file.name = &"StoryVideoFile"
	file.text = "ファイル" if video.file.is_empty() else video.file.get_file()
	file.tooltip_text = video.file
	file.clip_text = true
	file.pressed.connect(_choose.bind(board,track))
	board._fields.add_child(file)
	for field in ["loop","audio"]:
		var option := preload("cutscene_text_style.gd").TextOption.new()
		option.name = "StoryVideo" + field.capitalize()
		option.text = "ループ再生" if field == "loop" else "音声付き"
		option.button_pressed = video[field]
		option.disabled = field == "audio" and String(video.get("sound","")).is_empty()
		if option.disabled:
			option.modulate = Color("999999")
		option.toggled.connect(_set_value.bind(board,track,field,option.text))
		board._fields.add_child(option)


static func _number(board: Control, track: Dictionary, title: String, field: String, low: float, high: float, step: float) -> void:
	var row := HBoxContainer.new()
	board._fields.add_child(row)
	row.add_theme_constant_override("separation",6)
	row.add_child(Control.new())
	var caption := Caption.new()
	caption.text = title
	caption.key.hide()
	row.add_child(caption)
	var value := VideoSlider.new()
	value.name = "StoryVideo" + field.capitalize()
	value.inspector_row = true
	value.digits = 3 if field == "position" else 2
	value.min_value = low
	value.max_value = high
	value.step = step
	value.value = track.video[field]
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(value)
	row.add_child(Control.new())
	caption.pressed.connect(value.get_line_edit().grab_focus)
	value.value_changed.connect(_set_value.bind(board,track,field,title))
	value.bar.gui_input.connect(board._pointer_edit_input.bind(value))
	board._watch_spin_edit(value)


static func _set_value(value: Variant, board: Control, track: Dictionary, field: String, title: String) -> void:
	if not is_same(board._current(),track) or track.video[field] == value:
		return
	var before: Dictionary = board._edit_view()
	track.video[field] = value
	board._changed(title+"を変更",before)


static func _choose(board: Control, track: Dictionary) -> void:
	var dialog := FileDialog.new()
	dialog.name = &"StoryVideoDialog"
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.title = "動画ファイル"
	var patterns := PackedStringArray()
	for extension: String in Media.INPUT_FORMATS:
		patterns.append("*."+extension)
	dialog.add_filter(",".join(patterns),"動画ファイル")
	dialog.file_selected.connect(func(path: String):
		dialog.queue_free()
		if is_same(board._current(),track) and not track.get("locked",false) and Media.INPUT_FORMATS.has(path.get_extension().to_lower()):
			board._import_dropped_media(PackedStringArray([path]), {"video_id":track.id}))
	dialog.canceled.connect(dialog.queue_free)
	board.add_child(dialog)
	dialog.popup_centered_ratio(0.65)


# ファイル指定とドロップで同じ素材参照を使う。音声の有無は追加時だけ選び直す。
# 動画は .ogv のまま再生する（stream）。GIF だけは従来どおりコマ送り素材にする。
static func attach(track: Dictionary, entry: Dictionary) -> void:
	for key in STREAM_KEYS:
		track.video.erase(key)
	if entry.has("video"):
		track.erase("frame_clip")
		for key in STREAM_KEYS:
			track.video[key] = entry.video[key]
	else:
		track.frame_clip = entry.clip
	track.video.file = entry.source
	track.video.sound = entry.get("audio", "")
	track.video.duration = entry.duration
	if track.video.sound.is_empty():
		track.video.audio = false


static func can_attach(entry: Dictionary) -> bool:
	return entry.has("video") or entry.has("clip")


# 取り込み中の場面変更は呼び出し側で照合済み。元の帯の段、時刻、キーを保持する。
static func apply(board: Control, entries: Array[Dictionary], id: String) -> bool:
	if entries.size()!=1 or not can_attach(entries[0]):
		return false
	var entry := entries[0]
	for track: Dictionary in board.shot.tracks:
		if track.id != id or not track.has("video") or track.get("locked",false):
			continue
		var before: Dictionary = board._edit_view()
		attach(track, entry)
		if is_same(board._current(),track):
			board._rebuild()
		board._changed("動画ファイルを指定",before,true)
		board._show_track_status("")
		return true
	return false
