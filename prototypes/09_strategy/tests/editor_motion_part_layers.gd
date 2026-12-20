# 骨の親子を維持したまま画像だけの前後・表示・作業ロックを変える。
extends SceneTree

const Rig := preload("res://scripts/motion_rig.gd")
const Maker := preload("res://scripts/editor/motion_maker.gd")
const Loader := preload("res://scripts/data_loader.gd")
const PALETTE := {
	"face": [Color("#c68d99"), Color("#9ac2d7")],
	"hair": [Color("#7445dd"), Color("#ead248")],
	"weapon": [Color("#e98826"), Color("#29f2c2")],
	"arm": [Color("#199859"), Color("#7c4a49")],
}
const PROBE := Vector2(9, -17)

var _ok := 0
var _ng := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var data := _rig()
	var weapon: Dictionary = data.parts[2]
	weapon.visible_near = false
	var near := Rig.sample(data, "idle", 0.0, "near")
	var far := Rig.sample(data, "idle", 0.0, "far")
	_check(_part_ids(near) == ["face", "hair", "arm"] and _part_ids(far).has("weapon"),
		"手前で隠した剣は奥で見え、骨の数は変わらない")
	_check(near.bones == far.bones and near.bones.size() == 4, "表示の設定で骨の評価を変えない")
	weapon.visible_far = "false"
	_check(not Rig.validate(data).is_empty(), "保存する表示は真偽値だけを許す")
	weapon.erase("visible_far")
	_check(Rig.validate(data).is_empty(), "省略していた旧データも同じ形式で読める")
	if DisplayServer.get_name() != "headless":
		await _author()
	_finish()


func _rig() -> Dictionary:
	return {"format":"vahren-motion", "version":1, "name":"剣と髪と腕",
		"bones":[{"id":"root"}, {"id":"body", "parent":"root"}, {"id":"hand", "parent":"body"},
			{"id":"head", "parent":"body"}],
		"parts":[{"id":"face", "name":"顔", "bone":"head", "image":"face.png", "order_near":0, "order_far":2},
			{"id":"hair", "name":"前髪", "bone":"head", "image":"hair.png", "order_near":1, "order_far":3},
			{"id":"weapon", "name":"手の剣", "bone":"hand", "image":"sword.png", "order_near":2, "order_far":1},
			{"id":"arm", "name":"奥の腕", "bone":"body", "image":"arm.png", "order_near":3, "order_far":0}],
		"clips":{"idle":{"duration":1.0,"loop":true,"tracks":{}}}}


