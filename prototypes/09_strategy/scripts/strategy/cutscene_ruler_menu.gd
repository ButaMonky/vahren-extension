# AviUtl2 2.1.21a の時間目盛・横倍率。共通の表示設定は空白メニューと共有。
extends RefCounted

const ViewMenu := preload("cutscene_blank_menu.gd")


static func open(line: Control, x := -1.0) -> void:
	var board: Control = line.workbench
	var menu := PopupMenu.new()
	menu.name = &"StoryRulerMenu" if x >= 0 else &"StoryScaleMenu"
	if x >= 0:
		var frame: int = line.frame_range._frame(line, line.time_at(x))
		menu.add_item("フレームをマーク")
		menu.set_item_metadata(0, board._add_marker_at.bind(frame / float(line.FPS)))
		menu.add_item("グリッド(BPM)区間を追加")
		menu.set_item_disabled(1, true)
		menu.add_item("指定時間に移動")
		menu.set_item_metadata(2, _seek.bind(board))
		menu.add_item("フレーム範囲選択を解除")
		menu.set_item_disabled(3, line.frame_range.anchor < 0)
		menu.set_item_metadata(3, _clear.bind(line))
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


static func _seek(board: Control) -> void:
	var field := board.find_child("StorySeekField", true, false) as LineEdit
	field.grab_focus.call_deferred()
