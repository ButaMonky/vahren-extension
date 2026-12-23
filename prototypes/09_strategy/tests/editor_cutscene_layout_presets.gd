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
	# タブ・境界・別窓も戻す。同じ並びを2回選んでも別窓の名前が崩れない。
	layout._set_open("markers", true)
	layout._set_open("scenes", true)
	layout._set_open("player", true)
	await _settle()
	var area: int = layout._area_of("markers")
	var partner := ""
	for id: String in layout._areas[area]:
		if id != "markers" and not layout._closed.has(id):
			partner = id
			break
	if not partner.is_empty():
		layout._join(partner, {})
		layout._join("markers", layout._group_of(partner))
	layout._detach("player")
	await _settle()
	var split := layout._frame as SplitContainer
	if split != null:
		split.split_offset = 37
	Presets.test_name = "別窓あり"
	_choose(menu, "レイアウトを作成")
	Presets.test_name = ""
	var saved := Presets.load_layout("別窓あり")
	_check(saved.detached.has("player") and not saved.groups.is_empty(), "別窓とタブを保存")
	_choose(menu, "いつもの")
	await _settle()
	_check(layout._windows.is_empty() and layout._groups.is_empty(), "いつものに戻すと別窓とタブは無い")
	for round in 2:
		menu.about_to_popup.emit()
		_choose(menu, "別窓あり")
		await _settle()
		var window: Window = layout._windows.get("player")
		_check(window != null and window.name == "StoryWindow_player", "別窓を戻す（%d 回目）%s" % [round + 1, window.name if window else "なし"])
	_check(not partner.is_empty() and layout._group_of("markers").get("tabs", []).has(partner), "タブのまとまりを戻す")
	_check(layout._offsets.get((layout._frame as SplitContainer).get_meta("layout_key")) == 37 if layout._frame is SplitContainer else true, "境界の位置を戻す")
	# 閉じた別窓は、別窓のまま隠れて戻る。
	layout._set_open("player", false)
	Presets.test_name = "閉じた別窓"
	_choose(menu, "レイアウトを作成")
	Presets.test_name = ""
	menu.about_to_popup.emit()
	_choose(menu, "いつもの")
	await _settle()
	menu.about_to_popup.emit()
	_choose(menu, "閉じた別窓")
	await _settle()
	_check(layout._windows.has("player") and layout._closed.has("player") and not layout._windows.player.visible, "閉じた別窓は隠れた別窓のまま")
	menu.about_to_popup.emit()
	_choose(menu, "いつもの")
	await _settle()
	# 型の違う保存は使わず、今の並びも変えない。
	var odd := before.duplicate(true)
	odd.closed = true
	var now := Presets.snapshot(layout)
	_check(not Presets.apply(layout, odd) and Presets.snapshot(layout).areas == now.areas, "型の違う保存は使わない")
	odd = before.duplicate(true)
	odd.groups = [{"tabs": ["timeline", "timeline", "inspector"], "active": 3}]
	odd.offsets = {"x": [1], "y": "a"}
	odd.detached = {"color": {"maximized": "yes"}}
	_check(Presets.apply(layout, odd) and layout._groups.size() == 1 and layout._groups[0].tabs == ["timeline"] and not layout._offsets.has("x"), "おかしな所は捨てて使う")
	layout._integrate("color")
	await _settle()
	# 壊れた設定ファイルには上書きしない。
	var keep := FileAccess.get_file_as_string(Presets.PATH)
	FileAccess.open(Presets.PATH, FileAccess.WRITE).store_string("[layouts\n壊れた")
	_check(not Presets.save_layout("新しい", {}), "壊れた設定には書かない")
	FileAccess.open(Presets.PATH, FileAccess.WRITE).store_string(keep)
	for extra: String in ["別窓あり", "閉じた別窓"]:
		Presets.delete_layout(extra)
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
