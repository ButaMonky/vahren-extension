# 「素材」と「物を作る」で共用する、コマ送り素材の編集窓。
# 画像は同じアトラスを使い、再生位置・時間・区間の下書きをここで持つ。
extends Window

const Timing := preload("res://scripts/map_anim_clip.gd")

var _textures: Array[AtlasTexture] = []
var _times: Array[float] = []
var _tags: Dictionary = {}
var _times_changed := false
var _tags_changed := false
var _tag := ""
var _playing := false
var _clock := 0.0
var _configuring := false
var _active_frame := -1
var _write: Callable
var _duplicate_clip: Callable

var _picture := TextureRect.new()
var _seek := HSlider.new()
var _at := Label.new()
var _play := Button.new()
var _frames := ItemList.new()
var _duration: SpinBox
var _tag_choices := OptionButton.new()
var _tag_name := LineEdit.new()
var _first: SpinBox
var _last: SpinBox
var _status := Label.new()


# art は素材台帳から展開済みの連番またはシート。保存時だけ呼び出し元に変更を渡す。
func setup(id: String, art: Dictionary, writer: Callable, copy_writer: Callable) -> void:
	name = "FrameClipEditor"
	title = "コマ送り素材　%s" % String(art.get("name", id))
	min_size = Vector2i(690, 525)
	transient = true
	exclusive = true
	close_requested.connect(queue_free)
	_write = writer
	_duplicate_clip = copy_writer
	_read_frames(art)
	_build()
	_refresh_tags()
	_set_range()
	set_process(false)


# 素材に元から無い個別時間も、表示上は旧来のFPSから求める。
func _read_frames(art: Dictionary) -> void:
	var image: Image = art._img
	var count := int(art.get("frames", 1))
	var width := image.get_width() / count
	var atlas := ImageTexture.create_from_image(image)
	var seconds := 1.0 / maxf(0.01, float(art.get("fps", 12)))
	var ms: Variant = art.get("durations_ms", [])
	var tags: Variant = art.get("tags", {})
	if tags is Dictionary: _tags = tags.duplicate(true)
	for i in count:
		var texture := AtlasTexture.new()
		texture.atlas = atlas
		texture.region = Rect2(i * width, 0, width, image.get_height())
		texture.filter_clip = true
		_textures.append(texture)
		var duration := seconds
		if ms is Array and i < ms.size() and (ms[i] is int or ms[i] is float) and is_finite(ms[i]):
			duration = maxf(0.001, float(ms[i]) / 1000.0)
		_times.append(duration)


# 区間は両端を含む、素材の中のコマ番号。
static func valid_range(value: Variant, count: int) -> bool:
	if not value is Array or value.size() != 2:
		return false
	for n: Variant in value:
		if not (n is int or n is float) or not is_finite(n) or n != floorf(n):
			return false
	return value[0] >= 0 and value[1] >= value[0] and value[1] < count


func _build() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 14)
	add_child(margin)
	var panel := VBoxContainer.new()
	panel.add_theme_constant_override("separation", 8)
	margin.add_child(panel)

	var well := PanelContainer.new()
	well.custom_minimum_size.y = 142
	well.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(well)
	_picture.name = "FrameClipPreview"
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	well.add_child(_picture)

	var playback := HBoxContainer.new()
	panel.add_child(playback)
	_play.name = "FrameClipPlay"
	_play.text = "▶ 再生"
	_play.pressed.connect(func() -> void: _play_preview(not _playing))
	playback.add_child(_play)
	_seek.name = "FrameClipSeek"
	_seek.step = 1.0
	_seek.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seek.value_changed.connect(_seek_to)
	playback.add_child(_seek)
	_at.custom_minimum_size.x = 154
	playback.add_child(_at)

	_frames.name = "FrameClipFrames"
	_frames.max_columns = 0
	_frames.same_column_width = true
	_frames.fixed_column_width = 92
	_frames.icon_mode = ItemList.ICON_MODE_TOP
	_frames.fixed_icon_size = Vector2i(46, 43)
	_frames.custom_minimum_size.y = 100
	_frames.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_frames.item_selected.connect(_select_frame)
	for i in _textures.size():
		_frames.add_item(_caption(i), _textures[i])
	panel.add_child(_frames)
	var timing := HBoxContainer.new()
	panel.add_child(timing)
	timing.add_child(_label("選んだコマの表示時間"))
	_duration = _spin("FrameClipDuration", 1, 600000)
	_duration.suffix = " ms"
	_duration.value_changed.connect(_duration_changed)
	timing.add_child(_duration)

	var ranges := HBoxContainer.new()
	panel.add_child(ranges)
	ranges.add_child(_label("区間"))
	_tag_choices.name = "FrameClipTags"
	_tag_choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tag_choices.item_selected.connect(_choose_tag)
	ranges.add_child(_tag_choices)
	_tag_name.name = "FrameClipTagName"
	_tag_name.placeholder_text = "区間名"
	_tag_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ranges.add_child(_tag_name)
	_first = _spin("FrameClipFirst", 1, _textures.size())
	_last = _spin("FrameClipLast", 1, _textures.size())
	_last.value = _textures.size()
	ranges.add_child(_first)
	ranges.add_child(_label("〜"))
	ranges.add_child(_last)
	ranges.add_child(_button("FrameClipStoreTag", "区間を記録", _store_tag))
	ranges.add_child(_button("FrameClipRemoveTag", "区間を消す", _remove_tag))

	_status.name = "FrameClipStatus"
	_status.text = "共有素材の時間と区間を編集します。別の動きにするには複製して保存します。"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(_status)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	panel.add_child(actions)
	actions.add_child(_button("FrameClipCancel", "取り消す", queue_free))
	actions.add_child(_button("FrameClipSaveCopy", "複製して保存", _save.bind(true)))
	actions.add_child(_button("FrameClipSave", "共有素材に保存", _save.bind(false)))


