# 戦略地図での作品名と戦場の下見を、作者が使う順番で確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Data := preload("res://scripts/data_loader.gd")
const SHEET := "res://data/strategy/city_workshop.json"
const FIELD := "maps/st_field.json"
const OTHER := "res://data/maps/fort_workshop.json"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var world: Dictionary = Data.load_json(SHEET)
	world.bases[0].maps = {"default": FIELD}
	var editor := Editor.new()
	editor.initial_data = world
	root.add_child(editor)
	await process_frame
	await process_frame
	var first: Dictionary = editor.doc.data.bases[0]
	var original_name: String = editor.doc.data.name
	var menu := editor.find_child("StrategyFileMenu", true, false) as MenuButton
	if not _check(menu != null and menu.text == "ファイル", "ファイルの位置から作品の設定を探せる"):
		editor.queue_free()
		await process_frame
		_finish()
		return
	var popup := menu.get_popup()
	var index := -1
	for item in popup.item_count:
		if popup.get_item_text(item) == "作品の設定…":
			index = item
	_check(index >= 0, "作品の設定がファイルの一覧にある")
	var settings := await _open_settings(editor, menu, index)
	var field := settings.find_child("StrategyProjectName", true, false) as LineEdit
	field.text = "取り消した題名"
	_click_button(settings, settings.get_cancel_button())
	await process_frame
	_check(editor.doc.data.name == original_name and not editor._dirty, "取り消しても作品名と状態が変わらない")
	settings = await _open_settings(editor, menu, index)
	field = settings.find_child("StrategyProjectName", true, false) as LineEdit
	field.text = "海辺の新しい作品"
	_click_button(settings, settings.get_ok_button())
	await process_frame
	_check(editor.doc.data.name == "海辺の新しい作品" and editor._dirty, "適用すると作品名だけ変わって未保存になる")
	await _check_sortie_limits(editor, menu, index)
	var canvas = editor.map_canvas
	var loc: Vector2 = canvas.map_to_local(Vector2(first.x, first.y))
	if DisplayServer.get_name() == "headless":
		editor.map_pressed(canvas._at_base(loc), Vector2(first.x, first.y))
	else:
		_click(canvas.get_global_rect().position + loc)
	await process_frame
	_check(editor.selected == first.id, "札の下の拠点を選べる")
	var image := editor._inspector.find_child("StrategyBaseMapThumbnail", true, false) as TextureRect
	var caption := editor._inspector.find_child("StrategyBaseMapName", true, false) as Label
	_check(caption != null and caption.text.contains("st_field.json") and not caption.text.contains("maps/"),
		"戦場名とファイル名が見え、フォルダーは説明に出る")
	var field_checksum := _pixels(image)
	_check(not field_checksum.is_empty(), "選んだ戦場の小画像に地形の色がある")
	editor._apply_battle_map(OTHER, first, "default")
	await process_frame
	image = editor._inspector.find_child("StrategyBaseMapThumbnail", true, false) as TextureRect
	caption = editor._inspector.find_child("StrategyBaseMapName", true, false) as Label
	_check(caption.text.contains("fort_workshop.json") and not _pixels(image).is_empty()
		and _pixels(image) != field_checksum, "同じ拠点に別の地図を指定すると下見も更新する")
	var screenshot := OS.get_environment("VAHREN_510_SCREENSHOT")
	if not screenshot.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(screenshot) == OK, "拠点の設定と小画像を実画面で撮る")
	first.maps.default = "user://ない戦場.json"
	editor._refresh()
	await process_frame
	image = editor._inspector.find_child("StrategyBaseMapThumbnail", true, false) as TextureRect
	caption = editor._inspector.find_child("StrategyBaseMapName", true, false) as Label
	_check(caption.text.contains("見つかりません") and _pixels(image).is_empty(),
		"地図が見つからないときに別の拠点の小画像を残さない")
	_check(first.maps.default == "user://ない戦場.json", "下見だけでは地図の参照を変えない")
	editor.queue_free()
	await process_frame
	_finish()


