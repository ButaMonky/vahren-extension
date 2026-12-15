# 空白メニューで指定したコマを基準に全段を一度の履歴で編集する。
extends "cutscene_time_dialog.gd"

const COMMAND := "空のフレームを挿入"
const Keys := preload("cutscene_key_tools.gd")
const Cuts := preload("cutscene_sample.gd")
const Composition := preload("cutscene_composition.gd")
const EPS := 0.0000001
var stretch := CheckBox.new()
var _at := 0.0
var _count := 0
var _source: Dictionary


static func open(editor: Control, at: float) -> void:
	var dialog := new()
	dialog.board = editor
	dialog._source = editor.shot
	dialog._at = floorf(at * editor.MARKER_FPS + EPS) / editor.MARKER_FPS
	editor.pause()
	editor._timeline.get_window().add_child(dialog)
	dialog._open()


func _open() -> void:
	name = &"StoryInsertFrames"
	title = COMMAND
	_show_time(0.0, _change, _apply, Vector2i(409, 132))
	stretch.text = "基準フレーム上のオブジェクトを伸長する"
	stretch.position = Vector2(9, 65)
	_style(stretch)
	stretch.toggled.connect(func(_on: bool): _clear_refusal())
	add_child(stretch)


# 条件が変わったら、OK の旧理由だけを消す。マウスが静止中は文字列を消しても表示済みの吹き出しが残る。
func _clear_refusal() -> void:
	var reason := ok.tooltip_text
	if reason.is_empty():
		return
	ok.tooltip_text = ""
	for panel in ok.get_children(true):
		if not panel is PopupPanel or panel.theme_type_variation != &"TooltipPanel":
			continue
		for label in panel.get_children(true):
			if label is Label and label.theme_type_variation == &"TooltipLabel" and label.text == reason.strip_edges():
				panel.queue_free()
				return


func _change(text: String, by_frame: bool) -> void:
	var value := text.strip_edges()
	var valid := value.is_valid_int() if by_frame else value.is_valid_float()
	var count: float = value.to_float() * (1.0 if by_frame else board.MARKER_FPS)
	ok.disabled = not valid or not is_finite(count) or count < 0 or count > 2147483647.0
	var previous := _count
	_count = 0 if ok.disabled else floori(count + EPS)
	if ok.disabled or _count != previous:
		_clear_refusal()
	if by_frame:
		seconds.text = "" if ok.disabled else String.num(_count / float(board.MARKER_FPS), 6).trim_suffix(".0")
	else:
		frames.text = "" if ok.disabled else str(_count)


func _apply() -> void:
	if not visible or ok.disabled:
		return
	if _count == 0 or not is_same(_source, board.shot):
		_dismiss()
		return
	var delta: float = _count / float(board.MARKER_FPS)
	var draft := _source.duplicate()
	draft.tracks = _source.tracks.duplicate()
	var changed := false
	for i in draft.tracks.size():
		var source: Dictionary = draft.tracks[i]
		var move: bool = source.start >= _at - EPS
		if not move and (not stretch.button_pressed or source.end <= _at + EPS):
			continue
		if source.get("locked", false) or board.Layers.reserved(draft, board.Layers.layer_of(source)):
			continue
		var track := source.duplicate(true)
		if move:
			track.start = Keys.frame_boundary(track.start + delta, board.MARKER_FPS)
			Keys.shift_source_origins(track, track.start - source.start)
			# 分割前からのずれがない起点は、差を足し戻すと丸め誤差で開始を越えることがある。
			if source.has("key_start") and float(source.key_start) == float(source.start):
				track.key_start = track.start
		else:
			_extend_points(track, delta)
		board._apply_track_edge(track, "end", Keys.frame_boundary(source.end + delta, board.MARKER_FPS))
		# 端をコマ境界に揃えた差が最終キーをわずかに下回っても、隣の帯の開始を越えない。
		var horizon := Cuts._key_horizon(source) + (0.0 if move else delta)
		if track.has("keys") and Cuts._key_horizon(track) < horizon:
			track.key_duration = horizon
		draft.tracks[i] = track
		draft.duration = maxf(draft.duration, track.end)
		changed = true
	if changed:
		var problem := Cuts.validate(draft)
		if problem.is_empty():
			problem = Composition.replacement_problem(draft, board._project, board._origin)
		if not problem.is_empty():
			ok.tooltip_text = problem
			return
		var before: Dictionary = board._edit_view()
		board.shot.tracks = draft.tracks
		board.shot.duration = draft.duration
		board._rebuild()
		board._changed(COMMAND, before, true)
	_dismiss()


func _extend_points(track: Dictionary, delta: float) -> void:
	var local := _at - Cuts.key_origin(track)
	var offsets: Array = track.get("midpoints", [])
	for i in offsets.size():
		if offsets[i] >= local - EPS:
			offsets[i] += delta
	for curve: Array in track.get("keys", {}).values():
		for key: Array in curve:
			if key[0] >= local - EPS:
				key[0] += delta
	if track.has("key_duration"):
		track.key_duration += delta
