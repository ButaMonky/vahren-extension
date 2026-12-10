# 同じコマ送りトラックを、絵の並びと再生位置で編集する。
extends VBoxContainer

const SpriteAssets := preload("res://scripts/gimmick_sprite_assets.gd")
const Clips := preload("res://scripts/map_anim_clip.gd")
const Playback := preload("res://scripts/gimmick_view.gd")
const Schema := preload("res://scripts/editor/gimmick_schema.gd")
const MODES := ["once", "loop", "pingpong"]
const MODE_NAMES := ["最後の絵で止まる", "くり返す", "行きと帰り"]

var tool
var _picker := OptionButton.new()
var _frames := ItemList.new()
var _source := OptionButton.new()
var _paths := OptionButton.new()
var _hazard: Button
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
var _asset: Array = []
var _portable_images := {}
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
	var hazard_controls := HBoxContainer.new()
	_content.add_child(hazard_controls)
	var path_label := Label.new()
	path_label.text = "道筋"
	hazard_controls.add_child(path_label)
	_paths.name = &"GimmickFramePath"
	_paths.item_selected.connect(func(_index: int): _highlight_current(_track()))
	hazard_controls.add_child(_paths)
	_hazard = _button(hazard_controls, "表示中のコマに当たり判定を追加", _add_frame_hazard)
	_hazard.name = &"GimmickAddFrameHazard"
	_hazard.tooltip_text = "選んだ道筋の現在のコマが映る時間と位置を、当たり判定の帯に写します。"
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
	var new_track := _slot != selected
	if new_track:
		_slot = selected
		_selected_frame = 0
	var paths: Array = tr.get("paths", [])
	if new_track or _paths.item_count != paths.size():
		var path_index := 0 if new_track else _paths.selected
		_paths.clear()
		for i in paths.size():
			_paths.add_item("道筋 %d" % (i + 1))
		if not paths.is_empty():
			_paths.select(clampi(path_index, 0, paths.size() - 1))
	_hazard.disabled = paths.is_empty()
	var asset_key := [asset, tr.get(SpriteAssets.FIELD), tr.get(SpriteAssets.ORIGIN)]
	if _asset != asset_key or _textures.is_empty():
		_asset = asset_key
		_build_textures(tr, asset)
	var signature := [selected, asset_key, tr.get("frames", []), tr.get("fps", 12), tr.get("playback", "loop")]
	if signature != _signature:
		_signature = signature
		_build_entries(tr)
	_highlight_current(tr)


func _build_textures(tr: Dictionary, asset: String) -> void:
	_textures = []
	if SpriteAssets.has_reference(tr):
		var art := SpriteAssets.read_sheet(tr, _portable_images)
		if not art.has("error"):
			_slice_sheet(art.image, art.frames)
	else:
		_textures = Clips.get_clip(asset).get("frames", [])
	if _textures.is_empty():
		var generator := Playback.new()
		var sheet := generator._boulder_sheet()
		generator.free()
		_slice_sheet(sheet, 8)

	_source.clear()
	for i in _textures.size():
		_source.add_icon_item(_textures[i], "絵 %d" % (i + 1))


func _slice_sheet(sheet: Image, count: int) -> void:
	var atlas := ImageTexture.create_from_image(sheet)
	var width := float(sheet.get_width()) / count
	for i in count:
		var tile := AtlasTexture.new()
		tile.atlas = atlas
		tile.region = Rect2(i * width, 0, width, sheet.get_height())
		_textures.append(tile)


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


func _selected_path(tr: Dictionary) -> Array:
	var paths: Array = tr.get("paths", [])
	return paths[_paths.selected] if _paths.selected >= 0 and _paths.selected < paths.size() else []


func _highlight_current(tr: Dictionary) -> void:
	var pose := Playback.sample_sprite(_selected_path(tr), tool.time, tr, 0.0)
	var index := -1
	if not pose.is_empty():
		index = Playback.frame_at({"fps": tr.get("fps", 12.0), "playback": tr.get("playback", "loop")},
			pose.frame_time, _frames.item_count)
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


# 選んだ道筋の、クリックした絵が最初に現れる時刻に移動する。
func choose_frame(index: int) -> void:
	var tr := _track()
	if tr.is_empty() or index < 0 or index >= _frames.item_count:
		return
	_selected_frame = index
	_frames.select(index)
	_update_buttons()
	var path := _selected_path(tr)
	if path.is_empty():
		return
	if tool.playing:
		tool.toggle_play()
	var fps := maxf(1.0, float(tr.get("fps", 12.0)))
	var start := float(path[0][0])
	if tr.has("playback") or tr.has("frames"):
		tool.seek(start + index / fps)
	else:
		var first := floori(start * fps + 0.000001)
		var cycle := maxi(0, ceili(float(first - index) / _frames.item_count))
		tool.seek(maxf(start, (index + cycle * _frames.item_count) / fps))


func _add_frame_hazard() -> void:
	var tr := _track()
	var path := _selected_path(tr)
	var pose := Playback.sample_sprite(path, tool.time, tr, 0.0)
	if pose.is_empty() or pose.fade <= 0.0:
		tool.editor._message("選んだ道筋で絵が表示されている時刻へ移動してください")
		return
	var cell := Vector2i(floorf(pose.point.x), floorf(pose.point.y))
	if not tool.editor.map.in_bounds(cell):
		tool.editor._message("現在の絵は地図の外にあります")
		return
	var fps := maxf(1.0, float(tr.get("fps", 12.0)))
	var offset := float(tool.time) - float(pose.frame_time)
	var slot := floori(float(pose.frame_time) * fps + 0.000001)
	var start := offset + slot / fps
	var tail := maxf(0.0, float(tr.get("appearance", {}).get("fade", 0.4)))
	var finish := float(path.back()[0]) + tail
	if tr.get("playback", "loop") == "once" and slot >= _frames.item_count - 1:
		start = offset + (_frames.item_count - 1) / fps
	else:
		finish = minf(finish, offset + (slot + 1) / fps)
	var rate: int = tool.battle_tick_rate()
	var first_tick := ceili(maxf(start, float(path[0][0])) * rate - 0.000001)
	var end_tick := ceili(finish * rate - 0.000001)
	if end_tick <= first_tick:
		tool.editor._message("このコマには戦闘の刻みがありません。絵の速度か道筋の長さを調整してください")
		return
	tool.add_frame_hazard(first_tick, end_tick, cell)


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
