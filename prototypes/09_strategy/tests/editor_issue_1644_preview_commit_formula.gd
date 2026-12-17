# #1644 プレビューで別の帯を選ぶ前に、元の帯の数式が一度だけ確定するかを調べる。
# 物理キーではなく、実際のGodot Viewportへ合成入力を送る。
extends SceneTree
const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const TrackBar := preload("res://scripts/strategy/cutscene_track_bar.gd")
var _good := 0
var _bad := 0

func _initialize() -> void:
	_run.call_deferred()

func _settle() -> void:
	for i in 3:
		await process_frame

func _check(ok: bool, label: String) -> bool:
	if ok:
		_good += 1
	else:
		_bad += 1
		print("FAIL: ", label)
	return ok

func _key(code: int, uni := 0, shift := false, ctrl := false, alt := false) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.unicode = uni if down else 0
		event.pressed = down
		event.shift_pressed = shift
		event.ctrl_pressed = ctrl
		event.alt_pressed = alt
		root.push_input(event,true)

func _click_control(control: Control, inside: Vector2, alt := false) -> void:
	var at := control.get_global_transform_with_canvas() * inside
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	root.push_input(motion, true)
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = at
		e.global_position = at
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.alt_pressed = alt
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(e, true)
		await process_frame

func _finish(board: Board, other: TrackBar, how: String) -> void:
	match how:
		"Tab": _key(KEY_TAB)
		"Shift+Tab": _key(KEY_TAB, 0, true)
		"Keypad Enter": _key(KEY_KP_ENTER)
		"Escape": _key(KEY_ESCAPE)
		"mouse other":
			await _click_control(other.bar, other.bar.size * 0.5)
		"click timeline band":
			var line: Control = board._timeline
			var inside := Vector2(line.pixel(2.0), line.HEADER + 1.5 * line.row_height)
			await _click_control(line, inside)
		"click preview text", "Alt+click preview text", "preview after Enter", "preview after Escape":
			if how == "preview after Enter" or how == "preview after Escape":
				_key(KEY_ENTER if how == "preview after Enter" else KEY_ESCAPE)
				await _settle()
			var guide: Control = board._object_guide
			var item: Dictionary = guide._item("B")
			_check(item.has("quad"), "プレビューで別帯の形が存在")
			if item.has("quad"):
				var quad: PackedVector2Array = item.quad
				await _click_control(guide, quad[0].lerp(quad[2], 0.5), how == "Alt+click preview text")
		"replace selection", "hover preview and replace":
			if how == "hover preview and replace":
				var guide: Control = board._object_guide
				var item: Dictionary = guide._item("B")
				_check(item.has("quad"), "ホバー対照の別帯の形が存在")
				if item.has("quad"):
					var quad: PackedVector2Array = item.quad
					var at := guide.get_global_transform_with_canvas() * quad[0].lerp(quad[2], 0.5)
					var motion := InputEventMouseMotion.new()
					motion.position = at
					motion.global_position = at
					root.push_input(motion, true)
					await process_frame
					_check(root.gui_get_hovered_control() == guide and board.selected == 0, "プレビュー上のカーソルだけでは選択は変わらない")
			board.select_track(1)
		"press plus":
			var plus: Button = other.strip.get_child(2)
			await _click_control(plus, plus.size * 0.5)
	await _settle()

