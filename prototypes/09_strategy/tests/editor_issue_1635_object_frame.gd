extends "res://tests/editor_issue_1635_panel_lists.gd"


var _logic_only := OS.get_cmdline_user_args().has("--object-fill-logic")
var _fill_samples := 0


func _settle() -> void:
	if _logic_only and DisplayServer.get_name() == "headless":
		await process_frame
		await process_frame
	else:
		await super._settle()


# 別々の実画素2走査線。見出し・文字・鍵・枠を拾った測定は有効にしない。
func _expect_fill(panel: Control, row: int, expected: String, stage: String) -> void:
	if _logic_only:
		return
	_fill_samples += 1
	var h: Window = panel.get_window()
	var im := h.get_texture().get_image()
	if im == null or im.get_width() <= 1 or im.get_height() <= 1:
		_check(false, stage + " readback unavailable")
		return
	var width: int = panel._width()
	var y: float = panel._row_top() + row * panel.LIST_ROW - roundi(panel._scroll.value * panel.LIST_ROW)
	var t: Transform2D = h.get_final_transform() * panel.get_global_transform_with_canvas()
	var area := Rect2i(Vector2i.ZERO, im.get_size())
	var scanlines := {}
	var histogram := {}
	var valid: bool = y >= panel._row_top() and y + 2.5 < panel.size.y and width - 48 > 96
	for by: float in [1.5, 2.5]:
		var points := {}
		for x: int in range(96, mini(160, width - 48)):
			var px := Vector2i((t * Vector2(x + 0.5, y + by)).floor())
			if not area.has_point(px):
				valid = false
				break
			scanlines[px.y] = true
			if not points.has(px):
				points[px] = true
				var code := im.get_pixelv(px).to_html(false)
				histogram[code] = int(histogram.get(code, 0)) + 1
		valid = valid and points.size() >= 32
	_check(valid and scanlines.size() == 2 and histogram.size() == 1 and histogram.has(expected),
		"%s %s row %d: expected #%s, captured %s" % [root.content_scale_size, stage, row, expected, histogram])


# 選択IDとホバーは別。既存の明示複数選択をタイムラインから渡す。
func _check_selected_fill(board: Control, panel: Control) -> void:
	var saved: Dictionary = board.shot.duplicate(true)
	var history: Dictionary = board.get_edit_history().duplicate(true)
	_check(panel._selected_ids().keys() == ["t3"] and panel._hover == 0, "同名のt2とt3の選択をIDで区別")
	_expect_fill(panel, 0, "606060", "未選択のホバー")
	_expect_fill(panel, 1, "7070c0", "t3選択")
	_send(panel, 64, 0)
	await _settle()
	_check(panel._hover == 1 and panel._selected_ids().has("t3"), "選択した行をホバー")
	_expect_fill(panel, 0, "202020", "ホバー外の未選択")
	_expect_fill(panel, 1, "7070c0", "選択とホバーの重なり")
	board._timeline._set_box_selection({"t2": true, "t3": true})
	_send(panel, 36, 0)
	await _settle()
	_check(panel._selected_ids().size() == 2 and panel._selected_ids().has("t2")
		and panel._selected_ids().has("t3"), "タイムライン明示選択の2ID")
	_expect_fill(panel, 0, "7070c0", "複数選択t2")
	_expect_fill(panel, 1, "7070c0", "複数選択t3")
	await _click(panel, 52, 1)
	_send(panel, 36, 0)
	await _settle()
	_check(panel._selected_ids().keys() == ["t3"] and panel._hover == 0, "通常クリックでt3単独に戻る")
	_expect_fill(panel, 0, "606060", "複数から外れたホバー")
	_check(board.shot == saved and board.get_edit_history() == history, "色と選択で作品と履歴は変えない")


func _send(panel: Control, y: int, button: int, down := false) -> void:
	var point := panel.get_global_transform_with_canvas() * Vector2(52, y)
	var event: InputEventMouse
	if button:
		var click := InputEventMouseButton.new()
		click.button_index = button
		click.pressed = down
		event = click
	else:
		event = InputEventMouseMotion.new()
		event.button_mask = MOUSE_BUTTON_MASK_RIGHT if down else 0
	event.global_position = point
	event.position = point
	panel.get_window().push_input(event, true)


