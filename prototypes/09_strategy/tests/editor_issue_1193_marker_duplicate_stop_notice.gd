# #1193: 本物のタイムラインに合成入力を通し、目印の重複拒否と案内だけを採点する。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const REASON := "同じ時刻にクリック待ちは1つだけ置けます。"
var pass_count := 0
var fail_count := 0
var gates := 0
var actual_reasons := []
const UiFont := preload("res://scripts/strategy/cutscene_ui_font.gd")

func _initialize() -> void:
	_run.call_deferred()

func _settle() -> void:
	await process_frame
	await process_frame

func _check(ok: bool, label: String) -> void:
	if ok:
		pass_count += 1
	else:
		fail_count += 1
		print("1193_CHECK_FAIL ", label)

func _positions(t: Control, at: float) -> Vector2:
	var y: float = (t.MARKER_TOP + t.MARKER_BOTTOM) / 2.0 + t._scroll_y()
	return t.get_global_transform_with_canvas() * Vector2(t.pixel(at), y)

func _motion(p: Vector2, hold: bool, from: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.window_id = root.get_window_id()
	e.position = p
	e.global_position = p
	e.relative = p - from
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if hold else 0
	root.push_input(e, true)

func _button(p: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.window_id = root.get_window_id()
	e.position = p
	e.global_position = p
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	e.pressed = down
	root.push_input(e, true)

func _escape() -> void:
	for down: bool in [true,false]:
		var e := InputEventKey.new()
		e.window_id = root.get_window_id()
		e.keycode = KEY_ESCAPE
		e.physical_keycode = KEY_ESCAPE
		e.pressed = down
		root.push_input(e, true)

func _trace(t: Control, board: Control, from: float, to: float, idx: int, escaping: bool, key: String) -> Dictionary:
	var seen := {"down":0, "motion":0, "up":0, "esc":0, "xmove":0.0, "xup":0.0, "local":Vector2.ZERO}
	var ingest := func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			var slot := "down" if e.pressed else "up"
			seen[slot] += 1
			if not e.pressed:
				seen.xup = e.position.x
				seen.local = e.position
		elif e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
			seen.motion += 1
			seen.xmove = e.position.x
		elif e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
			seen.esc += 1
	t.gui_input.connect(ingest)
	var a := _positions(t,from)
	var z := _positions(t,to)
	var doc: Dictionary = board.shot.duplicate(true)
	var history: Dictionary = board.get_edit_history()
	_motion(a,false,a)
	_button(a,true)
	await _settle()
	var grabbed: int = t.marker_drag
	_motion(z,true,a)
	await _settle()
	var draft: float = t._marker_preview
	var requested: float = t._marker_drag_time(float(seen.xmove)) if t.marker_drag >= 0 else -1.0
	var temporary_clock: float = board.time
	var clean: bool = board.shot == doc and board.get_edit_history() == history
	var had_focus := root.gui_get_focus_owner() == t
	if escaping:
		_escape()
		await _settle()
	var before_up: int = t.marker_drag
	_button(z,false)
	await _settle()
	t.gui_input.disconnect(ingest)
	var ok: bool = int(seen.down)==1 and int(seen.motion)==1 and int(seen.up)==1 and grabbed==idx \
		and int(seen.esc)==int(escaping) and before_up==(-1 if escaping else idx) \
		and (escaping or is_equal_approx(float(seen.xup),float(seen.xmove))) and had_focus
	print("1193_ROUTE ", key, " routed=", ok, " stats=", seen, " grabbed=", grabbed,
		" before_up=", before_up, " intended=", to, " preview=", draft,
		" exact_request=", "%.17f" % requested, " pre_commit_clean=", clean,
		" temporary_clock=", temporary_clock, " after=", board.time)
	if ok:
		gates += 1
	return {"routed":ok,"exact":requested==to,"requested":requested,"draft":draft,"local":seen.local,
		"clean":clean,"temporary_clock":temporary_clock}

# 枠と文字は表示する側と同じ情報を取り、目印から実入力で到達したときだけ採点する。
func _notice(t: Control) -> Dictionary:
	if not t.has_method("_marker_stop_notice_bounds"):
		return {"bounds":Rect2(), "text":""}
	var bounds: Rect2 = t.call("_marker_stop_notice_bounds", UiFont.regular())
	return {"bounds":bounds, "text":str(t.call("_marker_stop_notice_text", UiFont.regular()))}


# 既存の説明がどこへ届いたかと、目印帯の新しい案内を分ける。
func _without_reason_near_timeline(t: Control, board: Control, at: Vector2) -> Dictionary:
	var line := str(t.get_tooltip(at))
	var source: Control = board._marker_seconds
	var frames: Control = board._marker_frames
	var field_tip := str(source.tooltip_text)
	var frame_tip := str(frames.tooltip_text)
	var kind_tip := str(board._marker_kind.tooltip_text)
	return {"timeline_tooltip":line,"seconds_tooltip":field_tip,"frames_tooltip":frame_tip,
		"kind_tooltip":kind_tip, "reason_near":line.contains(REASON) or field_tip.contains(REASON) or frame_tip.contains(REASON),
		"reason_kind":kind_tip.contains(REASON), "timing_kind_visible":board._marker_kind.is_visible_in_tree()}

func _case(extent: Vector2i) -> bool:
	root.size = extent
	root.content_scale_size = extent
	await _settle()
	var observed := root.get_visible_rect().size
	if observed != Vector2(extent):
		print("1193_UNCONFIRMED_VIEWPORT requested=", extent, " effective=", observed)
		return false
	var tag := "%dx%d" % [extent.x, extent.y]
	print("1193_VIEWPORT ", tag, " effective=", observed, " screen_fit_overridden_in_fixture=true")
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration":8.0,"layer_order":"free","tracks":[
		{"id":"memo-view","kind":"text","start":0.0,"end":8.0,"properties":{"text":"Private test"}}],
		"markers":[{"name":"A stop","time":2.0,"kind":"stop"},{"name":"B stop","time":4.0,"kind":"stop"},
		{"name":"C memo","time":1.0,"kind":"memo"}]})
	var t: Control = board._timeline
	t.fit_view()
	board.seek(0.5)
	await _settle()
	var old: Dictionary = board.shot.duplicate(true)
	var hist: Dictionary = board.get_edit_history()
	var logs: Array = board._edit_log.lines.duplicate()
	var standby := not board._playing
	var refused := await _trace(t,board,4.0,2.0,1,false,tag+" B→A")
	if not refused.routed or not refused.exact:
		print("1193_UNCONFIRMED_EXACT_DROP ", tag, " requested=", "%.17f" % refused.requested)
		board.free()
		return false
	_check(refused.clean and is_equal_approx(refused.temporary_clock,2.0),tag+" 保留中は作品不変・下見だけ追従")
	_check(board.shot==old and board.get_edit_history()==hist and t.marker_drag==-1,
		tag+" 拒否時は既存の待ち両方と履歴を保持")
	var near := _without_reason_near_timeline(t,board,refused.local)
	actual_reasons.append({"dim":tag,"near":near})
	print("1193_REASON ", JSON.stringify({"dim":tag,"near":near}))
	_check(near.reason_kind,tag+" 指定先が重複という種類欄の既存理由")
	var shown := _notice(t)
	_check(shown.text == "2.000秒には『A stop』のクリック待ちがあります。" \
		and shown.bounds.has_area() and t.is_visible_in_tree(),tag+" 拒否した位置に重なる相手と時刻を表示")
	_check(board._edit_log.lines == logs and not board._playing and standby
		and root.gui_get_focus_owner() == t and is_equal_approx(float(board.time),2.0),
		tag+" 案内はログ・再生・焦点・元の試聴時刻を変えない")
	var valid := await _trace(t,board,4.0,3.0,1,false,tag+" B→3")
	if not valid.routed:
		board.free()
		return false
	var changed: Dictionary = old.duplicate(true)
	changed.markers[1].time=valid.requested
	_check(valid.clean and is_equal_approx(valid.requested,3.0) and board.shot==changed
		and board.get_edit_history().position==hist.position+1,tag+" 3秒の正常移動だけ1履歴")
	_check(not str(board._marker_kind.tooltip_text).contains(REASON) and not _notice(t).bounds.has_area(),
		tag+" 次の目印操作は古い案内を消し正常完了")
	_check(board.undo_edit() and board.shot==old and board.redo_edit() and board.shot==changed,
		tag+" Undo/Redoで正しい1件だけ復元")
	board.seek(0.5)
	var esc_history: Dictionary = board.get_edit_history()
	var esc := await _trace(t,board,float(changed.markers[1].time),5.0,1,true,tag+" Esc")
	if not esc.routed:
		board.free()
		return false
	_check(esc.clean and is_equal_approx(esc.temporary_clock,5.0) and is_equal_approx(float(board.time),0.5)
		and board.shot==changed and board.get_edit_history()==esc_history,
		tag+" Esc後の解放で作品/履歴不変・時計復元")
	var memo := await _trace(t,board,1.0,2.0,2,false,tag+" 通過メモ→A")
	if not memo.routed:
		board.free()
		return false
	var next: Dictionary = changed.duplicate(true)
	next.markers[2].time=memo.requested
	_check(memo.clean and memo.exact and board.shot==next
		and board.get_edit_history().position==esc_history.position+1,
		tag+" 通過メモはAの時刻に重ねられ1履歴")
	_check(board.undo_edit() and board.shot==changed and not _notice(t).bounds.has_area(),tag+" メモだけUndo・案内なし")
	var one := await _trace(t,board,3.0,2.0,1,false,tag+" 期限1")
	if not one.routed or not one.exact:
		board.free()
		return false
	await create_timer(1.30).timeout
	var two := await _trace(t,board,3.0,2.0,1,false,tag+" 期限2")
	if not two.routed or not two.exact:
		board.free()
		return false
	await create_timer(1.30).timeout
	_check(_notice(t).bounds.has_area(),tag+" 前の期限に次の案内は消されない")
	await create_timer(1.35).timeout
	_check(not _notice(t).bounds.has_area(),tag+" 最後の案内も一時表示だけ")
	var escape_notice := await _trace(t,board,3.0,2.0,1,false,tag+" 表示のEsc")
	if not escape_notice.routed or not escape_notice.exact:
		board.free()
		return false
	var before_escape := _notice(t)
	var at_escape: float = board.time
	var log_before_escape: Array = board._edit_log.lines.duplicate()
	var edits_before_escape: Dictionary = board.get_edit_history()
	_escape()
	await _settle()
	_check(before_escape.bounds.has_area() and not _notice(t).bounds.has_area()
		and board.get_edit_history() == edits_before_escape and board.shot == changed
		and board._edit_log.lines == log_before_escape and is_equal_approx(float(board.time),at_escape),
		tag+" ドラッグ終了後のEscは案内のみ消去")
	for where: float in [0.125, 7.875]:
		var edge_shot: Dictionary = old.duplicate(true)
		edge_shot.markers[0].time = where
		if where > 1.0:
			edge_shot.markers[0].name = "長い目印".repeat(256)
		board.edit_shot(edge_shot)
		t.fit_view()
		await _settle()
		var edge := await _trace(t,board,4.0,where,1,false,tag+" 帯の端 %.3f" % where)
		if not edge.routed or not edge.exact:
			board.free()
			return false
		var item := _notice(t)
		var bounds: Rect2 = item.bounds
		var detail := "%.3f秒には『%s』のクリック待ちがあります。" % [where, edge_shot.markers[0].name]
		var expected := detail if where < 1.0 else REASON
		if where > 1.0:
			var width := UiFont.regular().get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 12.0
			_check(width > t.size.x - t.LABELS,tag+" 長い相手名は目印帯に入らない対照")
		_check(bounds.has_area() and item.text == expected and bounds.position.x >= t.LABELS
			and bounds.end.x <= t.size.x and bounds.position.y >= t.MARKER_TOP and bounds.end.y <= t.HEADER,
			tag+" 目印帯の端にも案内が収まる %.3f" % where)
		if where < 1.0:
			t.hide()
			await _settle()
			t.show()
			await _settle()
			_check(not _notice(t).bounds.has_area(),tag+" パネル非表示から戻しても旧案内なし")
		else:
			board.edit_shot(old.duplicate(true))
			await _settle()
			_check(not _notice(t).bounds.has_area(),tag+" 場面を替えた後に旧案内なし")
	var focus_ok := await _focus_and_popups(t,board,tag)
	board.free()
	await _settle()
	return focus_ok


