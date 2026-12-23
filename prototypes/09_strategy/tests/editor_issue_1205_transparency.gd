extends SceneTree
# #1205: 単独シーンの下見だけで、透明部分を市松で確認する。作品と保存は変えない。

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const DARK := Color("#313844")
const LIGHT := Color("#414a58")

var passed := 0
var failed := 0
var _board: Control


func _init() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", label)


func _settle() -> void:
	for _i in 4:
		await process_frame
	await RenderingServer.frame_post_draw


# 下見の切り抜き枠の中を、左上寄りと中央で読む。
func _pixels() -> Array[Color]:
	await _settle()
	var clip: Control = _board._preview_stage._clip
	var rect := clip.get_global_rect()
	var image := root.get_texture().get_image()
	var result: Array[Color] = []
	for at: Vector2 in [Vector2(30, 30), Vector2(42, 30), rect.size * 0.5]:
		result.append(image.get_pixelv(Vector2i(rect.position + at)))
	return result


func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.03


# 下見の中の赤（絵）の点の数。市松を出しても絵が隠れないことを確かめる。
func _red() -> int:
	await _settle()
	var rect: Rect2 = _board._preview_stage._clip.get_global_rect()
	var image := root.get_texture().get_image().get_region(Rect2i(rect))
	var count := 0
	for y in range(0, image.get_height(), 4):
		for x in range(0, image.get_width(), 4):
			if _near(image.get_pixel(x, y), Color.RED):
				count += 1
	return count


func _checkered(colors: Array[Color]) -> bool:
	return (_near(colors[0], DARK) and _near(colors[1], LIGHT)) or (_near(colors[0], LIGHT) and _near(colors[1], DARK))


func run() -> void:
	root.size = Vector2i(1920, 1080)
	var file := ProjectSettings.globalize_path("user://issue1205.png")
	var image := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	image.fill(Color.RED)
	image.save_png(file)
	var art := {"id": "art", "kind": "portrait", "source": file, "layer": 2, "start": 0.0, "end": 4.0,
		"properties": {"x": 960.0, "y": 690.0, "scale": 1.0}}
	var entry := {"id": "alone", "shot": {"scene_name": "透過", "duration": 4.0, "layer_order": "free", "tracks": [art]}}
	var multiply := art.duplicate(true)
	multiply.blend = "multiply"
	var other := {"id": "mix", "shot": {"scene_name": "合成", "duration": 4.0, "layer_order": "free", "tracks": [multiply]}}
	var blue := entry.duplicate(true)
	blue.id = "blue"
	blue.shot.scene_name = "背景色"
	blue.shot.scene_settings = {"background": "#0000ff"}
	var parent := {"duration": 4.0, "layer_order": "free", "tracks": [], "editor_scenes": [entry, other, blue]}
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board.edit_shot(parent)
	await _settle()
	var toggle := _board._preview_row.find_child("StoryPreviewTransparencyToggle", false, false) as CheckButton
	check(toggle != null and not toggle.visible, "親のシーンには切り替えを出さない")

	_board._navigation.enter(_board, entry)
	_board.seek(1.0)
	await _settle()
	var document := parent.duplicate(true)
	var history := _board.get_edit_history().duplicate(true) as Dictionary
	check(toggle.is_visible_in_tree() and not toggle.disabled, "単独シーンの下見に切り替えが出る")
	var before := await _pixels()
	check(_near(before[0], Color.BLACK), "初めは黒い下地")
	var red := await _red()
	toggle.button_pressed = true
	var on := await _pixels()
	check(toggle.button_pressed and _board._preview_stage.author_transparency_active(), "オンが保たれる")
	check(_checkered(on), "透明部分が市松になる %s" % [on])
	check(red > 0 and await _red() == red, "絵はそのまま見える %d" % red)
	var checker: Control = _board._preview_stage._clip.get_node_or_null(^"StoryAuthorTransparencyChecker")
	check(checker != null and checker.get_index() == 0 and checker.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"市松は一番下でマウスを受けない")
	_board.seek(2.0)
	check(_checkered(await _pixels()) and toggle.button_pressed, "時刻を動かしても市松のまま")
	toggle.button_pressed = false
	check(_near((await _pixels())[0], Color.BLACK), "オフで黒へ戻る")
	check(parent == document and _board.get_edit_history() == history, "作品と履歴は変わらない")

	toggle.button_pressed = true
	_board._navigation.back_to(_board, 0)
	await _settle()
	check(not toggle.visible and not toggle.button_pressed and not _board._preview_stage.author_transparency_active(),
		"親へ戻ると市松は消える")
	_board._navigation.enter(_board, other)
	await _settle()
	check(toggle.visible and toggle.disabled, "非通常合成では押せない")
	_board._navigation.back_to(_board, 0)
	_board._navigation.enter(_board, blue)
	await _settle()
	check(toggle.disabled, "背景色を決めたシーンでは押せない")
	_board.free()
	DirAccess.remove_absolute(file)
	print("transparency: ", passed, " passed, ", failed, " failed")
	quit(int(failed > 0))
