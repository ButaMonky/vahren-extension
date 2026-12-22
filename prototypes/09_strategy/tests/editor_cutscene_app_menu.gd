# 上のメニュー「その他」18項目と「設定」の6項目（Ex 用に読み替えたもの）が押せて、フォルダを開くか説明の窓を出すかを確かめる。
extends "res://tests/editor_issue_1641_main_menu.gd"

const AppMenu := preload("res://scripts/strategy/cutscene_app_menu.gd")
const ScriptRoot := preload("res://scripts/strategy/cutscene_script_root.gd")


func _sub(parent: PopupMenu, label: String) -> PopupMenu:
	return parent.get_node(parent.get_item_submenu(_index(parent, label))) as PopupMenu


func _dialog(board: Control) -> AcceptDialog:
	return board.get_node_or_null(NodePath(AppMenu.DIALOG_NAME)) as AcceptDialog


func _body(board: Control) -> String:
	var dialog := _dialog(board)
	return (dialog.get_node("Body") as RichTextLabel).text if dialog != null else ""


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	root.gui_embed_subwindows = true
	AppMenu.record_only = true
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	await _settle()
	var before: Dictionary = board.shot.duplicate(true)
	var bar := board.find_child("StoryMainMenu", true, false) as HBoxContainer
	var settings := (bar.get_child(3) as MenuButton).get_popup()
	var other := (bar.get_child(4) as MenuButton).get_popup()
	var folders := _sub(other, "アプリケーションデータ")
	var site := _sub(other, "ウェブサイト")
	for menu: PopupMenu in [other, folders, site]:
		menu.about_to_popup.emit()
		for i in menu.item_count:
			if not menu.is_item_separator(i) and menu.get_item_submenu(i).is_empty():
				_check(not menu.is_item_disabled(i), "押せる " + menu.get_item_text(i))
	for label: String in ["入力プラグインの設定", "バックアップ履歴の設定", "キャッシュサイズの設定", "画面の設定", "言語の設定", "プラグイン設定"]:
		settings.about_to_popup.emit()
		_check(not settings.is_item_disabled(_index(settings, label)), "押せる " + label)
		_choose(settings, label)
		await _settle()
		_check(_dialog(board) != null and _dialog(board).visible and not _body(board).is_empty(), "説明の窓 " + label)
	_check(_body(board).contains("Lua"), "プラグイン設定の説明")
	_choose(settings, "入力プラグインの設定")
	await _settle()
	_check(_body(board).contains("png") and _body(board).contains("ogg") and _body(board).contains("mp4"), "読める形式の一覧")
	_check(board.find_children("*", "AcceptDialog", true, false).filter(func(n: Node) -> bool: return n.name == AppMenu.DIALOG_NAME).size() == 1, "窓は1つだけ")
	_choose(other, "バージョン情報")
	await _settle()
	_check(_body(board).contains("Godot 4."), "版の情報 " + _body(board))
	_choose(other, "スクリプト情報")
	await _settle()
	_check(_body(board).contains("同梱のスクリプト"), "スクリプトの一覧")
	_choose(other, "プラグイン情報")
	await _settle()
	_check(_body(board).contains("GDExtension"), "拡張の一覧")
	AppMenu.opened.clear()
	_choose(folders, "アプリケーションデータフォルダ")
	_check(AppMenu.opened.size() == 1 and AppMenu.opened[0] == ProjectSettings.globalize_path("user://"), "データフォルダを開く %s" % [AppMenu.opened])
	_choose(folders, "エイリアスファイルフォルダ")
	_check(AppMenu.opened.size() == 2 and AppMenu.opened[1].ends_with("cutscene_aliases"), "エイリアスのフォルダを作って開く")
	_dialog(board).free()
	_choose(folders, "言語ファイルフォルダ")
	await _settle()
	_check(AppMenu.opened.size() == 2 and _body(board).contains("日本語だけ"), "無いフォルダは説明")
	_choose(site, "AviUtlのお部屋")
	_check(AppMenu.opened.back() == AppMenu.WEBSITE_URL, "ウェブサイト")
	_check(board.shot == before and not board.can_undo_edit(), "作品も履歴も変えない")
	# 制作中に作品のフォルダが変わったら、スクリプト情報はその作品の scripts を見る。
	var work := "user://test_app_menu_work"
	DirAccess.make_dir_recursive_absolute(work.path_join("scripts"))
	var file := FileAccess.open(work.path_join("scripts/only_here.lua"), FileAccess.WRITE)
	file.store_string("return 1")
	file.close()
	ScriptRoot.set_editor(func() -> String: return work)
	_choose(other, "スクリプト情報")
	await _settle()
	_check(_body(board).contains("only_here.lua") and _body(board).contains("作品のスクリプト"), "作品のスクリプトの一覧")
	AppMenu.opened.clear()
	_choose(folders, "スクリプトフォルダ")
	_check(AppMenu.opened.size() == 1 and AppMenu.opened[0] == ProjectSettings.globalize_path(work.path_join("scripts")), "作品の scripts を開く %s" % [AppMenu.opened])
	ScriptRoot.set_editor(Callable())
	DirAccess.remove_absolute(work.path_join("scripts/only_here.lua"))
	# メディアエクスプローラーの右クリック「アプリケーションデータ」も同じ表で移動する。
	var explorer: Control = board._panel_layout._panels["media1"]
	var dirs := PopupMenu.new()
	dirs.add_item("エイリアスファイルフォルダ")
	dirs.add_item("図形ファイルフォルダ")
	explorer._open_app_folder(0, dirs)
	_check(explorer.cursor >= 0 and String(explorer.history[explorer.cursor]).ends_with("cutscene_aliases"), "エクスプローラーで移動")
	if _dialog(board) != null:
		_dialog(board).free()
	explorer._open_app_folder(1, dirs)
	await _settle()
	_check(_body(board).contains("図形は組み込み"), "エクスプローラーでも無いフォルダは説明")
	dirs.free()
	print("その他・設定メニュー 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