# 別欄と自動メニューへの通常入力は、案内を表示する側から奪わない。
func _focus_and_popups(t: Control, board: Control, tag: String) -> bool:
	var e := LineEdit.new()
	e.position = Vector2(100, 90)
	e.size = Vector2(220, 32)
	e.text = "確定していない本文"
	root.add_child(e)
	var panel_one := MenuButton.new()
	var panel_two := MenuButton.new()
	var seen := {"exit":0,"mouse":0,"field_esc":0,"field_down":0,"pop":[0,0]}
	for i in [0,1]:
		var button: MenuButton = [panel_one,panel_two][i]
		button.position = Vector2(330 + i*112, 90)
		button.size = Vector2(106, 30)
		button.text = "独立メニュー%d" % i
		button.focus_mode = Control.FOCUS_ALL
		root.add_child(button)
		button.get_popup().add_item("表示のみ", 1)
		var show := func() -> void: seen.pop[i] += 1
		button.get_popup().about_to_popup.connect(show)
	var track_exit := func() -> void: seen.exit += 1
	var track_mouse := func() -> void: seen.mouse += 1
	var track_field := func(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			seen.field_esc += 1
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			seen.field_down += 1
	t.focus_exited.connect(track_exit)
	t.mouse_exited.connect(track_mouse)
	e.gui_input.connect(track_field)
	await _settle()
	var expected: Dictionary = board.shot.duplicate(true)
	var edits: Dictionary = board.get_edit_history()
	var logs: Array = board._edit_log.lines.duplicate()
	var old_focus := await _trace(t,board,4.0,2.0,1,false,tag+" 別欄の前")
	var now := Time.get_ticks_msec()
	var visible_before: bool = _notice(t).bounds.has_area()
	var over_field: Vector2 = e.get_global_rect().get_center()
	_motion(over_field,false,_positions(t,2.0))
	await _settle()
	_check(visible_before and _notice(t).bounds.has_area() and root.gui_get_focus_owner() == t
		and seen.mouse == 1 and seen.exit == 0,tag+" ポインターの離脱だけでは案内を消さない")
	_button(over_field,true)
	_button(over_field,false)
	await _settle()
	var focused: bool = root.gui_get_focus_owner() == e and seen.exit == 1 and seen.field_down == 1
	_check(old_focus.routed and old_focus.exact and focused and Time.get_ticks_msec() - now < 2100
		and not _notice(t).bounds.has_area(),tag+" 別の入力欄への焦点離脱で案内だけ消去")
	_escape()
	await _settle()
	_check(seen.field_esc == 1 and root.gui_get_focus_owner() == e and e.text == "確定していない本文"
		and not _notice(t).bounds.has_area() and expected == board.shot and edits == board.get_edit_history()
		and logs == board._edit_log.lines and is_equal_approx(float(board.time),2.0),
		tag+" 別欄自身のEsc・本文・時計・履歴を奪わない")
	for i in [0,1]:
		var button: MenuButton = [panel_one,panel_two][i]
		var again := await _trace(t,board,4.0,2.0,1,false,tag+" 通常自動メニュー%d の前" % i)
		var showing: bool = _notice(t).bounds.has_area()
		var hit: Vector2 = button.get_global_rect().get_center()
		_motion(hit,false,_positions(t,2.0))
		_button(hit,true)
		_button(hit,false)
		await _settle()
		var popup := button.get_popup()
		var opened: bool = popup.visible and seen.pop[i] == 1 and seen.pop[1-i] == i
		_check(again.routed and again.exact and showing and opened,tag+" 次回案内と自動メニューそれぞれが正常")
		popup.hide()
		await _settle()
		_check(not popup.visible and expected == board.shot and edits == board.get_edit_history()
			and logs == board._edit_log.lines and is_equal_approx(float(board.time),2.0),
			tag+" メニューの閉じ方・他メニュー・作品を変えない")
	t.focus_exited.disconnect(track_exit)
	t.mouse_exited.disconnect(track_mouse)
	e.free()
	panel_one.free()
	panel_two.free()
	await _settle()
	return old_focus.routed and focused and seen.field_esc == 1


func _run() -> void:
	root.mode=Window.MODE_WINDOWED
	root.gui_embed_subwindows=true
	var fit := root.get_node_or_null("ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var completed := 0
	for dim: Vector2i in [Vector2i(1920,1080),Vector2i(1366,768)]:
		if await _case(dim):
			completed += 1
	print("1193_RESULT cases=",completed," gates=",gates," checks=",pass_count,"/",fail_count,
		" reason_observations=",actual_reasons.size())
	if completed!=2 or gates!=24:
		quit(2)
		return
	print("元1193 目印の重複案内 成功 %d 件、失敗 %d 件" % [pass_count,fail_count])
	quit(int(fail_count>0))
