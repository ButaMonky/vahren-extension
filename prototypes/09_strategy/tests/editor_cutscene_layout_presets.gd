# 表示＞レイアウト＞レイアウトを作成（今のパネルの並びを名前で覚えて戻す）を確かめる（#1563）。
extends "res://tests/editor_issue_1641_main_menu.gd"

const Presets := preload("res://scripts/strategy/cutscene_layout_presets.gd")


func _sub(parent: PopupMenu, label: String) -> PopupMenu:
	return parent.get_node(parent.get_item_submenu(_index(parent, label))) as PopupMenu


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	root.gui_embed_subwindows = true
	var old_file := FileAccess.get_file_as_string(Presets.PATH)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Presets.PATH))
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 1.0, "layer_order": "free", "tracks": []})
	await _settle()
	var layout: Control = board._panel_layout
	var bar := board.find_child("StoryMainMenu", true, false) as HBoxContainer
	var view := (bar.get_child(2) as MenuButton).get_popup()
	var menu := _sub(view, "レイアウト")
	menu.about_to_popup.emit()
	_check(menu.item_count == 1 and not menu.is_item_disabled(0), "保存が無いときは作成だけ（押せる）")
	var before := Presets.snapshot(layout)
	var shot_before := JSON.stringify(board.shot)
	# 名前を聞く窓。
	_choose(menu, "レイアウトを作成")
	await _settle()
	var dialog := board.get_node_or_null(NodePath(Presets.DIALOG_NAME)) as ConfirmationDialog
	_check(dialog != null and dialog.visible, "名前を聞く窓")
	if dialog != null:
		(dialog.find_child("LayoutName", true, false) as LineEdit).text = "いつもの"
		dialog.confirmed.emit()
		dialog.hide()
	await _settle()
	_check(Presets.names() == PackedStringArray(["いつもの"]), "保存した名前 %s" % [Presets.names()])
	# メニューの項目名と同じ名前は断る。
	Presets.test_name = "終了"
	_choose(menu, "レイアウトを作成")
	_check(not Presets.names().has("終了"), "メニューの項目名は使えない")
	Presets.test_name = ""
	# 並びを変える：シーンリストを開いてオブジェクト設定を左へ、プレビューを閉じる。
	layout._set_open("scenes", true)
	layout.move_panel("inspector", 0)
	layout._set_open("preview", false)
	await _settle()
	_check(layout._closed.has("preview") and layout._area_of("inspector") == 0, "並びを変えた")
	menu.about_to_popup.emit()
	var at := _index(menu, "いつもの")
	_check(at > 0 and menu.get_item_metadata(at) == "いつもの" and _index(menu, "レイアウトを削除") > 0, "保存した名前と削除が並ぶ")
	_choose(menu, "いつもの")
	await _settle()
	var after := Presets.snapshot(layout)
	_check(after.areas == before.areas and after.closed == before.closed, "元の並びに戻る")
	_check(not layout._closed.has("preview") and layout._area_of("inspector") == 1 and layout._closed.has("scenes"), "プレビューが開き、設定は右、シーンリストは閉じる")
	_check(board.find_child("StoryPanelPreview", true, false).is_visible_in_tree(), "プレビューが見える")
	# 合わない保存（パネルが欠けている）は使わない。
	var broken := before.duplicate(true)
	broken.areas[0].erase("scenes")
	_check(not Presets.valid(layout, broken) and not Presets.apply(layout, broken), "合わない保存は使わない")
	_check(Presets.valid(layout, before), "今の保存は使える")
	# 削除。
	var remove := _sub(menu, "レイアウトを削除")
	_choose(remove, "いつもの")
	_check(Presets.names().is_empty(), "削除した")
	menu.about_to_popup.emit()
	_check(menu.item_count == 1, "削除するとメニューも作成だけ")
	_check(JSON.stringify(board.shot) == shot_before, "作品は変えない")
	if old_file.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Presets.PATH))
	else:
		FileAccess.open(Presets.PATH, FileAccess.WRITE).store_string(old_file)
	print("レイアウトメニュー 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
