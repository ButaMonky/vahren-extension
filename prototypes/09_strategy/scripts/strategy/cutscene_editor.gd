# 演出のプレビューと時刻・項目ごとのキーを編集する。
extends VBoxContainer

signal edited

const Cuts := preload("cutscene_sample.gd")
const Composition := preload("cutscene_composition.gd")
const Canvas := preload("cutscene_canvas.gd")
const Waveform := preload("cutscene_waveform.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const Ease := preload("res://scripts/editor/motion_ease_editor.gd")
const PROPS := {"x":"横位置", "y":"縦位置", "zoom":"拡大", "opacity":"不透明度", "scale":"大きさ",
	"rotation":"角度", "size":"粒の直径（px）", "text":"文字", "color":"色", "clip":"動作", "facing":"向き", "expression":"表情", "mouth":"口の形", "volume":"音量", "strength":"白黒の強さ（%）", "silhouette":"影絵の強さ（%）"}

var shot := {}
var time := 0.0
var selected := -1
var channel := ""
var selected_key := -1
var _playing := false
var _settings_open := false
var _canvas: Control
var _timeline: Timeline
var _fields: VBoxContainer
var _clock_label: Label
var _play: Button
var _kinds: OptionButton
var _display := 0
var _track_picker: OptionButton
var _timeline_scroll: ScrollContainer
var _frame_table: Tree
var _project := {}
var _origin := {}
var _composition_choices: Array[Dictionary] = []
var _composition_labels := {}
var _composition_status: Label


class Timeline extends Control:
	const LABELS := 160.0
	const HEADER := 28.0
	const ROW := 24.0
	const WAVE_BUDGET_USEC := 1600
	var workbench
	var dragging := false
	var _waveforms := {}
	var _wave_lines := {}

	# 同じ素材を使う複数の帯は解析を共有する。押した再生位置は解析に影響しない。
	func sync_waveforms(tracks: Array) -> void:
		var next := {}
		var pending := false
		for track: Dictionary in tracks:
			if track.kind != "audio":
				continue
			var source := String(track.get("source", ""))
			if not next.has(source):
				var wave: Waveform = _waveforms.get(source)
				if wave == null:
					var path := "" if source.is_empty() else Rig.image_path(Canvas.SOURCE_BASE, source)
					wave = Waveform.new(path)
				next[source] = wave
				pending = pending or not wave.done
		_waveforms = next
		_wave_lines.clear()
		set_process(pending)

	# 帯の素材から、現在共有している解析を取り出す。
	func _audio_waveform(track: Dictionary) -> Waveform:
		return _waveforms.get(String(track.get("source", "")))

	# 1フレームの読み込み時間を抑え、長い音声でも編集操作を受け付ける。
	func _process(_delta: float) -> void:
		var until := Time.get_ticks_usec() + WAVE_BUDGET_USEC
		for wave: Waveform in _waveforms.values():
			if wave.done:
				continue
			var before := wave.analyzed
			while not wave.done and Time.get_ticks_usec() < until:
				wave.advance()
			if wave.done or wave.analyzed != before:
				queue_redraw()
			if not wave.done:
				return
		set_process(false)

	func time_at(x: float) -> float:
		return clampf((x - LABELS) / maxf(1.0, size.x - LABELS - 12), 0, 1) * float(workbench.shot.duration)

	func pixel(at: float) -> float:
		return LABELS + (size.x - LABELS - 12) * at / maxf(0.01, workbench.shot.duration)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				var i := floori((event.position.y - HEADER) / ROW)
				if workbench._display == 1:
					var props: Array = workbench._current_channels()
					if i >= 0 and i < props.size():
						workbench._pick_timeline_key(props[i], time_at(event.position.x), event.position.x >= LABELS)
				elif i >= 0 and i < workbench.shot.tracks.size():
					workbench.select_track(i)
				dragging = event.position.x >= LABELS
			if dragging:
				workbench.seek(time_at(event.position.x))
			if not event.pressed:
				dragging = false
			accept_event()
		elif event is InputEventMouseMotion and dragging:
			workbench.seek(time_at(event.position.x))
			accept_event()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#19212b"))
		if workbench.shot.is_empty():
			return
		var font := get_theme_default_font()
		var length: float = workbench.shot.duration
		for division in 9:
			var seconds := length * float(division) / 8
			var x := pixel(seconds)
			draw_line(Vector2(x, 22), Vector2(x, size.y), Color("#354350"))
			if division < 8:
				draw_string(font, Vector2(x + 3, 18), "%.2f" % seconds, 0, -1, 14, Color("#bbcad6"))
		if workbench._display == 1:
			var track: Dictionary = workbench._current()
			if not track.is_empty():
				_draw_channels(font, track)
		else:
			_draw_bands(font)
		draw_line(Vector2(pixel(workbench.time), 0), Vector2(pixel(workbench.time), size.y), Color("#ffbb6e"), 2.0)

	func _draw_bands(font: Font) -> void:
		for i in workbench.shot.tracks.size():
			var track: Dictionary = workbench.shot.tracks[i]
			var top: float = HEADER + i * ROW
			var shade := Color("#253948") if i == workbench.selected else Color("#202a35")
			draw_rect(Rect2(0, top, size.x, ROW - 1), shade)
			var ink := Color("#9adcc7") if i == workbench.selected else Color("#5d9f9b")
			var band := Rect2(pixel(track.start), top + 3, maxf(2, pixel(track.end) - pixel(track.start)), ROW - 7)
			if track.kind == "audio":
				_draw_audio_band(font, track, band, ink)
			else:
				draw_rect(band, Color(ink, 0.55))
			draw_string(font, Vector2(10, top + 17), Cuts.KINDS[track.kind] + " · " + workbench.track_title(track), 0, 140, 14, Color.WHITE)
			if i == workbench.selected:
				for pair: Array in track.get("keys", {}).get(workbench.channel, []):
					var x := pixel(float(track.start) + float(pair[0]))
					draw_circle(Vector2(x, top + 11), 3, ink)

	# 濃い帯は音声が届く範囲。素材が先に終わった場合は残りを薄くする。
	func _draw_audio_band(font: Font, track: Dictionary, band: Rect2, ink: Color) -> void:
		draw_rect(band, Color(ink, 0.20))
		var wave := _audio_waveform(track)
		if wave == null:
			return
		var visible_time := minf(wave.seconds, float(track.end) - float(track.start))
		var analyzed_time := minf(visible_time, wave.analyzed)
		var right := pixel(float(track.start) + analyzed_time)
		if not wave.message.is_empty():
			var note_end := pixel(float(track.start) + visible_time) if wave.seconds > 0.0 else band.end.x
			if note_end - right > 12.0:
				draw_string(font, Vector2(right + 5, band.position.y + 13), wave.message,
					HORIZONTAL_ALIGNMENT_LEFT, note_end - right - 10, 12, Color("#d2e2e9"))
		var audio_rect := Rect2(band.position, Vector2(right - band.position.x, band.size.y))
		if audio_rect.size.x < 1.0:
			return
		draw_rect(audio_rect, Color(ink, 0.53))
		var middle := audio_rect.get_center().y
		draw_line(Vector2(audio_rect.position.x, middle), Vector2(right, middle), Color("#a5cfc9"))
		var fraction := analyzed_time / wave.seconds
		var saved: Dictionary = _wave_lines.get(track.id, {})
		if saved.get("rect") != audio_rect or saved.get("fraction") != fraction:
			saved = {"rect": audio_rect, "fraction": fraction,
				"lines": _audio_lines(wave.peaks, audio_rect, fraction)}
			_wave_lines[track.id] = saved
		if not saved.lines.is_empty():
			draw_multiline(saved.lines, Color("#c5fff0"), 1.0)

	# 縮小時に短いピークを捨てないよう、画面上の同じ列に来る山は最大値を使う。
	func _audio_lines(peaks: PackedFloat32Array, bounds: Rect2, fraction: float) -> PackedVector2Array:
		var visible_bins := fraction * peaks.size()
		var columns := clampi(floori(bounds.size.x), 1, peaks.size())
		var compressed := PackedFloat32Array()
		compressed.resize(columns)
		for i in mini(peaks.size(), ceili(visible_bins)):
			var column := mini(columns - 1, floori(i * columns / visible_bins))
			compressed[column] = maxf(compressed[column], peaks[i])
		var middle := bounds.get_center().y
		var max_height := bounds.size.y * 0.45
		var result := PackedVector2Array()
		for i in columns:
			var height := compressed[i] * max_height
			if height < 0.5:
				continue
			var x := bounds.position.x + (i + 0.5) * bounds.size.x / columns
			result.append(Vector2(x, middle - height))
			result.append(Vector2(x, middle + height))
		return result

	func _draw_channels(font: Font, track: Dictionary) -> void:
		var i := 0
		for prop: String in workbench._current_channels():
			var top := HEADER + i * ROW
			var active: bool = workbench.channel == prop
			var shade := Color("#253948") if active else Color("#202a35")
			draw_rect(Rect2(0, top, size.x, ROW - 1), shade)
			draw_line(Vector2(pixel(track.start), top + 11), Vector2(pixel(track.end), top + 11), Color("#597489"))
			draw_string(font, Vector2(10, top + 17), PROPS[prop], 0, 140, 14, Color.WHITE)
			var keys: Array = track.get("keys", {}).get(prop, [])
			for j in keys.size():
				var position := Vector2(pixel(float(track.start) + float(keys[j][0])), top + 11)
				var ink := Color("#ffbb6e") if active and j == workbench.selected_key else Color("#9adcc7")
				draw_circle(position, 4, ink)
			i += 1


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var bar := HBoxContainer.new()
	add_child(bar)
	_play = _button(bar, "再生", _toggle)
	_button(bar, "最初へ", seek.bind(0.0))
	_clock_label = Label.new()
	bar.add_child(_clock_label)
	_kinds = OptionButton.new()
	_kinds.name = "StoryTrackKind"
	for kind: String in Cuts.KINDS:
		_kinds.add_item(Cuts.KINDS[kind])
		_kinds.set_item_metadata(_kinds.item_count - 1, kind)
	bar.add_child(_kinds)
	_button(bar, "トラックを足す", func(): add_track(String(_kinds.get_selected_metadata()))).name = "StoryTrackAdd"
	_composition_status = Label.new()
	_composition_status.name = "StoryCompositionStatus"
	_composition_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_composition_status.hide()
	add_child(_composition_status)
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)
	_canvas = Canvas.new()
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.custom_minimum_size = Vector2(460, 255)
	split.add_child(_canvas)
	var inspector := ScrollContainer.new()
	inspector.custom_minimum_size.x = 330
	inspector.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(inspector)
	_fields = VBoxContainer.new()
	_fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspector.add_child(_fields)
	var views := HBoxContainer.new()
	add_child(views)
	var pick := OptionButton.new()
	pick.name = "StoryTimelineDisplay"
	for title: String in ["帯", "項目のキー", "コマ表"]:
		pick.add_item(title)
	pick.item_selected.connect(_select_display)
	views.add_child(pick)
	_track_picker = OptionButton.new()
	_track_picker.fit_to_longest_item = false
	_track_picker.custom_minimum_size.x = 220
	_track_picker.item_selected.connect(select_track)
	views.add_child(_track_picker)
	_track_picker.hide()
	_timeline_scroll = ScrollContainer.new()
	_timeline_scroll.custom_minimum_size.y = 175
	_timeline_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_timeline_scroll)
	_timeline = Timeline.new()
	_timeline.workbench = self
	_timeline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_timeline.custom_minimum_size.y = 175
	_timeline_scroll.add_child(_timeline)
	_frame_table = Tree.new()
	_frame_table.columns = 4
	_frame_table.column_titles_visible = true
	_frame_table.hide_root = true
	_frame_table.custom_minimum_size.y = 175
	var titles := ["時刻（秒）", "項目", "値", "次への変わり方"]
	for i in titles.size():
		_frame_table.set_column_title(i, titles[i])
	_frame_table.item_selected.connect(_select_frame_row)
	add_child(_frame_table)
	_frame_table.hide()
	set_process(false)
	visibility_changed.connect(func():
		if not is_visible_in_tree(): pause())


