# #1189：子の場面の編集中に、親の場面を薄く重ねて見せる。作品には何も保存しない。
# 画面の部品（切り替え・親の選択・案内）は下見の操作の列に置き、このノード自身は下見の絵の上に重ねる。
extends Control

const Cuts := preload("cutscene_sample.gd")
const Composition := preload("cutscene_composition.gd")
const FRONT_ALPHA := 0.55
const BACK_ALPHA := 0.25
const NO_PARENT := "この場面を使っている親がありません"
const BLOCKED := "この帯では重ねられません"


# 親の絵は背景を透明にする。下地の色と枠の外の覆いを描かない。
class ParentCanvas extends "cutscene_canvas.gd":
	func draws_opaque_backdrop() -> bool:
		return false


var board: Variant
var toggle := CheckButton.new()
var choice := OptionButton.new()
var status := Label.new()
var parent_time := -1.0
var reason := ""
var placement := Transform2D.IDENTITY
var redraw_count := 0  # 試験用：親の絵を描き直した回数
var compile_count := 0  # 試験用：親の場面を展開した回数
# 親の展開は重いので、帯を調べ直すまで結果を使い回す（再生中は毎コマ呼ばれる）。
var _compiled: Dictionary = {}
var _surfaces: Array[SubViewport] = []  # 0＝奥、1＝手前
var _picture_keys: Array = ["", ""]
var _picture_times: Array[float] = [-1.0, -1.0]
var _candidates: Array[Dictionary] = []
var _picked := ""
var _last_choice := ""
var _scene_key := ""
var _dirty := true
var _area := Rect2()


func setup(editor: Control, row: Control) -> void:
	board = editor
	name = &"StoryParentOverlay"
	mouse_filter = MOUSE_FILTER_IGNORE
	var blend := CanvasItemMaterial.new()
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	material = blend
	toggle.name = &"StoryPreviewParentOverlayToggle"
	toggle.text = "親を薄く重ねる"
	toggle.size_flags_vertical = SIZE_SHRINK_CENTER
	toggle.disabled = true
	toggle.toggled.connect(_on_toggled)
	row.add_child(toggle)
	choice.name = &"StoryPreviewParentOverlayChoice"
	choice.tooltip_text = "どの親の帯に重ねるか"
	choice.size_flags_vertical = SIZE_SHRINK_CENTER
	choice.focus_mode = FOCUS_NONE
	choice.hide()
	choice.item_selected.connect(_on_chosen)
	row.add_child(choice)
	status.name = &"StoryPreviewParentOverlayStatus"
	status.size_flags_vertical = SIZE_SHRINK_CENTER
	status.hide()
	row.add_child(status)
	editor.history_changed.connect(invalidate)


# 作品や帯が変わったとき。次の表示で親を調べ直す。
func invalidate() -> void:
	_dirty = true


# 別の場面を開くときは切に戻す。直前に選んでいた参照の帯は、次の初めの選択にする。
func reset(previous: Dictionary = {}, origin: Dictionary = {}) -> void:
	if previous.get("shot_ref") is Dictionary and not origin.is_empty():
		_last_choice = _choice_key(origin.event, origin.node, [previous.id])
	_scene_key = ""
	_turn_off()


func sync() -> void:
	if board.shot.is_empty():
		_turn_off()
		toggle.disabled = true
		status.hide()
		return
	var key := var_to_str([board._origin, board._navigation.current_path()])
	if key != _scene_key:
		_scene_key = key
		_dirty = true
		_turn_off()
	if _dirty:
		_dirty = false
		_collect()
	_update()


func _turn_off() -> void:
	toggle.set_pressed_no_signal(false)
	choice.hide()
	parent_time = -1.0
	reason = ""
	_drop_surfaces()
	queue_redraw()


func _drop_surfaces() -> void:
	for surface: SubViewport in _surfaces:
		remove_child(surface)
		surface.queue_free()
	_surfaces.clear()
	_picture_keys = ["", ""]
	_picture_times = [-1.0, -1.0]


func _on_toggled(active: bool) -> void:
	if not active:
		_turn_off()
		status.hide()
		return
	_dirty = true
	sync()


func _on_chosen(index: int) -> void:
	_picked = _candidates[index].key
	_last_choice = _picked
	_picture_keys = ["", ""]
	_update()


func _choice_key(event: String, node: String, path: Array) -> String:
	return "%s/%s/%s" % [event, node, "/".join(path)]


