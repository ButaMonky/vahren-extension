# 任意メッシュは旧九点の内容を引き継ぎ、絵を三角形の UV で描く。
extends "res://tests/editor_cutscene_mesh_pins.gd"

const Art := preload("res://scripts/motion_rig_art.gd")
const Maker := preload("res://scripts/editor/motion_maker.gd")
const TIP := Color("#e8bc58")
const FAR_TIP := Color("#539ef0")
const TIP_AT := Vector2(36.25, -1.5)


func _run() -> void:
	var model: Variant = load("res://scripts/motion_rig.gd")
	if not _check(model.get_script_method_list().any(func(method: Dictionary) -> bool: return method.name == "topology_from_part"), "九点のメッシュを任意の頂点と面へ変換できる"):
		_finish()
		return
	var data := _rig()
	var part: Dictionary = data.parts[0]
	part.mesh[4].blend = {"bone":"", "weight":0.25}
	var old: Dictionary = Art.part_geometry(Rig.sample(data, "wave", 1.0).parts[0], SIZE)
	var topology: Dictionary = model.topology_from_part(part)
	_check(topology.vertices.size() == 9 and topology.triangles.size() == 8 and part.has("mesh"),
		"旧データに手を加えず九点・八面を移す")
	part.mesh_topology = topology
	part.erase("mesh")
	var converted := Art.part_geometry(Rig.sample(data, "wave", 1.0).parts[0], SIZE)
	_check(converted == old, "重み付きの九点を変換しても変形後の位置・UV・面の順が一致する")
	var vertices: Array = topology.vertices
	var triangles: Array = topology.triangles
	vertices.append({"uv":[0.6875, 0.125], "bone":"gust", "offset":[0, 0]})
	triangles.remove_at(2)
	triangles.insert(2, [1, 2, 9])
	triangles.insert(3, [2, 5, 9])
	triangles.insert(4, [5, 1, 9])
	_check(Rig.validate(data).is_empty(), "九点と異なる位置に骨の影響を持つ頂点を追加できる")
	var pose: Dictionary = Rig.sample(data, "wave", 1.0).parts[0]
	var changed := Art.part_geometry(pose, SIZE)
	_check(changed.uvs.size() == 10 and changed.points[9].is_equal_approx(Vector2(37.5, -3))
		and changed.indices.size() == 30 and not pose.has("mesh_transforms"), "任意の頂点と面を使い、従来の九点と区別する")
	triangles.append([9, 2, 1])
	_check(Rig.validate(data).contains("重複"), "順番の違う重複面を理由付きで拒否する")
	triangles[-1] = [0, 1, 2]
	_check(Rig.validate(data).contains("面積"), "面積がゼロの三角形を理由付きで拒否する")
	triangles.pop_back()
	var folder := "user://topology-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join("banner.json")
	_check(Rig.save_file(path, data) == OK, "任意の頂点と面を保存する")
	var loaded := Rig.load_file(path)
	_check(not loaded.is_empty() and Art.part_geometry(Rig.sample(loaded, "wave", 1.0).parts[0], SIZE) == changed,
		"再読込後も三角形と UV が同じ")
	if DisplayServer.get_name() != "headless":
		var authored := await _author(folder)
		if not authored.is_empty():
			await _render_topology(authored)
	_remove_fixture(folder)
	_finish()


