extends "res://tests/editor_issue_1645_band_menu.gd"

const Alias := preload("res://scripts/strategy/cutscene_alias.gd")
const SAVE := "エイリアスをファイルに保存"
var folder := ""


func _embed(node: Node) -> void:
	if node is FileDialog and node.name == &"StoryAliasFile":
		_check(node.use_native_dialog, "通常はOSの保存窓")
		node.use_native_dialog = false
		node.current_dir = folder


func _export(board: Control, index: int) -> FileDialog:
	var menu := await _open(board, index)
	_check(not _disabled(menu, SAVE), "帯メニューの保存が有効")
	await _press(menu, SAVE)
	var dialog := root.get_node_or_null("StoryAliasFile") as FileDialog
	_check(dialog != null and dialog.visible, "保存窓を開く")
	return dialog


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920,1080)
	folder = ProjectSettings.globalize_path("user://alias_%s" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	root.child_entered_tree.connect(_embed)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration":10.0,"layer_order":"free","tracks":[
		{"id":"a","kind":"text","layer":1,"start":0.0,"end":2.0,"name":"渡し場","midpoints":[1.0],"properties":{"text":"渡し場"}},
		{"id":"b","kind":"text","layer":3,"start":0.5,"end":2.0,"properties":{"text":"舟"}},
		{"id":"c","kind":"text","layer":4,"start":0.0,"end":1.0,"properties":{"text":"岸"}}]})
	board._select_preview_objects(PackedStringArray(["a","b"]), "b")
	await _settle()
	var before := board.shot.duplicate(true)
	var history: int = board.get_edit_history().position
	var dialog := await _export(board, 2)
	if dialog == null:
		quit(1)
		return
	_check(dialog.current_file == "c.object" and dialog.file_mode == FileDialog.FILE_MODE_SAVE_FILE, "選択外はクリック先だけ")
	dialog.get_cancel_button().pressed.emit()
	await _settle()
	_check(board.shot == before and board.selected == 1 and board._band_selection.size() == 2, "取消で選択を維持")
	dialog = await _export(board, 0)
	_check(dialog.current_file == "渡し場.object" and dialog.filters[0].begins_with("*.object"), "選択の名前と拡張子")
	var path := folder.path_join("霧の朝.object")
	dialog.current_file = path.get_file()
	await _settle()
	dialog.get_ok_button().pressed.emit()
	await _settle()
	var saved := Alias.load_bands(path)
	_check(saved.size() == 2 and saved[0].id == "a" and saved[1].id == "b", "2本だけファイルに保存")
	_check(board.shot == before and board.get_edit_history().position == history and board._band_clipboard.is_empty(), "履歴とクリップボードは不変")
	if saved.size() != 2:
		print("保存先 ", folder, " ", DirAccess.get_files_at(folder))
		quit(1)
		return
	var line: Control = board._timeline
	line.fit_view()
	await _settle()
	var point := Vector2(line.pixel(4.0) + 0.25, line.HEADER + 1.5 * line.row_height)
	line._drop_data(point, {"cutscene_files":PackedStringArray([path])})
	await _settle()
	var placed: Array = board.shot.tracks.filter(func(t): return board._band_selection.has(t.id))
	_check(placed.size() == 2 and board.shot.tracks.size() == 5 and placed[0].layer == 2 and placed[1].layer == 4, "段の間隔")
	_check(placed.size() == 2 and placed[0].start == 4.0 and placed[1].start == 4.5 and placed[0].get("midpoints") == [1.0], "配置時刻と中間点")
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	if capture:
		root.get_texture().get_image().save_png(capture)
	_check(board.undo_edit() and board.shot == before, "一度で取消")
	var second := folder.path_join("二つ目.object")
	DirAccess.copy_absolute(path, second)
	board._import_dropped_media(PackedStringArray([path,second]), {"layer":2, "at":6.0})
	await _settle()
	_check(board.shot.tracks.size() == 7 and board._band_selection.size() == 4 and board.shot.tracks.back().layer == 7, "複数ファイルを重ねず配置")
	_check(board.undo_edit() and board.shot == before, "複数ファイルも一度で取消")
	var base := {"id":"base","kind":"portrait","source":"res://library/共通/motions/temae_yarare_sample/face_ouch.png",
		"layer":2,"start":0.0,"end":1.0,"properties":{"x":960.0,"y":860.0,"scale":0.9}}
	var child := base.duplicate(true)
	child.merge({"id":"child","clip_base":"base","layer":3},true)
	board.edit_shot({"duration":10.0,"layer_order":"free","tracks":[base,child]})
	await _settle()
	Alias.export_selection(board, {"child":true})
	_check(not root.has_node("StoryAliasFile") and board._track_status.text.contains("参照先"), "子だけでは保存窓を出さず土台を案内")
	child = child.duplicate(true)
	child.layer = 4
	board.edit_shot({"duration":10.0,"layer_order":"free","tracks":[
		{"id":"middle","kind":"text","layer":3,"start":1.0,"end":4.0,"properties":{"text":"既存"}}]})
	Alias._write_file(second, Alias.OBJECT, {"tracks":[base,child]})
	Alias.add_files(board, PackedStringArray([second,path]), 2, 2.0)
	await _settle()
	var rows := []
	for t in board.shot.tracks:
		if board._band_selection.has(t.id):
			rows.append(t.layer)
	_check(rows == [4,6,7,9], "移動した土台と子の下に次のファイルを置く %s" % [rows])
	board.free()
	print("エイリアス保存と配置 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