# 実際の画像の色を見ながら順序・隠す範囲と作業状態を決める。
func _author() -> void:
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1366, 768) if "narrow" in OS.get_cmdline_user_args() else Vector2i(1920, 1080)
	var temp := "user://motion-part-layers-%s/" % Time.get_ticks_usec()
	var work := temp + "work/"
	DirAccess.make_dir_recursive_absolute(work)
	var path := work + "parts.json"
	var source := _rig()
	_write_images(work, source)
	if not _check(Rig.save_file(path, source) == OK, "剣・前髪・腕のある旧形式の作品を用意する"):
		return
	var editor = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	editor.set_mode("motion_maker")
	await process_frame
	var maker: Maker = editor.motion_maker
	maker._load_draft(path)
	var tabs := maker.find_child("MotionPartTabs", true, false) as TabContainer
	if not _check(tabs != null, "骨の隣に画像の前後を開ける"):
		editor.queue_free()
		return
	tabs.current_tab = 1
	await process_frame
	await _check_order_hint(maker, true, "画像を選")
	var hierarchy := _hierarchy(maker)
	_check(hierarchy == {"face":"head", "hair":"head", "weapon":"hand", "arm":"body"},
		"元の骨の子として全画像を表示する")
	_check(_color(await _preview_pixel(maker), PALETTE.arm[0]), "手前の初期の絵で奥の腕が前に出る")

	var list := maker.find_child("MotionPartList", true, false) as ItemList
	var search := maker.find_child("MotionPartSearch", true, false) as LineEdit
	search.text = "head"
	search.text_changed.emit(search.text)
	_check(_shown(list) == ["hair", "face"], "骨名で絞ると顔と前髪だけを表示する")
	search.text = "剣"
	search.text_changed.emit(search.text)
	_check(_shown(list) == ["weapon"], "画像名でも絞り込める")
	search.text = ""
	search.text_changed.emit("")
	_select(list, ["hair", "weapon"])
	await _check_order_hint(maker, false, "一段")
	var original := maker.draft.duplicate(true)
	_press(maker, "MotionPartForward")
	_check(maker._undo.size() == 1 and maker._part_selection.size() == 2
		and _part_ids(Rig.sample(maker.draft, "idle", 0.0, "near")) == ["face", "arm", "hair", "weapon"],
		"選んだ2枚を同じ順のまま一段手前へ動かす")
	_check(_color(await _preview_pixel(maker), PALETTE.weapon[0]), "実際に重なった絵の手前に剣が出る")
	maker.undo()
	_check(maker.draft == original and _color(await _preview_pixel(maker), PALETTE.arm[0]), "元に戻す1回で両方の前後を戻す")
	maker.redo()
	_check(_color(await _preview_pixel(maker), PALETTE.weapon[0])
		and _part_ids(Rig.sample(maker.draft, "idle", 0, "far")) == ["arm", "weapon", "face", "hair"],
		"やり直しで手前だけが変わり奥の前後を保つ")

	_press(maker, "MotionPartTemporary")
	_check(_color(await _preview_pixel(maker), PALETTE.arm[0]) and maker._undo.size() == 1
		and maker.current_pose().parts.back().id == "weapon", "一時非表示は画面だけで作品や履歴に書かない")
	_press(maker, "MotionPartTemporary")
	_select(list, ["weapon"])
	_press(maker, "MotionPartLock")
	await _check_order_hint(maker, true, "固定")
	var before_lock := maker.draft.duplicate(true)
	maker.drag_handle("part", "weapon", Vector2(123, 321))
	maker._remove_selected()
	_check(maker.draft == before_lock and not maker.part_editable("weapon")
		and (maker.find_child("MotionPartForward", true, false) as Button).disabled, "固定した剣の移動・削除・前後変更を止める")

	_press(maker, "MotionPartVisible")
	_check(not Rig.part_visible(maker.draft.parts[2], "near") and Rig.part_visible(maker.draft.parts[2], "far")
		and _color(await _preview_pixel(maker), PALETTE.hair[0]), "手前の保存用表示で剣を隠し、作業固定とは独立して前髪を出す")
	maker.undo()
	_check(Rig.part_visible(maker.draft.parts[2], "near") and not maker.part_editable("weapon"),
		"保存表示のUndoは作業中の固定を保つ")
	maker.redo()

	maker._change_facing("far")
	_check(_color(await _preview_pixel(maker), PALETTE.hair[1]), "奥の別画像では前髪が前にある")
	_select(list, ["weapon"])
	_press(maker, "MotionPartLock")
	_press(maker, "MotionPartForward")
	_press(maker, "MotionPartForward")
	_check(_color(await _preview_pixel(maker), PALETTE.weapon[1])
		and not Rig.part_visible(maker.draft.parts[2], "near"), "奥だけで剣を前へ動かす")
	_press(maker, "MotionPartLock")
	maker._change_facing("near")
	_select(list, ["hair"])
	_press(maker, "MotionPartTemporary")
	_check(_color(await _preview_pixel(maker), PALETTE.arm[0]), "保存前の作業画面では前髪も一時的に隠せる")
	var capture := OS.get_environment("VAHREN_MOTION_PART_LAYERS_CAPTURE")
	if not capture.is_empty():
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture)

	maker._save_to(path)
	_check(DirAccess.rename_absolute(work, temp + "receiver") == OK, "作品のフォルダと画像を移す")
	var moved := temp + "receiver/parts.json"
	maker._load_draft(moved)
	_check(maker.document_path == moved and maker.part_preview_visible("hair") and maker.part_editable("weapon")
		and not Rig.part_visible(maker.draft.parts[2], "near")
		and _hierarchy(maker) == hierarchy, "別の場所で開くと保存表示と骨を維持し、一時非表示と固定は初期化")
	_check(_color(await _preview_pixel(maker), PALETTE.hair[0]), "開き直した手前の絵は一時非表示に影響されない")
	editor.queue_free()
	await process_frame
	if FileAccess.file_exists(moved):
		await _battle(temp + "receiver/", moved)
	_remove_folder(temp)



