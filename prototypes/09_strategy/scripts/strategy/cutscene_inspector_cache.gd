# 帯ごとの設定欄の作り置き。
# 帯を選ぶたびに設定欄を全部作り直すと、日本語の文字を持つ部品を作るだけで1つ数msかかり、
# クリックのたびに一瞬止まる。一度作った設定欄は帯を離れても消さずに取っておき、
# 同じ帯をまた選んだときは、帯の中身が変わっていなければそのまま戻して数値だけ合わせる。
#
# 戻してよいのは、作ったときと同じ条件のときだけ：
#   - 同じ帯の辞書（取り消し等で作品が作り直されたら別物）で、中身（hash）が離れたときと同じ。
#   - 作品の帯の並び（ID・種類・名前・段・施錠・組・時間・切り抜き・粒子の親）と帯の外の設定、設定欄の中の開閉が同じ。
#   - 1本だけ選んでいる（Ctrl 選択や複数選択ではない）。
#   - 設定欄の項目とキーが、選び直したときの既定（最初の項目、キーなし）と同じ。
# 設定欄のための変数は、cutscene_editor.gd の _rebuild_fields が最初に初期化しているものと同じ一覧（STATE）。
extends RefCounted

const STATE := [
	"_trim_inspector_track", "_trim_inspector_fields", "_property_details_dirty", "_property_rows",
	"_property_details", "_audio_source_end_info", "_audio_source_end_jump", "_motion_edit_button",
	"_camera_key_field", "_emission_inputs", "_mask_notice", "_mask_file_problem", "_mask_jump",
	"_mask_inputs", "_mask_base_field", "_mask_key_field", "_mask_key_picker", "_region_notice",
	"_region_jump", "_region_inputs",
]
const INSPECTOR_STATE := ["aux_start", "aux_fields", "switches", "anchor_lock", "enabled", "master", "groups", "duration"]
# 作り置きしない種類。音声は波形の読み込み待ちで作り直しを遅らせ、粒子は別の編集面の状態を持つ。
const SKIP_KINDS := ["audio", "particle"]
# 取っておく帯の数の上限。古いものから捨てる。
const LIMIT := 24

var _entries := {}
var _order: Array[String] = []
# 今見えている設定欄で、作品が書き換えられたか（_changed を通った）。書き換えの途中で欄の見た目が
# 変わっている（施錠で灰色になる等）ことがあるので、こういう欄は取っておかず、手が空いたときに作り直す。
var live_dirty := false


# 作品を開き直したときなどに全部捨てる。
func clear() -> void:
	for id: String in _entries.keys():
		_free_entry(_entries[id])
	_entries.clear()
	_order.clear()


func forget(id: String) -> void:
	if _entries.has(id):
		_free_entry(_entries[id])
		_entries.erase(id)
		_order.erase(id)


static func _free_entry(entry: Dictionary) -> void:
	for node: Variant in [entry.fields, entry.title]:
		if is_instance_valid(node):
			if node.get_parent():
				node.get_parent().remove_child(node)
			node.queue_free()


# 設定欄の入れ物（cutscene_editor.gd の _fields と同じ作り）。
static func _new_fields() -> VBoxContainer:
	var fields := VBoxContainer.new()
	fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fields.add_theme_constant_override("separation", 1)
	return fields


# 作品の帯の並びと、帯の外の設定。設定欄にはほかの帯の名前・段・施錠・組・時間に左右される所があるので、
# これが変わったら作り直す（作り直しは手が空いたときに先に済ませる）。
# heading（切り抜き）はほかの帯の欄の既定に、followup（粒子の親）は親の帯の欄に効く。
const LAYOUT_FIELDS := ["id", "kind", "name", "layer", "locked", "band_group", "split_group", "start", "end", "heading", "followup"]
# 設定欄の中の開閉。開閉は欄の作りを変えるので、作ったときと同じときだけ戻す。
const OPEN_FLAGS := ["_settings_open", "_expression_parameters_open", "_lifetime_open", "_audio_mix_open", "_mask_panel_open"]


static func layout_key(board: Variant) -> int:
	var parts := []
	for track: Dictionary in board.shot.get("tracks", []):
		var part := []
		for field: String in LAYOUT_FIELDS:
			part.append(track.get(field))
		parts.append(part)
	var rest := {}
	for key: Variant in board.shot:
		if key != "tracks":
			rest[key] = board.shot[key]
	return [parts, rest].hash()


static func _conditions(board: Variant, track: Dictionary, layout: Variant = null) -> Dictionary:
	var open := []
	for name: String in OPEN_FLAGS:
		open.append(board.get(name))
	return {"layout": layout_key(board) if layout == null else layout, "open": open, "hash": track.hash(),
		"audio": _ready_mp3_stamp(board, track) if track.get("kind") == "audio" else []}


