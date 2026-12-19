# 帯ごとの設定欄の作り置き（cutscene_inspector_cache.gd）を確かめる。
# - 一度開いた帯を選び直すと、作り直さずに前の設定欄を戻す（部品が同じもの）。
# - 戻した設定欄と、作り直した設定欄が、見た目・中身・編集画面の変数まで同じ。
# - 帯の中身が変わった・項目を変えたなど、条件が違うときは作り直す。
# - 見ている間に作品を書き換えた設定欄は取っておかない。
# - 手が空いたときに、まだ開いていない帯の設定欄を先に作っておく（今の設定欄や本文の取り消し履歴は変えない）。
# 画素は見ないので headless でも動く。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Cache := preload("res://scripts/strategy/cutscene_inspector_cache.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)


func _tracks() -> Array:
	return [
		{"id": "text", "name": "文字", "layer": 1, "kind": "text", "start": 0.0, "end": 3.0, "midpoints": [1.0],
			"properties": {"text": "テスト", "x": 0.0, "y": 0.0}, "keys": {"x": [[0.0, 0.0, "linear"], [1.0, 50.0, "linear"], [3.0, 100.0]]}},
		{"id": "face", "name": "立ち絵", "layer": 2, "kind": "portrait", "start": 0.0, "end": 3.0, "properties": {"x": 960.0, "y": 900.0}},
		{"id": "time", "name": "時間", "layer": 3, "kind": "time_control_object", "start": 0.0, "end": 3.0, "properties": {"position": 0.0}, "keys": {}},
		{"id": "group", "name": "まとめ", "layer": 4, "kind": "group_control", "start": 0.0, "end": 3.0, "properties": {}},
		{"id": "camera", "name": "カメラ制御", "layer": 5, "kind": "camera_control", "start": 0.0, "end": 3.0, "properties": {}},
		{"id": "back", "name": "背景", "layer": 6, "kind": "background", "start": 0.0, "end": 3.0, "properties": {"x": 0.0, "y": 0.0}},
	]


# 設定欄の部品の並びと中身。
func _tree(node: Node) -> Array:
	var item := [node.get_class(), String(node.name)]
	if node is CanvasItem:
		item.append((node as CanvasItem).visible)
	for prop: String in ["text", "disabled", "value", "tooltip_text", "button_pressed", "selected", "editable", "min_value", "max_value"]:
		if prop in node:
			item.append([prop, node.get(prop)])
	var children := []
	for child: Node in node.get_children():
		children.append(_tree(child))
	item.append(children)
	return item


# 編集画面の変数を、部品は木の中の位置に直して比べられる形にする。
func _plain(board: Node, value: Variant) -> Variant:
	if value is Node:
		return "node:" + str(board.get_path_to(value)) if (value as Node).is_inside_tree() else "detached:" + (value as Node).get_class()
	if value is Dictionary:
		var result := {}
		for key: Variant in value:
			result[str(key)] = _plain(board, value[key])
		return result
	if value is Array:
		var result := []
		for item: Variant in value:
			result.append(_plain(board, item))
		return result
	if value is Object:
		return "object:" + (value as Object).get_class()
	return value


func _snapshot(board: Board) -> Dictionary:
	var state := {}
	for name: String in Cache.STATE:
		state[name] = _plain(board, board.get(name))
	var inspector := {}
	for name: String in Cache.INSPECTOR_STATE:
		inspector[name] = _plain(board, board._inspector.get(name))
	inspector.presets = board._inspector.presets.disabled
	inspector.effects = board._inspector.effects.disabled
	inspector.folded = board._inspector.folded.duplicate()
	var colors := []
	for item: Dictionary in board._color_panel._colors:
		colors.append([item.caption, item.prop, _plain(board, item.button)])
	return {"fields": _tree(board._fields), "title": _tree(board._inspector.title) if board._inspector.title else [],
		"state": state, "inspector": inspector, "colors": colors, "text_source": _plain(board, board._text_panel.source),
		"color_source": _plain(board, board._color_panel.source), "color_title": board._color_panel.title.text,
		"channel": board.channel, "key": board.selected_key, "visible": board._fields.visible}


func _diff(a: Variant, b: Variant, path := "") -> String:
	if typeof(a) != typeof(b):
		return path + " の型"
	if a is Dictionary:
		for key: Variant in a:
			if not b.has(key):
				return path + "/" + str(key) + " が無い"
			var inner := _diff(a[key], b[key], path + "/" + str(key))
			if not inner.is_empty():
				return inner
		return "" if a.size() == b.size() else path + " の数"
	if a is Array:
		if a.size() != b.size():
			return path + " の数 %d と %d" % [a.size(), b.size()]
		for i in a.size():
			var inner := _diff(a[i], b[i], path + "[%d]" % i)
			if not inner.is_empty():
				return inner
		return ""
	return "" if a == b else "%s: %s と %s" % [path, str(a), str(b)]