func _case(board: Board, how: String, text: String, want: float) -> void:
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id":"A", "layer":1, "kind":"text", "start":0.0, "end":4.0, "properties":{"text":"A","scale":1.0,"x":100.0}},
		{"id":"B", "layer":2, "kind":"text", "start":0.0, "end":4.0, "properties":{"text":"B","scale":0.75,"x":190.0}}
	]})
	board.select_track(0)
	board.seek(1.0)
	await _settle()
	var row: TrackBar = board._property_rows.scale.input
	var other: TrackBar = board._property_rows.x.input
	var field := row.get_line_edit()
	var tag := how + " " + text
	var initial := board.shot.duplicate(true)
	var hits: Array[float] = []
	row.value_changed.connect(func(v: float) -> void: hits.append(v))
	await _click_control(row.bar, row.bar.size * 0.5)
	for ch in text:
		_key(ch.unicode_at(0), ch.unicode_at(0))
	await _settle()
	_check(field.has_focus() and row.editing and field.text == text and board.shot == initial and hits.is_empty(), tag + " 実入力陽性・未確定")
	await _finish(board, other, how)
	var value: float = float(board.shot.tracks[0].properties.scale)
	var hist := int(board.get_edit_history().position)
	var left := not is_instance_valid(field) or not field.has_focus()
	var stale := is_instance_valid(row) and row.editing
	print("CASE ",tag," scale=",value," other=",board.shot.tracks[1].properties.scale,
		" history=",hist," hits=",hits," unfocused=",left," editing=",stale," selection=",board.selected)
	_check(left and not stale, tag + " 旧入力欄から離脱")
	var actual_target := how in ["click timeline band","click preview text","Alt+click preview text",
		"preview after Enter","preview after Escape","replace selection","hover preview and replace"]
	if actual_target:
		_check(board.selected == 1, tag + " 別帯の選択陽性")
	_check(is_equal_approx(value,want) and board.shot.tracks[1] == initial.tracks[1] and board.time == 1.0, tag + " 式結果・別帯・時刻")
	if how == "press plus":
		_check(hist == 2 and hits == [125.0] and board.shot.tracks[0].properties.x > 100.0,
			tag + " 元の式と次の＋が独立の履歴")
		_check(board.undo_edit() and board.shot.tracks[0].properties.x == 100.0
			and board.shot.tracks[0].properties.scale == 1.25, tag + " ＋だけのUndo")
		_check(board.undo_edit() and board.shot == initial and not board.is_edit_dirty(), tag + " 式だけのUndo")
	else:
		var expected_history := 0 if is_equal_approx(want,1.0) else 1
		_check(hist == expected_history and hits.size() == expected_history, tag + " 確定と通知は重複なし")
		if expected_history == 1:
			var edited := board.shot.duplicate(true)
			_check(board.undo_edit() and board.shot == initial and not board.is_edit_dirty()
				and board.get_edit_history().position == 0, tag + " 一度のUndoで全体復元")
			_check(board.redo_edit() and board.shot == edited and board.get_edit_history().position == 1,
				tag + " 一度のRedoで正しい帯だけに戻る")
	await _settle()

# 入力欄のショートカットと作品のショートカットを、同じ履歴の一続きで確かめる。
func _chain_type(text: String) -> void:
	for character in text:
		var code := character.unicode_at(0)
		_key(code, code)

func _chain_next(board: Board, id: String, selected: int, alt := false) -> void:
	var guide: Control = board._object_guide
	var item: Dictionary = guide._item(id)
	if not _check(item.has("quad"), "shape " + id):
		return
	var quad: PackedVector2Array = item.quad
	await _click_control(guide,quad[0].lerp(quad[2],0.5),alt)
	_check(board.selected == selected,"actual preview selection " + id)

func _chain_row(board: Board) -> TrackBar:
	return board._property_rows.scale.input

func _chain_type_at(board: Board, text: String, hits: Array[float]) -> LineEdit:
	var row := _chain_row(board)
	var field := row.get_line_edit()
	row.value_changed.connect(func(v: float) -> void: hits.append(v))
	await _click_control(row.bar,row.bar.size*0.5)
	_chain_type(text)
	await _settle()
	_check(field.has_focus() and row.editing and field.text == text and hits.is_empty(),
		"typing is live " + text)
	return field

func _chain_snapshot(board: Board, model: Dictionary, hist: int, dirty: bool, tag: String) -> void:
	print("STATE ", tag, " A=", board.shot.tracks[0].properties.scale, " B=", board.shot.tracks[1].properties.scale,
		" pos=", board.get_edit_history().position, " dirty=", board.is_edit_dirty())
	_check(board.shot == model and board.time == 1.0, tag + " exact shot/time")
	_check(board.get_edit_history().position == hist and board.is_edit_dirty() == dirty,
		tag + " exact history/dirty")