# 選び直したときの項目（最初の項目）。
static func _default_channel(board: Variant, track: Dictionary) -> String:
	var channels: Array = board._without_clip_effects(track, board.Cuts.channels_for(track)).keys()
	return channels[0] if not channels.is_empty() else ""


# 今の設定欄を作り置けるか。shown_channel・shown_key は設定欄が表示している項目とキー。
# 既に読めるMP3だけ。新規読込やWAVの待機欄を作り置きしない。
static func _ready_mp3_stamp(board: Variant, track: Dictionary) -> Array:
	var source := String(track.get("source", ""))
	if board._playing or track.get("audio_group", "") == "voice" or track.get("audio_loop", false) == true \
		or track.has("clear_audio_buffer") or source.get_extension().to_lower() != "mp3" or source.begins_with("res://"):
		return []
	var resolved: String = board.Rig.image_path(board.Canvas.SOURCE_BASE, source).simplify_path()
	if ProjectSettings.localize_path(resolved).begins_with("res://"):
		return []
	var ready: Variant = board._canvas._sounds.get(resolved)
	if not ready is AudioStreamMP3 or not FileAccess.file_exists(resolved):
		return []
	return [ready.get_instance_id(), FileAccess.get_modified_time(resolved)]

static func _storable(board: Variant, track: Dictionary, shown_channel: String, shown_key: int) -> bool:
	if track.is_empty() or track.get("locked", false) or track.get("kind") == "particle":
		return false
	if track.get("kind") == "audio" and _ready_mp3_stamp(board, track).is_empty():
		return false
	if track.has("particle_output") or board._wav_inspector_waiting or board._ctrl_bands or board._band_selection.size() > 1:
		return false
	if not is_same(board._trim_inspector_track, track) or board._inspector.title == null:
		return false
	return shown_channel == _default_channel(board, track) and shown_key == -1


# 選択を離れるときに、今の設定欄を隠して取っておく。取っておけないときは何もしない（今までどおり作り直しで消える）。
# 選択を次の帯に移してから呼ぶ。入力中の欄が隠れて確定しようとしても、前の帯には書き込まれない（作り直しと同じ）。
# keep_dirty：手が空いたときの作り置きで、今の設定欄を一時的に隠すだけのとき true（書き換え済みでも預かる）。
func store(board: Variant, track: Dictionary, shown_channel: String, shown_key: int, keep_dirty := false) -> void:
	if (keep_dirty and track.get("kind") == "audio") or not _storable(board, track, shown_channel, shown_key) or (live_dirty and not keep_dirty):
		forget(String(track.get("id", "")))
		return
	var id := String(track.id)
	forget(id)
	var fields: VBoxContainer = board._fields
	var inspector: Variant = board._inspector
	var title: Control = inspector.title
	var body: Control = fields.get_parent()
	var fields_visible := fields.visible
	_drop_typing(fields)
	# 今の設定欄の場所に空の入れ物を置き、今のものは隠して末尾へ回す。
	var fresh := _new_fields()
	body.add_child(fresh)
	body.move_child(fresh, fields.get_index())
	board._fields = fresh
	fields.hide()
	title.hide()
	body.move_child(fields, body.get_child_count() - 1)
	body.move_child(title, body.get_child_count() - 1)
	# 入れ物（辞書・配列）はそのまま預かり、編集画面には空の新しい入れ物を渡す。
	# 次の作り直しは入れ物をその場で空にする（clear）ので、預かった中身を消されないようにする。
	var state := {}
	for name: String in STATE:
		state[name] = _take(board, name)
	var inspector_state := {}
	for name: String in INSPECTOR_STATE:
		inspector_state[name] = _take(inspector, name)
	inspector_state.presets_disabled = inspector.presets.disabled
	inspector_state.effects_disabled = inspector.effects.disabled
	# 本文の欄（テキストのみ）。作り置き中は編集面につながないので、名前で探す。
	var text_source: Variant = fields.find_child("TextBody", true, false) if track.get("kind") == "text" else null
	var colors: Array = []
	for item: Dictionary in (board._prepared_colors if board._preparing_inspector else board._color_panel._colors):
		colors.append(item.duplicate())
	# 外した見出しは clear_selection で消されないように手放す。
	inspector.title = null
	_entries[id] = {"track": track, "conditions": _conditions(board, track), "fields": fields, "title": title, "dirty": live_dirty,
		"state": state, "inspector": inspector_state, "text_source": text_source,
		"colors": colors, "fields_visible": fields_visible}
	_order.erase(id)
	_order.append(id)
	while _order.size() > LIMIT:
		forget(_order[0])


