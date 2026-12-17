extends "res://tests/editor_issue_1642_preview_zoom.gd"


func _mouse(win: Window, point: Vector2, index: int, down := true, ctrl := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = index
	event.pressed = down
	event.ctrl_pressed = ctrl
	win.push_input(event, true)


func _move(win: Window, point: Vector2, mask: int) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.button_mask = mask
	win.push_input(event, true)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var vertex_only := "--wheel-vertex-hover-only" in args
	var pan_only := "--wheel-pan-release-only" in args
	if vertex_only and pan_only:
		printerr("虫眼鏡の試験：--wheel-vertex-hover-only と --wheel-pan-release-only は同時に指定できません。")
		quit(2)
		return
	var ops := preload("res://scripts/strategy/cutscene_common_ops.gd")
	ops.path = "user://lens_mouse_%d.cfg" % Time.get_ticks_usec()
	ops.load_settings()
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		if not pan_only:
			await _check_wheel_vertex_hover(extent)
		if not vertex_only:
			await _check_orphan_middle_pan(extent, false)
			if not pan_only:
				await _check_orphan_middle_pan(extent, true)
		if vertex_only or pan_only:
			continue
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":8.0,"tracks":[]})
		board.add_short_text()
		board.seek(1.0)
		var original := board.shot.duplicate(true)
		var canvas := board._canvas
		var lens := board._preview_row.lens
		await _settle()
		for separate in [false,true]:
			if separate:
				board._panel_layout._detach("preview")
				await _settle()
				canvas.get_window().size = Vector2i(1100,700)
				await _settle()
			var win := canvas.get_window()
			_check_lens_tooltip(board, win, "%dx%d / %s" % [extent.x, extent.y, "別窓" if separate else "統合"])
			var key := lens.key.get_global_rect().get_center()
			board._set_preview_percent(0)
			_mouse(win,key,MOUSE_BUTTON_LEFT)
			await _settle()
			_check(lens.readout.visible and lens.readout.text == "WindowSize","左押下で枠合わせ表示")
			_move(win,key+Vector2.UP*20,MOUSE_BUTTON_MASK_LEFT)
			_check(canvas.editor_percent > 0 and lens.readout.text.ends_with("%"),"上ドラッグで倍率表示")
			_mouse(win,key+Vector2.UP*20,MOUSE_BUTTON_LEFT,false)
			_check(not lens.readout.visible and not lens.menu.visible,"解放で閉じる")
			board._set_preview_percent(50)
			_move(win,key,0)
			_mouse(win,key,MOUSE_BUTTON_RIGHT)
			_mouse(win,key,MOUSE_BUTTON_RIGHT,false)
			await _settle()
			_check(lens.menu.visible and lens.menu.item_count == 8,"右クリック8項目")
			_check(lens.menu.is_item_checked(2) and not lens.menu.is_item_checked(0),"50%チェック")
			lens.menu.hide()
			await _settle()
			lens.menu.id_pressed.emit(200)
			await _settle()
			_check(canvas.editor_percent == 200,"倍率選択")
			var anchor := canvas.size * Vector2(0.34,0.64)
			var point := canvas.global_position + anchor
			var before: Vector2 = canvas._stage_view().affine_inverse() * anchor
			_mouse(win,point,MOUSE_BUTTON_WHEEL_UP,true,true)
			_mouse(win,point,MOUSE_BUTTON_WHEEL_UP,false,true)
			var after: Vector2 = canvas._stage_view().affine_inverse() * anchor
			_check(canvas.editor_percent == 220 and before.distance_to(after)<0.01,"ポインタ基準の拡大")
			_mouse(win,point,MOUSE_BUTTON_WHEEL_DOWN,true,true)
			_mouse(win,point,MOUSE_BUTTON_WHEEL_DOWN,false,true)
			_check(canvas.editor_percent == 198 and before.distance_to(canvas._stage_view().affine_inverse() * anchor)<0.01,"ポインタ基準の縮小")
			var pan: Vector2 = canvas.current_pan()
			_mouse(win,point,MOUSE_BUTTON_MIDDLE)
			_move(win,point+Vector2(50,20),MOUSE_BUTTON_MASK_MIDDLE)
			_mouse(win,point+Vector2(50,20),MOUSE_BUTTON_MIDDLE,false)
			_check(canvas.current_pan().distance_to(pan+Vector2(50,20))<0.01,"中ボタンで移動")
			_move(win,key,0)
			_mouse(win,key,MOUSE_BUTTON_RIGHT)
			_move(win,key-Vector2(30,10),MOUSE_BUTTON_MASK_RIGHT)
			_mouse(win,key-Vector2(30,10),MOUSE_BUTTON_RIGHT,false)
			_check(not lens.menu.visible and canvas.current_pan().distance_to(pan+Vector2(20,10))<0.01,"右ドラッグで移動")
			board._set_preview_percent(200,Vector2.ONE*9000)
			_check(canvas._stage_view().origin.length()<0.01,"端で停止")
			board._set_preview_percent(25,Vector2.ONE*9000)
			_check(canvas.current_pan().length()<0.01,"収まる軸を中央に戻す")
			var time := board.time
			_mouse(win,point,MOUSE_BUTTON_WHEEL_DOWN)
			_mouse(win,point,MOUSE_BUTTON_WHEEL_DOWN,false)
			_check(is_equal_approx(board.time,time+1.0/60),"ホイールで1コマ")
			_check(original == board.shot,"作品の値は不変")
			var drag_at := canvas.global_position + canvas.size * 0.5
			_mouse(win,drag_at,MOUSE_BUTTON_LEFT)
			_check(not board._object_guide._drag.is_empty(),"操作枠でドラッグ開始")
			var held_time := board.time
			_mouse(win,drag_at,MOUSE_BUTTON_WHEEL_UP,true,true)
			_mouse(win,drag_at,MOUSE_BUTTON_WHEEL_UP,false,true)
			_mouse(win,drag_at,MOUSE_BUTTON_WHEEL_DOWN)
			_mouse(win,drag_at,MOUSE_BUTTON_WHEEL_DOWN,false)
			_check(canvas.editor_percent == 25 and board.time == held_time,"編集ドラッグ中の倍率と時刻を保持")
			_mouse(win,drag_at,MOUSE_BUTTON_LEFT,false)
			if not separate and extent.x == 1920 and OS.get_environment("VAHREN_BAND_CAPTURE"):
				board._set_preview_percent(50)
				_mouse(win,key,MOUSE_BUTTON_LEFT)
				await _settle()
				win.get_texture().get_image().save_png(OS.get_environment("VAHREN_BAND_CAPTURE"))
				_mouse(win,key,MOUSE_BUTTON_LEFT,false)
			_check_pan_zoom(win, board)
			_check(ops.save({ops.WHEEL: true}), "中ボタンの読み替えを有効にする")
			board._set_preview_percent(200)
			_move(win, point, 0)
			await _settle()
			var hovered := win.gui_get_hovered_control()
			_check(hovered != null and board._preview_stage.is_ancestor_of(hovered) or hovered == board._preview_stage, "映像面にカーソル")
			_check(win.find_child("StoryCommonOps", true, false) != null or not separate, "別窓にも共通操作を接続")
			var base: Vector2 = canvas.current_pan()
			_mouse(win, point, MOUSE_BUTTON_MIDDLE)
			_move(win, point + Vector2(34, 16), MOUSE_BUTTON_MASK_MIDDLE)
			_mouse(win, point + Vector2(34, 16), MOUSE_BUTTON_MIDDLE, false)
			await _settle()
			_check(canvas.current_pan().distance_to(base + Vector2(34, 16)) < 0.01, "中ドラッグを優先 "+str(extent)+" 別窓 "+str(separate))
			for popup: PopupMenu in win.find_children("*", "PopupMenu", true, false):
				if popup.visible:
					_check(false, "中ドラッグでメニューを開かない "+str(popup.name))
					popup.hide()
			ops.save({})
			if DisplayServer.get_name() == "Windows":
				await _check_tip_motion(board, win)
		board._panel_layout._integrate("preview")
		await _settle()
		if DisplayServer.get_name() == "Windows":
			await _check_tip_rejoined(board)
		board.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ops.path))
	print("虫眼鏡 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed>0))


# ウィンドウ位置や実画素を読まない頂点確認だけは、隔離headlessでも同じGUI経路へ送れる。
func _wait_vertex_layout() -> void:
	if DisplayServer.get_name() == "headless":
		for frame in 3:
			await process_frame
	else:
		await _settle()


# 軸が中央へ戻る縮小と、ポインター地点が保たれる拡大を同じ選択と入力経路で比べる。
func _check_wheel_vertex_hover(extent: Vector2i) -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board._show_aux_bars(true)
	var image := Image.create_empty(180,180,false,Image.FORMAT_RGBA8)
	image.fill(Color.CORAL)
	var texture := ImageTexture.create_from_image(image)
	var guide := board._object_guide
	const ID := "lens-wheel-vertex"
	const SOURCE := "lens-wheel-vertex-memory.png"
	for centered: bool in [true,false]:
		var zoom := 25 if centered else 100
		var wanted_zoom := 23 if centered else 110
		var tag := "%s / %d→%d%%" % [str(extent), zoom, wanted_zoom]
		var x := 1410.0 if centered else 960.0
		var y := 670.0 if centered else 590.0
		board.edit_shot({"duration": 4.0, "layer_order": "free", "tracks": [
			{"id": ID, "kind": "portrait", "layer": 1, "source": SOURCE, "start": 0.0, "end": 4.0,
				"properties": {"x": x, "y": y, "scale": 1.0}}]})
		board.select_track(0)
		board.seek(1.25)
		board._set_preview_percent(zoom)
		await _wait_vertex_layout()
		board._canvas._textures[SOURCE] = texture
		board._sync_object_guide(board._current())
		await _wait_vertex_layout()
		var handles: Dictionary = guide.handle_points(ID)
		_check(handles.has("vertices"), tag + " 頂点を持つ選択枠")
		if not handles.has("vertices"):
			continue
		var vertices: PackedVector2Array = handles.vertices
		var local_to_window: Transform2D = guide.get_global_transform_with_canvas()
		var center: Vector2 = local_to_window * ((vertices[0] + vertices[2]) * 0.5)
		_move(root, center, 0)
		_mouse(root, center, MOUSE_BUTTON_LEFT)
		_mouse(root, center, MOUSE_BUTTON_LEFT, false)
		await _wait_vertex_layout()
		var old_corner: Vector2 = vertices[2]
		var pointer: Vector2 = local_to_window * old_corner
		_move(root, pointer, 0)
		await _wait_vertex_layout()
		var old_hover := {"id": ID, "part": "vertex", "index": 2}
		var focused := root.gui_get_focus_owner()
		_check(guide._hover == old_hover and focused == guide, tag + " 頂点ホバーと通常の編集フォーカス")
		var original := board.shot.duplicate(true)
		var history := board.get_edit_history()
		var time := board.time
		var dirty := board.is_edit_dirty()
		var moved: Array[int] = []
		var motion := func(event: InputEvent):
			if event is InputEventMouseMotion:
				moved.append(1)
		guide.gui_input.connect(motion)
		var wheel := MOUSE_BUTTON_WHEEL_DOWN if centered else MOUSE_BUTTON_WHEEL_UP
		_mouse(root, pointer, wheel, true, true)
		_mouse(root, pointer, wheel, false, true)
		await _wait_vertex_layout()
		guide.gui_input.disconnect(motion)
		_check(board._canvas.editor_percent == wanted_zoom and moved.is_empty(), tag + " ポインター移動なしで拡縮")
		var actual: Dictionary = guide._anchor_at(old_corner)
		var new_corner: Vector2 = guide.handle_points(ID).vertices[2]
		var distance: float = (new_corner-old_corner).length() * root.get_stretch_transform().x.length()
		_check((actual.is_empty() and distance > 7.0) if centered else (actual == old_hover and distance < 0.05),
			tag + " 拡縮後の頂点とポインターの位置は独立に一致または離脱")
		_check(guide._hover == actual, tag + " 強調は止まっているポインターの現在の頂点に一致")
		_check(board.shot == original and board.get_edit_history() == history and board.time == time
			and board.is_edit_dirty() == dirty and guide.selected == PackedStringArray([ID])
			and root.gui_get_focus_owner() == focused, tag + " 作品・履歴・時刻・変更印・選択とフォーカスを維持")
		for down: bool in [true,false]:
			var key := InputEventKey.new()
			key.keycode = KEY_RIGHT
			key.physical_keycode = KEY_RIGHT
			key.pressed = down
			root.push_input(key)
		await _wait_vertex_layout()
		var nudged := original.duplicate(true)
		nudged.tracks[0].properties.x += 1
		var one_edit: bool = board.shot == nudged and board.time == time and board.get_edit_history().position == history.position + 1
		var restored := board.undo_edit()
		_check(one_edit and restored and board.shot == original and board.is_edit_dirty() == dirty
			and board.get_edit_history().position == history.position and board.can_redo_edit(),
			tag + " 通常の右キーが1px動かしUndoは1回だけ")
	board.free()


# Windowへの合成入力はwindow_inputを発行しない。実PopupMenuの子が受けた解放を記録する。
class PanPopupInput extends Node:
	var releases: Array[int] = []
	func _input(event: InputEvent) -> void:
		if event is InputEventMouseButton and not event.pressed:
			releases.append(event.button_index)


func _pan_button(win: Window, point: Vector2, code: MouseButton, down: bool, mask: int, ctrl := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = code
	event.pressed = down
	event.button_mask = mask
	event.ctrl_pressed = ctrl
	win.push_input(event, true)


# 通常の別窓・統合で、ポップアップへ離した後に押していない移動を渡す。
func _check_orphan_middle_pan(extent: Vector2i, detached: bool) -> void:
	const ID := "lens-middle-release"
	var name := "%s %s" % [str(extent), "別窓" if detached else "統合"]
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 4.0, "tracks": [
		{"id": ID, "kind": "text", "layer": 1, "start": 0.0, "end": 4.0,
			"properties": {"text": "中ドラッグ", "x": 960.0, "y": 540.0}}]})
	board.select_track(0)
	board.seek(1.25)
	if detached:
		board._panel_layout._detach("preview")
		await _wait_vertex_layout()
		board._canvas.get_window().size = Vector2i(1100,700)
	board._set_preview_percent(200)
	await _wait_vertex_layout()
	var canvas := board._canvas
	var guide := board._object_guide
	var lens := board._preview_row.lens
	var win := guide.get_window()
	var start: Vector2 = guide.get_global_rect().position + guide.size * Vector2(0.35,0.58)
	var moved := start + Vector2(27,13)
	var later := moved + Vector2(34,20)
	var model := board.shot.duplicate(true)
	var history := board.get_edit_history()
	var dirty := board.is_edit_dirty()
	var time := board.time
	var initial_pan: Vector2 = canvas.current_pan()
	_move(win, start, 0)
	await _wait_vertex_layout()
	_check(win.gui_get_hovered_control() == guide and guide.selected == PackedStringArray([ID])
		and (win != root) == detached, name + " 選択した下見ガイドと窓が入力を所有")
	var input_middle: Array[bool] = []
	var receive_guide := func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE:
			input_middle.append(event.pressed)
	guide.gui_input.connect(receive_guide)
	_pan_button(win, start, MOUSE_BUTTON_MIDDLE, true, MOUSE_BUTTON_MASK_MIDDLE)
	_move(win, moved, MOUSE_BUTTON_MASK_MIDDLE)
	await _wait_vertex_layout()
	_check(lens._panning and canvas.current_pan().is_equal_approx(initial_pan + Vector2(27,13)),
		name + " 中ボタン保持中は普通にパン")
	_pan_button(win, moved, MOUSE_BUTTON_RIGHT, true, MOUSE_BUTTON_MASK_MIDDLE | MOUSE_BUTTON_MASK_RIGHT)
	await _wait_vertex_layout()
	var popups := board.find_children("*", "PopupMenu", true, false).filter(func(menu: PopupMenu): return menu.visible)
	var popup: PopupMenu = popups[0] if popups.size() == 1 else null
	var menu_open := popup != null and popup.name == &"StoryPanelMenu" and popup != win
	_check(menu_open, name + " 下見の既存ポップアップに受け渡す")
	if not menu_open:
		board.free()
		return
	var spy := PanPopupInput.new()
	popup.add_child(spy)
	_pan_button(popup, Vector2(8,8), MOUSE_BUTTON_MIDDLE, false, 0)
	var releases := spy.releases.duplicate()
	_pan_button(popup, Vector2(8,8), MOUSE_BUTTON_RIGHT, false, 0)
	popup.hide()
	await _wait_vertex_layout()
	_check(input_middle == [true] and releases == [MOUSE_BUTTON_MIDDLE] and lens._panning,
		name + " 既存ポップアップだけが中ボタンの解放を受信")
	var last_pan: Vector2 = canvas.current_pan()
	_move(win, later, 0)
	await _wait_vertex_layout()
	_check(canvas.current_pan().is_equal_approx(last_pan) and not lens._panning,
		name + " 押していない移動では前のパンを続けない")
	_check(board.time == time and board.shot == model and board.get_edit_history() == history
		and board.is_edit_dirty() == dirty and guide.selected == PackedStringArray([ID]),
		name + " 時刻、作品、Undo、選択を変えない")
	var restarted: Vector2 = canvas.current_pan()
	var next := later + Vector2(17,9)
	_pan_button(win, later, MOUSE_BUTTON_MIDDLE, true, MOUSE_BUTTON_MASK_MIDDLE)
	_move(win, next, MOUSE_BUTTON_MASK_MIDDLE)
	_check(canvas.current_pan().is_equal_approx(restarted + Vector2(17,9)),
		name + " 新しい中ドラッグを現在位置から開始")
	_pan_button(win, next, MOUSE_BUTTON_MIDDLE, false, 0)
	var stopped: Vector2 = canvas.current_pan()
	_move(win, next + Vector2(15,8), 0)
	_check(not lens._panning and canvas.current_pan().is_equal_approx(stopped),
		name + " 同じ窓での正規解放を変えない")
	_pan_button(win, next, MOUSE_BUTTON_MIDDLE, true, MOUSE_BUTTON_MASK_MIDDLE)
	var anchor: Vector2 = guide.make_canvas_position_local(next)
	var before_zoom: Vector2 = canvas._stage_view().affine_inverse() * anchor
	_pan_button(win, next, MOUSE_BUTTON_WHEEL_UP, true, 0, true)
	_pan_button(win, next, MOUSE_BUTTON_WHEEL_UP, false, 0, true)
	var zoomed: Vector2 = canvas.current_pan()
	var after_zoom: Vector2 = canvas._stage_view().affine_inverse() * anchor
	_move(win, next + Vector2(9,4), MOUSE_BUTTON_MASK_MIDDLE)
	_check(lens._panning and canvas.editor_percent == 220 and before_zoom.is_equal_approx(after_zoom)
		and canvas.current_pan().is_equal_approx(zoomed + Vector2(9,4)),
		name + " 中を保持したCtrl拡縮後は正しくパンを継続")
	_pan_button(win, next + Vector2(9,4), MOUSE_BUTTON_MIDDLE, false, 0)
	_pan_button(win, next, MOUSE_BUTTON_WHEEL_DOWN, true, 0)
	_pan_button(win, next, MOUSE_BUTTON_WHEEL_DOWN, false, 0)
	await _wait_vertex_layout()
	_check(is_equal_approx(board.time, time + 1.0 / 60.0) and board.shot == model
		and board.get_edit_history() == history and guide.selected == PackedStringArray([ID]),
		name + " Ctrlなしホイールは通常どおり1コマ")
	board.free()


