# 新規の背景選択と、右欄から行う背景変更を戦略地図の実画面で確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Data := preload("res://scripts/data_loader.gd")
const MAP := "res://data/strategy/city_workshop.json"
const SAMPLE_BG := "strategy/world.png"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var path := ProjectSettings.globalize_path("user://strategy-background-%d.png" % Time.get_ticks_usec())
	var image := Image.create(37, 23, false, Image.FORMAT_RGBA8)
	image.fill(Color.CORNFLOWER_BLUE)
	if _check(image.save_png(path) == OK, "試験用PNGを保存する"):
		await _exercise(path)
		DirAccess.remove_absolute(path)
	print("戦略地図の背景　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _exercise(path: String) -> void:
	var editor := Editor.new()
	editor.initial_data = Data.load_json(MAP)
	root.add_child(editor)
	await _settle()
	var menu := editor.find_child("StrategyFileMenu", true, false) as MenuButton
	if not _check(menu != null, "戦略地図のファイルメニューがある"):
		return

	editor.doc.data.name = "未保存の作品"
	editor.mark_dirty()
	await _settle()
	var original := editor.doc.data.duplicate(true)
	var choice := await _start_new(editor, menu)
	if not _check(choice != null, "破棄確認後に新規の背景選択を開く"):
		return
	_check(editor.doc.data == original and editor._dirty, "背景の未選択中は未保存の作品を開いたままにする")
	var capture := OS.get_environment("VAHREN_STRATEGY_BACKGROUND_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture)
	var pick := _button(choice, "地図の絵を選ぶ…")
	var sample := _button(choice, "見本の島で始める")
	var blank := _button(choice, "白紙で始める")
	if not _check(pick != null and sample != null and blank != null, "新規の背景を3つから選べる"):
		return
	await _press(pick)
	var files := _file_dialog(editor)
	if not _check(files != null, "新規からPNG選択窓を開ける"):
		return
	await _press(files.get_cancel_button())
	_check(editor.doc.data == original and editor._dirty, "PNGを選ばず戻っても未保存の作品を保つ")

	choice = _new_choice(editor)
	if choice == null:
		choice = await _start_new(editor, menu)
	if not _check(choice != null, "PNGの選択をやり直せる"):
		return
	await _press(_button(choice, "地図の絵を選ぶ…"))
	files = _file_dialog(editor)
	if not _check(files != null, "再度開いたPNGの選択窓が見える"):
		return
	await _select_png(files, path)
	_check(_has_png(editor) and editor.doc.data.bases.is_empty(), "自分の絵で空の新規作品を作る")

	choice = await _start_new(editor, menu)
	if not _check(choice != null, "新規作品から背景選択へ再度進める"):
		return
	await _press(_button(choice, "見本の島で始める"))
	_check(editor.doc.data.map_image == SAMPLE_BG and editor.map_canvas.background != null,
		"見本の島を背景に設定する")

	choice = await _start_new(editor, menu)
	if not _check(choice != null, "白紙を選ぶために新規を開く"):
		return
	await _press(_button(choice, "白紙で始める"))
	_check(editor.doc.data.map_image == "" and editor.map_canvas.background == null, "白紙では背景画像を持たない")
	var replace := _button(editor._inspector, "地図の絵を替える…")
	if not _check(replace != null and editor.selected.is_empty(), "選択のない右欄から背景を変更できる"):
		return
	await _press(replace)
	files = _file_dialog(editor)
	if not _check(files != null, "右欄からもPNGの選択窓を開ける"):
		return
	await _select_png(files, path)
	_check(_has_png(editor) and editor._dirty, "右欄のPNGが表示され、未保存の変更になる")
	var undo := editor.find_child("StrategyMapUndo", true, false) as Button
	var redo := editor.find_child("StrategyMapRedo", true, false) as Button
	if not _check(undo != null and not undo.disabled and redo != null, "背景の変更を履歴に記録する"):
		return
	await _press(undo)
	_check(editor.doc.data.map_image == "" and editor.map_canvas.background == null and not editor._dirty,
		"一度の元に戻すで白紙と保存前の状態に戻る")
	_check(not redo.disabled, "背景の変更をやり直せる")
	await _press(redo)
	_check(_has_png(editor), "やり直すと背景画像を再表示する")


func _start_new(editor: Control, menu: MenuButton) -> AcceptDialog:
	var popup := menu.get_popup()
	if DisplayServer.get_name() == "headless":
		popup.id_pressed.emit(popup.get_item_id(0))
	else:
		await _press(menu)
		if popup.visible:
			var row_center := Vector2(popup.size.x * 0.5, popup.size.y * 0.5 / popup.item_count)
			_click(root, Vector2(popup.position) + row_center)
	await _settle()
	for child: Node in editor.get_children():
		var confirmation := child as ConfirmationDialog
		if confirmation != null and confirmation.visible and confirmation.dialog_text.contains("保存していない"):
			await _press(confirmation.get_ok_button())
			break
	return _new_choice(editor)


func _new_choice(editor: Control) -> AcceptDialog:
	var dialog := editor.find_child("StrategyNewMapBackground", true, false) as AcceptDialog
	return dialog if dialog != null and dialog.visible else null


func _file_dialog(editor: Control) -> FileDialog:
	for child: Node in editor.find_children("*", "FileDialog", true, false):
		var dialog := child as FileDialog
		if dialog.visible and dialog.filters.has("*.png ; PNG画像"):
			return dialog
	return null


func _button(parent: Node, text: String) -> Button:
	for child: Node in parent.find_children("*", "Button", true, false):
		var button := child as Button
		if button.text == text and button.is_visible_in_tree():
			return button
	return null


func _has_png(editor: Control) -> bool:
	var texture: Texture2D = editor.map_canvas.background
	return not String(editor.doc.data.map_image).is_empty() and texture != null \
		and texture.get_size() == Vector2(37, 23)


# OSのファイル選択の結果を渡し、編集側の処理は通常どおりに通す。
func _select_png(dialog: FileDialog, path: String) -> void:
	dialog.hide()
	dialog.file_selected.emit(path)
	await _settle()


func _press(button: BaseButton) -> void:
	if not _check(button != null, "選んだ操作ボタンが表示されている"):
		return
	if DisplayServer.get_name() == "headless":
		button.pressed.emit()
	else:
		var window := button.get_window()
		var at := button.get_global_rect().get_center()
		if window != root:
			at += Vector2(window.position)
		_click(root, at)
	await _settle()


func _click(window: Window, point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	window.push_input(motion, true)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		window.push_input(event, true)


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