# 入力途中の数値欄は確定せずに入力を終える。作り直しで欄が消えるときと同じく、打ちかけの値は捨てる。
static func _drop_typing(fields: Control) -> void:
	var focus := fields.get_viewport().gui_get_focus_owner() if fields.is_inside_tree() else null
	if focus == null or not fields.is_ancestor_of(focus):
		return
	var node: Node = focus
	while node != null and node != fields:
		if node is SpinBox:
			node.set("editing", false)
			# SpinBox は入力欄から離れると、打ってある文字を値にする。今の値に戻してから離れる。
			(node as SpinBox).get_line_edit().text = str((node as SpinBox).value)
		node = node.get_parent()
	focus.release_focus()


static func _take(owner: Object, name: String) -> Variant:
	var value: Variant = owner.get(name)
	if value is Dictionary or value is Array:
		var empty: Variant = value.duplicate()
		empty.clear()
		owner.set(name, empty)
	return value


# 作り置きのある帯か（今の中身のまま戻せるか）。
func ready_for(board: Variant, track: Dictionary, allow_dirty := false, layout: Variant = null) -> bool:
	var entry: Dictionary = _entries.get(String(track.get("id", "")), {})
	return not entry.is_empty() and is_same(entry.track, track) and entry.conditions == _conditions(board, track, layout) \
		and (allow_dirty or not entry.dirty)


# 手が空いているときに先に作っておく帯の番号。無ければ -1。
# 上限まで作り置いたら、それ以上は作らない（古いものを捨てて作り直し続けないように）。
func next_to_prepare(board: Variant) -> int:
	var tracks: Array = board.shot.get("tracks", [])
	var layout := layout_key(board)
	# 消えた帯や、中身が変わって戻せない作り置きは先に捨てる。
	for id: String in _entries.keys():
		var entry: Dictionary = _entries[id]
		if not tracks.any(func(track: Dictionary) -> bool: return is_same(track, entry.track)) or not ready_for(board, entry.track, false, layout):
			forget(id)
	if _entries.size() >= LIMIT - 1:
		return -1
	for i in tracks.size():
		var track: Dictionary = tracks[i]
		if i == board.selected or track.get("locked", false) or track.get("kind") in SKIP_KINDS or track.has("particle_output"):
			continue
		if not ready_for(board, track, false, layout):
			return i
	return -1


# 選んだ帯の作り置きがあれば戻す。戻せたら true（作り直しは要らない）。
func restore(board: Variant, track: Dictionary, allow_dirty := false) -> bool:
	var id := String(track.get("id", ""))
	if not _entries.has(id):
		return false
	var entry: Dictionary = _entries[id]
	if (entry.dirty and not allow_dirty) or not is_same(entry.track, track) or entry.conditions != _conditions(board, track) or board._wav_inspector_waiting \
			or board._ctrl_bands or board._band_selection.size() > 1 or track.get("locked", false) \
		or (track.get("kind") == "audio" and _ready_mp3_stamp(board, track).is_empty()):
		forget(id)
		return false
	if board.channel != _default_channel(board, track) or board.selected_key != -1:
		forget(id)
		return false
	_entries.erase(id)
	_order.erase(id)
	var fields: VBoxContainer = board._fields
	var inspector: Variant = board._inspector
	var body: Control = fields.get_parent()
	# 今の設定欄を捨てる（作り直しと同じ始末）。作り置きに回した後なら空の入れ物。
	inspector.clear_selection()
	board._release_detail_panels(track.get("kind") == "text")
	var cached: VBoxContainer = entry.fields
	body.move_child(cached, fields.get_index())
	body.remove_child(fields)
	fields.queue_free()
	board._fields = cached
	cached.visible = entry.fields_visible
	body.move_child(entry.title, 0)
	entry.title.show()
	inspector.title = entry.title
	if inspector.source_id != id:
		inspector.folded.clear()
		inspector.source_id = id
	for name: String in INSPECTOR_STATE:
		inspector.set(name, entry.inspector[name])
	inspector.presets.disabled = entry.inspector.presets_disabled
	inspector.effects.disabled = entry.inspector.effects_disabled
	for name: String in STATE:
		board.set(name, entry.state[name])
	live_dirty = entry.dirty
	# 作り置きの最中に元の帯へ戻すときは、別窓は元の欄につながったままなので、つなぎ直さない。
	if board._preparing_inspector:
		return true
	if entry.text_source != null and is_instance_valid(entry.text_source):
		# 本文の欄は作ったときに一度つないである。同じ欄をつなぎ直すので先に外す。
		var panel: Variant = board._text_panel
		if entry.text_source.focus_entered.is_connected(panel._show_on_focus):
			entry.text_source.focus_entered.disconnect(panel._show_on_focus)
		panel.bind_source(entry.text_source)
	var color_panel: Variant = board._color_panel
	for item: Dictionary in entry.colors:
		color_panel.add_color_target(item.caption, item.prop, item.button)
	# 作り直しでは、色設定は最初の色の欄（offer_color）につながる。それに合わせる。
	for item: Dictionary in entry.colors:
		if item.prop == "" and is_instance_valid(item.button):
			color_panel.bind_source(item.button, item.caption)
			break
	return true
