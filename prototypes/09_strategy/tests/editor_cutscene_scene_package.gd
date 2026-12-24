# #1187 ファイルメニューからの書き出し・取り込みと、帯の追加・元に戻す。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Package := preload("res://scripts/strategy/cutscene_scene_package.gd")
const Data := preload("check_cutscene_scene_package.gd")
const BASE := "user://issue1187_editor"
var failed := 0
var passed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗 ", label)


func _settle() -> void:
	for i in 3:
		await process_frame


func _menu(board: Control, label: String) -> Array:
	for button: Node in board.find_children("*", "MenuButton", true, false):
		if button.text == "ファイル":
			var popup: PopupMenu = button.get_popup()
			popup.about_to_popup.emit()
			for i in popup.item_count:
				if popup.get_item_text(i) == label:
					return [popup, i]
	return []


func _press(board: Control, label: String) -> void:
	var found := _menu(board, label)
	_check(not found.is_empty() and not found[0].is_item_disabled(found[1]), "メニューにある " + label)
	if not found.is_empty():
		found[0].index_pressed.emit(found[1])
	await _settle()


func _message(board: Control) -> String:
	var out := ""
	for dialog: Node in board.find_children("*", "AcceptDialog", true, false):
		if dialog.visible:
			var body := dialog.find_child("Body", true, false) as RichTextLabel
			out += body.text if body != null else ""
			dialog.hide()
			dialog.queue_free()
	await _settle()
	return out


# 報告に付ける画面。環境変数 PACK_SHOT にフォルダーを指定したときだけ保存する。
func _capture(label: String) -> void:
	if OS.has_environment("PACK_SHOT"):
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("PACK_SHOT").path_join("2026-12-24_ISSUE-1187-%s.png" % label))


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	Data._wipe(BASE)
	var green := Data._png(BASE + "/src/green.png", Color.GREEN)
	var inner := {"duration": 2.0, "tracks": [{"id": "bg", "kind": "background", "start": 0.0, "end": 2.0, "source": green}]}
	var parent := {"duration": 4.0, "tracks": [{"id": "c", "kind": "composition", "start": 0.0, "end": 4.0, "source_in": 0.0,
		"shot_ref": {"event": "main", "node": "child"}}]}
	var project := {"events": [{"id": "main", "name": "本編", "start": "parent", "nodes": [
		{"id": "parent", "kind": "shot", "title": "橋の場面", "shot": parent, "next": "end"},
		{"id": "child", "kind": "shot", "title": "灯火", "shot": inner, "next": "end"},
		{"id": "end", "kind": "end", "text": ""}]}]}
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_preset(Control.PRESET_FULL_RECT)
	await _settle()
	board.edit_shot(parent)
	await _press(board, Package.EXPORT)
	_check("作品のイベントの演出" in await _message(board), "作品が無いときは理由を出す")
	board.edit_shot(parent, project, "main", "parent")
	await _settle()
	await _press(board, Package.EXPORT)
	var list := board.find_child("StoryScenePackageContents", true, false) as TextEdit
	_check(list != null and "橋の場面" in list.text and "灯火" in list.text and "green.png" in list.text, "始める前に一覧")
	await _capture("list")
	var folder := ProjectSettings.globalize_path(BASE + "/pack")
	if list != null:
		(list.get_parent() as ConfirmationDialog).get_ok_button().pressed.emit()
		await _settle()
		var chooser := board.find_child("StoryScenePackageExport", true, false) as FileDialog
		_check(chooser != null, "保存先の窓")
		if chooser != null:
			chooser.hide()
			chooser.file_selected.emit(folder)
			await _settle()
	_check("書き出しました" in await _message(board) and FileAccess.file_exists(folder + "/シナリオ.json"), "書き出し")
	var tracks: int = parent.tracks.size()
	await _press(board, Package.IMPORT)
	var chooser := board.find_child("StoryScenePackageImport", true, false) as FileDialog
	_check(chooser != null, "取り込みの窓")
	if chooser != null:
		chooser.hide()
		chooser.dir_selected.emit(folder)
		await _settle()
	await _capture("imported")
	var said: String = await _message(board)
	_check("足したイベントは作品に残ります" in said, "結果の説明 " + said)
	_check(project.events.size() == 2 and parent.tracks.size() == tracks + 1, "イベントと帯が1つ増える")
	var id := String(project.events[-1].id)
	_check(parent.tracks.any(func(track: Dictionary) -> bool: return track.get("shot_ref", {}).get("event") == id), "帯が取り込んだ親を指す")
	_check(board.undo_edit() and parent.tracks.size() == tracks and project.events.size() == 2, "元に戻すと帯だけ消える")
	await _settle()
	var stores := DirAccess.get_directories_at("user://cutscene_packs")
	_check(Package.import_into(board, ProjectSettings.globalize_path(BASE + "/src")) != "" and project.events.size() == 2 \
		and DirAccess.get_directories_at("user://cutscene_packs") == stores, "違うフォルダーは何も足さない")
	Data._wipe("user://cutscene_packs/" + id)
	Data._wipe(BASE)
	print("成功 %d / 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)