func edit_shot(value: Dictionary, project_data: Dictionary = {}, event_id := "", node_id := "") -> void:
	shot = value
	_project = project_data
	_origin = {"event": event_id, "node": node_id} if not event_id.is_empty() and not node_id.is_empty() else {}
	_composition_choices.clear()
	if not _origin.is_empty():
		_composition_choices = Composition.choices(_project)
	_composition_labels.clear()
	for candidate: Dictionary in _composition_choices:
		_composition_labels[[candidate.event, candidate.node]] = candidate.label
	_playing = false
	set_process(false)
	_play.text = "再生"
	_canvas.present(_resolved_preview())
	_update_kind_choice()
	select_track(0 if not shot.tracks.is_empty() else -1)
	seek(0.0)


func seek(seconds: float) -> void:
	time = clampf(seconds, 0, float(shot.get("duration", 0)))
	_clock_label.text = "%.2f / %.2f 秒" % [time, shot.get("duration", 0)]
	_canvas.seek(time, _playing)
	_timeline.queue_redraw()


func pause() -> void:
	if _playing:
		_toggle()


func _toggle() -> void:
	_playing = not _playing
	if _playing and time >= shot.duration:
		time = 0.0
	_play.text = "一時停止" if _playing else "再生"
	set_process(_playing)
	seek(time)


