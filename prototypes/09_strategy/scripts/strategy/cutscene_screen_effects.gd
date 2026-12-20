# レイヤー編集の「画面効果」。数値は2.1.21aで保存した順と桁数を使う。
extends RefCounted

const PARTIAL := "partial_filter"
const SCAN := "scanlines"
const EDGE := "vignette"
const PROPS := {
	PARTIAL: ["partial_x", "partial_y", "partial_rotation", "partial_size", "partial_ratio", "partial_blur"],
	SCAN: ["scan_density", "scan_width", "scan_gap"],
	EDGE: ["edge_blur", "edge_light", "edge_radius", "edge_border", "edge_strength", "edge_shift"],
}
# 表示名、下限、上限、刻み、初期値。
const FIELDS := {
	"partial_x": ["X", -5000.0, 5000.0, 1.0, 0.0],
	"partial_y": ["Y", -5000.0, 5000.0, 1.0, 0.0],
	"partial_rotation": ["回転", -3600.0, 3600.0, 0.01, 0.0],
	"partial_size": ["サイズ", 0.0, 4000.0, 1.0, 100.0],
	"partial_ratio": ["縦横比", -100.0, 100.0, 0.01, 0.0],
	"partial_blur": ["ぼかし", 0.0, 1000.0, 1.0, 0.0],
	"scan_density": ["濃さ", 0.0, 100.0, 0.1, 40.0],
	"scan_width": ["ライン幅", 1.0, 100.0, 0.1, 2.0],
	"scan_gap": ["間隔補正", -100.0, 100.0, 0.1, 0.0],
	"edge_blur": ["ボケ", 0.0, 200.0, 0.1, 60.0],
	"edge_light": ["光量", 0.0, 200.0, 0.1, 90.0],
	"edge_radius": ["半径", 0.0, 200.0, 0.1, 100.0],
	"edge_border": ["境界", 0.0, 200.0, 0.1, 150.0],
	"edge_strength": ["光の強さ", 0.0, 200.0, 0.1, 8.0],
	"edge_shift": ["色ずれ量", 0.0, 200.0, 0.1, 0.0],
}


static func defaults(type: String) -> Dictionary:
	var fields := {}
	for key: String in PROPS[type]:
		fields[key] = FIELDS[key][4]
	if type == SCAN:
		fields.color = "#000000ff"
	return fields


static func initialize(track: Dictionary) -> void:
	var source: Dictionary = track.frame_source
	track.properties = defaults(source.type)
	if source.type == PARTIAL:
		source.merge({"mask":"円", "invert":false, "fit":false})
	else:
		track.properties.merge({"x":0.0, "y":0.0, "scale":1.0})
		if source.type == EDGE:
			source.adjust = false


static func _update(value: Variant, board: Control, track: Dictionary, key: String, label: String) -> void:
	if not is_same(board._current(), track) or not board._can_edit_target(track) or track.frame_source[key] == value:
		return
	var before: Dictionary = board._edit_view()
	track.frame_source[key] = value
	board._changed(label + "を変更", before)


static func _check(board: Control, track: Dictionary, key: String, id: String, label: String, hint := "") -> void:
	var option := preload("cutscene_text_style.gd").TextOption.new()
	option.name = id
	option.text = label
	option.tooltip_text = hint
	option.button_pressed = track.frame_source[key]
	option.toggled.connect(_update.bind(board, track, key, label))
	board._fields.add_child(option)


static func build(board: Control, track: Dictionary) -> void:
	if track.frame_source.type == EDGE:
		_check(board, track, "adjust", "StoryEdgeAspect", "縦横比補正")
	elif track.frame_source.type == PARTIAL:
		board._inspector.groups.object.button.tooltip_text = "追加されたフィルタ効果を画面の一部分のみに反映させます\n指定したマスクの部分のみフィルタ効果が反映されます"
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.add_child(Control.new())
		var label := preload("cutscene_number_caption.gd").new()
		label.text = "マスクの種類"
		label.tooltip_text = "マスクの種類を選択します"
		label.key.hide()
		row.add_child(label)
		var picker := OptionButton.new()
		picker.name = "StoryPartialMask"
		picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		picker.add_theme_font_size_override("font_size", 13)
		for shape: String in board.Cuts.FIGURE_TYPES:
			picker.add_item(shape)
		picker.select(board.Cuts.FIGURE_TYPES.find(track.frame_source.mask))
		picker.item_selected.connect(func(index: int):
			_update(board.Cuts.FIGURE_TYPES[index], board, track, "mask", "マスクの種類"))
		label.pressed.connect(picker.show_popup)
		row.add_child(picker)
		row.add_child(Control.new())
		board._fields.add_child(row)
		_check(board, track, "fit", "StoryPartialFit", "シーンの長さを合わせる", "オブジェクトの範囲にシーン全体が収まるように時間位置を調整します")
		_check(board, track, "invert", "StoryPartialInvert", "マスクの反転", "マスクを反転させます")
