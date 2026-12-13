# AviUtl2 2.1.21a の時間目盛・横倍率。共通の表示設定は空白メニューと共有。
extends RefCounted

const ViewMenu := preload("cutscene_blank_menu.gd")


static func open(line: Control, x := -1.0, index := -1, tempo_index := -1) -> void:
	var board: Control = line.workbench
	var menu := PopupMenu.new()
	menu.name = &"StoryRulerMenu" if x >= 0 else &"StoryScaleMenu"
	if x >= 0:
		var frame: int = floori(line.ruler_time(x) * line.FPS + 0.00001)
		var dialog := preload("cutscene_mark_dialog.gd")
		if index >= 0:
			menu.add_item("マークのメモを変更")
			menu.set_item_metadata(0, dialog.open.bind(board, 0.0, index))
			menu.add_item("マークを削除")
			menu.set_item_metadata(1, board._delete_marker.bind(index))
			menu.add_check_item("マークをロック")
			menu.set_item_checked(2, board._markers()[index].get("locked", false))
			menu.set_item_metadata(menu.item_count - 1, board._toggle_mark_lock.bind(index))
		else:
			menu.add_item("フレームをマーク")
			menu.set_item_metadata(0, dialog.open.bind(board, frame / float(line.FPS)))
		line.tempo.append_menu(menu, line, frame / float(line.FPS), tempo_index if index < 0 else -1)
		menu.add_item("指定時間に移動")
		menu.set_item_metadata(menu.item_count - 1, board._focus_seek)
		menu.add_item("フレーム範囲選択を解除")
		menu.set_item_disabled(menu.item_count - 1, line.frame_range.anchor < 0)
		menu.set_item_metadata(menu.item_count - 1, _clear.bind(line))
		menu.add_separator()
		var units := PopupMenu.new()
		units.add_check_item("時間単位")
		units.add_check_item("フレーム単位")
		units.set_item_checked(int(line.ruler_frames), true)
		units.index_pressed.connect(_unit.bind(line))
		menu.add_submenu_node_item("目盛りの表示形式", units)
	ViewMenu.append_view(menu, board)
	menu.popup_hide.connect(menu.queue_free)
	board._panel_layout.popup_at_panel(menu, "timeline")


static func _unit(index: int, line: Control) -> void:
	line.ruler_frames = index == 1
	line.queue_redraw()


static func _clear(line: Control) -> void:
	line.frame_range.clear()
	line.queue_redraw()
