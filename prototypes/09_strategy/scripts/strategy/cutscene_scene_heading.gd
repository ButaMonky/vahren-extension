# 実機では時間軸左上、一覧の行、余白で項目が異なる。
extends RefCounted

const ITEMS := ["シーンを新規作成", "シーンを削除", "シーンを複製", "コピー", "貼り付け", "シーン名を変更",
	"シーンの設定", "シーンをプリセットから追加", "シーンのプリセットを作成", "シーンをファイルから作成", "シーンをファイルに保存"]


static func fill(menu: PopupMenu, board: Control, track: Dictionary, heading: bool, blank: bool) -> void:
	for i in ITEMS.size():
		if blank and i not in [0, 7]:
			continue
		if heading and i in [3, 4]:
			continue
		if not blank and i in [3, 5, 7, 9]:
			menu.add_separator()
		menu.add_item(ITEMS[i], i)
		menu.set_item_disabled(menu.item_count - 1, i != 5 or board.shot.is_empty() or track.get("locked", false))
	menu.id_pressed.connect(_command.bind(board, board.shot, track))


static func open(board: Control) -> void:
	var menu := PopupMenu.new()
	menu.name = &"StorySceneHeadingMenu"
	fill(menu, board, {}, true, false)
	preload("cutscene_popup_style.gd").apply(menu)
	board._panel_layout._show_popup(menu, "timeline")


static func _current(board: Control, owner: Dictionary, track: Dictionary) -> bool:
	if not is_same(board.shot, owner) or owner.is_empty():
		return false
	return track.is_empty() or (not track.get("locked", false) and owner.tracks.any(
		func(t: Dictionary) -> bool: return is_same(t, track)))


static func _command(id: int, board: Control, owner: Dictionary, track: Dictionary) -> void:
	if id != 5 or not _current(board, owner, track):
		return
	var target: Dictionary = track.get("shot", owner)
	var dialog := ConfirmationDialog.new()
	dialog.name = &"StorySceneRename"
	dialog.title = ITEMS[id]
	var field := LineEdit.new()
	field.name = &"StorySceneName"
	field.custom_minimum_size.x = 320
	field.text = board._scene_title(track)
	dialog.add_child(field)
	board.add_child(dialog)
	var submit := func():
		var value := field.text.strip_edges()
		if _current(board, owner, track) and is_same(target, track.get("shot", owner)) and not value.is_empty() and value != board._scene_title(track):
			var before: Dictionary = board._edit_view()
			target.scene_name = value
			board._changed(ITEMS[id], before)
		dialog.queue_free()
	dialog.confirmed.connect(submit)
	dialog.canceled.connect(dialog.queue_free)
	field.text_submitted.connect(func(_text: String):
		dialog.hide()
		submit.call())
	dialog.popup_centered()
	field.grab_focus()
	field.select_all()
