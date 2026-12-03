# 素材と物の編集から同じコマ列を開き、時間・区間・複製・再読込を確かめる。
extends "res://tests/editor_asset_search.gd"

const Clips := preload("res://scripts/map_anim_clip.gd")
const COLORS := [Color("#ed524a"), Color("#40db88"), Color("#587ee8")]
var _sequence := "test_frame_%d" % OS.get_process_id()
var _sheet := _sequence + "_sheet"
var _first_object := _sequence + "_first"
var _second_object := _sequence + "_second"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	root.gui_embed_subwindows = true
	if not _prepare():
		await _finish()
		return
	ed = EditorScene.instantiate()
	root.add_child(ed)
	await _settle()
	shop = ed.tools[ed._tool_numbers.tool_assets]
	shop.world = world
	ed.set_mode("assets")
	await _settle()
	await _tab(1)
	await _choose(_sequence)
	var entry := _node("AssetFrameClipEdit") as Button
	_check("素材のコマ送り一覧から共通の編集を開ける", entry != null)
	if entry != null:
		await _check_assets(entry)
		await _check_maker()
	await _finish()


func _prepare() -> bool:
	DirAccess.make_dir_recursive_absolute(folder)
	var frames: Array[Image] = []
	var names: Array[String] = []
	for i in COLORS.size():
		var image := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
		image.fill_rect(Rect2i(2, 2, 12, 12), COLORS[i])
		var filename := "frame-%d.png" % i
		if image.save_png(folder.path_join(filename)) != OK:
			_check("試験のPNGを保存する", false)
			return false
		names.append(filename)
		frames.append(image)
	var sheet := Library.join_frames(frames)
	if sheet.save_png(folder.path_join("sheet.png")) != OK:
		_check("試験のシートを保存する", false)
		return false
	var lib := {"format":"vahren-library", "version":1, "world":world, "objects":{}, "anims":{}, "sounds":{}}
	lib.anims[_sequence] = {"name":"自作の三コマ", "sequence":names, "fps":10, "foot":[8, 14]}
	lib.anims[_sheet] = {"name":"自作の横一列", "image":"sheet.png", "frames":3, "fps":5, "foot":[8, 14]}
	for id in [_first_object, _second_object]:
		lib.objects[id] = {"name":id, "anim":_sequence, "category":"試験", "cells":[[0, 0]],
			"height":0, "image":"frame-0.png", "foot":[8, 14]}
	var problem := Tiles._write(world, lib)
	_check("三枚のPNG、横一列のシート、同じ素材を使う二つの物を用意", problem.is_empty())
	return problem.is_empty()