# 中ボタンを離さずに拡縮し、次の移動が拡縮後の表示位置から始まることを確認する。
func _check_pan_zoom(win: Window, board: Control) -> void:
	var canvas: Control = board._canvas
	var model: Dictionary = board.shot.duplicate(true)
	var history: Dictionary = board.get_edit_history()
	var time: float = board.time
	var start := canvas.global_position + canvas.size * 0.5 + Vector2(108, 76)
	var cursor := start + Vector2(26, 12)
	for wheel in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		board._set_preview_percent(200)
		_mouse(win, start, MOUSE_BUTTON_MIDDLE)
		_move(win, cursor, MOUSE_BUTTON_MASK_MIDDLE)
		var before: Vector2 = canvas._stage_view().affine_inverse() * (cursor - canvas.global_position)
		_mouse(win, cursor, wheel, true, true)
		_mouse(win, cursor, wheel, false, true)
		var after: Vector2 = canvas._stage_view().affine_inverse() * (cursor - canvas.global_position)
		var pan: Vector2 = canvas.current_pan()
		var level := 220 if wheel == MOUSE_BUTTON_WHEEL_UP else 180
		_check(canvas.editor_percent == level and before.distance_to(after) < 0.01, "中ドラッグ中の拡縮で指す点を維持")
		_move(win, cursor + Vector2.RIGHT, MOUSE_BUTTON_MASK_MIDDLE)
		_check(canvas.current_pan().distance_to(pan + Vector2.RIGHT) < 0.01, "拡縮後も右へ1pxだけ移動")
		_mouse(win, cursor + Vector2.RIGHT, MOUSE_BUTTON_MIDDLE, false)
	for direction in [Vector2.ONE, -Vector2.ONE]:
		board._set_preview_percent(200, direction * 9000)
		_mouse(win, cursor, MOUSE_BUTTON_MIDDLE)
		_mouse(win, cursor, MOUSE_BUTTON_WHEEL_DOWN, true, true)
		_mouse(win, cursor, MOUSE_BUTTON_WHEEL_DOWN, false, true)
		var edge: Vector2 = canvas.current_pan()
		_move(win, cursor - direction, MOUSE_BUTTON_MASK_MIDDLE)
		_check(canvas.current_pan().distance_to(edge - direction) < 0.01, "縮小で端に達した位置から内側に1px")
		_mouse(win, cursor - direction, MOUSE_BUTTON_MIDDLE, false)
	_check(board.shot == model and board.get_edit_history() == history and board.time == time, "中ドラッグと拡縮で作品・履歴・時刻は不変")