func _label(value: String) -> Label:
	var label := Label.new()
	label.text = value
	return label


func _button(id: String, label: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.text = label
	button.pressed.connect(action)
	return button


func _spin(id: String, minimum: int, maximum: int) -> SpinBox:
	var spin := SpinBox.new()
	spin.name = id
	spin.min_value = minimum
	spin.max_value = maximum
	spin.step = 1
	return spin


func _caption(i: int) -> String:
	return "%d　%.0f ms" % [i + 1, _times[i] * 1000.0]


func _frame_start(index: int) -> float:
	var milliseconds := 0.0
	for i in index:
		milliseconds += _times[i] * 1000.0
	return milliseconds


func _bounds() -> Vector2i:
	if _tag != "" and valid_range(_tags.get(_tag), _times.size()):
		var r: Array = _tags[_tag]
		return Vector2i(int(r[0]), int(r[1]))
	return Vector2i(0, _times.size() - 1)


func _set_range() -> void:
	var bounds := _bounds()
	_configuring = true
	_seek.min_value = _frame_start(bounds.x)
	_seek.max_value = _frame_start(bounds.y + 1)
	_seek.set_value_no_signal(clampf(_clock, _seek.min_value, _seek.max_value))
	_configuring = false
	_clock = _seek.value
	_show_time()


# 手で再生位置を動かしたときは、その入力で絵を確定する。
func _seek_to(value: float) -> void:
	if _configuring: return
	_play_preview(false)
	_clock = value
	_show_time()


func _show_time() -> void:
	var index := Timing.frame_at({"times": _times, "tags": _tags},
		(_clock - _seek.min_value) / 1000.0, false, _tag)
	_at.text = "%.3f / %.3f 秒" % [_clock / 1000.0, _seek.max_value / 1000.0]
	if index == _active_frame: return
	_active_frame = index
	_picture.texture = _textures[index]
	_frames.select(index)
	_frames.ensure_current_is_visible()
	_duration.set_value_no_signal(roundf(_times[index] * 1000.0))


func _select_frame(index: int) -> void:
	var bounds := _bounds()
	if index < bounds.x or index > bounds.y:
		_tag_choices.select(0)
		_tag = ""
		_set_range()
	_seek_to(_frame_start(index) + minf(1.0, _times[index] * 500.0))
	_seek.set_value_no_signal(_clock)


func _duration_changed(value: float) -> void:
	if _active_frame < 0: return
	var index := _active_frame
	_times[index] = value / 1000.0
	_times_changed = true
	_frames.set_item_text(index, _caption(index))
	_clock = _frame_start(index)
	_set_range()
	_select_frame(index)


func _refresh_tags(selected := "") -> void:
	_tag_choices.clear()
	_tag_choices.add_item("全コマ")
	_tag_choices.set_item_metadata(0, "")
	_tag_choices.select(0)
	var names: Array = _tags.keys()
	names.sort()
	for tag: String in names:
		if not valid_range(_tags[tag], _times.size()): continue
		var index := _tag_choices.item_count
		_tag_choices.add_item(tag)
		_tag_choices.set_item_metadata(index, tag)
		if tag == selected: _tag_choices.select(index)


func _choose_tag(index: int) -> void:
	_tag = _tag_choices.get_item_metadata(index)
	_play_preview(false)
	var bounds := _bounds()
	_tag_name.text = _tag
	_first.value = bounds.x + 1
	_last.value = bounds.y + 1
	_clock = _frame_start(bounds.x)
	_set_range()


func _store_tag() -> void:
	var tag := _tag_name.text.strip_edges()
	var interval := [int(_first.value) - 1, int(_last.value) - 1]
	if tag.is_empty() or not valid_range(interval, _times.size()):
		_status.text = "区間の名前と、先頭から末尾の順にコマを指定してください"
		return
	if tag != _tag and _tags.has(tag):
		_status.text = "上書きする区間を一覧で選んでください"
		return
	if _tag != "" and _tag != tag:
		_tags.erase(_tag)
		_tag = tag
	_tags[tag] = interval
	_tags_changed = true
	_refresh_tags(_tag)
	_set_range()
	_status.text = "「%s」を下書きに記録しました" % tag


func _remove_tag() -> void:
	if _tag.is_empty(): return
	_tags.erase(_tag)
	_tags_changed = true
	_refresh_tags()
	_choose_tag(0)
	_status.text = "区間を下書きから外しました"


func _play_preview(enabled: bool) -> void:
	_playing = enabled
	_play.text = "■ 停止" if enabled else "▶ 再生"
	set_process(enabled)


func _process(delta: float) -> void:
	var span := _seek.max_value - _seek.min_value
	if span <= 0.0: return
	_clock = _seek.min_value + fposmod(_clock - _seek.min_value + 1000.0 * delta, span)
	_seek.set_value_no_signal(_clock)
	_show_time()


func _save(as_copy: bool) -> void:
	var changes := {}
	if _times_changed:
		changes.durations_ms = _times.map(func(t: float) -> float: return t * 1000.0)
	if _tags_changed: changes.tags = _tags.duplicate(true)
	var writer := _duplicate_clip if as_copy else _write
	var problem: String = writer.call(changes)
	if problem.is_empty():
		queue_free()
	else:
		_status.text = problem