func _check_order_hint(maker: Maker, disabled: bool, reason: String) -> void:
	for name in ["MotionPartForward", "MotionPartBackward"]:
		var button := maker.find_child(name, true, false) as Button
		var at := button.get_global_transform_with_canvas() * (button.size * 0.5)
		var motion := InputEventMouseMotion.new()
		motion.position = at
		motion.global_position = at
		root.push_input(motion, true)
		var hit := root.gui_get_hovered_control()
		var hint := button.get_tooltip(button.size * 0.5)
		_check(hit == button and button.disabled == disabled, "%s normal hover disabled=%s" % [name, disabled])
		_check(hint.contains(reason), "%s reason=%s got=%s" % [name, reason, hint])
	await process_frame


func _shown(list: ItemList) -> Array:
	var ids := []
	for row in list.item_count:
		ids.append(list.get_item_metadata(row))
	return ids


func _select(list: ItemList, ids: Array) -> void:
	list.deselect_all()
	var last := -1
	for row in list.item_count:
		if list.get_item_metadata(row) in ids:
			list.select(row, false)
			last = row
	if last >= 0:
		list.multi_selected.emit(last, true)


func _press(parent: Node, id: String) -> void:
	var button := parent.find_child(id, true, false) as Button
	if not button.disabled:
		button.pressed.emit()


func _hierarchy(maker: Maker) -> Dictionary:
	var result := {}
	var row := maker._tree.get_root().get_first_child()
	while row != null:
		var meta: Array = row.get_metadata(0)
		if meta[0] == "part":
			result[meta[1]] = row.get_parent().get_metadata(0)[1]
		row = row.get_next_in_tree()
	return result


func _preview_pixel(maker: Maker) -> Color:
	await process_frame
	await RenderingServer.frame_post_draw
	var canvas: Control = maker._canvas
	var view: Transform2D = canvas.get_global_transform_with_canvas() * canvas._view()
	return _read_pixel(root.get_texture().get_image(), view * PROBE)


func _read_pixel(image: Image, location: Vector2) -> Color:
	var scale := Vector2(image.get_size()) / root.get_visible_rect().size
	return image.get_pixelv(Vector2i(location * scale))


func _color(a: Color, b: Color) -> bool:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length() < 0.14


func _write_images(folder: String, document: Dictionary) -> void:
	for part: Dictionary in document.parts:
		for facing in 2:
			var file := "%s-%d.png" % [part.id, facing]
			var image := Image.create_empty(24, 26, false, Image.FORMAT_RGBA8)
			var color: Color = PALETTE[part.id][facing]
			match part.id:
				"face":
					image.fill_rect(Rect2i(4, 3, 15, 20), color)
					image.fill_rect(Rect2i(6, 21, 10, 4), color)
				"hair":
					image.fill_rect(Rect2i(2, 2, 18, 10), color)
					image.fill_rect(Rect2i(5, 11, 11, 8), color)
					image.fill_rect(Rect2i(17, 11, 3, 12), color)
				"weapon":
					image.fill_rect(Rect2i(3, 13, 19, 5), color)
					image.fill_rect(Rect2i(2, 10, 4, 12), color.darkened(0.3))
					image.fill_rect(Rect2i(6, 14, 14, 4), color)
				"arm":
					image.fill_rect(Rect2i(4, 11, 17, 9), color)
					image.fill_rect(Rect2i(19, 15, 4, 10), color)
			image.save_png(folder + file)
			part[["image", "image_far"][facing]] = file
		part["y"] = -33


