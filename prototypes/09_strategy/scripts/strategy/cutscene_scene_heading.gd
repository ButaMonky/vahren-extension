# 実機では時間軸左上、一覧の行、余白で項目が異なる。
extends RefCounted

const Presets := preload("cutscene_scene_preset.gd")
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
		if i == 7:
			Presets.add_menu(menu,ITEMS[i],i,board)
			continue
		menu.add_item(ITEMS[i], i)
		var enabled: bool = i in [0,9] or (i in [2, 3, 5, 6, 8, 10] and not track.get("locked", false))
		if i == 4:
			enabled = not board._navigation.copied_scene(board).is_empty() and not track.get("locked",false)
		if i == 1 and track.is_empty():
			enabled = not board._navigation.current_scene(board).is_empty()
		menu.set_item_disabled(menu.item_count - 1, not enabled or board.shot.is_empty())
	menu.id_pressed.connect(_command.bind(board, board.shot, track, heading))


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


static func from_main(board: Control, id: int) -> void:
	_command(id,board,board.shot,{},true,board.get_window())


static func _command(id: int, board: Control, owner: Dictionary, track: Dictionary, heading: bool, host_override: Window = null) -> void:
	var parent_window := host_override
	if not parent_window:
		parent_window = board._timeline.get_window() if heading else board._scenes.get_window()
	if (id == 9 and is_same(board.shot,owner)) or (id == 10 and _current(board,owner,track)):
		preload("cutscene_scene_file.gd").choose(board,parent_window,track,id==10,ITEMS[id])
		return
	if id == 0 and is_same(board.shot, owner):
		preload("cutscene_scene_dialog.gd").open(board, parent_window)
		return
	if id == 1 and track.is_empty() and is_same(board.shot, owner):
		preload("cutscene_scene_delete.gd").open(board,parent_window,board._navigation.current_scene(board))
		return
	if id in [3,4] and _current(board,owner,track):
		if id == 3:
			board._navigation.copy_scene(track)
		else:
			board._navigation.paste_scene(board,track.get("shot",owner))
		return
	if id == 6 and _current(board, owner, track):
		preload("cutscene_scene_dialog.gd").open(board, parent_window, true, track)
		return
	if id not in [2,5,8] or not _current(board, owner, track):
		return
	var target: Dictionary = track.get("shot", owner)
	var dialog := preload("cutscene_scene_rename.gd").new()
	var parent: Node = board if parent_window == board.get_window() else parent_window
	dialog.force_native = parent_window != board.get_window()
	parent.add_child(dialog)
	board.tree_exiting.connect(dialog.queue_free, CONNECT_ONE_SHOT)
	if id == 8:
		dialog.confirmed.connect(_register.bind(board,owner,track,target,dialog,parent_window))
		dialog.open(board._scene_title(track),target,board._navigation.document(owner),true)
		return
	if id == 2:
		dialog.confirmed.connect(_duplicate.bind(board,owner,track,target,dialog))
		dialog.open_duplicate()
		return
	dialog.confirmed.connect(_rename.bind(board,owner,track,target,dialog))
	dialog.open(board._scene_title(track),target,board._navigation.document(owner))


# 名前とラベルは同じ履歴で戻す。表示名しかない場合はラベルだけで改名しない。
static func _rename(board: Control, owner: Dictionary, track: Dictionary, target: Dictionary, dialog: ConfirmationDialog) -> void:
	dialog.queue_free()
	if not is_instance_valid(board) or not _current(board,owner,track) or not is_same(target,track.get("shot",owner)):
		return
	var value: String = dialog.caption.text.strip_edges()
	var tag: String = dialog.tag.text.strip_edges()
	var settings := preload("cutscene_scene_dialog.gd")._settings(target)
	var rename: bool = value != board._scene_title(track)
	var relabel := tag != str(settings.get("label",""))
	if value.is_empty() or not (rename or relabel):
		return
	var before: Dictionary = board._edit_view()
	if rename:
		target.scene_name = value
	if relabel:
		settings.label = tag
		target.scene_settings = settings
	board._changed(ITEMS[5],before)


static func _duplicate(board: Control, owner: Dictionary, track: Dictionary, target: Dictionary, dialog: ConfirmationDialog) -> void:
	dialog.queue_free()
	if not is_instance_valid(board) or not _current(board,owner,track) or not is_same(target,track.get("shot",owner)):
		return
	var value: String = dialog.caption.text.strip_edges()
	if not value.is_empty():
		var at: float = board.time if track.is_empty() else board._child_positions.get(track.id,0.0)
		board._navigation.duplicate_scene(board,target,value,at)


static func _register(board: Control, owner: Dictionary, track: Dictionary, target: Dictionary, dialog: ConfirmationDialog, host: Window) -> void:
	dialog.queue_free()
	if not is_instance_valid(board) or not _current(board,owner,track) or not is_same(target,track.get("shot",owner)):
		return
	Presets.register(board,host,target,dialog.caption.text.strip_edges(),dialog.tag.text.strip_edges())