# いまの場面を使っている親の帯を集める。埋め込みの子は直前の親だけ。
func _collect() -> void:
	_candidates.clear()
	_compiled.clear()
	_picture_keys = ["", ""]
	var navigation: RefCounted = board._navigation
	if not navigation.parents.is_empty():
		var parent: Dictionary = navigation.parents.back()
		for track: Dictionary in parent.model.get("tracks", []):
			if track.get("id") == parent.id and track.get("kind") == Cuts.COMPOSITION:
				_candidates.append({"key": "embedded/" + String(track.id), "model": parent.model, "track": track,
					"origin": board._origin if navigation.parents.size() == 1 else {}, "title": parent.title})
	elif not board._origin.is_empty():
		var indexed: Dictionary = Composition._index(board._project)
		var target := [board._origin.event, board._origin.node]
		for owner: Array in indexed:
			if owner != target:
				_find_references(indexed[owner], indexed[owner].shot, [], target, 0)
	choice.clear()
	var selected_index := 0
	for i in _candidates.size():
		var item: Dictionary = _candidates[i]
		choice.add_item("%s：%.2f 秒からの帯" % [item.title, float(item.track.start)])
		if item.key == _last_choice:
			selected_index = i
	if not _candidates.is_empty():
		choice.select(selected_index)
		_picked = _candidates[selected_index].key


func _find_references(entry: Dictionary, model: Dictionary, path: Array, target: Array, depth: int) -> void:
	if depth > Cuts.COMPOSITION_MAX_DEPTH or not model.get("tracks") is Array:
		return
	for track: Variant in model.tracks:
		if not track is Dictionary or track.get("kind") != Cuts.COMPOSITION:
			continue
		var next: Array = path + [track.get("id", "")]
		var ref: Variant = track.get("shot_ref")
		if ref is Dictionary and [ref.get("event"), ref.get("node")] == target:
			_candidates.append({"key": _choice_key(entry.event, entry.node, next), "model": model, "track": track,
				"origin": {"event": entry.event, "node": entry.node},
				"title": model.get("scene_name", entry.label)})
		elif track.get("shot") is Dictionary:
			_find_references(entry, track.shot, next, target, depth + 1)


func _picked_item() -> Dictionary:
	var index := choice.selected
	return _candidates[index] if index >= 0 and index < _candidates.size() else {}


func _update() -> void:
	var item := _picked_item()
	toggle.disabled = item.is_empty()
	board._action_state(toggle, NO_PARENT if item.is_empty() else "",
		"この場面を使っている親の絵を、下見へ薄く重ねます。手前の物は濃く、奥の物は淡く出ます。作品には保存しません。")
	choice.visible = toggle.button_pressed and not item.is_empty()
	status.visible = toggle.button_pressed or item.is_empty()
	parent_time = -1.0
	reason = ""
	if item.is_empty():
		toggle.set_pressed_no_signal(false)
		status.text = NO_PARENT
	elif toggle.button_pressed:
		reason = _prepare(item)
		status.text = reason if not reason.is_empty() else "親「%s」・親の %.2f 秒" % [item.title, parent_time]
		if not reason.is_empty():
			parent_time = -1.0
	queue_redraw()


# 子の時刻に対応する親の時刻を返す。使われない時刻は -1 と、出る範囲の文。
static func parent_time_for(track: Dictionary, child_time: float) -> Dictionary:
	var window: Dictionary = Cuts.composition_window(track)
	var length := float(track.shot.duration)
	var start: float = window.start
	var finish: float = window.end
	var first: float = start - float(window.origin) + float(window.source_in)  # 帯の頭で出る子の時刻
	var period: float = window.period
	var ranges: Array = []
	var at := -1.0
	if period > 0.0 and Cuts._valid_composition_loop(track, length):
		var begin: float = window.begin
		var head := begin + fposmod(first - begin, period)
		var span := minf(period, finish - start)
		if span >= period - 0.000001:
			ranges.append([begin, float(window.finish)])
		elif head + span <= float(window.finish):
			ranges.append([head, head + span])
		else:
			ranges.append([begin, begin + head + span - float(window.finish)])
			ranges.append([head, float(window.finish)])
		if child_time >= begin - 0.000001 and child_time < float(window.finish):
			var offset := fposmod(child_time - head, period)
			if offset < span - 0.000001:
				at = start + offset
	else:
		var low := maxf(0.0, first)
		var high := minf(length, finish - float(window.origin) + float(window.source_in))
		if high > low:
			ranges.append([low, high])
		var candidate := float(window.origin) + child_time - float(window.source_in)
		if child_time >= low - 0.000001 and child_time < high and candidate < finish:
			at = maxf(start, candidate)
	var words := PackedStringArray()
	for item: Array in ranges:
		words.append("%.2f〜%.2f" % [item[0], item[1]])
	return {"time": at, "ranges": "、".join(words)}