func _check_assets(entry: Button) -> void:
	entry.pressed.emit()
	await _settle()
	var dialog := _dialog()
	_check("同じ窓に連番の三コマを表示", dialog != null and _frames(dialog).item_count == 3 and _color(dialog) == COLORS[0])
	if dialog == null: return
	_ms(dialog, 0, 80)
	_ms(dialog, 1, 190)
	_ms(dialog, 2, 470)
	_add_tag(dialog, "湯気", 2, 3)
	var seek := dialog.find_child("FrameClipSeek", true, false) as HSlider
	_seek_drag(dialog, seek, 0.10, true)
	await _settle()
	var early := _color(dialog)
	_seek_drag(dialog, seek, 0.72, true, true)
	await _settle()
	var late := _color(dialog)
	_seek_drag(dialog, seek, 0.10, true, true)
	await _settle()
	var back := _color(dialog)
	_seek_drag(dialog, seek, 0.10, false)
	_check("再生線を実際に前後へ引くとその場で絵が替わり、同じ時刻で同じコマ", early == COLORS[0] and late == COLORS[2] and back == early)
	var ranges := _control(dialog, "FrameClipTags") as OptionButton
	var tag_index := _option(ranges, "湯気")
	_check("編集中の名前付き区間を選べる", tag_index >= 0)
	if tag_index < 0:
		dialog.queue_free()
		return
	ranges.select(tag_index)
	ranges.item_selected.emit(tag_index)
	_check("選んだ区間は元の時刻を示し、先頭のコマから下見する",
		is_equal_approx(seek.min_value, 80.0) and is_equal_approx(seek.max_value, 740.0) and _color(dialog) == COLORS[1])
	var capture := OS.get_environment("VAHREN_FRAME_CLIP_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check("再生線・コマ・区間を有画面で記録", root.get_texture().get_image().save_png(capture) == OK)
	_press(dialog, "FrameClipSave")
	await _settle()
	var saved: Dictionary = Library.load_world(world).anims[_sequence]
	_check("素材の保存で個別時間と区間を読む", saved.get("durations_ms", []) == [80.0, 190.0, 470.0] and saved.get("tags", {}) == {"湯気":[1.0, 2.0]})
	shop.undo_settings(false)
	await _settle()
	var prior: Dictionary = Library.load_world(world).anims[_sequence]
	_check("一回で元に戻すと時間と区間だけ消える", not prior.has("durations_ms") and not prior.has("tags") and prior.sequence == saved.sequence)
	shop.undo_settings(true)
	await _settle()
	_check("一回のやり直しで両方とも戻る", Library.load_world(world).anims[_sequence] == saved)
	await _choose(_sheet)
	_press(ed, "AssetFrameClipEdit")
	await _settle()
	var horizontal := _dialog()
	_check("既存の横一列シートも同じ窓で開く", horizontal != null and _frames(horizontal).item_count == 3 and _color(horizontal) == COLORS[0])
	if horizontal != null:
		_ms(horizontal, 0, 901)
		_press(horizontal, "FrameClipCancel")
		await _settle()
	_check("取り消すとシートの時間を変更しない", not Library.load_world(world).anims[_sheet].has("durations_ms"))


func _check_maker() -> void:
	shop.world = "共通"
	ed.set_mode("object_maker")
	await _settle()
	var maker = ed.object_maker
	maker._load_world(world, _first_object)
	await _settle()
	var edit := maker.find_child("ObjectMakerFrameClipEdit", true, false) as Button
	_check("物を作るの「ふだんの動き」からも開く", edit != null and not edit.disabled)
	if edit == null or edit.disabled: return
	edit.pressed.emit()
	await _settle()
	var again := _dialog()
	_check("別の入口で時間と名前付き区間を開き直せる", again != null and _has_tag(again, "湯気")
		and (_control(again, "FrameClipDuration") as SpinBox).value == 80)
	if again == null: return
	_ms(again, 0, 130)
	_press(again, "FrameClipSaveCopy")
	await _settle()
	var copy_id := String(maker.draft.get("anim", ""))
	var definitions: Dictionary = Library.load_world(world)
	_check("複製の時間だけ変わり、元の定義と同じPNGを読める",
		shop.world == "共通" and not copy_id.is_empty() and copy_id != _sequence and definitions.anims.has(copy_id)
		and definitions.anims[copy_id].get("durations_ms", []) == [130.0, 190.0, 470.0]
		and definitions.anims[_sequence].get("durations_ms", []) == [80.0, 190.0, 470.0]
		and definitions.anims[copy_id].sequence == definitions.anims[_sequence].sequence)
	var tags := maker.find_child("ObjectMakerLoopTag", true, false) as OptionButton
	var index := _option(tags, "湯気")
	_check("名前付き区間を一つの物に割り当てられる", index >= 0)
	if index < 0: return
	tags.select(index)
	tags.item_selected.emit(index)
	_check("物の設定を保存できる", maker.save_current())
	maker._load_world(world, _first_object)
	await _settle()
	var original: Dictionary = Library.load_world(world).objects[_second_object]
	var clip := Clips.get_clip(copy_id)
	_check("割当と区間を再読込し、共有していた別の物は元のIDを保つ",
		maker.draft.get("anim") == copy_id and maker.draft.get("anim_tag") == "湯気" and original.anim == _sequence)
	_check("既存の実戦のコマ評価が、割り当てた区間と時間を使う",
		Clips.frame_at(clip, 0.03, true, "湯気") == 1 and Clips.frame_at(clip, 0.21, true, "湯気") == 2)


func _dialog() -> Window:
	return ed.find_child("FrameClipEditor", true, false) as Window


func _frames(dialog: Window) -> ItemList:
	return _control(dialog, "FrameClipFrames") as ItemList


func _control(parent: Node, id: String) -> Node:
	return parent.find_child(id, true, false)


func _press(parent: Node, id: String) -> void:
	var button := _control(parent, id) as Button
	if button != null: button.pressed.emit()


func _ms(dialog: Window, index: int, value: int) -> void:
	var frames := _frames(dialog)
	frames.select(index)
	frames.item_selected.emit(index)
	(_control(dialog, "FrameClipDuration") as SpinBox).value = value


func _add_tag(dialog: Window, value: String, first: int, last: int) -> void:
	(_control(dialog, "FrameClipTagName") as LineEdit).text = value
	(_control(dialog, "FrameClipFirst") as SpinBox).value = first
	(_control(dialog, "FrameClipLast") as SpinBox).value = last
	_press(dialog, "FrameClipStoreTag")


func _has_tag(dialog: Window, value: String) -> bool:
	return _option(_control(dialog, "FrameClipTags") as OptionButton, value) >= 0


func _option(options: OptionButton, value: String) -> int:
	if options == null: return -1
	for i in options.item_count:
		if options.get_item_text(i) == value: return i
	return -1


func _color(dialog: Window) -> Color:
	var picture := _control(dialog, "FrameClipPreview") as TextureRect
	var tex := picture.texture as AtlasTexture
	if tex == null: return Color.TRANSPARENT
	return tex.atlas.get_image().get_pixel(int(tex.region.position.x) + 5, 5)


# 窓に直接入力し、物理的なマウスを動かさない。
func _seek_drag(dialog: Window, seek: HSlider, fraction: float, down: bool, moving := false) -> void:
	var pos := seek.get_global_rect().position + Vector2(seek.size.x * fraction, seek.size.y * 0.5)
	var e: InputEventMouse
	if moving:
		e = InputEventMouseMotion.new()
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
	else:
		e = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
	e.position = pos
	e.global_position = pos
	dialog.push_input(e, true)


func _finish() -> void:
	if is_instance_valid(ed):
		ed.free()
	Clips.invalidate()
	for file in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("共通のコマ素材編集：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng > 0))