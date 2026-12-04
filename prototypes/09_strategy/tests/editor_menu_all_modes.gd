# #755：地図エディターのどのモードでも、上の帯は同じメニュー（古いボタンの列は出さない）。
extends "res://tests/editor_menu_merge.gd"

func menus(bar: Control) -> Array:
	var names := []
	for child in bar.get_children():
		if child is MenuButton and child.visible: names.append(child.text)
	return names


func items(bar: Control, category: String) -> Array:
	for child in bar.get_children():
		if child is MenuButton and child.text == category:
			var popup: PopupMenu = child.get_popup()
			var result := []
			for i in popup.item_count:
				if not popup.is_item_separator(i): result.append(popup.get_item_text(i))
			return result
	return []


func pick_menu(bar: Control, category: String, caption: String) -> bool:
	for child in bar.get_children():
		if child is MenuButton and child.text == category:
			var popup: PopupMenu = child.get_popup()
			for i in popup.item_count:
				if popup.get_item_text(i) == caption:
					popup.id_pressed.emit(popup.get_item_id(i))
					return true
	return false


func _initialize() -> void:
	await settle()
	root.size = Vector2i(1920, 1080)
	temp_dir = OS.get_temp_dir().path_join("menu-all-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	ed.replace_map(ed.BattleMap.blank_dict(24, 18), false)
	await settle()
	var bar: Control = ed.find_child("HeightMenuBar", true, false)
	var old_band: Control = ed._top_bar.get_parent()
	for mode in ["height", "terrain", "object", "region", "gimmick", "assets"]:
		ed.set_mode(mode)
		await settle()
		check(mode + "：メニューの帯が見える", bar.is_visible_in_tree())
		check(mode + "：古いボタンの列は出ない", not old_band.is_visible_in_tree())
		check(mode + "：最初はファイル・編集", menus(bar).slice(0, 2) == ["ファイル", "編集"])
	ed.set_mode("region")
	await settle()
	check("区域・配置のメニューのまとまり", menus(bar) == ["ファイル", "編集", "表示", "地図", "ウィンドウ", "ヘルプ"])
	var file_items := items(bar, "ファイル")
	for caption in ["新規作成", "開く", "最近開いたファイル", "保存", "名前を付けて保存", "ゲーム用の地図を書き出す"]:
		check("区域・配置のファイルに「" + caption + "」", file_items.has(caption))
	check("区域・配置の編集に元に戻す・やり直し", items(bar, "編集").slice(0, 2) == ["元に戻す", "やり直し"])
	check("区域・配置の地図に大きさの変更と試験戦闘の編成", items(bar, "地図").has("キャンバスサイズの変更") and items(bar, "地図").has("試験戦闘の編成…"))
	check("区域・配置に高さだけの操作（レイヤー・選択・フィルター）は出ない", not menus(bar).has("レイヤー") and not menus(bar).has("選択") and not menus(bar).has("フィルター"))
	var grid_before: bool = ed.view.show_grid
	check("表示→マス目を選べる", pick_menu(bar, "表示", "マス目"))
	await settle()
	check("マス目が切り替わる", ed.view.show_grid != grid_before)
	check("ウィンドウ→データを選べる", pick_menu(bar, "ウィンドウ", "データ"))
	await settle()
	var data_window = ed.data_window
	check("データの窓が開く", data_window != null and data_window.visible)
	if data_window != null: data_window.hide()
	ed._update_status()
	check("区域・配置でも下の帯に地図の大きさ", ed._status.text.contains("地図 24×18 マス"))
	ed.set_mode("height")
	await settle()
	check("高さに戻るとレイヤー・選択のメニューが戻る", menus(bar).has("レイヤー") and menus(bar).has("選択"))
	ed.queue_free()
	await settle()
	print("全モードのメニュー：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng != 0))
