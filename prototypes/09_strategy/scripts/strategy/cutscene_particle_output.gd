# 実機の図形＋パーティクル出力を追加したときの設定欄。描画用の既存エミッタと分ける。
extends RefCounted

const SliderRow := preload("cutscene_track_bar.gd")
const Caption := preload("cutscene_number_caption.gd")
const Toggle := preload("cutscene_text_style.gd").TextOption
const NORMAL := "パーティクル出力"
const CAMERA := "パーティクル出力(カメラ制御)"
const ROTATION := ["標準", "回転角の基準をカメラ方向にする", "回転角の基準を出力方向にする", "3Dランダム回転"]
const RANDOM_POSITION := "移動範囲の座標からランダムに出力"
const FOLLOW := "出力方向の基準を移動方向にする"
const HINTS := {
	"出力頻度": "1秒間に出力するパーティクルの数を指定します",
	"出力速度": "出力時の速度を指定します",
	"加速度": "出力後の加速度を指定します",
	"出力方向": "出力する方向を指定します",
	"拡散角度": "出力する方向を拡散させる角度を指定します",
	"透過率": "出力時の透過率を指定します",
	"透過速度": "出力後の透過率の変化速度を指定します",
	"拡大率": "出力時の拡大率を指定します",
	"拡大速度": "出力後の拡大率の変化速度を指定します",
	"回転角": "出力時のパーティクルの角度を指定します",
	"回転速度": "出力後のパーティクルの回転速度を指定します",
	"重力": "重力加速度を指定します",
	"生存時間": "出力後のパーティクルが生存する時間を指定します(透過・縮小のタイミングを調整します)",
	"出力終了調整": "パーティクルの出力終了をオブジェクトの終了の何秒前にするかを指定します",
	"合成モード": "画像の合成方法を指定します",
	"回転角の基準": "パーティクルの回転角の基準を指定します",
	RANDOM_POSITION: "オブジェクトの移動範囲の座標からランダムに出力します",
	FOLLOW: "オブジェクトの移動方向を出力方向の基準角度にします",
	"回転角の基準を出力方向にする": "オブジェクトの出力方向を回転角の基準角度にします",
	"3Dランダム回転": "回転速度の設定を最大速度としてランダムに3軸回転させます",
}
# 実機保存順。最小、最大、小数桁、通常値、異なる場合だけカメラ制御値。
const FIGURE := {
	"サイズ": [0,4000,0,100], "縦横比": [-100,100,2,0], "ライン幅": [0,4000,0,4000],
}
const COMMON := {
	"X": [-100000,100000,2,0], "Y": [-100000,100000,2,0], "Z": [-100000,100000,2,0],
	"出力頻度": [0,5000,1,20,40], "出力速度": [0,20000,1,400], "加速度": [-20000,20000,1,0],
}
const DIRECTION := {"出力方向": [-3600,3600,2,0], "拡散角度": [0,360,2,30]}
const DIRECTION_3D := {
	"出力方向X": [-10000,10000,2,0], "出力方向Y": [-10000,10000,2,1000], "出力方向Z": [-10000,10000,2,0],
	"拡散角度": [0,360,2,45],
	"X軸回転": [-3600,3600,2,0], "Y軸回転": [-3600,3600,2,0], "Z軸回転": [-3600,3600,2,0],
	"X軸回転速度": [-10,10,2,0], "Y軸回転速度": [-10,10,2,0], "Z軸回転速度": [-10,10,2,0],
}
const LOOK := {
	"透過率": [0,100,2,0], "透過速度": [-200,200,2,0],
	"拡大率": [0,10000,3,100], "拡大速度": [-1000,1000,3,0],
}
const SPIN := {"回転角": [-3600,3600,2,0], "回転速度": [-10,10,2,0]}
const LIFE := {"重力": [-2000,2000,2,0], "生存時間": [0,600,1,0], "出力終了調整": [0,600,1,0]}


static func _numbers(camera: bool) -> Dictionary:
	var fields := COMMON.merged(DIRECTION_3D if camera else DIRECTION).merged(LOOK)
	if not camera:
		fields.merge(SPIN)
	fields.merge(LIFE)
	return fields


static func _checks(camera: bool) -> Array:
	return [FOLLOW, RANDOM_POSITION] if camera else [RANDOM_POSITION, FOLLOW, ROTATION[2], ROTATION[3]]


