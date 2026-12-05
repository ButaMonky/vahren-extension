# 初めて画面を開いても、保存・データ・試遊にたどれることを確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Data := preload("res://scripts/data_loader.gd")
const MAP := "res://data/strategy/city_workshop.json"

var _passed := 0
var _failed := 0


# オートロードの準備ができてから、作品を画面に開く。
func _initialize() -> void:
	_run.call_deferred()


# どちらの画面寸法でも保存と制作の入口が読めることを確認する。
func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
	for viewport: Vector2i in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = viewport
		await _exercise(viewport)
	print("戦略地図のメニュー　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 作品の保存を確かめ、一時ファイルはこの試験の最後に片付ける。
func _exercise(viewport: Vector2i) -> void:
	var ed := Editor.new()
	ed.initial_data = Data.load_json(MAP)
	root.add_child(ed)
	await _settle()
	var bar := ed.find_child("StrategyMenuBar", true, false) as HBoxContainer
	if not _check(bar != null, "%s ファイル・編集・データ・イベント・ツールを1段から開ける" % str(viewport)):
		_capture("VAHREN_STRATEGY_MENU_BEFORE", viewport)
		ed.queue_free()
		await _settle()
		return
	var file := bar.get_node("StrategyFileMenu") as MenuButton
	var edit := bar.get_node("StrategyEditMenu") as MenuButton
	var data := bar.get_node("StrategyDataMenu") as MenuButton
	var event := bar.get_node("StrategyEventMenu") as MenuButton
	var tools := bar.get_node("StrategyToolsMenu") as MenuButton
	_check(_labels(file) == ["新規", "開く…", "保存", "名前を付けて保存…", "作品を書き出す…", "作品の設定…", "閉じる"],
		"ファイルに保存、持ち出し、作品全体の設定がある")
	_check(_labels(data) == ["勢力…", "人材…", "人材の動き…", "兵種と配属…", "装備…", "技を作る…", "効果を作る…"],
		"データの一覧に全7種類の制作画面がそろう")
	_check(_labels(event) == ["イベントを作る"] and _labels(tools) == ["背景画像…", "作品の検査…", "Lua関数一覧…"],
		"イベントと地図の道具を見分けられる")
	var save := bar.get_node("StrategyQuickSave") as Button
	var play := bar.get_node("StrategyPlay") as Button
	_check(save.is_visible_in_tree() and play.is_visible_in_tree() and play.get_global_rect().end.x <= ed.get_viewport_rect().end.x + 0.5,
		"よく使う保存と試遊は上段から押せる")
	edit.get_popup().about_to_popup.emit()
	_check(edit.get_popup().is_item_disabled(0) and edit.get_popup().is_item_disabled(1),
		"地図の変更がなければ、編集メニューの元に戻すとやり直しは押せない")
	if DisplayServer.get_name() != "headless":
		_click(data.get_global_rect().get_center())
		await _settle()
		_check(data.get_popup().visible, "データを押すとメニューが目の前に開く")
		_capture("VAHREN_STRATEGY_MENU_AFTER", viewport)
	await _choose_command(data, 5)
	await _settle()
	var skills := _window(ed, "戦闘の技を作る")
	_check(skills != null and skills.visible, "データから技を作る画面を開ける")
	if skills != null:
		skills.queue_free()
		await _settle()
	await _choose_command(file, 5)
	var settings := ed.find_child("StrategyProjectSettings", true, false) as ConfirmationDialog
	_check(settings != null and settings.visible, "ファイルから作品全体の設定を開ける")
	if settings != null:
		settings.queue_free()
		await _settle()
	var target := "user://strategy-menu-%d.json" % Time.get_ticks_usec()
	ed._path = target
	ed.doc.data.name = "メニューで保存"
	ed.mark_dirty()
	await _choose_command(file, 2)
	await _settle()
	_check(_saved_name(target) == "メニューで保存" and not ed._dirty,
		"ファイル→保存で開いている作品を上書きする")
	ed.doc.data.name = "Ctrl+Sで保存"
	ed.mark_dirty()
	var key := InputEventKey.new()
	key.keycode = KEY_S
	key.ctrl_pressed = true
	key.pressed = true
	root.push_input(key, true)
	await _settle()
	_check(_saved_name(target) == "Ctrl+Sで保存" and not ed._dirty,
		"Ctrl+Sでも同じ場所に上書きする")
	ed.queue_free()
	await _settle()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(target))


# 画面では本物のポップアップを開き、表示されている行をクリックする。
func _choose_command(menu: MenuButton, row: int) -> void:
	var popup := menu.get_popup()
	if DisplayServer.get_name() == "headless":
		popup.id_pressed.emit(popup.get_item_id(row))
		return
	if not popup.visible:
		_click(menu.get_global_rect().get_center())
		await _settle()
	if popup.visible:
		var row_center := Vector2(popup.size.x * 0.5, popup.size.y * (row + 0.5) / popup.item_count)
		_click(Vector2(popup.position) + row_center)
	await _settle()


# 操作が失敗してファイルが無い場合は、元の失敗をそのまま報告する。
func _saved_name(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	return String(Data.load_json(path).get("name", ""))


# 区切り線を除いて、作者が読む語だけを並べる。
func _labels(menu: MenuButton) -> Array[String]:
	var names: Array[String] = []
	var popup := menu.get_popup()
	for row in popup.item_count:
		if not popup.is_item_separator(row):
			names.append(popup.get_item_text(row))
	return names


# 指定された制作画面が開いたことを、ウィンドウの題名で確かめる。
func _window(ed: Control, title: String) -> Window:
	for child in ed.get_children():
		if child is Window and child.title == title:
			return child
	return null


# 窓の座標から実際のクリックの順番で入力を渡す。
func _click(at: Vector2) -> void:
	var mouse := InputEventMouseMotion.new()
	mouse.position = at
	mouse.global_position = at
	root.push_input(mouse, true)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		root.push_input(event, true)


# 狭い方の画面だけを報告に添付する。
func _capture(variable: String, viewport: Vector2i) -> void:
	var path := OS.get_environment(variable)
	if path.is_empty() or viewport.x != 1366 or DisplayServer.get_name() == "headless":
		return
	_check(root.get_texture().get_image().save_png(path) == OK, "1366×768で画面を記録する")


# 窓とコンテナの配置が終わるまで待つ。
func _settle() -> void:
	for i in 3:
		await process_frame


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
	return ok