func _shortcut_workflow(board: Board, extent: Vector2i, through_enter: bool) -> void:
	print("WORKFLOW ",extent," prior_enter=",through_enter)
	board.edit_shot({"duration":8.0,"layer_order":"free","tracks":[
		{"id":"A","kind":"text","layer":1,"start":0.0,"end":4.0,"properties":{"scale":1.0,"x":100.0,"text":"A"}},
		{"id":"B","kind":"text","layer":2,"start":0.0,"end":4.0,"properties":{"scale":0.75,"x":230.0,"text":"B"}}]})
	board.select_track(0)
	board.seek(1.0)
	await _settle()
	var initial := board.shot.duplicate(true)
	var edited := initial.duplicate(true)
	edited.tracks[0].properties.scale = 1.25
	var initial_hits: Array[float] = []
	await _chain_type_at(board,"5^3",initial_hits)
	if through_enter:
		_key(KEY_ENTER)
		await _settle()
	await _chain_next(board,"B",1)
	_chain_snapshot(board,edited,1,true,"first blur to B")
	_check(initial_hits == [125.0],"first notification once")
	if board.shot != edited:
		print("Short chain stopped because the required commit did not occur.")
		return

	await _chain_next(board,"A",0)
	var invalid_hits: Array[float] = []
	var field := await _chain_type_at(board,"5**3",invalid_hits)
	_key(KEY_Z,0,false,true)
	await _settle()
	var after_text_undo := field.text
	_check(field.has_focus() and after_text_undo != "5**3" and invalid_hits.is_empty(),
		"Ctrl+Z while typing changes text, not document")
	_chain_snapshot(board,edited,1,true,"text undo")
	_key(KEY_Z,0,true,true)
	await _settle()
	_check(field.has_focus() and field.text == "5**3" and invalid_hits.is_empty(),
		"Ctrl+Shift+Z while typing restores text")
	_chain_snapshot(board,edited,1,true,"text redo")
	await _chain_next(board,"B",1,true)
	_chain_snapshot(board,edited,1,true,"invalid text dismissed")
	_check(invalid_hits.is_empty(),"invalid does not notify")

	await _chain_next(board,"A",0)
	var eq_hits: Array[float] = []
	await _chain_type_at(board,"5^3",eq_hits)
	await _chain_next(board,"B",1)
	_chain_snapshot(board,edited,1,true,"same result")
	_check(eq_hits.is_empty(),"same result does not notify")

	await _chain_next(board,"A",0)
	var round_hits: Array[float] = []
	var delta := _chain_row(board).step * 0.25
	_check(delta>0 and float(String.num(delta,12))>0,"rounding test uses real step and nonzero quarter tick")
	await _chain_type_at(board,"125+"+String.num(delta,12),round_hits)
	await _chain_next(board,"B",1)
	_chain_snapshot(board,edited,1,true,"same after rounding")
	_check(round_hits.is_empty(),"rounding to existing value does not notify")

	await _chain_next(board,"A",0)
	var esc_hits: Array[float] = []
	await _chain_type_at(board,"7^2",esc_hits)
	_key(KEY_ESCAPE)
	await _settle()
	await _chain_next(board,"B",1)
	_chain_snapshot(board,edited,1,true,"Escape on non-default value")
	_check(esc_hits.is_empty(),"Escape does not notify")

	board._timeline.grab_focus()
	await _settle()
	_check(root.gui_get_focus_owner() == board._timeline,"document shortcut owner is the timeline, not LineEdit")
	_key(KEY_Z,0,false,true,true)
	await _settle()
	_chain_snapshot(board,edited,1,true,"Ctrl+Alt+Z does not undo")
	_key(KEY_Z,0,false,true)
	await _settle()
	_chain_snapshot(board,initial,0,false,"document Ctrl+Z")
	_key(KEY_Y,0,false,true)
	await _settle()
	_chain_snapshot(board,edited,1,true,"document Ctrl+Y")
	_key(KEY_Z,0,false,true)
	await _settle()
	_chain_snapshot(board,initial,0,false,"document second Ctrl+Z")
	_key(KEY_Z,0,true,true)
	await _settle()
	_chain_snapshot(board,edited,1,true,"document Ctrl+Shift+Z")
	_check(initial_hits == [125.0] and invalid_hits.is_empty() and eq_hits.is_empty()
		and round_hits.is_empty() and esc_hits.is_empty(),"original field not called again across model edits")

func _run() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		printerr("この試験はDummy音声で実行します。")
		quit(2)
		return
	var run_args := OS.get_cmdline_user_args()
	var only_chain := "--formula-shortcuts-only" in run_args
	var enter_control := "--formula-enter-control" in run_args
	if enter_control and not only_chain:
		printerr("Enter対照はショートカットの個別検査と組み合わせます。")
		quit(2)
		return
	var chain_good := 0
	var chain_bad := 0
	root.gui_embed_subwindows=true
	root.mode=Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size=extent
		root.content_scale_size=extent
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		print("EXTENT ",extent)
		if not only_chain:
			for item in [["click preview text","5^3",1.25],["Alt+click preview text","5^3",1.25],
				["click preview text","5**3",1.0],["preview after Escape","5^3",1.0],
				["preview after Enter","5^3",1.25],["click timeline band","5^3",1.25],
				["Tab","5^3",1.25],["Shift+Tab","5^3",1.25],["Keypad Enter","5^3",1.25],
				["replace selection","5^3",1.0],["hover preview and replace","5^3",1.0],
				["press plus","5^3",1.25]]:
				await _case(board,item[0],item[1],item[2])
		var previous_good := _good
		var previous_bad := _bad
		await _shortcut_workflow(board, extent, enter_control)
		chain_good += _good - previous_good
		chain_bad += _bad - previous_bad
		board.free()
		await _settle()
	print("NUMBER_BLUR_SHORTCUTS ",chain_good,"/",chain_bad)
	print("NUMBER_BLUR ",_good,"/",_bad)
	quit(int(_bad>0))