func _check_sortie_limits(editor: Editor, menu: MenuButton, index: int) -> void:
	var data := editor.doc.data
	var settings := await _open_settings(editor, menu, index)
	var main := settings.find_child("StrategyMainSortieLimit", true, false) as SpinBox
	var support := settings.find_child("StrategyReinforcementOriginLimit", true, false) as SpinBox
	if not _check(main != null and support != null, "作品の設定に本隊と援軍の派遣元ごとの上限がある"):
		_click_button(settings, settings.get_cancel_button())
		await process_frame
		return
	_check(main.value == 0 and support.value == 0 and main.max_value == 1000 and support.max_value == 1000,
			"既存作品では両上限とも無制限で、最大1000部隊まで入力できる")
	main.value = 3
	support.value = 6
	_click_button(settings, settings.get_cancel_button())
	await process_frame
	_check(not data.has("main_sortie_limit") and not data.has("reinforcement_origin_limit"), "取消では既存作品に上限を追加しない")
	settings = await _open_settings(editor, menu, index)
	main = settings.find_child("StrategyMainSortieLimit", true, false)
	support = settings.find_child("StrategyReinforcementOriginLimit", true, false)
	main.get_line_edit().grab_focus()
	main.get_line_edit().text = "2"
	support.get_line_edit().grab_focus()
	support.get_line_edit().text = "5"
	_click_button(settings, settings.get_ok_button())
	await process_frame
	print("適用した上限：本隊 ", data.get("main_sortie_limit"), "、援軍元 ", data.get("reinforcement_origin_limit"))
	_check(data.get("main_sortie_limit") == 2 and data.get("reinforcement_origin_limit") == 5,
			"適用で本隊2部隊・援軍は1拠点5部隊を別々に保存")
	var path := "user://sortie-limits-%d.json" % OS.get_process_id()
	var reopened := Editor.Document.new()
	_check(editor.doc.save(path) == OK and reopened.open(path) == OK and reopened.data.get("main_sortie_limit") == 2
			and reopened.data.get("reinforcement_origin_limit") == 5, "JSONを保存して開き直すと両方の上限が戻る")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	settings = await _open_settings(editor, menu, index)
	main = settings.find_child("StrategyMainSortieLimit", true, false)
	support = settings.find_child("StrategyReinforcementOriginLimit", true, false)
	_check(main.value == 2 and support.value == 5, "設定を開き直すと両方の入力欄に保存値が出る")
	var capture := OS.get_environment("VAHREN_SORTIE_LIMITS_SCREENSHOT")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "入力した二つの上限が見える設定画面を撮る")
	main.get_line_edit().grab_focus()
	main.get_line_edit().text = "0"
	_click_button(settings, settings.get_ok_button())
	await process_frame
	_check(not data.has("main_sortie_limit") and data.get("reinforcement_origin_limit") == 5,
			"本隊だけ無制限にするとその項目だけを省略")
	data.reinforcement_origin_limit = 0
	settings = await _open_settings(editor, menu, index)
	_click_button(settings, settings.get_ok_button())
	await process_frame
	_check(not data.has("main_sortie_limit") and data.has("reinforcement_origin_limit") and data.reinforcement_origin_limit == 0,
			"変更なしで適用すると、省略と明示的な0がそれぞれ元のまま")
	for key: String in ["main_sortie_limit", "reinforcement_origin_limit"]:
		var draft := data.duplicate(true)
		for valid in [0, 1, 1000, 1000.0]:
			draft[key] = valid
			_check(Editor.Document.validate(draft).is_empty(), "%s の整数 %s を作品検査で受理" % [key, valid])
		for invalid in [-1, 0.5, 1001, "2", true, null]:
			draft[key] = invalid
			_check(not Editor.Document.validate(draft).is_empty(), "%s の不正値 %s を作品検査で拒否" % [key, invalid])


func _open_settings(editor: Editor, menu: MenuButton, index: int) -> ConfirmationDialog:
	var popup := menu.get_popup()
	if DisplayServer.get_name() != "headless":
		_click(menu.get_global_rect().get_center())
		await process_frame
		_check(popup.visible, "ファイルをクリックすると一覧を開ける")
	popup.id_pressed.emit(popup.get_item_id(index))
	popup.hide()
	await process_frame
	return editor.find_child("StrategyProjectSettings", true, false) as ConfirmationDialog


func _click_button(window: Window, button: Button) -> void:
	if DisplayServer.get_name() == "headless":
		button.pressed.emit()
	else:
		_click(Vector2(window.position) + window.get_final_transform() * button.get_global_rect().get_center())


func _click(position: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	root.push_input(motion, true)
	for pressed: bool in [true, false]:
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = pressed
		button.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		button.position = position
		button.global_position = position
		root.push_input(button, true)


func _pixels(image: TextureRect) -> String:
	if image == null or image.texture == null:
		return ""
	var picture := image.texture.get_image()
	return picture.get_data().hex_encode().sha256_text()


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		print("NG ", label)
		_failed += 1
	return ok


func _finish() -> void:
	print("戦略地図の作品の設定と戦場の下見　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))
