# カスタムオブジェクトの数値と色は共通のキー編集を使用。選択項目は帯ごとに保持する。
extends RefCounted

const Fields := preload("cutscene_custom_fields.gd")
const Caption := preload("cutscene_number_caption.gd")
const Toggle := preload("cutscene_text_style.gd").TextOption
# プリセット名は保存せず、解像度・間隔・表示方法をまとめて変更する。
const WAVE_PRESETS := {
	"Type1": [0, 0, 0, 0, false, false],
	"Type2": [200, 100, 50, 50, false, false],
	"Type3": [32, 40, 25, 25, true, false],
	"Type4": [0, 0, 0, 0, true, false],
	"Type5": [40, 40, 80, 0, true, true],
}
const WAVE_AXES := ["custom_wave_res_x", "custom_wave_res_y", "custom_wave_gap_x", "custom_wave_gap_y"]
const WAVE_HINTS := {
	"横幅": "波形の横サイズを指定します",
	"高さ": "波形の縦サイズを指定します",
	"再生位置": "再生範囲の場合は音声の再生範囲を指定します\nそれ以外では再生する音声の位置を指定します",
	"再生速度": "再生速度を指定します\nマイナス値を設定すると逆再生になります\n再生速度を変化させた場合は中間点のみで速度が変更されます",
	"波形のプリセット": "波形のプリセット設定を反映します",
	"スペクトラム表示": "波形を周波数毎の音量グラフで表示するかを切り替えます",
	"ミラー表示": "スペクトラム表示の場合に上下対称のグラフで表示するかを切り替えます",
	"横解像度": "波形情報の横解像度を指定します",
	"縦解像度": "波形情報の縦解像度を指定します",
	"横スペース": "波形の解像度毎の横間隔を指定します",
	"縦スペース": "波形の解像度毎の縦間隔を指定します",
}


static func defaults(type: String) -> Dictionary:
	var result := {}
	for key: String in Fields.ORDER[type]:
		if Fields.NUMBERS.has(key):
			result[key] = Fields.NUMBERS[key][4]
		elif Fields.COLORS[type].has(key):
			result[key] = Fields.COLORS[type][key][1]
	return result


static func initialize(track: Dictionary) -> void:
	var type: String = track.frame_source.type
	track.frame_source.options = Fields.OPTIONS.get(type, {}).duplicate()
	track.properties = defaults(type)
	# AviUtl2 と同じく、置いたときは画面の中心に出す（演出の舞台の座標は左上が原点）。
	track.properties.merge({"x":960.0, "y":540.0, "scale":1.0})


static func valid(source: Dictionary) -> bool:
	var options: Variant = source.get("options")
	if not options is Dictionary:
		return false
	for key: String in Fields.OPTIONS.get(source.type, {}):
		if typeof(options.get(key)) != typeof(Fields.OPTIONS[source.type][key]):
			return false
		var choices: Array = Fields.CHOICES.get(source.type + "/" + key, [])
		if not choices.is_empty() and not choices.has(options[key]):
			return false
	return true


static func _change(value: Variant, board: Control, track: Dictionary, key: String) -> void:
	if not is_same(board._current(), track) or not board._can_edit_target(track):
		return
	if track.frame_source.options[key] == value:
		return
	var before: Dictionary = board._edit_view()
	track.frame_source.options[key] = value
	board._changed(key + "を変更", before)


static func _choices(board: Control, type: String, key: String, current: String) -> Array:
	if key == "フォント名":
		var names := Array(OS.get_system_fonts())
		names.sort()
		if not names.has(current):
			names.push_front(current)
		return names
	if key == "波形のプリセット":
		return WAVE_PRESETS.keys()
	return Fields.CHOICES.get(type + "/" + key, board.Cuts.FIGURE_TYPES)