# 統合・別窓ともに虫眼鏡だけが実機と同じ説明を返すことを確認する。
func _check_lens_tooltip(board: Control, win: Window, case_label: String) -> void:
	const EXPECTED := "プレビュー表示の拡大率を変更"
	var row: Control = board._preview_row
	var button: Button = row.get_node("StoryPreviewLens")
	_check(button.get_window() == win and button.is_visible_in_tree() and not button.disabled
		and button.get_tooltip(button.size * 0.5) == EXPECTED, "虫眼鏡のツールチップ " + case_label)
	var neighbors_match := false
	for child in row.get_children():
		if child is Button and child != button and child.get_tooltip(child.size * 0.5) == EXPECTED:
			neighbors_match = true
	_check(not neighbors_match, "隣接ボタンには虫眼鏡の案内を付けない " + case_label)


# 入力は実際に所有する窓だけに送り、相対値と位置を別々に指定する。
func _tip_move(win: Window, at: Vector2, delta: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.relative = delta
	win.push_input(event, true)


# 文言だけの照会と区別し、指定した親で表示中の案内個体を返す。
func _tip_id(owner: Control) -> int:
	for panel in owner.get_children(true):
		if panel is PopupPanel and panel.visible and panel.theme_type_variation == &"TooltipPanel":
			for label in panel.get_children(true):
				if label is Label and label.is_visible_in_tree() and label.theme_type_variation == &"TooltipLabel" \
						and label.text == "プレビュー表示の拡大率を変更":
					return panel.get_instance_id()
	return 0


# 追加の入力をせず、通常の表示待ちに任せる。
func _wait_lens_tip(key: Button) -> int:
	var limit := Time.get_ticks_msec() + 2500
	while Time.get_ticks_msec() < limit:
		var tip := _tip_id(key)
		if tip != 0:
			return tip
		await process_frame
	return 0


# 入場後の最初の移動、静止、続けて動かしたときの実表示を比べる。
func _check_tip_motion(board: Board, win: Window) -> void:
	var row := board._preview_row
	var key: Button = row.lens.key
	var at := key.get_global_rect().get_center()
	var away := row.next.get_global_rect().get_center()
	var screen := win.get_screen_transform()
	var one := screen.affine_inverse().basis_xform(Vector2.RIGHT)
	var pixel := Vector2i((screen * at).round())
	var keep := is_accessibility_enabled() or not DisplayServer.has_feature(DisplayServer.FEATURE_ACCESSIBILITY_SCREEN_READER) \
			or DisplayServer.accessibility_screen_reader_active() != 0
	var expected := OS.get_environment("VAHREN_TOOLTIP_EXPECT_AT")
	if not expected.is_empty():
		_check(is_accessibility_enabled() == (expected == "on") and keep == (expected == "on"), "支援機能の実効状態")
	board._set_preview_percent(200)
	await _settle()
	var before := [board.shot.duplicate(true), board.get_edit_history(), board.time, board.selected,
		board._playing, row.volume.percent, key.accessibility_name, key.get_instance_id(), key.focus_mode]
	_tip_move(win, away, away - at)
	await process_frame
	_tip_move(win, at, at - away)
	var first := await _wait_lens_tip(key)
	_check(first != 0 and key.get_window() == win and win.gui_get_hovered_control() == key, "虫眼鏡に初回表示")
	# 同座標の補助入力を挟まず、初回の1画面px相当を送る。
	_tip_move(win, at + one, Vector2.ZERO)
	await process_frame
	await process_frame
	var moved := _tip_id(key)
	_check(win.gui_get_hovered_control() == key and screen == win.get_screen_transform()
		and Vector2i((screen * (at + one)).round()) == pixel + Vector2i.RIGHT, "同じボタンで1画面px相当の変化")
	_check(moved == (first if keep else 0) and _tip_id(row) == 0, "最初の移動で案内を閉じる（支援時は維持）")
	var renewed := await _wait_lens_tip(key)
	_check(renewed != 0 and (renewed == first if keep else renewed != first), "静止後の案内の個体")
	_tip_move(win, at + one, one)
	await process_frame
	_check(_tip_id(key) == renewed, "同じ画面座標なら相対値が変わっても維持")
	_tip_move(win, at + one * 2, one)
	_tip_move(win, at + one * 3, one)
	await process_frame
	await process_frame
	_check(_tip_id(key) == (renewed if keep else 0) and win.gui_get_hovered_control() == key, "連続入力中の案内")
	var final_tip := await _wait_lens_tip(key)
	_check(final_tip != 0 and (final_tip == renewed if keep else final_tip != renewed), "連続入力後も静止だけで表示")
	print("案内 ", root.content_scale_size, " 窓=", win.get_window_id(), " 支援=", is_accessibility_enabled(),
		" 読上=", DisplayServer.accessibility_screen_reader_active(), " 個体=", [first, moved, renewed, final_tip])
	_tip_move(win, away, away - at - one * 3)
	await process_frame
	await process_frame
	_check(win.gui_get_hovered_control() == row.next and _tip_id(key) == 0, "別ボタンへ移ると閉じる")
	_tip_move(win, at, at - away)
	var returned := await _wait_lens_tip(key)
	_check(returned != 0 and returned != final_tip and key.tooltip_text == "プレビュー表示の拡大率を変更"
		and key.get_tooltip(key.size * 0.5) == key.tooltip_text, "再入場で正しい案内を新しく表示")
	_check(board._canvas.editor_percent == 200 and board._canvas.current_pan().is_zero_approx(), "案内で倍率とパンは変わらない")
	await _check_tip_right_drag(board, win, at)
	_check(before == [board.shot, board.get_edit_history(), board.time, board.selected, board._playing,
		row.volume.percent, key.accessibility_name, key.get_instance_id(), key.focus_mode], "作品・履歴・選択・再生・音量・読み上げ名・個体・フォーカス設定を維持")


# ボタンの局所座標で、右クリックとパンを分ける既存の境界を確かめる。
func _check_tip_right_drag(board: Board, win: Window, at: Vector2) -> void:
	var lens := board._preview_row.lens
	var canvas: Control = board._canvas
	for distance in [2, 3]:
		var delta := Vector2(distance, 0)
		if distance == 3:
			_move(win, at, 0)
		_mouse(win, at, MOUSE_BUTTON_RIGHT)
		_move(win, at + delta, MOUSE_BUTTON_MASK_RIGHT)
		_mouse(win, at + delta, MOUSE_BUTTON_RIGHT, false)
		await _settle()
		var menu: PopupMenu = lens.menu
		if distance == 2:
			var checked: Array[int] = []
			var radio := true
			for i in menu.item_count:
				radio = radio and menu.is_item_radio_checkable(i)
				if menu.is_item_checked(i):
					checked.append(menu.get_item_id(i))
			_check(menu.visible and menu.item_count == 8 and radio and checked == [200] and canvas.current_pan().is_zero_approx(),
				"右押下中の局所移動2はメニューだけ、チェックは200%のみ")
		else:
			_check(not menu.visible and canvas.current_pan().distance_to(delta) < 0.01, "右押下中の局所移動3はパンだけ")
		_check(_tip_id(lens.key) == 0 and not lens.readout.visible and canvas.editor_percent == 200, "案内と倍率表示は閉じ倍率は維持")
		if menu.visible:
			menu.hide()
			await _settle()


# 再統合後は元の窓で案内が出る。
func _check_tip_rejoined(board: Board) -> void:
	var row := board._preview_row
	var key: Button = row.lens.key
	var point := key.get_global_rect().get_center()
	var away := row.next.get_global_rect().get_center()
	_tip_move(root, away, away - point)
	await process_frame
	_tip_move(root, point, point - away)
	var tip := await _wait_lens_tip(key)
	_check(key.get_window() == root and root.gui_get_hovered_control() == key and tip != 0, "再統合した虫眼鏡の案内")
	_tip_move(root, away, away - point)
	await process_frame