func _process(delta: float) -> void:
	if time + delta >= shot.duration:
		_toggle()
		seek(shot.duration)
	else:
		seek(time + delta)


func add_track(kind: String) -> void:
	if not Cuts.KINDS.has(kind):
		return
	if kind == Cuts.COMPOSITION:
		_choose_composition()
		return
	if kind == Cuts.REGION_GRAYSCALE and _has_grayscale():
		return
	var track := {"id": _id(kind), "kind": kind, "start": 0.0, "end": shot.duration,
		"source": "", "properties": {}, "keys": {}}
	if kind == Cuts.REGION_GRAYSCALE:
		track.region = Cuts.GRAYSCALE_DEFAULT_RECT.duplicate()
		track.enabled = true
	elif kind == Cuts.PARTICLE:
		track.emitter = Cuts.EMITTER_DEFAULT.duplicate()
	shot.tracks.append(track)
	_update_kind_choice()
	_settings_open = true
	select_track(shot.tracks.size() - 1)
	_changed()


# 画面の読み取り順を一意にするため、一つの場面につき一つに絞る。
func _has_grayscale() -> bool:
	return shot.tracks.any(func(track: Dictionary) -> bool: return track.kind == Cuts.REGION_GRAYSCALE)


# 追加済みなら種類の一覧でその項目を無効にする。
func _update_kind_choice() -> void:
	for i in _kinds.item_count:
		if _kinds.get_item_metadata(i) == Cuts.REGION_GRAYSCALE:
			var used := _has_grayscale()
			_kinds.set_item_disabled(i, used)
			_kinds.get_popup().set_item_tooltip(i, "一つの場面に一つまで")
			if used and _kinds.selected == i:
				_kinds.select(0)
		elif _kinds.get_item_metadata(i) == Cuts.COMPOSITION:
			var can_choose := not _available_compositions().is_empty()
			_kinds.set_item_disabled(i, not can_choose)
			_kinds.get_popup().set_item_tooltip(i, "同じ作品にある別の演出を選びます。")
			if not can_choose and _kinds.selected == i:
				_kinds.select(0)


