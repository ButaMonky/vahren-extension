# 演出の帯と立ち絵にマスクを設定し、移した作品を戦略と戦闘で再生する。
extends "res://tests/editor_cutscene_compositions.gd"

const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const SOFT := Vector2(720, 440)
const CUT_TOP := Vector2(720, 360)
const CUT_SIDE := Vector2(855, 520)

var _with_masks := false


func _author(source: String) -> bool:
	if not await super._author(source):
		return false

	# 青色の画像を使い、色ではなく透明度で縁が抜けることを確認する。
	var matte := Image.create_empty(192, 108, false, Image.FORMAT_RGBA8)
	matte.fill(Color(0.0, 0.0, 1.0, 0.0))
	matte.fill_rect(Rect2i(0, 40, 192, 8), Color(0.0, 0.0, 1.0, 0.5))
	matte.fill_rect(Rect2i(0, 48, 192, 60), Color(0.0, 0.0, 1.0, 1.0))
	var png := source.path_join("stage-matte.png")
	var from := Editor.Document.new()
	if not _check(matte.save_png(png) == OK and from.open(source.path_join(SOURCE)) == OK,
			"透明・半透明・不透明を含むPNGと保存した演出を用意する"):
		return false
	# 一枚絵の立ち絵は AviUtl2 の画像ファイルと同じく X・Y が絵の中央。親の試験の作りは足元を
	# (FOCUS.x, FOCUS.y + 48) に置く値なので、24px×10倍の絵が前と同じ所（縦 328〜568）に来るよう、
	# 絵の中央を高さの半分だけ上に置く。四角いマスクと PNG のマスクで切る位置は、この絵の広がりで決めている。
	var actor: Dictionary = from.data.events[1].nodes[0].shot.tracks[0]
	if not _check(actor.id == "actor" and actor.kind == "portrait", "マスクを付ける立ち絵の帯を用意する"):
		return false
	actor.properties.y = FOCUS.y + 48.0 - 24.0 * 10.0 * 0.5
	var editor := Editor.new()
	editor.initial_data = from.data
	root.add_child(editor)
	_press(editor, "イベントを作る")
	var events = editor.get_child(editor.get_child_count() - 1)
	var workbench = events._shot
	events.select_event(1)
	workbench.select_track(0)
	if not _enable_mask(workbench):
		editor.queue_free()
		return false
	var portrait: Dictionary = workbench._current()
	var shape := workbench.find_child("StoryMaskKind", true, false) as OptionButton
	if not _check(_pick(shape, "ellipse"), "立ち絵のマスクを楕円に切り替えられる"):
		editor.queue_free()
		return false
	shape.item_selected.emit(shape.selected)
	shape = workbench.find_child("StoryMaskKind", true, false) as OptionButton
	_pick(shape, "rectangle")
	shape.item_selected.emit(shape.selected)
	var set_shape := _number(workbench, "StoryMaskX", 600.0) and _number(workbench, "StoryMaskY", 100.0) and \
		_number(workbench, "StoryMaskWidth", 230.0) and _number(workbench, "StoryMaskHeight", 600.0)
	if not _check(set_shape and portrait.mask.kind == "rectangle", "立ち絵に四角いマスクの座標と大きさを指定する"):
		editor.queue_free()
		return false
	workbench.channel = "mask_x"
	workbench._rebuild()
	workbench.seek(0.0)
	var first_key := _press(workbench._fields, "再生位置にキーを足す")
	workbench.seek(0.5)
	var next_key := _press(workbench._fields, "再生位置にキーを足す")
	var key_value := _number(workbench, "StoryMaskKey_mask_x", 580.0)
	_check(first_key and next_key and key_value and portrait.get("keys", {}).get("mask_x", []).size() == 2,
		"マスクの横位置を別々の時刻にキーで記録する")
	await process_frame
	var outline := workbench.find_child("StoryMaskShowBounds", true, false) as BaseButton
	if _check(outline != null, "下見の枠を表示するスイッチがある"):
		outline.button_pressed = true
		var overlay: Control = workbench._mask_overlay
		if _check(overlay.visible, "現在の位置に調整枠が表示される"):
			_move_mask(overlay, Vector2(10.0, 0.0))
			var stored: Array = portrait.keys.mask_x
			_check(is_equal_approx(float(stored[1][1]), 590.0) and is_equal_approx(float(portrait.mask.x), 600.0),
				"枠のドラッグで今のキーだけが動き、元の横位置は保たれる")
		outline.button_pressed = false
	events.select_event(0)
	workbench.select_track(1)
	if not _enable_mask(workbench):
		editor.queue_free()
		return false
	var top: Dictionary = workbench._current()
	var kind := workbench.find_child("StoryMaskKind", true, false) as OptionButton
	if not _check(_pick(kind, "png_alpha"), "参照の帯にPNGのマスクを選ぶ"):
		editor.queue_free()
		return false
	kind.item_selected.emit(kind.selected)
	var dialog := _last_window(workbench, "FileDialog") as FileDialog
	if not _check(dialog != null, "PNGのファイルを選ぶ窓を開く"):
		editor.queue_free()
		return false
	dialog.file_selected.emit(png)
	await process_frame
	var fit := _number(workbench, "StoryMaskX", 0.0) and _number(workbench, "StoryMaskY", 0.0) and \
		_number(workbench, "StoryMaskWidth", 1920.0) and _number(workbench, "StoryMaskHeight", 1080.0)
	if not _check(fit and top.mask.source == png and top.mask.kind == "png_alpha",
			"PNGの透明度を画面全体に広げる"):
		editor.queue_free()
		return false
	workbench.seek(0.75)
	var invert := workbench.find_child("StoryMaskInvert", true, false) as BaseButton
	if not _check(invert != null, "マスクに内外反転の切り替えがある"):
		editor.queue_free()
		return false
	invert.button_pressed = true
	var inverted_inside := await _pixel(workbench._canvas, FOCUS)
	var inverted_outside := await _pixel(workbench._canvas, CUT_TOP)
	_check(_near(inverted_inside, BACK) and _near(inverted_outside, GOLD),
		"反転で不透明だった場所が消え、透明だった場所に立ち絵が出る")
	invert.button_pressed = false
	_with_masks = true
	var preview_ok := await _picture(workbench._canvas, true)
	_check(preview_ok, "下見でPNGの半透明と立ち絵への四角い切り抜きが同時に効く")
	var capture := OS.get_environment("VAHREN_MASK_CAPTURE")
	if not capture.is_empty():
		_check(root.get_texture().get_image().save_png(capture) == OK, "マスクの編集画面を保存する")

	var damaged: Dictionary = editor.doc.data.duplicate(true)
	damaged.events[0].nodes[0].shot.tracks[1].mask.source = source.path_join("missing.png")
	var diagnosed := Inspector.inspect(damaged).any(_missing_in_opening)
	_check(diagnosed, "見つからないマスクを使う場面へ検査から案内する")
	var saved := editor.doc.save(source.path_join(SOURCE)) == OK
	editor.queue_free()
	await process_frame
	return _check(saved, "マスクを付けた2本の帯を保存する") and preview_ok


