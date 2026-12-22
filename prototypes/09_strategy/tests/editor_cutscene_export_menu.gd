# 上のメニューの書き出し（AVI・PNG・JPEG・連番・バッチ）、出力の設定、画像のクリップボードを確かめる（#1563）。
extends "res://tests/editor_issue_1641_main_menu.gd"

const Export := preload("res://scripts/strategy/cutscene_export_menu.gd")
const AppMenu := preload("res://scripts/strategy/cutscene_app_menu.gd")
var folder := ""
var board: Control


func _sub(parent: PopupMenu, label: String) -> PopupMenu:
	return parent.get_node(parent.get_item_submenu(_index(parent, label))) as PopupMenu


# 書き出しが終わる（_busy が戻り、少し待つ）まで待つ。
func _wait_done() -> void:
	for i in 600:
		await process_frame
		if not board.has_meta(&"story_exporting"):
			break
	for i in 6:
		await process_frame


func _u32(bytes: PackedByteArray, at: int) -> int:
	return bytes.decode_u32(at)


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	root.gui_embed_subwindows = true
	folder = ProjectSettings.globalize_path("user://test_export_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	var old_settings := FileAccess.get_file_as_string(Export.SETTINGS_PATH)
	await _settle()
	board = Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 0.5, "layer_order": "free", "tracks": [],
		"editor_scenes": [{"id": "s1", "shot": {"scene_name": "二つ目", "duration": 0.25, "tracks": []}}]})
	board.add_short_text()
	await _settle()
	var before := JSON.stringify(board.shot)
	var history_size: int = board._history.size()
	var bar := board.find_child("StoryMainMenu", true, false) as HBoxContainer
	var file := (bar.get_child(0) as MenuButton).get_popup()
	var edit := (bar.get_child(1) as MenuButton).get_popup()
	var settings := (bar.get_child(3) as MenuButton).get_popup()
	var output := _sub(file, "ファイル出力")
	# 設定：画質と背景透過を保存し、窓で変えられる。
	var dialog: ConfirmationDialog = null
	_choose(settings, "ファイル出力の設定")
	await _settle()
	dialog = board.get_node_or_null(^"StoryExportSettings") as ConfirmationDialog
	_check(dialog != null and dialog.visible, "ファイル出力の設定の窓")
	if dialog != null:
		(dialog.find_child("Quality", true, false) as SpinBox).value = 70
		(dialog.find_child("Transparent", true, false) as CheckBox).button_pressed = true
		dialog.confirmed.emit()
		dialog.hide()
	_check(Export.settings().jpeg_quality == 70 and Export.settings().transparent, "設定を保存する")
	for label: String in ["出力プラグインの設定", "コーデックの設定"]:
		_choose(settings, label)
		await _settle()
		var note := board.get_node_or_null(NodePath(AppMenu.DIALOG_NAME)) as AcceptDialog
		_check(note != null and (note.get_node("Body") as RichTextLabel).text.contains("Motion JPEG"), "説明 " + label)
		if note != null:
			note.hide()
	# PNG（背景透過）と JPEG。
	board.seek(0.25)
	Export.test_path = folder.path_join("still.png")
	_choose(output, "PNGファイル出力")
	await _wait_done()
	var png := Image.load_from_file(Export.test_path)
	_check(png != null and png.get_size() == Vector2i(1920, 1080) and png.get_pixel(4, 4).a == 0.0, "PNG（背景透過）")
	_check(is_equal_approx(board._canvas.seconds, 0.25), "書き出し後も下見は今の時刻 %s" % board._canvas.seconds)
	Export.test_path = folder.path_join("still.jpg")
	_choose(output, "JPEGファイル出力")
	await _wait_done()
	var jpg := Image.load_from_file(Export.test_path)
	_check(jpg != null and jpg.get_size() == Vector2i(1920, 1080), "JPEG")
	# 連番：0.5 秒・60 コマ/秒で 30 枚。フレーム範囲選択があればその範囲だけ。
	Export.test_path = folder.path_join("seq")
	var selection: RefCounted = board._timeline.frame_range
	selection.anchor = 6
	selection.current = 11
	_check(Export.frame_times(board).size() == 6, "選択範囲は6コマ %d" % Export.frame_times(board).size())
	selection.clear()
	_check(Export.frame_times(board).size() == 30, "全体は30コマ")
	_choose(output, "連番ファイル出力")
	await _wait_done()
	var names := DirAccess.get_files_at(Export.test_path)
	_check(names.size() == 30 and names[0].ends_with("_00000.png"), "連番 30 枚 %d" % names.size())
	# AVI：RIFF・コマ数・索引。
	Export.test_path = folder.path_join("movie.avi")
	_choose(output, "AVIファイル出力")
	await _wait_done()
	var avi := FileAccess.get_file_as_bytes(Export.test_path)
	_check(avi.size() > 1000 and avi.slice(0, 4).get_string_from_ascii() == "RIFF" and avi.slice(8, 12).get_string_from_ascii() == "AVI ", "AVI の頭")
	_check(_u32(avi, 4) == avi.size() - 8, "RIFF の大きさ")
	var frames_at := 12 + 12 + 8 + 16
	_check(_u32(avi, frames_at) == 30, "AVI のコマ数 %d" % _u32(avi, frames_at))
	_check(avi.slice(avi.size() - 30 * 16 - 8, avi.size() - 30 * 16 - 4).get_string_from_ascii() == "idx1", "索引")
	var movi_at := 12 + 8 + 192 + 8
	var idx_at := avi.size() - 30 * 16
	_check(avi.slice(movi_at, movi_at + 4).get_string_from_ascii() == "movi", "movi の位置")
	var first := movi_at + _u32(avi, idx_at + 8)
	_check(avi.slice(first, first + 4).get_string_from_ascii() == "00dc" and _u32(avi, first + 4) == _u32(avi, idx_at + 12), "索引が最初のコマを指す")
	# 書き出し中は「書き出し中」の窓が出て、中止できる。
	Export.test_path = folder.path_join("stop.avi")
	_choose(output, "AVIファイル出力")
	await process_frame
	var busy := board.get_node_or_null(^"StoryExportBusy") as AcceptDialog
	_check(busy != null and busy.visible and busy.exclusive, "書き出し中の窓")
	_check(not Export.available(board, "PNGファイル出力"), "書き出し中は重ねて押せない")
	if busy != null:
		busy.confirmed.emit()
	await _wait_done()
	_check(not board.has_meta(&"story_exporting") and Export.available(board, "PNGファイル出力"), "中止すると元に戻る")
	_check(board._track_status.text.contains("中止"), "中止の知らせ")
	# バッチ：Root と一覧のシーンを1本ずつ。シーンを切り替えないので、表示履歴も変わらない。
	var visits: Array = board._navigation.visits.duplicate(true)
	selection.anchor = 6
	selection.current = 11
	Export.test_path = folder.path_join("batch")
	_choose(file, "バッチ出力")
	await _wait_done()
	var movies := DirAccess.get_files_at(Export.test_path)
	_check(movies.size() == 2 and movies.has("二つ目.avi"), "シーンごとの AVI %s" % [movies])
	var second := FileAccess.get_file_as_bytes(Export.test_path.path_join("二つ目.avi"))
	var root_movie := FileAccess.get_file_as_bytes(Export.test_path.path_join(movies[0] if movies[0] != "二つ目.avi" else movies[1]))
	_check(_u32(root_movie, frames_at) == 30, "バッチの Root は範囲選択にかかわらず全体 %d" % _u32(root_movie, frames_at))
	selection.clear()
	_check(second.size() > 100 and _u32(second, frames_at) == 15, "二つ目は 0.25 秒で 15 コマ")
	_check(board._navigation.current_path() == [] and board._navigation.visits == visits, "シーンと表示履歴はそのまま")
	# 子のシーンの中では、バッチ出力は Root へ戻るよう知らせて何もしない。
	board._navigation.switch_scene(board, board.shot.editor_scenes[0])
	await _settle()
	Export.test_path = folder.path_join("batch_child")
	_choose(file, "バッチ出力")
	await _wait_done()
	_check(not DirAccess.dir_exists_absolute(Export.test_path), "子のシーンではバッチ出力しない")
	board._navigation.back_to(board, 0)
	await _settle()
	# クリップボード：試験では PNG を作るところまで。
	Export.test_path = folder.path_join("unused")
	_choose(edit, "クリップボードにイメージをコピー(背景透過)")
	await _wait_done()
	var copied := Image.load_from_file(Export.clipboard_written)
	_check(copied != null and copied.get_pixel(4, 4).a == 0.0, "クリップボード用の画像（背景透過）")
	_choose(edit, "クリップボードにイメージをコピー")
	await _wait_done()
	copied = Image.load_from_file(Export.clipboard_written)
	_check(copied != null and copied.get_pixel(4, 4).a == 1.0, "クリップボード用の画像（背景あり）")
	# プレビューの右クリックからも同じ項目が押せる。
	Export.clipboard_written = ""
	var opened: bool = preload("res://scripts/strategy/cutscene_preview_context.gd").open(board._preview_stage, board)
	var panel := board.find_child("StoryPanelMenu", true, false) as PopupMenu
	_check(opened and panel != null and not panel.is_item_disabled(_index(panel, "クリップボードにイメージをコピー")), "プレビューの右クリックで押せる")
	if panel != null:
		_choose(panel, "クリップボードにイメージをコピー")
		panel.hide()
		await _wait_done()
	_check(not Export.clipboard_written.is_empty(), "右クリックからコピー")
	_check(JSON.stringify(board.shot) == before and board._history.size() == history_size, "書き出しで作品も履歴も変えない")
	Export.test_path = ""
	if old_settings.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Export.SETTINGS_PATH))
	else:
		var restore := FileAccess.open(Export.SETTINGS_PATH, FileAccess.WRITE)
		restore.store_string(old_settings)
	print("書き出しメニュー 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
