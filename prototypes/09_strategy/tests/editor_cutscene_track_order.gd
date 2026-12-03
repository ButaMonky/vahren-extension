# 演出の帯を画面で並べ替え、重なり・キー・作品の持ち運びを確かめる。
extends "res://tests/check_battle_cutscene.gd"

const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const RED := Color("#e0424f")
const BLUE := Color("#3768dd")
const FOCUS := Vector2(920, 500)
const OUTSIDE_MASK := Vector2(1080, 500)
const AT := 1.25


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://cutscene-track-order-%d" % Time.get_ticks_usec())
	var assets := folder.path_join("原本")
	DirAccess.make_dir_recursive_absolute(assets)
	if _check(_picture_file(assets.path_join("red.png"), RED) and _picture_file(assets.path_join("blue.png"), BLUE),
			"移動元だけに二枚の立ち絵を用意する"):
		await _author_and_save(folder, assets)
	_remove(folder)
	print("演出トラックの表示順　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


# 同じ場所の赤と青。青にだけマスクを付け、順序を変えたときもマスクを保つ。
func _scenario(assets: String) -> Dictionary:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var red := _portrait("red", "赤い立ち絵", assets)
	red.keys = {"x":[[0.0, 946.0, "curve", [0.22, 0.06, 0.61, 0.94]], [2.0, 964.0]]}
	var blue := _portrait("blue", "青い立ち絵", assets)
	blue.mask = {"kind":"rectangle", "x":846.0, "y":420.0, "width":164.0, "height":180.0}
	blue.keys = {"y":[[0.0, 626.0, "in"], [2.0, 636.0]], "mask_x":[[0.0, 846.0], [2.0, 856.0]]}
	data.events = [{"id":"order", "name":"立ち絵が重なる場面", "start":"opening", "nodes":[
		{"id":"opening", "kind":"shot", "next":"end", "shot":{"duration":3.0, "tracks":[red, blue]}},
		{"id":"end", "kind":"end"}]}]
	data.intro_events = {"blue":"order", "red":"order"}
	return data


func _author_and_save(folder: String, assets: String) -> void:
	var map := Editor.new()
	map.initial_data = _scenario(assets)
	root.add_child(map)
	await process_frame
	map._open_events()
	var events: Control = map.get_child(map.get_child_count() - 1)
	var editor: Control = events.get("_shot")
	var up := editor.find_child("StoryTrackUp", true, false) as Button
	var down := editor.find_child("StoryTrackDown", true, false) as Button
	if _check(up != null and down != null, "選択中の帯を上下に移すボタンがある"):
		var keys := _keys(editor.shot)
		if await _verify_move(editor, up, down, keys):
			var reopened := Editor.Document.new()
			var saved := folder.path_join("作業中.json")
			_check(map.doc.save(saved) == OK and reopened.open(saved) == OK and _saved_order(reopened.data, keys),
				"作品を保存して開き直しても表示順とキーを保つ")
			if not reopened.data.is_empty():
				await _play_moved(reopened, folder, assets, keys)
	map.queue_free()
	await process_frame


func _verify_move(editor: Control, up: Button, down: Button, keys: Dictionary) -> bool:
	var edits := [0]
	editor.edited.connect(func(): edits[0] += 1)
	editor.select_track(0)
	editor.seek(AT)
	_check(up.disabled and not down.disabled, "一番上の帯は上へ移せず、下へ移せる")
	_check(await _pixels(editor._canvas, BLUE), "青が赤の手前に重なり、マスクの外は赤が見える")
	_click(down)
	if not _check(editor.selected == 1 and editor.shot.tracks[1].id == "red" and editor.time == AT
			and editor._canvas.seconds == AT and edits[0] == 1,
			"下へ押すと赤を選んだまま、同じ再生位置で一つ下へ移して変更を知らせる"):
		return false
	_check(not up.disabled and down.disabled, "一番下の帯は下へ移せず、上へ移せる")
	_check(await _pixels(editor._canvas, RED), "同じ時刻・座標で赤が手前に描かれる")
	_click(up)
	_check(editor.selected == 0 and editor.shot.tracks[0].id == "red" and editor.time == AT
		and edits[0] == 2 and await _pixels(editor._canvas, BLUE),
		"上へ押すと選択と再生位置を保ち、青がまた手前に描かれる")
	_click(down)
	var preserved := _check(edits[0] == 3 and _keys(editor.shot) == keys,
		"帯を上下に動かしても、イージングと動くマスクのキーを保つ")
	var capture := OS.get_environment("VAHREN_TRACK_ORDER_CAPTURE")
	if not capture.is_empty():
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "並べ替えた演出画面を記録する")
	return preserved


# 元のPNGを開けない状態で、移した作品の保存順を実際の再生で確かめる。
func _play_moved(doc, folder: String, assets: String, keys: Dictionary) -> void:
	var out := folder.path_join("出力")
	var received := folder.path_join("受取")
	if not _check(doc.export_portable(out) == OK and DirAccess.rename_absolute(out, received) == OK
			and DirAccess.rename_absolute(assets, folder.path_join("利用できない原本")) == OK
			and doc.open(received.path_join(SCENARIO)) == OK and _saved_order(doc.data, keys),
			"作品を別フォルダーに移し、元の画像を外しても順番とキーが残る"):
		return
	var event: Dictionary = doc.data.events[0]
	var tracks: Array = event.nodes[0].shot.tracks
	_check(String(tracks[0].source).begins_with(received) and FileAccess.file_exists(tracks[0].source)
		and String(tracks[1].source).begins_with(received) and FileAccess.file_exists(tracks[1].source),
		"二枚とも持ち運んだ作品の画像を参照する")
	var player := Player.new()
	player.project = doc.data
	root.add_child(player)
	if _check(player.begin(event, {}), "保存した場面を再生画面で開ける"):
		player.set_process(false)
		player._canvas.seek(AT)
		_check(await _pixels(player._canvas, RED), "移した作品の再生でも赤が手前に描かれる")
	player.queue_free()
	await process_frame


func _portrait(id: String, title: String, assets: String) -> Dictionary:
	return {"id":id, "title":title, "kind":"portrait", "source":assets.path_join(id + ".png"),
		"start":0.0, "end":3.0, "properties":{"x":960.0, "y":634.0, "scale":14.0}}


func _picture_file(path: String, color: Color) -> bool:
	var image := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return image.save_png(path) == OK


func _keys(shot: Dictionary) -> Dictionary:
	var result := {}
	for track: Dictionary in shot.tracks:
		result[track.id] = track.keys.duplicate(true)
	return result


func _saved_order(project: Dictionary, keys: Dictionary) -> bool:
	var shot: Dictionary = project.events[0].nodes[0].shot
	return [shot.tracks[0].id, shot.tracks[1].id] == ["blue", "red"] and _keys(shot) == keys


func _click(button: Button) -> void:
	var point := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	for pressed in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.position = point
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = pressed
		root.push_input(mouse, true)


func _pixels(canvas: Control, center: Color) -> bool:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	return _near(image.get_pixelv(Vector2i(transform * FOCUS)), center) \
		and _near(image.get_pixelv(Vector2i(transform * OUTSIDE_MASK)), RED)


func _near(actual: Color, expected: Color) -> bool:
	return absf(actual.r - expected.r) < 0.07 and absf(actual.g - expected.g) < 0.07 \
		and absf(actual.b - expected.b) < 0.07