func _right(panel: Control, shift: int) -> void:
	_send(panel,93,0)
	_send(panel,93,MOUSE_BUTTON_RIGHT,true)
	await _settle()
	_check(panel.get_window().find_child("StoryListMenu",true,false) == null,"押した時点ではメニューなし")
	_send(panel,93 + shift,0,true)
	_send(panel,93 + shift,MOUSE_BUTTON_RIGHT)
	await _settle()


func _item(index: int, start: float, end: float) -> Dictionary:
	return {"kind":"text","id":"t%d" % index,"layer":index+1,"name":"円","properties":{"text":"円"},"start":start,"end":end}



# 同じIDが別の編集面にあっても、古い右押下で新しい行を選ばない。
func _context_owner_case(extent: Vector2i, mode: String) -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var target := _item(0,0,3)
	target.name = "元の帯"
	var sentinel := _item(1,0,3)
	board.edit_shot({"duration":4.0,"layer_order":"free","tracks":[target,sentinel]})
	board._panel_layout._set_open("objects",true)
	board._select_band(1,false)
	await _settle()
	var panel: Control = board._objects
	var original: Dictionary = board.shot
	var label := "%s 右メニューの元編集面 %s" % [extent,mode]
	var delivery := [0,0]
	var watch := func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
			delivery[0 if event.pressed else 1] += 1
	panel.gui_input.connect(watch)
	_send(panel,36,0)
	_send(panel,36,MOUSE_BUTTON_RIGHT,true)
	await _settle()
	_check(panel.rows == [0,1] and panel._right_origin != Vector2.INF
		and delivery == [1,0] and root.find_child("StoryListMenu",true,false) == null,
		label + " 本物の行へ未解放の押下1回")
	if mode != "same":
		var replacement := _item(0,0,3)
		replacement.name = "新しい帯"
		if mode == "other-id":
			replacement.id = "separate"
		board.edit_shot({"duration":4.0,"layer_order":"free","tracks":[replacement,_item(1,0,3)]})
		board._select_band(1,false)
		await _settle()
	var history: Dictionary = board.get_edit_history().duplicate(true)
	var snapshot: Dictionary = board.shot.duplicate(true)
	var same: bool = mode == "same"
	_check(panel == board._objects and panel.rows == [0,1] and board.selected == 1
		and is_same(board.shot,original) == same, label + " 保存先を独立比較")
	_send(panel,36,MOUSE_BUTTON_RIGHT)
	await _settle()
	var popup := root.find_child("StoryListMenu",true,false) as PopupMenu
	_check(delivery == [1,1], label + " 本物の行へ通常の解放1回")
	_check((popup != null and popup.visible) == same, label + " 有効な元編集面だけメニュー")
	_check(board.selected == (0 if same else 1), label + " 元の帯だけ選択")
	if popup != null and popup.visible:
		popup.hide()
		await _settle()
	if not same:
		_send(panel,36,0)
		_send(panel,36,MOUSE_BUTTON_RIGHT,true)
		await _settle()
		_send(panel,36,MOUSE_BUTTON_RIGHT)
		await _settle()
		popup = root.find_child("StoryListMenu",true,false) as PopupMenu
		_check(delivery == [2,2] and popup != null and popup.visible and board.selected == 0,
			label + " 取り消した直後の新しい右クリックは有効")
		if popup != null and popup.visible:
			popup.hide()
			await _settle()
	_check(board.shot == snapshot and board.get_edit_history() == history, label + " 作品・履歴を変えない")
	board.free()
	await _settle()