# 画面上での押下、移動、解放を使ってマスクの枠を動かす。
func _move_mask(overlay: Control, delta: Vector2) -> void:
	var start: Vector2 = overlay.view * overlay.stage_rect.get_center()
	var target: Vector2 = overlay.view * (overlay.stage_rect.get_center() + delta)
	var press := InputEventMouseButton.new()
	press.position = start
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	overlay._gui_input(press)
	var move := InputEventMouseMotion.new()
	move.position = target
	overlay._gui_input(move)
	var release := InputEventMouseButton.new()
	release.position = target
	release.button_index = MOUSE_BUTTON_LEFT
	overlay._gui_input(release)


func _missing_in_opening(issue: Dictionary) -> bool:
	return issue.route == "event" and issue.id == "chapter" and issue.node == "opening" and issue.message.contains("missing.png")


func _enable_mask(workbench: Control) -> bool:
	if workbench.find_child("StoryMaskSection", true, false) == null:
		for button: Button in workbench._fields.find_children("*", "Button", true, false):
			if button.text.contains("素材と時間"):
				button.pressed.emit()
				break
	var section := workbench.find_child("StoryMaskSection", true, false) as Button
	if section != null and workbench.find_child("StoryMaskEnabled", true, false) == null:
		section.pressed.emit()
	var box := workbench.find_child("StoryMaskEnabled", true, false) as BaseButton
	if not _check(box != null, "選んだ帯のマスクの設定欄を開く"):
		return false
	box.button_pressed = true
	return true


func _number(workbench: Control, field: String, value: float) -> bool:
	var input := workbench.find_child(field, true, false) as SpinBox
	if input == null:
		return false
	input.value = value
	return is_equal_approx(input.value, value)


func _picture(canvas: Control, grandchild: bool, child := true) -> bool:
	if not await super._picture(canvas, grandchild, child):
		return false
	if not _with_masks or not grandchild:
		return true
	var upper := await _pixel(canvas, CUT_TOP)
	var soft := await _pixel(canvas, SOFT)
	var clipped := await _pixel(canvas, CUT_SIDE)
	return _near(upper, BACK) and _near(soft, BACK.lerp(GOLD, 0.5)) and _near(clipped, BACK)


func _package_composition(folder: String, source: String, map_path: String) -> String:
	var path := super._package_composition(folder, source, map_path)
	if path.is_empty():
		return path
	var meta: Dictionary = Loader.load_json(path).gimmick_scripts.values()[0].tracks[0].shot
	var game_mask: String = meta.tracks[1].mask.source
	var story_mask: String = _received.events[0].nodes[0].shot.tracks[1].mask.source
	_check(game_mask.begins_with("./") and FileAccess.file_exists(path.get_base_dir().path_join(game_mask.get_file()))
		and FileAccess.file_exists(story_mask), "移動先の戦闘地図・戦略演出で同梱したPNGの場所を引ける")
	var hidden := story_mask + ".offline"
	if _check(DirAccess.rename_absolute(story_mask, hidden) == OK, "参照先PNGが足りない状態を作る"):
		var reader := Editor.Document.new()
		var scenario_path := folder.path_join("received").path_join(SCENARIO)
		_check(reader.open(scenario_path) != OK and reader.problem.contains("素材"),
			"渡された作品にマスク素材が欠けていれば開く時点で知らせる")
		DirAccess.rename_absolute(hidden, story_mask)
	return path
