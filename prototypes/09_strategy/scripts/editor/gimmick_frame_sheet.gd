# 同じコマ送りトラックを、絵の並びと再生位置で編集する。
extends VBoxContainer

const Clips := preload("res://scripts/map_anim_clip.gd")
const Playback := preload("res://scripts/gimmick_view.gd")
const Schema := preload("res://scripts/editor/gimmick_schema.gd")
const MODES := ["once", "loop", "pingpong"]
const MODE_NAMES := ["最後の絵で止まる", "くり返す", "行きと帰り"]

var tool
var _picker := OptionButton.new()
var _frames := ItemList.new()
var _source := OptionButton.new()
var _speed := SpinBox.new()
var _mode := OptionButton.new()
var _empty := Label.new()
var _content := VBoxContainer.new()
var _move_left: Button
var _move_right: Button
var _remove: Button
var _textures: Array = []
var _signature: Array = []
var _menu_labels: Array = [null]
var _asset := ""
var _selected_frame := 0
var _current_frame := -1
var _slot := -1


func _ready() -> void:
	add_child(_picker)
	_picker.item_selected.connect(_pick_track)
	_empty.text = "「コマ送りの絵」のトラックを選ぶと、ここでコマを編集できます"
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_empty)
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_content)
	var controls := HBoxContainer.new()
	_content.add_child(controls)
	_source.custom_minimum_size.x = 118
	controls.add_child(_source)
	_button(controls, "絵を追加", _add_frame)
	_move_left = _button(controls, "◀ 左へ", move_frame.bind(-1))
	_move_right = _button(controls, "右へ ▶", move_frame.bind(1))
	_remove = _button(controls, "削除", _remove_frame)
	_speed.min_value = 1.0
	_speed.max_value = 60.0
	_speed.step = 0.5
	_speed.suffix = "コマ/秒"
	_speed.value_changed.connect(func(value: float): _set_field("fps", value))
	controls.add_child(_speed)
	for label in MODE_NAMES:
		_mode.add_item(label)
	_mode.item_selected.connect(func(index: int): _set_field("playback", MODES[index]))
	controls.add_child(_mode)
	_frames.name = "FrameThumbnails"
	_frames.icon_mode = ItemList.ICON_MODE_TOP
	_frames.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_frames.fixed_icon_size = Vector2i(36, 36)
	_frames.fixed_column_width = 95
	_frames.max_columns = 0
	_frames.same_column_width = true
	_frames.custom_minimum_size.y = 110
	_frames.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_frames.item_selected.connect(choose_frame)
	_content.add_child(_frames)
	sync()


