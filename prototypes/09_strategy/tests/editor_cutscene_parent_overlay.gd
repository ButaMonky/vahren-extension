# #1189：子の編集中に親を薄く重ねる画面を、画素と状態で確かめる。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Render := preload("res://scripts/strategy/cutscene_frame_render.gd")
var passed := 0
var failed := 0
var folder := ""


func _initialize() -> void:
	_run.call_deferred()


func _settle() -> void:
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗 ", label)


func _picture(file: String, color: Color) -> String:
	var image := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	image.fill(color)
	image.save_png(folder.path_join(file))
	return folder.path_join(file)


# 親：奥に緑、子（半分の大きさ・90度回転）、手前に赤。
func _parent_shot() -> Dictionary:
	var green := _picture("green.png", Color.GREEN)
	var red := _picture("red.png", Color.RED)
	var child := {"scene_name": "子の場面", "duration": 4.0, "layer_order": "free", "tracks": []}
	return {"scene_name": "橋の場面", "duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "behind", "kind": "background", "layer": 1, "start": 0.0, "end": 8.0, "source": green,
			"properties": {"x": 800.0, "y": 400.0, "scale": 0.05}},
		{"id": "child", "kind": "composition", "layer": 2, "start": 2.0, "end": 4.0, "source_in": 1.0, "shot": child,
			"properties": {"x": 960.0, "y": 540.0, "scale": 0.5, "rotation": 90.0}},
		{"id": "front", "kind": "background", "layer": 3, "start": 0.0, "end": 8.0, "source": red,
			"properties": {"x": 960.0, "y": 640.0, "scale": 0.05}}]}