static func create(camera: bool) -> Dictionary:
	var values := {"図形の種類":"円", "角を丸くする":false, "合成モード":"通常"}
	var specs := FIGURE.merged(_numbers(camera))
	for key: String in specs:
		var spec: Array = specs[key]
		values[key] = float(spec[4] if camera and spec.size() == 5 else spec[3])
	if camera:
		values["回転角の基準"] = ROTATION[2]
	for key: String in _checks(camera):
		values[key] = false
	return {"camera":camera, "values":values}


static func title(track: Dictionary) -> String:
	return CAMERA if track.particle_output.camera else NORMAL


static func _change(value: Variant, board: Control, track: Dictionary, key: String) -> void:
	if not is_same(board._current(), track) or not board._can_edit_target(track):
		return
	var values: Dictionary = track.particle_output.values
	if values[key] == value:
		return
	var before: Dictionary = board._edit_view()
	values[key] = value
	board._changed(key + "を変更", before)


static func _hint(key: String) -> String:
	if key.begins_with("出力方向") and key.length() == 5:
		return "出力する%s軸方向を指定します" % key.right(1)
	if key.ends_with("軸回転"):
		return "出力時のパーティクルの%s軸角度を指定します" % key.left(1)
	if key.ends_with("軸回転速度"):
		return "出力後のパーティクルの%sを指定します" % key
	return HINTS.get(key, key)


static func _row(parent: Control, key: String, input: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(Control.new())
	var label := Caption.new()
	label.text = key
	label.key.hide()
	label.tooltip_text = _hint(key)
	if input is OptionButton:
		label.pressed.connect(input.show_popup)
	else:
		label.focus_mode = Control.FOCUS_NONE
	row.add_child(label)
	input.name = "StoryParticle_" + key
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(input)
	row.add_child(Control.new())
	parent.add_child(row)


static func _numeric(board: Control, parent: Control, track: Dictionary, specs: Dictionary) -> void:
	for key: String in specs:
		var spec: Array = specs[key]
		var slider := SliderRow.new()
		slider.inspector_row = true
		slider.digits = spec[2]
		slider.min_value = spec[0]
		slider.max_value = spec[1]
		slider.step = pow(10.0, -slider.digits)
		slider.value = track.particle_output.values[key]
		_row(parent, key, slider)
		slider.initial = spec[4] if track.particle_output.camera and spec.size() == 5 else spec[3]
		slider.value_changed.connect(_change.bind(board, track, key))
		slider.bar.gui_input.connect(board._pointer_edit_input.bind(slider))
		board._watch_spin_edit(slider)


static func _choice(board: Control, parent: Control, track: Dictionary, key: String, names: Array) -> void:
	var picker := OptionButton.new()
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.add_theme_font_size_override("font_size", 13)
	for item: String in names:
		picker.add_item(item)
	picker.select(names.find(track.particle_output.values[key]))
	picker.item_selected.connect(func(index: int): _change(names[index], board, track, key))
	_row(parent, key, picker)


static func _toggle(board: Control, parent: Control, track: Dictionary, key: String) -> void:
	var check := Toggle.new()
	check.name = "StoryParticle_" + key
	check.text = key
	check.tooltip_text = _hint(key)
	check.button_pressed = track.particle_output.values[key]
	check.toggled.connect(_change.bind(board, track, key))
	parent.add_child(check)


static func _section(board: Control, label: String, id: String) -> Control:
	board._inspector.section(board._fields, label, id)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 2)
	board._fields.add_child(rows)
	board._inspector.register_item(id, rows)
	return rows


static func build(board: Control, track: Dictionary) -> void:
	var camera: bool = track.particle_output.camera
	var figure := _section(board, "図形", "object")
	_choice(board, figure, track, "図形の種類", board.Cuts.FIGURE_TYPES)
	_numeric(board, figure, track, FIGURE)
	# 色は共通の色設定窓とスポイトを使う。
	board._build_property_rows(track, {"color":"#ffffff"})
	var rounded := VBoxContainer.new()
	board._fields.add_child(rounded)
	board._inspector.register_item("object", rounded)
	_toggle(board, rounded, track, "角を丸くする")
	var rows := _section(board, title(track), "output")
	_numeric(board, rows, track, _numbers(camera))
	_choice(board, rows, track, "合成モード", board.Cuts.LAYER_BLENDS.values())
	if camera:
		_choice(board, rows, track, "回転角の基準", ROTATION)
	for key: String in _checks(camera):
		_toggle(board, rows, track, key)