func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var tracks := [_item(0,40.0/30,4),_item(1,0,22.0/30),_item(2,0,4),_item(3,0,4)]
		for i in range(4,56):
			tracks.append(_item(i,2,3))
		board.edit_shot({"duration":4.0,"layer_order":"free","tracks":tracks})
		board._panel_layout._set_open("objects",true)
		var panel := board._objects
		await _settle()
		if extent.x == 1920:
			var split := board.find_child("StoryColumnSplit",true,false) as SplitContainer
			split.split_offset += int(panel.size.x) - 360
			await _settle()
		var original := board.shot.duplicate(true)
		board.seek(21.0/30)
		_check(panel.rows == [1,2,3],"21コマ目")
		_send(panel,36,0)
		_send(panel,36,MOUSE_BUTTON_RIGHT,true)
		var old_selection := board.selected
		board._set_playing(true)
		board._process(1.0/30)
		board._set_playing(false)
		_send(panel,36,MOUSE_BUTTON_RIGHT)
		await _settle()
		_check(root.find_child("StoryListMenu",true,false) == null and board.selected == old_selection,"右押下中に行が変わったら中止")
		_check(panel.rows == [2,3],"再生で22コマへ %s" % str(panel.rows))
		_check(panel._row_at(Vector2(52,50)) == 0 and panel._row_at(Vector2(52,51)) == 1,"28px間隔")
		await _click(panel,52,1)
		_check(board.selected == 3,"現在の2行目")
		_send(panel,36,0)
		await _settle()
		await _check_selected_fill(board, panel)
		var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not capture.is_empty():
			root.get_texture().get_image().get_region(Rect2i(panel.get_global_rect())).save_png(capture.replace(".png","-%d.png" % extent.y))
		board._remove_bands(false)
		_check(panel.rows == [2], "同じ時刻でも削除で更新")
		_check(board.undo_edit() and panel.rows == [2,3], "取り消しで復帰")
		board.seek(40.0/30)
		_check(panel.rows == [0,2,3],"開始コマで出現")
		board.seek(4.0)
		_check(panel.rows == [0,2,3],"最終表示コマ")
		board.seek(0.0)
		_check(panel.rows == [1,2,3],"逆向きに移動")
		board.seek(2.0)
		_check(panel.rows.size() == 55,"多数の帯")
		await _right(panel,-14)
		_check(panel._scroll.value == 0.5 and panel._row_at(Vector2(52,37)) == 1,"半行送り")
		await _right(panel,-42)
		board.seek(2.5)
		_check(panel._scroll.value == 2 and board.selected == 3,"再生位置だけの変更で右送り維持")
		_check(board.find_child("StoryListMenu",true,false) == null and board.shot == original,"ドラッグで選択や作品を変えない")
		await _right(panel,0)
		var popup := root.find_child("StoryListMenu",true,false) as PopupMenu
		_check(popup != null and popup.visible and popup.get_item_text(0) == "切り取り" and board.selected == 5,"右クリックの対象")
		if popup:
			popup.hide()
			await _settle()
		board._panel_layout._detach("objects")
		await _settle()
		panel._scroll.value = 0
		await _settle()
		await _right(panel,-56)
		_check(panel.get_window() != root and panel._scroll.value == 2,"別窓2行送り")
		await _click(panel,50,0)
		_check(board.selected == 3,"別窓で送り後の選択")
		board.seek(22.0/30)
		await _settle()
		_check(panel.rows == [2,3] and panel._scroll.value == 0,"別窓でも時刻追従")
		_check(panel._selected_ids().keys() == ["t3"], "別窓の同じ選択ID")
		_expect_fill(panel, 1, "7070c0", "別窓t3")
		await _click(panel,panel.size.x - 36,0)
		_check(board.shot.tracks[2].get("locked",false) and panel.rows == [2,3],"対象がずれず施錠")
		await _click(panel,52,1) # 鍵ボタンの直後と、通常選択中の拒否は分けて確認する。
		var lock_history: Dictionary = board.get_edit_history().duplicate(true)
		await _click(panel,52,0)
		_check(panel._selected_ids().keys() == ["t3"] and board.shot.tracks[2].get("locked", false)
			and board.get_edit_history() == lock_history, "鍵を掛けた帯は選択に入らない")
		await _click(panel,panel.size.x - 14,1)
		_check(board._preview_state(board.shot.tracks[3]) == "非表示" and panel.rows == [2,3],"非表示も残る")
		board._panel_layout._integrate("objects")
		await _settle()
		_send(panel,36,0)
		await _settle()
		_check(panel.get_window() == root and panel._hover == 0 and board.shot.tracks[2].get("locked", false)
			and not panel._selected_ids().has("t2"), "統合に戻した施錠行でホバーだけを確認")
		_expect_fill(panel, 0, "606060", "未選択で施錠したホバー")
		board.free()
		await _settle()
		for mode: String in ["same", "other-id", "same-id"]:
			await _context_owner_case(extent,mode)
	_check(_fill_samples == (0 if _logic_only else 18), "実描画条件の総数")
	print("OBJECT_FILL_READBACK ", _fill_samples)
	print("コマの一覧 成功 %d 失敗 %d" % [passed,failed])
	print("コマの一覧 成功 %d 件、失敗 %d 件" % [passed,failed])
	quit(int(failed > 0))