# 子の舞台の点の画素を読む。点は親の置き場所（中心、拡大0.5、回転90）から手で求めた固定値。
func _pixel(board: Control, point: Vector2) -> Color:
	var canvas: Control = board._canvas
	var at: Vector2 = canvas.get_global_transform_with_canvas() * (canvas._stage_view() * point)
	return root.get_texture().get_image().get_pixelv(Vector2i(at))


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	folder = ProjectSettings.globalize_path("user://parent-overlay-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var overlay: Control = board._preview_row.parent_overlay
	var parent := _parent_shot()
	board.edit_shot(parent)
	await _settle()
	_check(overlay.toggle.disabled and overlay.status.visible and overlay.status.text == overlay.NO_PARENT, "親が無い場面は押せず理由が出る")
	board._navigation.enter(board, board.shot.tracks[1])
	await _settle()
	_check(not overlay.toggle.disabled and not overlay.toggle.button_pressed, "子では押せて、初めは切")
	board.seek(1.5)
	await _settle()
	var document := JSON.stringify(board._navigation.document(board.shot)) + JSON.stringify(board.shot)
	var history := [board._history.size(), board._history_position]
	var edits := [0]
	board.edited.connect(func() -> void: edits[0] += 1)
	var exported_off: Image = await Render.render(board, 1.5, false)
	overlay.toggle.button_pressed = true
	await _settle()
	_check(is_equal_approx(overlay.parent_time, 2.5), "子の1.5秒が親の2.5秒（%f）" % overlay.parent_time)
	_check(overlay.status.text == "親「橋の場面」・親の 2.50 秒" or overlay.status.text.ends_with("親の 2.50 秒"), "表示：" + overlay.status.text)
	var front := _pixel(board, Vector2(1214, 444))
	var behind := _pixel(board, Vector2(734, 764))
	_check(absf(front.r - 0.55) < 0.05 and front.g < 0.05, "手前は濃さ0.55で計算した位置に出る %s" % front)
	_check(absf(behind.g - 0.25) < 0.05 and behind.r < 0.05, "奥は濃さ0.25で出る %s" % behind)
	_check(overlay._surfaces[0].get_child(0).shot.tracks.all(func(t: Dictionary) -> bool: return t.id != "child") \
		and overlay._surfaces[1].get_child(0).shot.tracks.all(func(t: Dictionary) -> bool: return t.id != "child"), "子の帯は重ねない")
	var count: int = overlay.redraw_count
	board._render_time()
	_check(overlay.redraw_count == count, "変わらなければ描き直さない")
	var compiles: int = overlay.compile_count
	board.seek(2.0)
	board.seek(1.5)
	await _settle()
	_check(overlay.compile_count == compiles, "シークでは親を展開し直さない")
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../../docs/codex/reports/2026-12-24_ISSUE-1189-parent-overlay.png"))
	var exported_on: Image = await Render.render(board, 1.5, false)
	_check(exported_off != null and exported_on != null and exported_off.get_data() == exported_on.get_data(), "書き出しの画像は入・切で同じ")
	board.seek(0.5)
	await _settle()
	_check(overlay.parent_time < 0.0 and overlay.status.text == "この時刻は親では使われていません（子の 1.00〜3.00 秒が出ます）", "使われない時刻：" + overlay.status.text)
	_check(is_equal_approx(board.time, 0.5), "再生位置は動かさない")
	overlay.toggle.button_pressed = false
	_check(overlay._surfaces.is_empty() and overlay.get_child_count() == 0, "切で部品が残らない")
	_check(document == JSON.stringify(board._navigation.document(board.shot)) + JSON.stringify(board.shot) \
		and history == [board._history.size(), board._history_position] and edits[0] == 0, "作品・履歴・未保存は変わらない")
	overlay.toggle.button_pressed = true
	var model: Dictionary = board._navigation.parents[0].model
	var plain: Array = model.tracks.duplicate(true)
	for item: Dictionary in model.tracks:
		item.layer += 1
	model.tracks.insert(0, {"id": "group", "kind": "group_control", "layer": 1, "start": 0.0, "end": 8.0,
		"properties": {"scale": 0.0}})
	board.seek(1.5)
	overlay.invalidate()
	board._render_time()
	_check(overlay.parent_time < 0.0 and overlay.status.text.contains("大きさが0"), "大きさ0は隠して理由：" + overlay.status.text)
	model.tracks.assign(plain)
	board._navigation.back_to(board, 0)
	await _settle()
	_check(not overlay.toggle.button_pressed and overlay.get_child_count() == 0, "場面を移ると切に戻る")

	# 参照された子：同じ子を2回使う親で、選び替えると時刻が変わる。
	var child := {"scene_name": "参照の子", "duration": 4.0, "layer_order": "free", "tracks": []}
	var ref := {"event": "e", "node": "child"}
	var owner := {"scene_name": "町の場面", "duration": 10.0, "layer_order": "free", "tracks": [
		{"id": "one", "kind": "composition", "layer": 1, "start": 1.0, "end": 5.0, "shot_ref": ref},
		{"id": "two", "kind": "composition", "layer": 2, "start": 6.0, "end": 10.0, "shot_ref": ref}]}
	var project := {"events": [{"id": "e", "name": "章", "nodes": [
		{"id": "owner", "kind": "shot", "shot": owner}, {"id": "child", "kind": "shot", "shot": child}]}]}
	board.edit_shot(child, project, "e", "child")
	board.seek(1.0)
	await _settle()
	overlay.toggle.button_pressed = true
	_check(overlay.choice.item_count == 2 and is_equal_approx(overlay.parent_time, 2.0), "参照元を全部並べる（%f）" % overlay.parent_time)
	overlay.choice.select(1)
	overlay.choice.item_selected.emit(1)
	_check(is_equal_approx(overlay.parent_time, 7.0), "選び替えると時刻が変わる（%f）" % overlay.parent_time)
	board.edit_shot({"duration": 2.0, "tracks": []})
	_check(not overlay.toggle.button_pressed and overlay.toggle.disabled and overlay.get_child_count() == 0, "別の作品で切に戻る")
	# 直前に選んでいた参照の帯が初めの選択になる。
	board.edit_shot(owner, project, "e", "owner")
	board.select_track(1)
	board.edit_shot(child, project, "e", "child")
	_check(overlay.choice.selected == 1, "直前に選んでいた帯が初めの選択")
	board.queue_free()
	await _settle()
	for file: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("親を薄く重ねる画面　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