# 親の時刻と子の置き場所を求めて絵を用意する。重ねられないときは理由を返す。
func _prepare(item: Dictionary) -> String:
	var track: Dictionary = item.track
	if track.get("loop", false) and track.get("run_during_wait", false):
		return BLOCKED + "（クリック待ちの間も進む帯です）"
	var sized := track.duplicate()
	sized.shot = board.shot
	var found := parent_time_for(sized, board.time)
	if float(found.time) < 0.0 and String(found.ranges).is_empty():
		return "この帯では子の場面が出る時刻がありません"
	if float(found.time) < 0.0:
		return "この時刻は親では使われていません（子の %s 秒が出ます）" % found.ranges
	parent_time = found.time
	if not _compiled.has(item.key):
		compile_count += 1
		var compiled: Dictionary = Composition.resolve(item.model, board._project, item.origin)
		var problem := String(compiled.problem)
		_compiled[item.key] = {"problem": problem,
			"document": Cuts.upgrade_layer_order(compiled.shot) if problem.is_empty() else {}}
	var ready: Dictionary = _compiled[item.key]
	if not String(ready.problem).is_empty():
		return BLOCKED + "（" + String(ready.problem) + "）"
	var document: Dictionary = ready.document
	for other: Dictionary in document.tracks:
		if other.kind == Cuts.TIME_CONTROL_OBJECT and float(other.start) < float(track.end) \
				and float(other.end) > float(track.start):
			return BLOCKED + "（時間制御が掛かっています）"
	var pose := Cuts.sample(document, parent_time, false)
	var frame := {}
	for entry: Dictionary in pose.compositions:
		if entry.id == track.id:
			frame = entry
	var behind := {track.id: true}
	var front := {track.id: true}
	var passed := false
	for entry: Dictionary in pose.order:
		if entry.id == track.id:
			passed = true
		elif passed:
			behind[entry.id] = true
		else:
			front[entry.id] = true
	if frame.is_empty() or not passed:
		return BLOCKED
	# behind は「奥の絵で隠す物（＝手前の物）」、front は「手前の絵で隠す物（＝奥の物）」。
	placement = frame.placement
	if absf(placement.determinant()) < 0.000001:
		return "親の帯の大きさが0のため重ねられません"
	_area = Cuts.scene_rect(document)
	_render_picture(0, document, behind)
	_render_picture(1, document, front)
	return ""


# 親と子が変わらず、時刻も同じなら描き直さない。
func _render_picture(index: int, document: Dictionary, hidden: Dictionary) -> void:
	while _surfaces.size() < 2:
		var surface := SubViewport.new()
		surface.transparent_bg = true
		surface.disable_3d = true
		surface.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var canvas := ParentCanvas.new()
		canvas.scene_frame = _surfaces.is_empty()
		surface.add_child(canvas)
		add_child(surface)
		_surfaces.append(surface)
	var view: SubViewport = _surfaces[index]
	var painter: Control = view.get_child(0)
	var extent := Vector2i(_area.size.round())
	var key := var_to_str([_picked, hidden.keys()])
	var fresh: bool = _picture_keys[index] != key or view.size != extent
	if not fresh and is_equal_approx(_picture_times[index], parent_time):
		return
	view.size = extent
	painter.size = Vector2(extent)
	if fresh:
		var picture := document.duplicate()
		picture.tracks = document.tracks.filter(func(entry: Dictionary) -> bool:
			return entry.kind != "audio" and not hidden.has(entry.id))
		painter.present(picture)
	painter.seek(parent_time)
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	_picture_keys[index] = key
	_picture_times[index] = parent_time
	redraw_count += 1
	_redraw_after_render.call_deferred()


func _redraw_after_render() -> void:
	queue_redraw()


func _draw() -> void:
	if not is_instance_valid(board) or not toggle.button_pressed or parent_time < 0.0 or _surfaces.size() < 2:
		return
	var canvas: Control = board._canvas
	var view: Transform2D = canvas._stage_view()
	view.origin += canvas.position
	draw_set_transform_matrix(view * placement.affine_inverse())
	for index in 2:
		var alpha := BACK_ALPHA if index == 0 else FRONT_ALPHA
		draw_texture_rect(_surfaces[index].get_texture(), _area, false, Color(alpha, alpha, alpha, alpha))
