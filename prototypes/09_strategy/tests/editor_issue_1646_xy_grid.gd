extends "res://tests/editor_issue_1646_preview_context.gd"

const SHOW := "グリッド(XY軸)の表示"
const Grid := preload("res://scripts/strategy/cutscene_xy_grid.gd")


func _settings(win: Window, stage: Control) -> ConfirmationDialog:
	var menu := await _open(win,stage.get_global_rect().get_center())
	var options := menu.get_item_submenu_node(_index(menu,"オプション"))
	_choose(options,Grid.TITLE)
	menu.hide()
	await _settle()
	return stage.find_child("StoryXYGridSettings",true,false)


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var lines := Grid.positions(1920,200,[16,-16,960,-1922])
	_check(lines.size()==11 and lines.has(16.0) and lines.has(1904.0) and lines.has(960.0) and lines.has(760.0),"中央から両側・両端・重複")
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":8.0,"tracks":[]})
		await _settle()
		var stage := board._preview_stage
		var grid: Control = stage.grid
		var view := (board.find_child("StoryMainMenu",true,false).get_child(2) as MenuButton).get_popup()
		for separate in [false,true]:
			if separate:
				board._panel_layout._detach("preview")
				await _settle()
				stage.get_window().size = Vector2i(1060,680)
			var win := stage.get_window()
			board._set_preview_percent(25)
			await _settle()
			var original := board.shot.duplicate(true)
			_check(not grid.visible,"初期非表示")
			var dialog := await _settings(win,stage)
			_check(dialog.visible and dialog.find_child("GridWidth",true,false).text=="200","非表示でも設定可")
			dialog.find_child("GridWidth",true,false).text="80"
			dialog.get_cancel_button().pressed.emit()
			await _settle()
			_check(board.shot==original and not grid.visible,"設定取消")
			_choose(view,SHOW)
			await _settle()
			_check(grid.visible and grid.mouse_filter==Control.MOUSE_FILTER_IGNORE,"表示メニューで有効・操作を遮らない")
			var menu := await _open(win,stage.get_global_rect().get_center())
			_check(menu.is_item_checked(_index(menu,SHOW)),"右クリックと共有")
			_choose(menu,SHOW)
			menu.hide()
			await _settle()
			view.about_to_popup.emit()
			_check(not view.is_item_checked(_index(view,SHOW)) and not grid.visible and board.shot==original,"右クリックで非表示")
			_choose(view,SHOW)
			dialog = await _settings(win,stage)
			var values := {"Width":"120","Height":"90","X":"24,-48","Y":""}
			for name in values:
				dialog.find_child("Grid"+name,true,false).text = values[name]
			await _settle()
			if not separate and extent.x==1920 and OS.get_environment("VAHREN_BAND_CAPTURE"):
				board._set_preview_percent(50)
				await _settle()
				root.get_texture().get_image().save_png(OS.get_environment("VAHREN_BAND_CAPTURE"))
			dialog.confirmed.emit()
			await _settle()
			_check(board.shot.get("xy_grid")=={"width":120,"height":90,"x":[24,-48],"y":[]},"確定")
			_check(board.undo_edit() and board.shot==original,"設定を一括取消")
			_check(board.redo_edit() and board.shot.xy_grid.width==120,"設定を再実行")
			for zoom in [25,200]:
				board._set_preview_percent(zoom,Vector2(31,15))
				await _settle()
				var center: Vector2 = stage.get_global_rect().get_center() + board._canvas.current_pan()
				var image := win.get_texture().get_image()
				var at := Vector2i(center + Vector2(0,13))
				var light := 0.0
				for dx in range(-2,3):
					light = maxf(light,image.get_pixelv(at+Vector2i(dx,0)).r)
				_check(light>image.get_pixelv(at+Vector2i(6,0)).r+0.1,"映像中心の線 "+str(zoom)+" "+str(light))
				if zoom == 25:
					# 24px と -48px の指定は、縮小後に左6px・右12px。
					for x in [center.x-234, center.x+228, center.x+30]:
						var ink := 0.0
						for dx in range(-1,2):
							ink = maxf(ink,image.get_pixelv(Vector2i(int(x)+dx,at.y)).r)
						_check(ink>0.15,"指定線と等間隔線 "+str(x))
				_check(stage.get_global_rect().encloses(grid.get_global_rect()),"映像面の範囲")
			board.undo_edit()
			_choose(view,SHOW)
			await _settle()
		var stale := await _settings(stage.get_window(),stage)
		stale.find_child("GridWidth",true,false).text = "320"
		board.edit_shot({"duration":3.0,"tracks":[]})
		stale.confirmed.emit()
		await _settle()
		_check(not board.shot.has("xy_grid"),"別窓の古い設定を別カットに書かない")
		board._panel_layout._integrate("preview")
		await _settle()
		var loaded: Dictionary = JSON.parse_string(JSON.stringify({"duration":8.0,"tracks":[],
			"xy_grid":{"width":120,"height":160,"x":[16,-24,960],"y":[16,-16]}}))
		board.edit_shot(loaded)
		await _settle()
		var clean := board.shot.duplicate(true)
		var history := board.get_edit_history()
		_check(not board.is_edit_dirty() and typeof(clean.xy_grid.width)==TYPE_FLOAT,"読込直後は未変更")
		var same := await _settings(root,stage)
		same.confirmed.emit()
		await _settle()
		_check(not board.is_edit_dirty() and board.get_edit_history()==history and board.shot==clean,"同値の確定は履歴なし")
		var change := await _settings(root,stage)
		change.find_child("GridX",true,false).text = "16,-32,960"
		change.confirmed.emit()
		await _settle()
		_check(board.is_edit_dirty() and board.get_edit_history().position==history.position+1 and board.shot.xy_grid.x[1]==-32,"任意線の実変更は1件")
		_check(board.undo_edit() and board.shot==clean and not board.is_edit_dirty(),"1回の取消で読込直後に戻る")
		await _check_grid_enter(board, stage, clean)
		await _check_detached_undo(board, stage, clean)
		board.free()
	print("XY格子 成功 %d、失敗 %d" % [passed,failed])
	quit(int(failed>0))