func _id(prefix: String) -> String:
	var n := 1
	var ids: Array = shot.tracks.map(func(track: Dictionary): return track.id)
	while ("%s_%d" % [prefix, n]) in ids:
		n += 1
	return "%s_%d" % [prefix, n]


func select_track(i: int) -> void:
	selected = i
	selected_key = -1
	channel = Cuts.CHANNELS[shot.tracks[i].kind].keys()[0] if i >= 0 else ""
	_rebuild()
	_sync_timeline()


func _select_display(value: int) -> void:
	_display = value
	_track_picker.visible = value != 0
	_timeline_scroll.visible = value != 2
	_frame_table.visible = value == 2
	_sync_timeline()


func _sync_timeline() -> void:
	var rows: int = _current_channels().size() if _display == 1 else shot.get("tracks", []).size()
	_timeline.custom_minimum_size.y = maxf(175, Timeline.HEADER + Timeline.ROW * rows)
	_timeline.sync_waveforms(shot.get("tracks", []))
	_timeline.queue_redraw()
	if _display == 0:
		return
	_track_picker.clear()
	for track: Dictionary in shot.get("tracks", []):
		_track_picker.add_item(Cuts.KINDS[track.kind] + " · " + track_title(track))
	_track_picker.select(selected)
	if _display == 2:
		_rebuild_frame_table()


func _current_channels() -> Array:
	var track := _current()
	return [] if track.is_empty() else Cuts.CHANNELS[track.kind].keys()


func _pick_timeline_key(prop: String, seconds: float, over_time: bool) -> void:
	var track := _current()
	channel = prop
	selected_key = -1
	if over_time:
		var keys: Array = track.get("keys", {}).get(prop, [])
		for i in keys.size():
			var at := float(track.start) + float(keys[i][0])
			if absf(_timeline.pixel(at) - _timeline.pixel(seconds)) < 6.0:
				selected_key = i
				break
	_rebuild()
	_timeline.queue_redraw()