func _button(container: Control, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(callback)
	container.add_child(button)
	return button


func _pick_track(index: int) -> void:
	if index != 0:
		tool.select(int(_picker.get_item_metadata(index)))


func sync() -> void:
	if not is_node_ready() or tool == null:
		return
	var tracks: Array = tool.tracks()
	var labels: Array = []
	for i in tracks.size():
		if tracks[i].type == "sprite":
			labels.append([i, String(tracks[i].get("anim", "boulder"))])
	if _menu_labels != labels:
		_menu_labels = labels
		_picker.clear()
		_picker.add_item("コマ送りの絵のトラックを選ぶ")
		_picker.set_item_disabled(0, true)
		for choice in labels:
			_picker.add_item("%d. コマ送りの絵（%s）" % [choice[0] + 1, choice[1]])
			_picker.set_item_metadata(_picker.item_count - 1, choice[0])
	var selected: int = tool.selected
	var selection := -1
	for i in labels.size():
		if labels[i][0] == selected:
			selection = i
			break
	_picker.select(selection + 1)
	_content.visible = selection >= 0
	_empty.visible = selection < 0
	if selection < 0:
		_slot = -1
		return
	var tr: Dictionary = tracks[selected]
	var asset := String(tr.get("anim", "boulder"))
	if _slot != selected:
		_slot = selected
		_selected_frame = 0
	if _asset != asset or _textures.is_empty():
		_asset = asset
		_build_textures(asset)
	var signature := [selected, asset, tr.get("frames", []), tr.get("fps", 12), tr.get("playback", "loop")]
	if signature != _signature:
		_signature = signature
		_build_entries(tr)
	_highlight_current(tr)


func _build_textures(asset: String) -> void:
	_textures = Clips.get_clip(asset).get("frames", [])
	if _textures.is_empty():
		var generator := Playback.new()
		var sheet := generator._boulder_sheet()
		generator.free()
		var atlas := ImageTexture.create_from_image(sheet)
		var width: float = float(sheet.get_width()) / 8.0
		for i in 8:
			var tile := AtlasTexture.new()
			tile.atlas = atlas
			tile.region = Rect2(i * width, 0, width, sheet.get_height())
			_textures.append(tile)
	_source.clear()
	for i in _textures.size():
		_source.add_icon_item(_textures[i], "絵 %d" % (i + 1))


func _build_entries(tr: Dictionary) -> void:
	_frames.clear()
	_current_frame = -1
	_speed.set_value_no_signal(float(tr.get("fps", 12)))
	_mode.select(maxi(0, MODES.find(String(tr.get("playback", "loop")))))
	var order := current_order()
	for i in order.size():
		_frames.add_item("%d　絵 %d" % [i + 1, order[i] + 1], _textures[order[i]])
	_selected_frame = clampi(_selected_frame, 0, order.size() - 1)
	_frames.select(_selected_frame)
	_update_buttons()


func current_order() -> Array:
	var tr := _track()
	var order: Array = tr.get("frames", [])
	if tr.is_empty():
		return []
	if order.is_empty():
		return range(_textures.size())
	return order.map(func(value): return clampi(int(value), 0, _textures.size() - 1))


func _track() -> Dictionary:
	var tracks: Array = tool.tracks()
	if _slot < 0 or _slot >= tracks.size() or tracks[_slot].type != "sprite":
		return {}
	return tracks[_slot]


func _highlight_current(tr: Dictionary) -> void:
	var extent := Schema.span(tr)
	var t: float = tool.time
	var fps := float(tr.get("fps", 12.0))
	var mode := String(tr.get("playback", "loop"))
	var index := -1
	if extent.x >= 0.0 and t >= extent.x and t <= extent.y:
		index = Playback.frame_at({"fps": fps, "playback": mode}, t - extent.x, _frames.item_count)
	if index == _current_frame:
		return
	if _current_frame >= 0 and _current_frame < _frames.item_count:
		_frames.set_item_custom_bg_color(_current_frame, Color.TRANSPARENT)
	_current_frame = index
	if index >= 0 and index < _frames.item_count:
		_frames.set_item_custom_bg_color(index, Color(0.37, 0.53, 0.69, 0.55))


func _update_buttons() -> void:
	_move_left.disabled = _selected_frame == 0
	_move_right.disabled = _selected_frame >= _frames.item_count - 1
	_remove.disabled = _frames.item_count < 2


# 先頭の道筋を基準に、クリックしたコマへ再生位置を移す。
func choose_frame(index: int) -> void:
	var tr := _track()
	if tr.is_empty() or index < 0 or index >= _frames.item_count:
		return
	_selected_frame = index
	_frames.select(index)
	_update_buttons()
	var extent := Schema.span(tr)
	if extent.x >= 0.0:
		if tool.playing:
			tool.toggle_play()
		tool.seek(extent.x + index / maxf(1.0, float(tr.get("fps", 12.0))))


func move_frame(direction: int) -> void:
	var order := current_order()
	var target := _selected_frame + direction
	if target < 0 or target >= order.size():
		return
	var frame = order.pop_at(_selected_frame)
	order.insert(target, frame)
	_selected_frame = target
	_set_field("frames", order)


func _add_frame() -> void:
	var order := current_order()
	_selected_frame += 1
	order.insert(_selected_frame, _source.selected)
	_set_field("frames", order)


func _remove_frame() -> void:
	var order := current_order()
	if order.size() < 2:
		return
	order.remove_at(_selected_frame)
	_selected_frame = mini(_selected_frame, order.size() - 1)
	_set_field("frames", order)


func _set_field(key: String, value: Variant) -> void:
	var track := _track()
	if track.is_empty() or track.get(key) == value:
		return
	tool.edit_begin()
	track[key] = value
	tool.edit_end()
	tool.changed()