# 実Dialogの埋込元へキーを送り、名前で選んだLineEditのfocusを先に確かめる。
func _grid_dialog_key(dialog: ConfirmationDialog, code: Key) -> bool:
	if dialog == null or not dialog.visible or not dialog.is_embedded() or not dialog.has_focus():
		return false
	var host: Viewport = dialog.get_parent().get_viewport()
	while host != null and not host.gui_embed_subwindows:
		var parent := host.get_parent()
		host = parent.get_viewport() if parent != null else null
	if host != root:
		return false
	var key := InputEventKey.new()
	key.keycode = code
	key.pressed = true
	host.push_input(key, true)
	return true


func _grid_enter_field(dialog: ConfirmationDialog, field: LineEdit, value: String) -> bool:
	if dialog == null or field == null or field.get_viewport() != dialog:
		return false
	field.grab_focus()
	field.text = value
	return dialog.gui_get_focus_owner() == field and field.is_editing() and _grid_dialog_key(dialog, KEY_ENTER)


func _check_grid_enter(board: Control, stage: Control, clean: Dictionary) -> void:
	board.edit_shot(clean.duplicate(true))
	board.seek(1.25)
	var original: Dictionary = board.shot.duplicate(true)
	var start_history: Dictionary = board.get_edit_history().duplicate(true)
	var dirty: bool = board.is_edit_dirty()
	var defaults := {"width":120, "height":160, "x":[16,-24,960], "y":[16,-16]}
	for row: Array in [["width", "180", 180], ["height", "192", 192], ["x", "-32,960", [-32,960]],
			["y", "12,-18", [12,-18]], ["width", "0120", 120]]:
		var key: String = row[0]
		var label := "実Enter " + key + " " + String(row[1])
		var dialog := await _settings(root, stage)
		if dialog == null or not dialog.visible:
			_check(false, label + " 実設定窓")
			return
		var field := dialog.find_child("Grid" + key.capitalize(), true, false) as LineEdit
		var entered: Array[String] = []
		var confirmations: Array[bool] = []
		if field != null:
			field.text_submitted.connect(func(value: String) -> void: entered.append(value))
		dialog.confirmed.connect(func() -> void: confirmations.append(true))
		var reached := _grid_enter_field(dialog, field, row[1])
		await _settle()
		_check(reached and entered == [row[1]] and confirmations.size() == 1,
			label + " LineEditと通常確認が一度")
		_check(not is_instance_valid(dialog) or not dialog.visible, label + " 有効なら窓を閉じる")
		if is_instance_valid(dialog) and dialog.visible:
			dialog.get_cancel_button().pressed.emit()
			await _settle()
		var expected: Dictionary = defaults.duplicate(true)
		expected[key] = row[2]
		if expected == defaults:
			_check(board.shot == original and board.get_edit_history().position == start_history.position
				and board.is_edit_dirty() == dirty and is_equal_approx(board.time, 1.25),
				label + " 同値なら作品・履歴・再生位置は変えない")
		else:
			_check(board.shot.get("xy_grid") == expected and board.get_edit_history().position == start_history.position + 1
				and is_equal_approx(board.time, 1.25), label + " 実変更1件")
			if board.can_undo_edit():
				_check(board.undo_edit() and board.shot == original and not board.is_edit_dirty()
					and is_equal_approx(board.time, 1.25), label + " 1回で元へ")
		# 各欄は独立した1回として判定し、他の欄の履歴を引き継がない。
		board.edit_shot(clean.duplicate(true))
		board.seek(1.25)
	var invalid := await _settings(root, stage)
	if invalid == null:
		_check(false, "無効入力の実設定窓")
		return
	var width := invalid.find_child("GridWidth", true, false) as LineEdit
	var axis := invalid.find_child("GridX", true, false) as LineEdit
	if width == null or axis == null:
		_check(false, "無効入力を検証する既存2欄")
		return
	width.text = "7"
	var attempts: Array[bool] = []
	invalid.confirmed.connect(func() -> void: attempts.append(true))
	var reached := _grid_enter_field(invalid, axis, axis.text)
	await _settle()
	_check(reached and attempts.size() == 1 and is_instance_valid(invalid) and invalid.visible
		and invalid.gui_get_focus_owner() == width
		and width.get_selected_text() == "7" and board.shot == original
		and board.get_edit_history().position == start_history.position, "無効値は拒否し欄へ戻り、履歴を変えない")
	var escaped := _grid_dialog_key(invalid, KEY_ESCAPE)
	await _settle()
	_check(escaped and (not is_instance_valid(invalid) or not invalid.visible) and board.shot == original
		and board.get_edit_history() == start_history and not board.is_edit_dirty()
		and is_equal_approx(board.time, 1.25), "通常Escは取消・作品と位置は不変")