# 移した作品の手前と奥を戦闘で描き、全部隠した場合の既定画像への置き換えも調べる。
func _battle(folder: String, path: String) -> void:
	var hidden := Rig.load_file(path)
	for part: Dictionary in hidden.parts:
		part.visible_near = false
		part.visible_far = false
	var hidden_path := folder + "hidden.json"
	_check(Rig.save_file(hidden_path, hidden) == OK, "全画像を隠す作品も同じ保存形式にする")
	var map: Dictionary = Loader.load_json("res://data/maps/town_workshop.json")
	map.height.fill("05".repeat(int(map.size[0])))
	map.terrain.fill("g".repeat(int(map.size[0])))
	map.objects.clear()
	map.gimmicks.clear()
	var map_path := folder + "map.json"
	var writer := FileAccess.open(map_path, FileAccess.WRITE)
	if writer == null:
		_check(false, "試験の地図を開く")
		return
	writer.store_string(JSON.stringify(map))
	writer.close()
	var stage: Dictionary = Loader.load_json("res://data/stage_motion.json")
	stage.map = map_path
	stage._seed = 729
	stage.squads = [
		{"team":0, "leader":"archer", "leader_motion":path, "x":6.5, "y":8.5, "facing":[1,0], "hold":true, "troops":[]},
		{"team":1, "leader":"archer", "leader_motion":path, "x":13.5, "y":9.5, "facing":[-1,0], "hold":true, "troops":[]},
		{"team":0, "leader":"archer", "leader_motion":hidden_path, "x":8.5, "y":16.5, "facing":[1,0], "hold":true, "troops":[]} ]
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage":stage}
	var game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	bridge.battle_request.clear()
	game.paused = true
	game.set_process(false)
	var view = game.view
	var feet := PackedVector2Array()
	for unit in game.sim.n:
		feet.append(view.foot_of(unit))
	if not _check(feet.size() == 3, "配布する画像を使う3体で通常戦闘を開く"):
		game.queue_free()
		await process_frame
		return
	game.camera.position = (feet[0] + feet[1] + feet[2]) / 3.0 - Vector2(0, 18)
	game.camera.zoom = Vector2.ONE * 4
	game.camera.force_update_scroll()
	view.cull_rect = Rect2(game.camera.position - Vector2(500, 500), Vector2(1000, 1000))
	game.hud.hide()
	game.minimap.hide()
	view.advance(0.0)
	await process_frame
	await RenderingServer.frame_post_draw
	var actual := root.get_texture().get_image()
	var camera: Transform2D = view.get_canvas_transform()
	_check(_color(_read_pixel(actual, camera * (feet[0] + PROBE)), PALETTE.hair[0])
		and _color(_read_pixel(actual, camera * (feet[1] + Vector2(-PROBE.x, PROBE.y))), PALETTE.weapon[1]),
		"通常戦闘でも手前は前髪、奥は剣を描く")
	# 風景や足元の影を含む同じバッチのまま、3体目の本体だけを消した画面と比較する。
	var mesh: MultiMesh = view._sprite_mm
	var buffer := mesh.buffer
	var rid := mesh.get_rid()
	var tile: Vector2 = game.sim.pos[2]
	var own_depth: float = tile.x + tile.y + view.renderer.DEPTH_BIAS
	var body_count := 0
	for instance in RenderingServer.multimesh_get_visible_instances(rid):
		var i := instance * 16
		var kind := floori(buffer[i + 10] * 16.0) >> 2
		var depth := roundf(buffer[i + 8] * 255.0) + buffer[i + 9]
		if kind == 0 and is_equal_approx(depth, own_depth):
			body_count += 1
			for axis in [0, 1, 4, 5]:
				buffer[i + axis] = 0.0
	RenderingServer.multimesh_set_buffer(rid, buffer)
	await process_frame
	await RenderingServer.frame_post_draw
	var ground := root.get_texture().get_image()
	var silent := body_count > 0
	for x in range(-10, 11, 2):
		for y in range(-28, -5, 2):
			var point := camera * (feet[2] + Vector2(x, y))
			silent = silent and _read_pixel(actual, point) == _read_pixel(ground, point)
	_check(silent, "完全に隠した部隊には既定の画像も出ない")
	game.queue_free()
	await process_frame


func _remove_folder(folder: String) -> void:
	for child in DirAccess.get_directories_at(folder):
		_remove_folder(folder.path_join(child))
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)


func _part_ids(pose: Dictionary) -> Array:
	return pose.parts.map(func(part: Dictionary) -> String: return part.id)


func _check(ok: bool, message: String) -> bool:
	if ok:
		_ok += 1
	else:
		_ng += 1
		print("NG: " + message)
	return ok


func _finish() -> void:
	print("画像パーツの前後と表示　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng > 0))