# 手が空いたときの作り置き：まだ開いていない帯の設定欄を先に作る。今の設定欄・選択・折りたたみは変えない。
func _prepare(board: Board) -> void:
	board.edit_shot({"duration": 4.0, "layer_order": "free", "tracks": _tracks()})
	await _select(board, 0)
	board._inspector.folded["drawing"] = true
	board._inspector.refresh()
	board._panel_layout._set_open("text", true)
	await process_frame
	var box: TextEdit = board._text_panel.text_box
	box.insert_text_at_caret("x")
	await process_frame
	var source: Variant = board._text_panel.source
	var shown := _snapshot(board)
	var live: Node = board._fields
	board._last_input_msec = 0
	for i in board.shot.tracks.size():
		board._prepare_inspector()
	_check(board._fields == live and board.selected == 0, "作り置きの間も今の設定欄と選択はそのまま")
	_check(board._text_panel.source == source and box.has_undo(), "作り置きの間も本文の欄のつながりと取り消し履歴はそのまま")
	var problem := _diff(shown, _snapshot(board))
	_check(problem.is_empty(), "作り置きの後も見た目と中身が同じ %s" % problem)
	_check(board._inspector.folded.get("drawing", false), "折りたたみもそのまま")
	var ready := 0
	for i in range(1, board.shot.tracks.size()):
		if board._inspector_cache.ready_for(board, board.shot.tracks[i]):
			ready += 1
	_check(ready == board.shot.tracks.size() - 1, "ほかの帯はすべて作り置きされる（%d 本）" % ready)
	await _select(board, 2)
	var prepared := _snapshot(board)
	board._inspector_cache.clear()
	await _select(board, 0)
	await _select(board, 2)
	_check(_diff(_snapshot(board), prepared).is_empty(), "先に作った設定欄も、その場で作ったものと同じ")
	# 操作の直後は作らない。
	board._inspector_cache.clear()
	board._last_input_msec = Time.get_ticks_msec()
	board._prepare_inspector()
	_check(board._inspector_cache._entries.is_empty(), "操作の直後は作り置きしない")


func _select(board: Board, index: int) -> void:
	board.select_track(index)
	await process_frame


func _run() -> void:
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 4.0, "layer_order": "free", "tracks": _tracks()})
	await process_frame
	board.seek(1.5)
	var count: int = board.shot.tracks.size()
	# 1回目はすべて作り直し、2回目は作り置きを戻す。作り直した直後と、戻した直後を比べる。
	var fresh := {}
	var first_child := {}
	for i in count:
		await _select(board, i)
		fresh[i] = _snapshot(board)
		first_child[i] = board._fields.get_child(0) if board._fields.get_child_count() > 0 else null
	for i in count:
		await _select(board, i)
		var kind: String = board.shot.tracks[i].kind
		_check(board._fields.get_child_count() > 0 and board._fields.get_child(0) == first_child[i], "%s：選び直すと前の設定欄を戻す" % kind)
		var problem := _diff(fresh[i], _snapshot(board))
		_check(problem.is_empty(), "%s：戻した設定欄が作り直しと同じ %s" % [kind, problem])
	# 戻した設定欄で値を変えても、作品と設定欄の行がつながっている。
	await _select(board, 1)
	await _select(board, 0)
	var row: Variant = board._property_rows.get("y", {}).get("input")
	_check(row != null and row.is_inside_tree(), "戻した設定欄の行が使える")
	if row != null:
		row.value = 123.0
		# 文字の Y は画面の中央が 0 の値で表示する（保存は左上が 0）。
		var stored: float = board._panel_input(board.shot.tracks[0], "y", 123.0)
		_check(is_equal_approx(float(board.shot.tracks[0].properties.y), stored), "戻した設定欄から値を変えられる")
	# 数値を打ちかけのまま別の帯を選んだら、作り直しのときと同じく打ちかけの値は捨てる。
	await _select(board, 0)
	var scale_row: Variant = board._property_rows.get("scale", {}).get("input")
	var history: int = board.get_edit_history().position
	var scale_before: Variant = board.shot.tracks[0].properties.get("scale")
	if scale_row != null:
		scale_row._edit()
		scale_row.get_line_edit().text = "5^3"
		await _select(board, 1)
		_check(board.shot.tracks[0].properties.get("scale") == scale_before and board.get_edit_history().position == history,
			"打ちかけの数値は別の帯を選ぶと捨てる")
	# 選んでいない帯の中身が変わったら作り直す。
	await _select(board, 1)
	var before: Node = board._fields.get_child(0)
	board.shot.tracks[0].properties.x = 77.0
	await _select(board, 0)
	_check(board._fields.get_child(0) != first_child[0], "帯の中身が変わったら作り直す")
	var rebuilt := _snapshot(board)
	await _select(board, 1)
	_check(board._fields.get_child(0) == before, "変わっていない帯は戻す")
	await _select(board, 0)
	_check(_diff(rebuilt, _snapshot(board)).is_empty(), "作り直した設定欄も、次は戻す")
	# 見ている間に作品を書き換えた設定欄は取っておかない（作り直しで正しい見た目に戻す）。
	await _select(board, 0)
	var edited_first: Node = board._fields.get_child(0)
	board._changed("試験の書き換え")
	await _select(board, 1)
	await _select(board, 0)
	_check(board._fields.get_child(0) != edited_first, "書き換えた後の設定欄は作り直す")
	# 項目を変えた設定欄は取っておかない（選び直すと最初の項目に戻るため）。
	board.channel = "y"
	board._rebuild()
	var with_channel: Node = board._fields.get_child(0)
	await _select(board, 1)
	await _select(board, 0)
	_check(board._fields.get_child(0) != with_channel and board.channel == board._current_channels()[0], "項目を変えた後は作り直す")
	# 取り消しで作品が作り直されたら、古い帯の設定欄は使わない。
	await _select(board, 1)
	var old_first: Node = board._fields.get_child(0)
	board.edit_shot(board.shot.duplicate(true))
	await _select(board, 2)
	await _select(board, 1)
	_check(board._fields.get_child(0) != old_first, "作品を開き直したら作り直す")
	await _prepare(board)
	board.free()
	print("設定欄の作り置き 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