# 分離したプレビューの設定を開いたまま、本体で取り消した格子と帯を保護する。
func _check_detached_undo(board: Control, stage: Control, clean: Dictionary) -> void:
	board._panel_layout._detach("preview")
	await _settle()
	for action: String in ["キャンセル", "帯だけ取消", "変更して戻す", "無編集"]:
		board.edit_shot(clean.duplicate(true))
		stage.grid.settings(board)
		var first := stage.find_child("StoryXYGridSettings", true, false) as ConfirmationDialog
		first.find_child("GridWidth", true, false).text = "180"
		first.confirmed.emit()
		await _settle()
		var changed: Dictionary = board.shot.duplicate(true)
		board.add_short_text()
		var with_text: Dictionary = board.shot.duplicate(true)
		_check(changed.xy_grid.width == 180 and with_text.tracks.size() == 1 and board.get_edit_history().position == 2,
			action + "：格子と帯の変更が各1件")
		stage.grid.settings(board)
		await _settle()
		var dialog := stage.find_child("StoryXYGridSettings", true, false) as ConfirmationDialog
		var width := dialog.find_child("GridWidth", true, false) as LineEdit
		_check(stage.get_window() != root and dialog.visible and width.text == "180", action + "：分離窓の初期値")
		_check(board.undo_edit() and board.shot == changed, action + "：帯を取り消す")
		if action != "帯だけ取消":
			_check(board.undo_edit() and board.shot == clean and not board.is_edit_dirty(), action + "：格子を取り消す")
		var before: Dictionary = board.shot.duplicate(true)
		var history: Dictionary = board.get_edit_history()
		var dirty: bool = board.is_edit_dirty()
		if action == "変更して戻す":
			width.text = "240"
			width.text = "180"
		if action == "キャンセル":
			dialog.get_cancel_button().pressed.emit()
		else:
			dialog.get_ok_button().pressed.emit()
		await _settle()
		_check(board.shot == before and board.is_edit_dirty() == dirty, action + "：作品と未保存表示を維持")
		_check(board.get_edit_history() == history and board.can_redo_edit(), action + "：履歴の先を維持")
		if action != "帯だけ取消":
			_check(board.redo_edit() and board.shot == changed, action + "：格子をやり直す")
		_check(board.redo_edit() and board.shot == with_text, action + "：帯をやり直す")
