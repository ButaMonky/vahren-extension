# #1563：色設定のパレットを AviUtl2 と同じく「1パレット1ファイル」で保存する。
# 既定のパレット「default」の中身、ファイルの読み書き、選んだパレットの記録、
# 作成・名前の変更・上書きでのファイルの出し入れ、名前順とラベルの階層、前の形からの写しを確かめる。
# 置き場所は試験専用の一時フォルダに切り替え、最後に消す。
extends "res://tests/editor_issue_1640_object_inspector.gd"

const Palettes := preload("res://scripts/strategy/cutscene_color_palettes.gd")


func _run() -> void:
	var base := "user://test_palette_files_%d" % Time.get_ticks_usec()
	var dir := base + "_a"
	Palettes.use_folder(dir)
	var switch: Palettes = Palettes.new()
	root.add_child(switch)
	await _settle()

	# 1. フォルダが無いときは default を作って保存する。
	var file := dir.path_join("default.palette")
	_check(FileAccess.file_exists(file), "default.palette を作る")
	var text := FileAccess.get_file_as_string(file)
	var lines := text.split("\r\n", false)
	_check(lines.size() == 64 and not text.replace("\r\n", "").contains("\n"), "1マス1行で改行は CRLF")
	_check(lines[0] == "0=ffffff|white" and lines[1] == "1=dfdfdf" and lines[8] == "8=ff0000|red" and lines[9] == "9=df0000", "白と赤の行")
	_check(lines[19] == "19=9f9f00" and lines[56] == "56=000000|black" and lines[63] == "63=000000", "黄と黒の行")
	var named := []
	for i in 64:
		if switch.books[0].cells[i][1] != "":
			named.append(switch.books[0].cells[i][1])
	_check(named == Palettes.NAMES and switch.books[0].cells[47][0] == "000020", "各行の先頭だけに名前")
	_check(_selected(Palettes.settings) == "default", "選んだパレットを記録")

	# 2. 作成すると新しいファイル。ラベルはファイルに残し、メニューでは階層になる。
	switch._select(Palettes.CREATE)
	await _settle()
	switch.label_field.text = "港町"
	switch.note_field.text = "地方\\港"
	switch.dialog.confirmed.emit()
	await _settle()
	var harbor := dir.path_join("港町.palette")
	_check(FileAccess.file_exists(harbor) and FileAccess.get_file_as_string(harbor).begins_with("label=地方\\港\r\n"), "作成でファイルを作る")
	_check(switch.books.size() == 2 and switch.books[switch.active].name == "港町" and _selected(Palettes.settings) == "港町", "作成したパレットを選ぶ")
	switch._select(Palettes.CREATE)
	await _settle()
	switch.label_field.text = "Alpha"
	switch.dialog.confirmed.emit()
	await _settle()
	_check(_names(switch) == ["Alpha", "default", "港町"] and switch.books[switch.active].name == "Alpha", "名前順に並べる")
	switch._select(Palettes.FIRST + 2)
	switch._list()
	var menu := switch.get_popup()
	_check(menu.get_item_text(0) == "Alpha" and menu.get_item_text(1) == "default" and menu.get_item_text(2) == "地方", "一覧は名前順でラベルは子メニュー")
	var region := menu.get_item_submenu_node(2)
	var port := region.get_item_submenu_node(0) if region and region.item_count == 1 else null
	_check(port != null and port.get_item_text(0) == "港町" and port.is_item_checked(0) and not menu.is_item_checked(0), "\\ で区切ると多階層、今のものにチェック")
	var tail := menu.item_count
	_check(menu.is_item_separator(tail - 3) and menu.get_item_text(tail - 2) == "新しいパレットを作成" and menu.get_item_text(tail - 1) == "パレット名を変更", "区切りのあとに作成と名前の変更")
	if port:
		port.id_pressed.emit(Palettes.FIRST + 1)
	_check(switch.books[switch.active].name == "default" and _selected(Palettes.settings) == "default", "子メニューから切り替える")

	# 3. 選んだパレットは次に開いたときも同じ。
	switch._select(Palettes.FIRST + 2)
	var again: Palettes = Palettes.new()
	_check(_names(again) == ["Alpha", "default", "港町"] and again.books[again.active].name == "港町", "選んだパレットを覚えている")
	_check(again.books[2].label == "地方\\港", "ラベルを読み直す")
	again.free()

	# 4. プリセット名とラベルはマスの行に「|」で続ける。「|」は名前に使えない。
	switch._cell_action(Palettes.CELL_NAME, 18, Color.WHITE)
	await _settle()
	switch.label_field.text = "朝の|海"
	switch.dialog.confirmed.emit()
	await _settle()
	_check(switch.dialog.visible and switch.warning.text.contains("|"), "「|」を断る")
	switch.label_field.text = "朝の海"
	switch.note_field.text = "背景の空"
	switch.dialog.confirmed.emit()
	await _settle()
	_check(FileAccess.get_file_as_string(harbor).contains("\r\n18=bfbf00|朝の海|背景の空\r\n"), "プリセット名とラベルを行に書く")
	_check(not FileAccess.get_file_as_string(file).contains("朝の海"), "ほかのパレットのファイルは変えない")

	# 5. 名前の変更はファイル名を変える。ファイル名に使えない文字は断る。
	switch._select(Palettes.RENAME)
	await _settle()
	switch.label_field.text = "海/辺"
	switch.dialog.confirmed.emit()
	await _settle()
	_check(switch.dialog.visible and switch.warning.text.contains("使えません") and FileAccess.file_exists(harbor), "ファイル名に使えない文字を断る")
	switch.label_field.text = "海辺"
	switch.dialog.confirmed.emit()
	await _settle()
	var seaside := dir.path_join("海辺.palette")
	_check(not FileAccess.file_exists(harbor) and FileAccess.file_exists(seaside) and _selected(Palettes.settings) == "海辺", "名前の変更でファイル名を変える")
	_check(FileAccess.get_file_as_string(seaside).contains("|朝の海|"), "変えたファイルに中身を残す")

	# 6. 同じ名前（大文字と小文字は区別しない）に変えると確認し、「はい」で前のファイルを置き換える。
	switch._select(Palettes.RENAME)
	await _settle()
	switch.label_field.text = "alpha"
	switch.dialog.confirmed.emit()
	await _settle()
	_check(is_instance_valid(switch.ask) and switch.ask.visible, "同じ名前は確認")
	switch.ask.confirmed.emit()
	await _settle()
	_check(_names(switch) == ["alpha", "default"] and switch.books[switch.active].name == "alpha", "はいで上書き")
	_check(_files(dir) == ["alpha.palette", "default.palette"], "上書きで消えたパレットのファイルも消す")
	_check(switch.books[0].cells[18][1] == "朝の海", "上書きしたのは名前を変えたパレット")
	switch.dialog.hide()

	# 7. 外から書いたファイルも読む。足りないマスは黒、読めない行は飛ばす。
	var handmade := FileAccess.open(dir.path_join("手書き.palette"), FileAccess.WRITE)
	handmade.store_string("3=ABCDEF|空\nこわれた行\n70=ffffff\n5=zzzzzz\n")
	handmade.close()
	switch.load_palettes(dir)
	var written: Dictionary = switch.books[2]
	_check(written.name == "手書き" and written.cells[3] == ["abcdef", "空", ""] and written.cells[5][0] == "000000" and written.cells[0][0] == "000000", "外から書いたファイルを読む")
	_check(switch.books[switch.active].name == "alpha", "読み直しても選択を保つ")

	# 8. 空のフォルダなら default を作り直す。
	for entry in DirAccess.get_files_at(ProjectSettings.globalize_path(dir)):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dir.path_join(entry)))
	switch.load_palettes(dir)
	_check(_names(switch) == ["default"] and _files(dir) == ["default.palette"], "空のフォルダに default を作る")
	switch.queue_free()

	# 9. 前の形（1つの設定ファイル）は、パレットのフォルダがまだ無いときに一度だけ写す。
	var moved := base + "_b"
	Palettes.use_folder(moved)
	var old_cells := []
	for i in 64:
		old_cells.append(["112233", "古い色", "メモ"] if i == 5 else ["445566", ""])
	var config := ConfigFile.new()
	config.set_value("colors", "palettes", [Palettes.default_book(), {"name": "前の/形", "label": "章\\1", "cells": old_cells}, {}])
	config.set_value("colors", "selected", 1)
	config.save(Palettes.old_file)
	var copied: Palettes = Palettes.new()
	_check(_files(moved) == ["default.palette", "前の_形.palette"], "前の形をパレットごとのファイルに写す")
	_check(copied.books[copied.active].name == "前の_形" and copied.books[copied.active].label == "章\\1", "選んでいたパレットとラベルも写す")
	_check(copied.books[1].cells[5] == ["112233", "古い色", "メモ"] and copied.books[1].cells[6] == ["445566", "", ""], "マスの名前とラベルを写す")
	_check(FileAccess.file_exists(Palettes.old_file), "前のファイルは消さない")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(moved.path_join("default.palette")))
	copied.load_palettes(moved)
	_check(_names(copied) == ["前の_形"], "フォルダがあれば写し直さない")
	copied.free()

	Palettes.use_folder("")
	for folder in [dir, moved]:
		_remove(folder)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(folder + ".cfg"))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(folder + "_old.cfg"))
	print("パレットのファイル 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _selected(record: String) -> String:
	var config := ConfigFile.new()
	return config.get_value("color", "SelectPalette", "") if config.load(record) == OK else ""


func _names(switch: Palettes) -> Array:
	var names := []
	for book: Dictionary in switch.books:
		names.append(book.name)
	return names


func _files(folder: String) -> Array:
	var names := Array(DirAccess.get_files_at(ProjectSettings.globalize_path(folder)))
	names.sort()
	return names


func _remove(folder: String) -> void:
	var path := ProjectSettings.globalize_path(folder)
	for entry in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(entry))
	DirAccess.remove_absolute(path)
