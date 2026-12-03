# 九点と任意の面で、同じ2骨の重みを筆で編集して通常戦闘へ渡す。
extends "res://tests/editor_battle_mesh_pins.gd"

const Maker := preload("res://scripts/editor/motion_maker.gd")

var _painted_legacy := {}


func _run() -> void:
	if not _model():
		_print_summary()
		return
	if DisplayServer.get_name() == "headless":
		_print_summary()
		return
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	var folder := "user://mesh-weight-brush-%d/" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	if not _check(_write_fixture(folder), "試験用の手前・奥の袖を用意する"):
		_finish(folder)
		return
	var editor = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	editor.set_mode("motion_maker")
	await process_frame
	var maker: Maker = editor.motion_maker
	_painted_legacy = await _author_grid(maker, folder)
	var custom := await _author_topology(maker, folder)
	editor.queue_free()
	await process_frame
	if not custom.is_empty():
		await _battle_custom(folder, custom)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder + file)
	DirAccess.remove_absolute(folder)
	if _painted_legacy.is_empty():
		_print_summary()
	else:
		await super._run()


func _print_summary() -> void:
	print("重みの筆　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _model() -> bool:
	var model: Variant = load("res://scripts/motion_rig.gd")
	if not _check(model.get_script_method_list().any(func(method: Dictionary) -> bool: return method.name == "set_pin_weight"),
			"選んだ骨へ既存の2骨形式で重みを入れられる"):
		return false
	var pin := {"bone":"root", "blend":{"bone":"pull", "weight":0.75}}
	model.set_pin_weight(pin, "cuff", 0.4, "")
	_check(is_equal_approx(model.pin_weight(pin, "pull"), 0.6) and is_equal_approx(model.pin_weight(pin, "cuff"), 0.4)
		and model.pin_weight(pin, "root") == 0.0, "3本目を塗っても影響の強い既存骨を残し、合計1にする")
	var original := pin.duplicate(true)
	_check(not model.set_pin_weight(pin, "cuff", INF, "") and pin == original, "無限大を受け付けない")
	model.set_pin_weight(pin, "cuff", 2.0, "")
	_check(model.pin_weight(pin, "cuff") == 1.0 and model.pin_weight(pin, "pull") == 0.0, "上限を1に収める")
	model.set_pin_weight(pin, "cuff", -2.0, "")
	_check(model.pin_weight(pin, "cuff") == 0.0 and model.pin_weight(pin, "pull") == 1.0, "下限を0に収める")
	var shape: Dictionary = model.topology_from_part(super._motion().parts[0])
	var peers: PackedInt32Array = model.pin_mirrors(shape.vertices)
	_check(peers == PackedInt32Array([2, 1, 0, 5, 4, 3, 8, 7, 6]), "中央の頂点は一つだけ、左右は相互の頂点を選ぶ")
	var graph: Array = model.pin_neighbours(shape)
	_check(graph[4].size() == 6 and graph[0].size() == 3, "隣り合う面で共通の辺は一度だけ数える")
	return true


func _sleeve() -> Dictionary:
	var data := super._motion()
	data.bones.append({"id":"other_pull", "parent":"root"})
	data.mirror_pairs = [["pull", "other_pull"]]
	data.parts[0].mesh[4].blend = {"bone":"root", "weight":1.0}
	data.clips.idle.tracks.pull.x[1][1] = 2.0 * CENTER_TRAVEL
	return data


# 色・筆・左右・数値・均しを試し、中央だけ50％の袖を保存する。
func _author_grid(maker: Maker, folder: String) -> Dictionary:
	var path := folder + "grid.json"
	_check(Rig.save_file(path, _sleeve()) == OK, "旧9点の袖を用意する")
	var dialog := await _open_brush(maker, path)
	if dialog == null:
		return {}
	var before := maker.draft.duplicate(true)
	var history := maker._undo.size()
	var picture: Control = dialog.picture
	var points: PackedVector2Array = picture.vertex_points(picture.image_rect())
	_choose(dialog, "MotionWeightBrushBone", 2)
	var unpainted := await _pixel(picture, points[4])
	dialog.target.value = 50
	_stroke(picture, points[4], points[4] + Vector2(7, 2))
	var painted := await _pixel(picture, points[4])
	_check(Rig.pin_weight(dialog.topology.vertices[4], "pull") == 0.5
		and Rig.pin_weight(dialog.topology.vertices[3], "root") == 1.0,
		"筆でひじの骨を50％にし、肩の頂点は固定する")
	_check(not _is_color(unpainted, painted), "選んだ骨の影響が画面の色へ反映される")
	_press(dialog, "MotionWeightBrushUndo")
	_check(Rig.pin_weight(dialog.topology.vertices[4], "pull") == 0.0 and dialog._undo.is_empty(),
		"押したまま動かした一筆が1回で戻る")

	dialog.symmetry.button_pressed = true
	_stroke(picture, points[2], points[2])
	_check(Rig.pin_weight(dialog.topology.vertices[2], "pull") == 0.5
		and Rig.pin_weight(dialog.topology.vertices[0], "other_pull") == 0.5
		and Rig.pin_weight(dialog.topology.vertices[1], "pull") == 0.0,
		"左右対称の筆が対になった骨と頂点だけに届く")
	_press(dialog, "MotionWeightBrushUndo")
	_choose(dialog, "MotionWeightBrushVertex", 2)
	dialog.value.value = 40
	_check(Rig.pin_weight(dialog.topology.vertices[2], "pull") == 0.4
		and Rig.pin_weight(dialog.topology.vertices[0], "other_pull") == 0.4
		and Rig.pin_weight(dialog.topology.vertices[0], "root") == 0.6,
		"数値で塗る場合も画像の左右と指定した対の骨を使う")
	_press(dialog, "MotionWeightBrushUndo")
	dialog.symmetry.button_pressed = false
	_stroke(picture, points[4], points[4])
	_choose(dialog, "MotionWeightBrushMode", 1)
	_stroke(picture, points[4], points[4])
	_check(Rig.pin_weight(dialog.topology.vertices[4], "pull") == 0.25
		and Rig.pin_weight(dialog.topology.vertices[0], "root") == 1.0,
		"均す筆が中心を隣接頂点へ近づけ、範囲外の肩を保つ")
	_press(dialog, "MotionWeightBrushUndo")
	_check(Rig.pin_weight(dialog.topology.vertices[4], "pull") == 0.5, "均した一筆を元に戻す")

	var capture := OS.get_environment("VAHREN_MOTION_WEIGHT_BRUSH_CAPTURE")
	if not capture.is_empty():
		await process_frame
		await RenderingServer.frame_post_draw
		dialog.get_texture().get_image().save_png(capture)
	dialog.confirmed.emit()
	await process_frame
	var final := maker.draft.duplicate(true)
	var mesh: Array = final.parts[0].mesh
	_check(not final.parts[0].has("mesh_topology") and mesh.size() == 9
		and Rig.pin_weight(mesh[4], "pull") == 0.5 and maker._undo.size() == history + 1,
		"適用しても旧9点の形式を使い、作品の履歴は1回")
	maker.undo()
	_check(maker.draft == before, "作品の元に戻すで重みを塗る前に戻る")
	maker.redo()
	maker._save_to(path)
	maker._load_draft(path)
	var saved := Rig.load_file(path)
	_check(not saved.is_empty() and Rig.pin_weight(saved.parts[0].mesh[4], "pull") == 0.5,
		"作品を開き直しても旧9点の重みを保つ")
	return saved


# 9点に無い頂点を同じ筆で塗り、面と位置と奥向きPNGを維持する。
func _author_topology(maker: Maker, folder: String) -> String:
	var path := folder + "topology.json"
	var data := _sleeve()
	var part: Dictionary = data.parts[0]
	var shape := Rig.topology_from_part(part)
	part.erase("mesh")
	part.mesh_topology = shape
	shape.vertices.append({"uv":[0.75, 0.125], "bone":"root"})
	shape.triangles.remove_at(2)
	for indices in [[1, 2, 9], [2, 5, 9], [5, 1, 9]]:
		shape.triangles.append(indices)
	data.clips.idle.tracks.pull["y"] = [[0.0, 0.0, "in"], [1.0, -14.0]]
	_check(Rig.save_file(path, data) == OK, "任意の頂点のある袖を用意する")
	var dialog := await _open_brush(maker, path)
	if dialog == null:
		return ""
	var picture: Control = dialog.picture
	_choose(dialog, "MotionWeightBrushBone", 2)
	var point: Vector2 = picture.vertex_points(picture.image_rect())[9]
	dialog.target.value = 75.0
	_stroke(picture, point, point)
	dialog.canceled.emit()
	await process_frame
	_check(Rig.pin_weight(maker.draft.parts[0].mesh_topology.vertices[9], "pull") == 0.0
		and maker._undo.is_empty(), "キャンセルで任意頂点の重みと作品の履歴を保つ")
	dialog = await _open_brush(maker, path)
	if dialog == null:
		return ""
	picture = dialog.picture
	point = picture.vertex_points(picture.image_rect())[9]
	_choose(dialog, "MotionWeightBrushBone", 2)
	dialog.target.value = 50.0
	_stroke(picture, point, point)
	dialog.confirmed.emit()
	await process_frame
	maker._save_to(path)
	maker._load_draft(path)
	var loaded := Rig.load_file(path)
	var vertices: Array = loaded.parts[0].mesh_topology.vertices
	_check(vertices.size() == 10 and vertices[9].uv == [0.75, 0.125]
		and Rig.topology_indices(loaded.parts[0].mesh_topology.triangles) == Rig.topology_indices(shape.triangles)
		and Rig.pin_weight(vertices[9], "pull") == 0.5,
		"任意頂点の重みが面と位置を変えず再読込される")
	var rest := Rig.topology_positions(Rig.sample(loaded, "idle", 0.0, "far").parts[0], FAR_SIZE)
	var bent := Rig.topology_positions(Rig.sample(loaded, "idle", 1.0, "far").parts[0], FAR_SIZE)
	_check(rest[0] == bent[0] and (bent[9] - rest[9]).is_equal_approx(Vector2(9, -7)),
		"奥向きの袖でも肩を残し、新しい頂点を骨の移動の半分だけ動かす")
	return path


func _open_brush(maker: Maker, path: String) -> ConfirmationDialog:
	maker._load_draft(path)
	var item := maker._tree.get_root().get_first_child().get_first_child()
	while item != null and item.get_metadata(0) != ["part", "cloth"]:
		item = item.get_next()
	if item != null:
		item.select(0)
		maker._tree_selected()
	var button := maker.find_child("MotionWeightBrushOpen", true, false) as Button
	if not _check(button != null, "画像パーツから重みの筆を開ける"):
		return null
	button.pressed.emit()
	await process_frame
	return maker.get_node_or_null("MotionWeightBrushDialog") as ConfirmationDialog


func _choose(panel: Node, id: String, index: int) -> void:
	var picker := panel.find_child(id, true, false) as OptionButton
	picker.select(index)
	picker.item_selected.emit(index)


func _press(panel: Node, id: String) -> void:
	var button := panel.find_child(id, true, false) as Button
	button.pressed.emit()


func _stroke(picture: Control, start: Vector2, end: Vector2) -> void:
	var left := InputEventMouseButton.new()
	left.button_index = MOUSE_BUTTON_LEFT
	left.position = start
	left.pressed = true
	picture._gui_input(left)
	if start != end:
		var drag := InputEventMouseMotion.new()
		drag.position = end
		drag.button_mask = MOUSE_BUTTON_MASK_LEFT
		picture._gui_input(drag)
	left.position = end
	left.pressed = false
	picture._gui_input(left)


func _pixel(picture: Control, point: Vector2) -> Color:
	await process_frame
	await RenderingServer.frame_post_draw
	var viewport := picture.get_viewport()
	var frame := viewport.get_texture().get_image()
	var pos := picture.get_global_transform_with_canvas() * point
	return frame.get_pixelv(Vector2i(pos * Vector2(frame.get_size()) / viewport.get_visible_rect().size))


# 作者が保存した任意頂点を通常戦闘で動かす。旧9点の実戦比較は既存の手順を続けて使う。
func _battle_custom(folder: String, path: String) -> void:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage":_stage(folder, path)}
	var game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	bridge.battle_request.clear()
	game.paused = true
	game.set_process(false)
	var view = game.view
	var foot: Vector2 = view.foot_of(0)
	_prepare_view(game, foot, 4.0)
	var before := await _frame(view, 0.0)
	var after := await _frame(view, 1.0)
	var above := foot + Vector2(32.5, ART_TOP - 3.0)
	_check(not _is_color(_at(before, view, above), NEAR[1]) and _is_color(_at(after, view, above), NEAR[1]),
		"任意頂点の筆で動かした袖が通常戦闘でも元の四角の外を描く")
	game.queue_free()
	await process_frame


func _motion() -> Dictionary:
	return _painted_legacy.duplicate(true) if not _painted_legacy.is_empty() else super._motion()