func _finish() -> void:
	print("任意メッシュ　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))

# 旧九点を作者画面から開き、実際のボタンと画像上のクリックで面を作る。
func _author(folder: String) -> String:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var near := _flag(Vector2i(40, 40), TIP)
	var far := _flag(Vector2i(80, 80), FAR_TIP)
	near.save_png(folder.path_join("front.png"))
	far.save_png(folder.path_join("far.png"))
	var legacy_path := folder.path_join("legacy.json")
	var legacy := _rig()
	legacy.clips["idle"] = legacy.clips.wave.duplicate(true)
	var save_result := Rig.save_file(legacy_path, legacy)
	if not _check(save_result == OK, "前の版の九点作品を用意する (%s・%s)" % [error_string(save_result), Rig.validate(legacy)]):
		return ""
	var editor = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	editor.set_mode("motion_maker")
	await process_frame
	var maker: Maker = editor.motion_maker
	maker._load_draft(legacy_path)
	var item := maker._tree.get_root().get_first_child().get_first_child()
	while item != null and item.get_metadata(0) != ["part", "banner"]:
		item = item.get_next()
	if item != null:
		item.select(0)
		maker._tree_selected()
	var open := _button_in(maker, "MotionTopologyOpen")
	if not _check(open != null, "既存の九点から頂点と面の編集を開ける"):
		editor.queue_free()
		return ""
	var before := maker.draft.duplicate(true)
	var history := maker._undo.size()
	open.pressed.emit()
	var dialog: ConfirmationDialog = maker.get_node_or_null("MotionTopologyDialog")
	if not _check(dialog != null and dialog.topology.vertices.size() == 9
			and dialog.topology.triangles.size() == 8, "編集窓に旧九点と八面が出る"):
		editor.queue_free()
		return ""
	await process_frame
	var picture: Control = dialog.picture
	_button_in(dialog, "MotionTopologyAddVertex").pressed.emit()
	_pointer(picture, picture.image_rect().position + picture.image_rect().size * Vector2(0.75, 0.10))
	var initial: Array = dialog.topology.vertices[9].uv
	_check(Vector2(initial[0], initial[1]).distance_to(Vector2(0.75, 0.10)) < 0.0001, "画像をクリックした位置に頂点を置く")
	_pointer(picture, picture.image_rect().position + picture.image_rect().size * Vector2(0.75, 0.10),
		picture.image_rect().position + picture.image_rect().size * Vector2(0.6875, 0.125))
	var dragged: Array = dialog.topology.vertices[9].uv
	_check(Vector2(dragged[0], dragged[1]).distance_to(Vector2(0.6875, 0.125)) < 0.0001, "頂点を画像上でドラッグできる")
	var bone := dialog.find_child("MotionTopologyBone", true, false) as OptionButton
	for i in bone.item_count:
		if bone.get_item_metadata(i) == "gust":
			bone.select(i)
			bone.item_selected.emit(i)
			break
	_check(dialog.topology.vertices[9].bone == "gust", "追加した頂点を別の骨へ結ぶ")
	_button_in(dialog, "MotionTopologyAddVertex").pressed.emit()
	_pointer(picture, picture.image_rect().get_center())
	_button_in(dialog, "MotionTopologyDeleteVertex").pressed.emit()
	_check(dialog.topology.vertices.size() == 10 and dialog.topology.triangles.size() == 8, "頂点を削除してもほかの面は残る")

	_pick_face(dialog, 2)
	_button_in(dialog, "MotionTopologyDeleteFace").pressed.emit()
	for indices in [[1, 2, 9], [2, 5, 9], [5, 1, 9]]:
		_face(dialog, indices)
	_check(dialog.topology.triangles.size() == 10 and not dialog.get_ok_button().disabled, "三点ずつ選んで三角形の面を張る")
	_face(dialog, [9, 2, 1])
	_check(dialog.status.text.contains("重複") and dialog.get_ok_button().disabled, "重複面の理由を表示し、適用を止める")
	_button_in(dialog, "MotionTopologyDeleteFace").pressed.emit()
	_face(dialog, [0, 1, 2])
	_check(dialog.status.text.contains("面積") and dialog.get_ok_button().disabled, "面積ゼロの理由を表示し、適用を止める")
	_button_in(dialog, "MotionTopologyDeleteFace").pressed.emit()
	var capture := OS.get_environment("VAHREN_MESH_TOPOLOGY_CAPTURE")
	if not capture.is_empty():
		await process_frame
		await RenderingServer.frame_post_draw
		var screenshot := dialog.get_viewport().get_texture().get_image()
		screenshot.save_png(capture)
	dialog.confirmed.emit()
	await process_frame
	var authored := maker.draft.duplicate(true)
	_check(not authored.parts[0].has("mesh") and authored.parts[0].mesh_topology.vertices.size() == 10
		and maker._undo.size() == history + 1, "窓内の編集を一度の適用・履歴にまとめる")
	maker.undo()
	_check(maker.draft == before, "元に戻す1回で旧九点と元の重み・面を復元する")
	maker.redo()
	_check(maker.draft == authored, "やり直す1回で編集した形を復元する")
	_button_in(maker, "MotionTopologyOpen").pressed.emit()
	var canceled: ConfirmationDialog = maker.get_node_or_null("MotionTopologyDialog")
	canceled.vertices.select(4)
	canceled.vertices.item_selected.emit(4)
	_button_in(canceled, "MotionTopologyDeleteVertex").pressed.emit()
	_check(canceled.topology.vertices.size() == 9 and canceled.topology.triangles.size() == 4
		and canceled.topology.triangles.has([1, 2, 8]), "頂点の削除で隣接する面を外し、残りの番号を詰める")
	canceled.canceled.emit()
	await process_frame
	_check(maker.draft == authored and maker._undo.size() == history + 1, "キャンセルは作品にも履歴にも変更を残さない")

	var save_dir := folder.path_join("author")
	var received := folder.path_join("receiver")
	DirAccess.make_dir_recursive_absolute(save_dir)
	DirAccess.make_dir_recursive_absolute(received)
	var authored_path := save_dir.path_join("flag.json")
	maker._save_to(authored_path)
	_check(DirAccess.rename_absolute(save_dir, received.path_join("flag")) == OK, "作品と画像のフォルダを別の場所に移す")
	var moved := received.path_join("flag/flag.json")
	maker._load_draft(moved)
	_check(maker.document_path == moved and maker.draft.parts[0].mesh_topology.vertices.size() == 10,
		"移した作品を作者画面で開き、任意の頂点を復元する")
	maker._change_facing("far")
	var far_part: Dictionary = maker.current_pose().parts[0]
	var far_image := maker.part_texture(far_part.image)
	_check(far_image != null and far_image.get_size() == Vector2(80, 80)
		and Art.part_geometry(far_part, far_image.get_size()).uvs.size() == 10, "奥向きの別寸法PNGにも同じUVを使う")
	editor.queue_free()
	await process_frame
	return moved if FileAccess.file_exists(moved) else ""


func _flag(dimensions: Vector2i, tip_color: Color) -> Image:
	var image := Image.create_empty(dimensions.x, dimensions.y, false, Image.FORMAT_RGBA8)
	var scale := dimensions.x / 40
	image.fill_rect(Rect2i(Vector2i(2, 2) * scale, Vector2i(36, 36) * scale), BASE)
	image.fill_rect(Rect2i(Vector2i(16, 16) * scale, Vector2i(8, 8) * scale), MARK)
	image.fill_rect(Rect2i(Vector2i(23, 3) * scale, Vector2i(10, 7) * scale), tip_color)
	return image


func _button_in(panel: Node, id: String) -> Button:
	return panel.find_child(id, true, false) as Button


func _pick_face(dialog: ConfirmationDialog, index: int) -> void:
	dialog.triangles.select(index)
	dialog.triangles.item_selected.emit(index)


func _face(dialog: ConfirmationDialog, indices: Array) -> void:
	for axis in 3:
		dialog.face_picks[axis].select(indices[axis])
	_button_in(dialog, "MotionTopologyAddFace").pressed.emit()


# 共有の Windows ポインターを動かさず、実際の画像面の入力へ渡す。
func _pointer(picture: Control, at: Vector2, target := Vector2.INF) -> void:
	var button := InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_LEFT
	button.position = at
	button.pressed = true
	picture._gui_input(button)
	if target.is_finite():
		var drag := InputEventMouseMotion.new()
		drag.position = target
		drag.button_mask = MOUSE_BUTTON_MASK_LEFT
		picture._gui_input(drag)
		button.position = target
	button.pressed = false
	picture._gui_input(button)


func _render_topology(path: String) -> void:
	var back := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	back.fill(BACK)
	var back_path := path.get_base_dir().path_join("background.png")
	back.save_png(back_path)
	var track := {"id":"flag", "kind":"portrait", "source":path, "start":0.0, "end":1.5,
		"properties":{"x":ANCHOR.x, "y":ANCHOR.y, "scale":SCALE, "clip":"wave"}, "keys":{}}
	var shot := {"duration":1.5, "tracks":[{"id":"back", "kind":"background", "source":back_path, "start":0.0, "end":1.5}, track]}
	var canvas := Canvas.new()
	root.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.present(shot)
	var rest := await _read(canvas, TIP_AT)
	_check(_near(rest, BACK) and _near(await _read(canvas, Vector2(1, 1)), BACK),
		"元の透明な縁と絵の外では背景が見える")
	canvas.seek(1.0)
	var tip := await _read(canvas, TIP_AT)
	_check(_near(tip, TIP), "任意頂点に結んだ骨が画像の色を元の四角の外へ動かす")
	canvas.seek(0.0)
	_check(_near(await _read(canvas, TIP_AT), rest), "巻き戻しで任意の面も同じ画素へ戻る")
	track.properties.facing = "far"
	canvas.seek(1.0)
	_check(_near(await _read(canvas, Vector2(62.5, 2.25)), FAR_TIP), "奥向きでも別寸法の画像から正しい位置を描く")
	track.properties.erase("facing")
	canvas.free()
	await process_frame
	await _actual_battle(path.get_base_dir(), shot, tip)


func _actual_battle(folder: String, shot: Dictionary, expected: Color) -> void:
	const EVENT := "topology-test.json"
	var map: Dictionary = Loader.load_json("res://data/maps/meadow_demo.json")
	map.gimmicks = [EVENT]
	map.gimmick_scripts = {EVENT: {"format":"vahren-gimmick", "version":1, "name":"布がたわむ演出",
		"start":{"type":"time", "t":1.0}, "tracks":[{"type":"cutscene", "at":0.0, "shot":shot}]}}
	var path := folder.path_join("map.json")
	var writer := FileAccess.open(path, FileAccess.WRITE)
	if writer == null:
		_check(false, "任意メッシュの演出を戦闘地図に保存する")
		return
	writer.store_string(JSON.stringify(map))
	writer.close()
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage":{"map":path, "_attack_team":0, "_seed":711,
		"sides":{"0":{"role":"attack", "dir":"west"}, "1":{"role":"defend"}},
		"squads":[{"team":0, "leader":"soldier", "x":2, "y":4, "facing":[1, 0], "troops":[]},
			{"team":1, "leader":"soldier", "x":20, "y":14, "facing":[-1, 0], "troops":[]}]}}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle._process(0.0)
	var view = battle.gimmick_view
	_check(view._cutscene == null or not view._cutscene.visible, "戦闘では指定時刻を待って演出を始める")
	for i in range(battle.sim.tick, roundi(2.0 / battle.sim.dt)):
		battle.sim.step()
	battle.paused = false
	battle._process(0.0)
	var canvas: Control = view._cutscene
	if _check(canvas != null and canvas.visible and is_equal_approx(canvas.seconds, 1.0),
			"実戦の2秒で台本の1秒に到達する"):
		_check(_near(await _read(canvas, TIP_AT), expected) and _near(expected, TIP),
			"実戦でも元の四角の外にある任意の面が戦略の下見と同じ画素を描く")
	bridge.battle_request = {}
	battle.queue_free()
	await process_frame


func _remove_fixture(folder: String) -> void:
	for child in DirAccess.get_directories_at(folder):
		_remove_fixture(folder.path_join(child))
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