func _rebuild_frame_table() -> void:
	_frame_table.clear()
	var root := _frame_table.create_item()
	var track := _current()
	var entries: Array = []
	var key_map: Dictionary = track.get("keys", {})
	for prop: String in _current_channels():
		var keys: Array = key_map.get(prop, [])
		for i in keys.size():
			entries.append([float(track.start) + float(keys[i][0]), prop, i])
	entries.sort_custom(func(a: Array, b: Array): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	for entry: Array in entries:
		var item := _frame_table.create_item(root)
		var key: Array = key_map[entry[1]][entry[2]]
		item.set_text(0, "%.3f" % entry[0])
		item.set_text(1, PROPS[entry[1]])
		item.set_text(2, str(key[1]))
		item.set_text(3, String({"linear":"等速", "in":"加速", "out":"減速", "inout":"加速減速",
			"step":"瞬時", "curve":"ベジェ"}.get(key[2] if key.size() > 2 else "linear", "")))
		item.set_metadata(0, entry)
		if channel == entry[1] and selected_key == entry[2]:
			item.select(0)


func _select_frame_row() -> void:
	var item := _frame_table.get_selected()
	if item == null:
		return
	var entry: Array = item.get_metadata(0)
	channel = entry[1]
	selected_key = entry[2]
	seek(entry[0])
	_rebuild()


func _current() -> Dictionary:
	return shot.tracks[selected] if selected >= 0 and selected < shot.tracks.size() else {}


func _rebuild() -> void:
	for c in _fields.get_children():
		_fields.remove_child(c)
		c.queue_free()
	var track := _current()
	if track.is_empty():
		_length_field()
		return
	_label(Cuts.KINDS[track.kind] + "　" + track_title(track))
	_button(_fields, ("▾" if _settings_open else "▸") + " 素材と時間", func():
		_settings_open = not _settings_open
		_rebuild())
	if _settings_open:
		_track_settings(track)
	var names := {}
	var schema: Dictionary = Cuts.CHANNELS[track.kind]
	for id: String in schema:
		names[id] = PROPS[id]
	_pick("項目", names, channel, func(id: String):
		channel = id
		selected_key = -1
		_rebuild()
		_timeline.queue_redraw())
	# 古い帯では設定が省略される。実際に入力したときだけ帯に書き戻す。
	var properties: Dictionary = track.get("properties", {})
	var base = properties.get(channel, schema[channel])
	_value("キーがない場合の値", base, func(v: Variant):
		properties[channel] = v
		track.properties = properties
		_changed())
	var keys: Array = track.get("keys", {}).get(channel, [])
	var available := {}
	for i in keys.size():
		available[str(i)] = "%.2f 秒　%s" % [track.start + float(keys[i][0]), str(keys[i][1])]
	var key_picker := _pick("キー", available, str(selected_key), func(id: String):
		selected_key = int(id)
		seek(track.start + float(keys[selected_key][0]))
		_rebuild())
	_button(_fields, "再生位置にキーを足す", _insert_keys.bind([channel]))
	_button(_fields, "全項目にキーを足す", _insert_keys.bind(schema.keys()))
	if selected_key >= 0 and selected_key < keys.size():
		var key: Array = keys[selected_key]
		var first: float = float(keys[selected_key - 1][0]) + 0.01 if selected_key > 0 else 0.0
		var last: float = float(keys[selected_key + 1][0]) - 0.01 if selected_key + 1 < keys.size() else track.end - track.start
		if first <= last:
			_number("キーの時刻（秒）", key[0] + track.start, first + track.start, last + track.start, func(v: float):
				key[0] = clampf(v - track.start, first, last)
				seek(v)
				_changed())
		_value("キーの値", key[1], func(v: Variant):
			key[1] = v
			if channel in ["strength", "silhouette"]:
				key_picker.set_item_text(selected_key, "%.2f 秒　%.2f%%" % [track.start + float(key[0]), v])
			_changed())
		if not base is String or channel == "color":
			var ease := Ease.new()
			_fields.add_child(ease)
			ease.set_segment(String(key[2]) if key.size() > 2 else "linear", key[3] if key.size() > 3 else [])
			ease.changed.connect(func(kind: String, handles: Array):
				key.resize(4 if kind == "curve" else 3)
				key[2] = kind
				if kind == "curve":
					key[3] = handles
				_changed())
		_button(_fields, "このキーを消す", func():
			keys.remove_at(selected_key)
			selected_key = -1
			_rebuild()
			_changed())
	_button(_fields, "このトラックを外す", func():
		shot.tracks.remove_at(selected)
		_update_kind_choice()
		select_track(mini(selected, shot.tracks.size() - 1))
		_changed())


func _insert_keys(props: Array) -> void:
	var track := _current()
	var schema: Dictionary = Cuts.CHANNELS[track.kind]
	var length := float(track.end) - float(track.start)
	var t := minf(snappedf(clampf(time - float(track.start), 0.0, length), 0.001), length)
	var key_map: Dictionary = track.get("keys", {})
	var properties: Dictionary = track.get("properties", {})
	for prop: String in props:
		var keys: Array = key_map.get(prop, [])
		var index := -1
		for i in keys.size():
			if is_equal_approx(float(keys[i][0]), t):
				index = i
				break
		if index == -1:
			var value = properties.get(prop, schema[prop])
			var discrete: bool = value is String and prop != "color"
			if not keys.is_empty():
				if discrete:
					var previous := Cuts.step_key(keys, t)
					if not previous.is_empty():
						value = previous[1]
				else:
					value = Cuts.Keyframes.sample(keys, t)
					if value is Color:
						value = "#" + value.to_html()
			var key := [t, value, "step" if discrete else "linear"]
			keys.append(key)
			keys.sort_custom(func(a: Array, b: Array): return a[0] < b[0])
			key_map[prop] = keys
			track.keys = key_map
			index = keys.find(key)
		if prop == channel:
			selected_key = index
	_rebuild()
	_changed()


func _length_field() -> void:
	_number("演出の長さ", shot.duration, 0.1, 600.0, func(v: float):
		var required: float = 0.1
		for row: Dictionary in shot.tracks:
			required = maxf(required, row.end)
		shot.duration = maxf(required, v)
		_changed())


func _track_settings(track: Dictionary) -> void:
	_length_field()
	_text("トラック名", String(track.get("title", "" if track.kind == Cuts.COMPOSITION else track.id)), func(v: String):
		track.title = v
		_changed())
	var required := 0.01
	for list: Array in track.get("keys", {}).values():
		if not list.is_empty():
			required = maxf(required, float(list.back()[0]))
	_number("開始（秒）", track.start, 0, float(track.end) - required, func(v: float):
		track.start = minf(v, track.end - required)
		_changed())
	_number("終了（秒）", track.end, float(track.start) + required, shot.duration, func(v: float):
		track.end = maxf(v, track.start + required)
		_changed())
	if track.kind in ["background", "portrait", "audio"]:
		_text("素材ファイル", String(track.get("source", "")), func(v: String):
			track.source = v
			_changed())
		_button(_fields, "素材を選ぶ…", _choose_asset.bind(track))
	if track.kind == "audio":
		_label("PCM 8/16ビット WAV は帯に波形を表示します。OGG・MP3 は再生できます。")
	if track.kind == "portrait":
		_portrait_frame_settings(track)
	elif track.kind == Cuts.REGION_GRAYSCALE:
		_grayscale_settings(track)
	elif track.kind == Cuts.PARTICLE:
		_particle_settings(track.emitter)
	elif track.kind == Cuts.COMPOSITION:
		_composition_settings(track)


# 粒の発生から消えるまでの設定は、時刻ごとの色や発生位置とは別の欄に置く。
func _particle_settings(emitter: Dictionary) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	_fields.add_child(grid)
	for id: String in Cuts.EMITTER_FIELDS:
		var spec: Array = Cuts.EMITTER_FIELDS[id]
		var label := Label.new()
		label.text = spec[0]
		grid.add_child(label)
		var field := SpinBox.new()
		field.name = "ParticleEmitter_" + id
		field.min_value = spec[1]
		field.max_value = spec[2]
		field.step = spec[3]
		field.value = emitter[id]
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		field.value_changed.connect(_set_emitter.bind(emitter, id))
		grid.add_child(field)


# 速さや向きが変わったら、今の再生位置の粒をすぐに作り直す。
func _set_emitter(value: float, emitter: Dictionary, id: String) -> void:
	emitter[id] = value
	_changed()


# 立ち絵の枠はカメラや立ち絵と別に、演出画面の座標で指定する。
func _portrait_frame_settings(track: Dictionary) -> void:
	var frame: Dictionary = track.get("frame", Cuts.PORTRAIT_FRAME_DEFAULT.duplicate())
	var grid := _stage_rect_inputs(frame, "PortraitFrame")
	grid.visible = frame.mode != "none"
	var mode := _pick("立ち絵の枠", Cuts.PORTRAIT_FRAME_MODES, frame.mode, func(id: String):
		frame.mode = id
		track.frame = frame
		grid.visible = id != "none"
		_changed())
	mode.name = "PortraitFrameMode"
	mode.tooltip_text = "「上にはみ出す」は、左右と下を枠で切り、上辺を立ち絵で覆います。"
	_fields.add_child(grid)


# 範囲を残したまま、この効果だけを切り替えられる。
func _grayscale_settings(track: Dictionary) -> void:
	var enabled := CheckButton.new()
	enabled.name = "GrayscaleEnabled"
	enabled.text = "白黒にする"
	enabled.button_pressed = track.get("enabled", true)
	enabled.toggled.connect(func(value: bool):
		track.enabled = value
		_changed())
	_fields.add_child(enabled)
	_fields.add_child(_stage_rect_inputs(track.region, "Grayscale"))


# 立ち絵の枠と白黒の範囲で、画面の位置と大きさの入力をそろえる。
func _stage_rect_inputs(region: Dictionary, prefix: String) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	var fields := {"x": ["横位置", "X"], "y": ["縦位置", "Y"], "width": ["幅", "Width"], "height": ["高さ", "Height"]}
	for key: String in fields:
		var label := Label.new()
		label.text = fields[key][0]
		grid.add_child(label)
		var field := SpinBox.new()
		field.name = prefix + fields[key][1]
		field.tooltip_text = "演出画面（1920 × 1080）の左上を基準にしたピクセル数"
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bounds: Vector2 = Cuts.STAGE_RECT_LIMITS[key]
		field.min_value = bounds.x
		field.max_value = bounds.y
		field.step = 1.0
		field.value = region[key]
		field.value_changed.connect(func(value: float):
			region[key] = value
			_changed())
		grid.add_child(field)
	return grid


# 場面名の変更が参照にも見えるよう、トラック名の既定値は保存しない。
func track_title(track: Dictionary) -> String:
	var title := String(track.get("title", ""))
	if not title.is_empty():
		return title
	return _composition_label(track) if track.kind == Cuts.COMPOSITION else track.id


func _composition_label(track: Dictionary) -> String:
	var reference: Variant = track.get("shot_ref")
	if reference is Dictionary:
		var event_id := String(reference.get("event", ""))
		var node_id := String(reference.get("node", ""))
		return _composition_labels.get([event_id, node_id], "見つからない場面（%s ／ %s）" % [event_id, node_id])
	return "取り込んだ演出" if track.has("shot") else "参照先なし"


func _available_compositions() -> Array[Dictionary]:
	return _composition_choices.filter(func(choice: Dictionary) -> bool:
		return choice.event != _origin.get("event") or choice.node != _origin.get("node"))


func _composition_settings(track: Dictionary) -> void:
	if track.has("shot_ref"):
		_label("参照する演出　" + _composition_label(track)).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_button(_fields, "参照先を選び直す…", _choose_composition.bind(track)).name = "StoryCompositionChange"
	elif track.has("shot"):
		_label("戦闘へ取り込んだ演出です。元の場面を編集しても、この内容は変わりません。").autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		_button(_fields, "参照先を選ぶ…", _choose_composition.bind(track)).name = "StoryCompositionChange"
	var source_in := _number("元の演出の何秒から使うか", float(track.get("source_in", 0.0)), 0.0, 600.0, func(v: float):
		track.source_in = v
		_changed())
	source_in.name = "StoryCompositionSourceIn"
	source_in.suffix = "秒"


# 参照先を決めるまで、現在の演出にはトラックを増やさない。
func _choose_composition(track: Dictionary = {}) -> void:
	var choices := _available_compositions()
	if choices.is_empty():
		_show_composition_problem("この場面とは別に、同じ作品へ演出の場面を作ってください。")
		return
	pause()
	var dialog := ConfirmationDialog.new()
	dialog.title = "参照する演出を選ぶ"
	dialog.ok_button_text = "この演出を使う"
	dialog.dialog_hide_on_ok = false
	var panel := VBoxContainer.new()
	panel.custom_minimum_size.x = 460.0
	dialog.add_child(panel)
	var picker := OptionButton.new()
	picker.name = "StoryCompositionChoice"
	picker.fit_to_longest_item = false
	picker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	panel.add_child(picker)
	var notice := Label.new()
	notice.name = "StoryCompositionChoiceProblem"
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(notice)
	for choice: Dictionary in choices:
		picker.add_item(choice.label)
		var index := picker.item_count - 1
		var reference := {"event": choice.event, "node": choice.node}
		picker.set_item_metadata(index, reference)
		if track.get("shot_ref", {}) == reference:
			picker.select(index)
	picker.item_selected.connect(func(_index: int): notice.text = "")
	var accept := dialog.get_ok_button()
	accept.name = "StoryCompositionAdd"
	dialog.confirmed.connect(func():
		var reference: Dictionary = picker.get_selected_metadata()
		var problem := _check_composition(reference, track)
		if not problem.is_empty():
			notice.text = problem
			return
		_set_composition(reference, float(choices[picker.selected].duration), track)
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()


# 健全な台本では合計も検査し、壊れた草稿は参照を一つずつ直せる。
func _check_composition(reference: Dictionary, track: Dictionary = {}) -> String:
	var end := minf(1.0, float(shot.duration))
	var candidate := {"id": _id(Cuts.COMPOSITION), "kind": Cuts.COMPOSITION, "start": 0.0, "end": end}
	if not track.is_empty():
		candidate = track.duplicate()
		candidate.erase("shot")
	candidate["shot_ref"] = reference
	var trial := {"duration": shot.duration, "tracks": [candidate]}
	if Composition.resolve(shot, _project, _origin).problem.is_empty():
		trial.tracks = shot.tracks.duplicate()
		if track.is_empty():
			trial.tracks.append(candidate)
		else:
			trial.tracks[shot.tracks.find(track)] = candidate
	return Composition.resolve(trial, _project, _origin).problem


func _set_composition(reference: Dictionary, length: float, track: Dictionary) -> void:
	if track.is_empty():
		var start := clampf(time, 0.0, maxf(0.0, float(shot.duration) - minf(length, 0.01)))
		track = {"id": _id(Cuts.COMPOSITION), "kind": Cuts.COMPOSITION, "start": start,
			"end": minf(float(shot.duration), start + length), "source_in": 0.0}
		shot.tracks.append(track)
	track["shot_ref"] = reference
	_settings_open = true
	select_track(shot.tracks.find(track))
	_changed()


# 未解決でも元の帯を編集できるように、下見に限り参照の帯を外す。
func _resolved_preview() -> Dictionary:
	if not shot.tracks.any(func(track: Dictionary) -> bool: return track.kind == Cuts.COMPOSITION):
		_show_composition_problem("")
		return shot
	var compiled := Composition.resolve(shot, _project, _origin)
	_show_composition_problem(compiled.problem)
	if compiled.problem.is_empty():
		return compiled.shot
	var preview := shot.duplicate()
	preview.tracks = shot.tracks.filter(func(track: Dictionary) -> bool: return track.kind != Cuts.COMPOSITION)
	return preview


func _show_composition_problem(problem: String) -> void:
	_composition_status.text = problem
	_composition_status.visible = not problem.is_empty()


func _choose_asset(track: Dictionary) -> void:
	var chooser := FileDialog.new()
	chooser.title = "演出に使う素材"
	chooser.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	chooser.access = FileDialog.ACCESS_FILESYSTEM
	match track.kind:
		"background": chooser.filters = PackedStringArray(["*.png ; PNG"])
		"portrait": chooser.filters = PackedStringArray(["*.png,*.json ; PNG・動きの文書"])
		"audio": chooser.filters = PackedStringArray(["*.ogg,*.wav,*.mp3 ; 音声"])
	chooser.file_selected.connect(func(path: String):
		var source := ProjectSettings.localize_path(path)
		if track.kind == "audio" and Canvas.load_audio(source) == null:
			_rebuild()
			_label("音声を開けませんでした。WAV・OGG・MP3 の音声を選んでください。")
		else:
			track.source = source
			_rebuild()
			_changed()
		chooser.queue_free())
	chooser.canceled.connect(chooser.queue_free)
	add_child(chooser)
	chooser.popup_centered_ratio(0.65)


func _changed() -> void:
	_canvas.shot = _resolved_preview()
	_sync_timeline()
	seek(time)
	edited.emit()


func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	_fields.add_child(label)
	return label


func _button(parent: Control, title: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.pressed.connect(callback)
	parent.add_child(b)
	return b


func _pick(title: String, items: Dictionary, value: String, callback: Callable) -> OptionButton:
	_label(title)
	var options := OptionButton.new()
	var ids := items.keys()
	for id in ids:
		options.add_item(items[id])
	options.select(ids.find(value))
	options.item_selected.connect(func(i: int): callback.call(ids[i]))
	_fields.add_child(options)
	return options


func _value(title: String, value: Variant, callback: Callable) -> void:
	if value is String:
		if channel in ["expression", "mouth"]:
			var source := String(_current().get("source", ""))
			var options: Dictionary = _canvas.mouth_options(source) if channel == "mouth" else _canvas.expression_options(source)
			if not options.has(value):
				options[value] = value + "（素材にありません）"
			var selector := _pick(title, options, value, callback)
			if channel == "mouth":
				selector.name = "PortraitMouth" + ("KeyValue" if title == "キーの値" else "BaseValue")
		elif channel == "color":
			_label(title)
			var color := ColorPickerButton.new()
			color.color = Color(value)
			color.color_changed.connect(func(c: Color): callback.call("#" + c.to_html()))
			_fields.add_child(color)
		else:
			_text(title, value, callback)
	elif channel in ["strength", "silhouette"]:
		var field := _number(title, value, 0, 100, callback)
		var prefix := "Grayscale" if channel == "strength" else "PortraitSilhouette"
		field.name = prefix + ("KeyValue" if title == "キーの値" else "BaseValue")
		field.suffix = "%"
	elif channel == "opacity" and _current().get("kind") == Cuts.COMPOSITION:
		var field := _number(title, value, 0.0, 1.0, callback)
		field.name = "StoryCompositionOpacityKey" if title == "キーの値" else "StoryCompositionOpacity"
	elif channel == "size":
		var field := _number(title, value, Cuts.PARTICLE_SIZE.x, Cuts.PARTICLE_SIZE.y, callback)
		field.name = "ParticleSize" + ("KeyValue" if title == "キーの値" else "BaseValue")
		field.suffix = "px"
	else:
		_number(title, value, -10000, 10000, callback)


func _text(title: String, value: String, callback: Callable) -> void:
	_label(title)
	var field := LineEdit.new()
	field.text = value
	field.text_changed.connect(callback)
	_fields.add_child(field)


func _number(title: String, value: float, minimum: float, maximum: float, callback: Callable) -> SpinBox:
	_label(title)
	var field := SpinBox.new()
	field.min_value = minimum
	field.max_value = maxf(minimum, maximum)
	field.step = 0.01
	field.value = value
	field.update_on_text_changed = false
	field.value_changed.connect(callback)
	_fields.add_child(field)
	return field