static func _preset(index: int, board: Control, track: Dictionary, picker: OptionButton) -> void:
	picker.select(-1)
	if not is_same(board._current(), track) or not board._can_edit_target(track):
		return
	# 後ろの項目が編集不可でも、先に解像度だけ書き換えない。
	var at: float = board._key_time(track)
	for prop: String in WAVE_AXES:
		var keys: Array = track.get("keys", {}).get(prop, [])
		if not board._can_write_number(track, keys, board._camera_key_at(keys, at)):
			board._show_track_status("波形のキーを編集できる位置を選択してください。")
			return
	var before: Dictionary = board._edit_view()
	var values: Array = WAVE_PRESETS.values()[index]
	for i in WAVE_AXES.size():
		var prop: String = WAVE_AXES[i]
		var keys: Array = track.get("keys", {}).get(prop, [])
		var index_at: int = board._camera_key_at(keys, at)
		board._write_playhead_number(track, prop, float(values[i]), at, keys, index_at)
	track.frame_source.options["スペクトラム表示"] = values[4]
	track.frame_source.options["ミラー表示"] = values[5]
	board._changed("波形のプリセットを反映", before)
	board._rebuild()


static func _file(board: Control, track: Dictionary, button: Button) -> void:
	board.pause()
	var chooser := FileDialog.new()
	chooser.name = "StoryWaveFile"
	chooser.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	chooser.title = "音声ファイル"
	chooser.access = FileDialog.ACCESS_FILESYSTEM
	chooser.filters = PackedStringArray(["*.wav,*.mp3,*.ogg,*.flac,*.m4a,*.aac ; 音声ファイル", "*.* ; すべてのファイル"])
	chooser.file_selected.connect(func(path: String):
		_change(path, board, track, "ファイル")
		if is_instance_valid(button):
			button.text = path.get_file()
			button.tooltip_text = path
		chooser.queue_free())
	chooser.canceled.connect(chooser.queue_free)
	board.add_child(chooser)
	chooser.popup_centered_ratio(0.65)


static func _coordinates(board: Control, track: Dictionary, button: Button) -> void:
	var dialog := AcceptDialog.new()
	dialog.name = "StoryPolygonCoordinates"
	dialog.title = "座標"
	dialog.add_cancel_button("キャンセル")
	var edit := TextEdit.new()
	edit.name = "StoryPolygonPoints"
	edit.custom_minimum_size = Vector2(360, 128)
	edit.text = track.frame_source.options["座標"]
	dialog.add_child(edit)
	dialog.confirmed.connect(func():
		_change(edit.text, board, track, "座標")
		if is_instance_valid(button):
			button.text = edit.text
			button.tooltip_text = edit.text)
	dialog.visibility_changed.connect(func():
		if not dialog.visible:
			dialog.queue_free())
	board.add_child(dialog)
	dialog.popup_centered()
	edit.grab_focus()


# 表示順を保つため、数値欄の間にある選択欄も同じグループへ登録する。
static func add_option(board: Control, rows: Control, track: Dictionary, key: String) -> void:
	var source: Dictionary = track.frame_source
	var value: Variant = source.options[key]
	var id := "StoryCustom_" + key
	if value is bool:
		var toggle := Toggle.new()
		toggle.name = id
		toggle.text = key
		toggle.tooltip_text = WAVE_HINTS.get(key, "")
		toggle.button_pressed = value
		toggle.toggled.connect(_change.bind(board, track, key))
		rows.add_child(toggle)
		board._inspector.register_item("object", toggle)
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(Control.new())
	var label := Caption.new()
	label.text = key
	label.key.hide()
	label.tooltip_text = WAVE_HINTS.get(key, key)
	row.add_child(label)
	var input: Button
	if key in ["ファイル", "座標"]:
		input = Button.new()
		input.text = String(value).get_file() if key == "ファイル" else String(value)
		input.tooltip_text = "現在のシーンの音声" if key == "ファイル" and value == "" else value
		var action := _file if key == "ファイル" else _coordinates
		input.pressed.connect(action.bind(board, track, input))
		label.pressed.connect(action.bind(board, track, input))
	else:
		var picker := OptionButton.new()
		var names := _choices(board, source.type, key, value)
		for name: String in names:
			picker.add_item(name)
		picker.select(names.find(value))
		picker.fit_to_longest_item = false
		picker.disabled = names.size() <= 1
		if not picker.disabled:
			label.pressed.connect(picker.show_popup)
		if key == "波形のプリセット":
			picker.item_selected.connect(_preset.bind(board, track, picker))
		else:
			picker.item_selected.connect(func(index: int): _change(names[index], board, track, key))
		input = picker
	input.name = id
	input.clip_text = true
	input.add_theme_font_size_override("font_size", 13)
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(input)
	row.add_child(Control.new())
	rows.add_child(row)
	board._inspector.register_item("object", row)
