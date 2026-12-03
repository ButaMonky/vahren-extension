# 複数画像を同じ骨に置き、差し替え前後の支点と通常戦闘の発射点を確かめる。
extends SceneTree

const Rig := preload("res://scripts/motion_rig.gd")
const Art := preload("res://scripts/motion_rig_art.gd")
const Maker := preload("res://scripts/editor/motion_maker.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const DRAW_INK := Color("#f058cf")
const MUZZLE := Vector2(7, -3)

var _ok := 0
var _ng := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_model()
	if DisplayServer.get_name() != "headless":
		await _author()
	print("成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng > 0))


func _model() -> void:
	var data := _rig()
	var part: Dictionary = data.parts[0]
	var old := Rig.sample(data, "idle", 0)
	part.pivot_near = [39, 18.5]
	var near := Rig.sample(data, "idle", 0)
	var far := Rig.sample(data, "idle", 0, "far")
	var face := Rig.sample(data, "idle", 0, "near", null, "grin")
	_check(Rig.validate(data).is_empty() and near.parts[0].pivot == Vector2(39, 18.5),
		"手前の PNG と組になる画素座標で新しい支点を使う")
	_check(near.parts[0].transform == old.parts[0].transform and near.bones == old.bones,
		"画像の支点を変更しても骨とパーツのワールド座標は同じ")
	_check(far.parts[0].pivot == Vector2(5, 7) and face.parts[0].pivot == Vector2(5, 7),
		"奥向きと表情は旧支点を使い、画像の位置を保つ")
	part.erase("image_far")
	_check(Rig.sample(data, "idle", 0, "far").parts[0].pivot == near.parts[0].pivot,
		"奥専用の絵がないときは表示する手前の絵とその支点を使う")
	part.pivot_near = [INF, 0]
	_check(not Rig.validate(data).is_empty(), "非有限な新しい支点は文書の検査で止める")


func _rig() -> Dictionary:
	return {"format":"vahren-motion", "version":1, "name":"腕の差し替え",
		"bones":[{"id":"body", "name":"胴"}, {"id":"hand", "name":"肘", "parent":"body", "x":9, "y":-34},
			{"id":"muzzle", "name":"発射点", "parent":"hand", "x":6, "y":-2}],
		"parts":[{"id":"glove", "name":"手袋", "bone":"hand", "image":"old.png", "image_far":"far.png",
			"pivot":[5, 7], "order_near":8, "order_far":13}],
		"expressions":{"grin":{"glove":"face.png"}}, "mouths":{"talk":{"glove":"mouth.png"}},
		"clips":{"idle":{"duration":1.0,"loop":true,"tracks":{}}}}


func _author() -> void:
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	var temp := "user://motion-multipart-%s/" % Time.get_ticks_usec()
	var art := temp + "art/"
	var work := temp + "work/"
	DirAccess.make_dir_recursive_absolute(art)
	DirAccess.make_dir_recursive_absolute(work)
	_make_png(art + "old.png", Vector2i(12, 16), Color.DARK_SLATE_BLUE)
	_make_png(art + "far.png", Vector2i(16, 14), Color.DEEP_SKY_BLUE)
	_make_png(art + "face.png", Vector2i(12, 16), Color.ORANGE)
	_make_png(art + "mouth.png", Vector2i(12, 16), Color.GREEN_YELLOW)
	_make_png(art + "arm.png", Vector2i(10, 18), Color.CADET_BLUE)
	_make_png(art + "hand.png", Vector2i(7, 8), Color.PERU)
	_make_png(art + "replacement.png", Vector2i(128, 96), DRAW_INK, Rect2i(43, 25, 25, 15))
	var path := art + "motion.json"
	var authored := _rig()
	authored.parts[0].mesh_topology = Rig.topology_from_part(authored.parts[0])
	_check(Rig.save_file(path, authored) == OK, "旧支点で手前・奥・表情・口を持つ作品を作る")
	var editor = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	editor.set_mode("motion_maker")
	await process_frame
	var maker: Maker = editor.motion_maker
	maker._load_draft(path)
	var tabs := maker.find_child("MotionPartTabs", true, false) as TabContainer
	tabs.current_tab = 1
	var list := maker.find_child("MotionPartList", true, false) as ItemList
	_choose_part(list, "glove")
	var snapshot := maker.draft.duplicate(true)
	var bone: Transform2D = maker.current_pose().bones.muzzle
	if not _check(_press(maker, "MotionPartAddImages"), "画像一覧から選んだ骨へ複数 PNG を取り込める"):
		editor.queue_free()
		await process_frame
		return
	_pick_files(maker, [art + "arm.png", art + "lost.png"])
	_check(maker.draft == snapshot and maker._undo.is_empty() and "lost.png" in maker._status.text,
		"開けない画像が混じるとファイル名を知らせ、一枚も追加しない")
	await process_frame

	_press(maker, "MotionPartAddImages")
	_pick_files(maker, [art + "arm.png", art + "hand.png"])
	_check(maker.draft.parts.size() == 3 and maker._undo.size() == 1 and list.get_selected_items().size() == 2,
		"追加した二枚を画像一覧で選び、一回分の編集に記録する")
	if maker.draft.parts.size() != 3:
		editor.queue_free()
		await process_frame
		return
	_check(maker.draft.parts[1].bone == "hand" and maker.draft.parts[2].bone == "hand"
		and maker.draft.parts[1].pivot == [5.0, 9.0] and maker.draft.parts[2].pivot == [3.5, 4.0],
		"それぞれの画像寸法から中央の支点を付ける")
	maker.undo()
	_check(maker.draft == snapshot and maker._undo.is_empty(), "Undo 一回で二枚が消える")
	maker.redo()
	_choose_part(list, "glove")
	var before := maker.draft.duplicate(true)
	var history := maker._undo.size()
	var initial_part: Dictionary = Rig.sample(before, "idle", 0).parts[0]
	var initial_geometry := Art.part_geometry(initial_part, Vector2(12, 16))
	_check(_press(maker, "MotionPartAnchor"), "既存の画像だけでも支点の下見を開ける")
	await process_frame
	var standalone := maker.find_child("MotionPartAnchorDialog", true, false) as ConfirmationDialog
	if standalone != null:
		standalone.canceled.emit()
	await process_frame
	_press(maker, "MotionPartReplaceNear")
	_pick_file(maker, art + "replacement.png")
	await process_frame
	var canceled := maker.find_child("MotionPartAnchorDialog", true, false) as ConfirmationDialog
	if not _check(canceled != null, "差し替えを適用する前に支点の下見を開く"):
		editor.queue_free()
		await process_frame
		return
	canceled.canceled.emit()
	await process_frame
	_check(maker.draft == before and maker._undo.size() == history,
		"支点の下見をキャンセルすると画像・履歴を変更しない")
	_press(maker, "MotionPartReplaceNear")
	_pick_file(maker, art + "replacement.png")
	await process_frame
	var dialog := maker.find_child("MotionPartAnchorDialog", true, false) as ConfirmationDialog
	if not _check(dialog != null and dialog.visible, "大きい差し替え PNG の支点を確定前に表示する"):
		editor.queue_free()
		await process_frame
		return
	var x := dialog.find_child("MotionPartAnchorX", true, false) as SpinBox
	var y := dialog.find_child("MotionPartAnchorY", true, false) as SpinBox
	var picture = dialog.find_child("MotionPartAnchorPicture", true, false)
	_check(is_equal_approx(x.value, 53.33) and is_equal_approx(y.value, 42.0),
		"元の画像の比率を新しい画像の最初の支点にする")
	var rect: Rect2 = picture.image_rect()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = rect.position + rect.size * Vector2(0.5, 0.25)
	picture._gui_input(click)
	_check(is_equal_approx(x.value, 64) and is_equal_approx(y.value, 24), "画像をクリックすると同じ画素座標が数値欄に出る")
	var drag := InputEventMouseMotion.new()
	drag.position = rect.position + rect.size * Vector2(0.25, 0.375)
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	picture._gui_input(drag)
	_check(is_equal_approx(x.value, 32) and is_equal_approx(y.value, 36), "支点をドラッグして狙った画素へ動かせる")
	x.value = 44.5
	y.value = 25.5
	_check(Vector2(picture.anchor).is_equal_approx(Vector2(44.5, 25.5)) and maker.draft == before,
		"数値欄の調整は画像の十字へ反映され、確定まで作品を変更しない")
	var capture := OS.get_environment("VAHREN_MOTION_MULTIPART_CAPTURE")
	if not capture.is_empty():
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture)
		dialog.get_texture().get_image().save_png(capture.get_basename() + "-detail.png")
	dialog.confirmed.emit()
	_check(maker._undo.size() == history + 1 and maker.draft.parts[0].pivot_near == [44.5, 25.5]
		and maker.current_pose().bones.muzzle == bone, "変更一回で画像と支点だけを移し、発射点は動かない")
	maker.undo()
	_check(maker.draft == before, "差し替えの Undo 一回で画像も支点も戻る")
	maker.redo()
	var near := Rig.sample(maker.draft, "idle", 0, "near")
	var far := Rig.sample(maker.draft, "idle", 0, "far")
	var face := Rig.sample(maker.draft, "idle", 0, "near", null, "grin")
	var mouth := Rig.sample(maker.draft, "idle", 0, "near", null, "", "talk")
	_check(far.parts[0].image == before.parts[0].image_far and face.parts[0].image == before.expressions.grin.glove
		and mouth.parts[0].image == before.mouths.talk.glove and mouth.parts[0].pivot == Vector2(5, 7),
		"奥・表情・口の PNG と従来の支点を変更しない")
	_check(near.parts[0].pivot == Vector2(44.5, 25.5) and maker.draft.bones == before.bones,
		"差し替えでは骨の三段の親子関係を保存する")
	var current_geometry := Art.part_geometry(near.parts[0], Vector2(128, 96))
	var top_left: Vector2 = near.parts[0].transform * Vector2(-44.5, -25.5)
	var bottom_right: Vector2 = near.parts[0].transform * Vector2(83.5, 70.5)
	_check(current_geometry.uvs == initial_geometry.uvs and current_geometry.indices == initial_geometry.indices
		and top_left in current_geometry.points and bottom_right in current_geometry.points,
		"差し替えのメッシュは既存の三角形と UV を保ち、新しい寸法・支点を使う")
	var campus: Control = maker._canvas
	var studio: Transform2D = campus.get_global_transform_with_canvas() * campus._view()
	_check(_near_color(await _screen_pixel(studio * Vector2(20.5, -28.5)), DRAW_INK),
		"制作画面に新しい手前 PNG が指定した肘を起点に表示される")

	var save := work + "motion.json"
	maker._save_to(save)
	var good := FileAccess.get_file_as_bytes(save)
	var saved: Dictionary = Rig.load_file(save)
	_check(not good.is_empty() and saved.parts[0].pivot_near == [44.5, 25.5]
		and not str(saved.parts[0].image).is_absolute_path(), "PNG を作品に同梱し、差し替え用支点は JSON に保存する")
	var valid_path: String = maker.draft.parts[0].image
	maker.draft.parts[0].image = art + "missing-on-save.png"
	maker._save_to(save)
	_check("画像を保存できません" in maker._status.text and FileAccess.get_file_as_bytes(save) == good,
		"同梱できない PNG があれば以前の保存作品を上書きしない")
	maker.draft.parts[0].image = valid_path
	var receiver := temp + "receiver/"
	_check(DirAccess.rename_absolute(work.trim_suffix("/"), receiver.trim_suffix("/")) == OK, "保存した画像と作品のフォルダを移設する")
	var moved := receiver + "motion.json"
	maker._load_draft(moved)
	_check(maker.document_path == moved and maker.current_pose().bones.muzzle == bone
		and maker.part_texture(maker.draft.parts[0].image).get_size() == Vector2(128, 96),
		"移設先で画像を開きなおしても骨の発射点は変わらない")
	editor.queue_free()
	await process_frame
	if FileAccess.file_exists(moved):
		await _battle(receiver, moved)
	_remove_folder(temp)


# 移設した PNG で両方の向きを描き、通常攻撃で実際に発射した位置を確認する。
func _battle(folder: String, motion_path: String) -> void:
	var map: Dictionary = Loader.load_json("res://data/maps/town_workshop.json")
	map.height.fill("08".repeat(int(map.size[0])))
	map.terrain.fill("g".repeat(int(map.size[0])))
	map.objects.clear()
	map.gimmicks.clear()
	var map_path := folder + "map.json"
	var writer := FileAccess.open(map_path, FileAccess.WRITE)
	if not _check(writer != null, "作品と組み合わせる試験地図を用意する"):
		return
	writer.store_string(JSON.stringify(map))
	writer.close()
	var stage: Dictionary = Loader.load_json("res://data/stage_motion.json")
	stage.map = map_path
	stage._seed = 919
	var skill := Skill.homing_shot("PNG 差し替え後の骨")
	skill.reach = 8.0
	skill.projectile_muzzle = {"bone":"muzzle", "offset_x":MUZZLE.x, "offset_y":MUZZLE.y}
	var caster: Dictionary = Loader.load_json("res://data/units.json").archer.duplicate(true)
	caster.cooldown = 1.0
	stage.unit_defs = {"anchor_archer":caster}
	stage.squads = [
		{"team":0, "leader":"anchor_archer", "leader_motion":motion_path, "leader_skill":skill,
			"x":6.5, "y":8.5, "facing":[1,0], "hold":true, "troops":[]},
		{"team":1, "leader":"archer", "leader_motion":motion_path,
			"x":12.5, "y":9.5, "facing":[-1,0], "hold":true, "troops":[]},
	]
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage":stage}
	var game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	bridge.battle_request.clear()
	game.paused = true
	game.set_process(false)
	var view = game.view
	var sim = game.sim
	if not _check(sim != null and sim.n == 2 and view._muzzle_layer != null,
		"移設した作品を部隊に割り当て、通常戦闘を開く"):
		game.queue_free()
		await process_frame
		return
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var near: Vector2 = view.foot_of(0)
	var far: Vector2 = view.foot_of(1)
	game.camera.position = (near + far) / 2.0 - Vector2(0, 25)
	game.camera.zoom = Vector2.ONE * 4.0
	game.camera.force_update_scroll()
	view.cull_rect = Rect2(game.camera.position - Vector2(500, 400), Vector2(1000, 800))
	game.hud.hide()
	game.minimap.hide()
	view.advance(0.0)
	var cam: Transform2D = view.get_canvas_transform()
	_check(_near_color(await _screen_pixel(cam * (near + Vector2(20.5, -28.5))), DRAW_INK)
		and _near_color(await _screen_pixel(cam * (far + Vector2(-17, -37))), Color.DEEP_SKY_BLUE),
		"通常戦闘の手前では新しい PNG、奥では従来の PNG が各支点に出る")
	sim.order_attack(0, 1)
	var checked_launch := false
	for tick in 120:
		sim.step()
		view.on_step()
		view.advance(sim.dt)
		var launches: PackedFloat32Array = sim.native.get_projectile_launches()
		for i in range(0, launches.size(), 6):
			if int(launches[i]) != 0:
				continue
			var flashes: Array = view._muzzle_layer.flashes
			if flashes.is_empty():
				continue
			var flash: Dictionary = flashes.back()
			var expected := Vector2(15, -36) + MUZZLE
			if flash.direction.x < flash.direction.y:
				expected.x *= -1
			var point: Vector2 = flash.ground_point + expected
			checked_launch = true
			_check(flash.found_bone and Vector2(flash.bone_point).is_equal_approx(point)
				and _near_color(await _screen_pixel(cam * point), Color.WHITE),
				"通常戦闘の弾が差し替え前と同じ骨の発射点から出る")
			break
		if checked_launch:
			break
	_check(checked_launch, "武器の発射は制作画面だけでなく、通常戦闘で起きる")
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.2).timeout
	game.queue_free()
	await process_frame


func _screen_pixel(point: Vector2) -> Color:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var scale := Vector2(image.get_size()) / root.get_visible_rect().size
	var where := Vector2i(point * scale)
	return image.get_pixelv(where) if Rect2i(Vector2i.ZERO, image.get_size()).has_point(where) else Color.TRANSPARENT


func _near_color(a: Color, b: Color) -> bool:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length() < 0.14


func _choose_part(list: ItemList, id: String) -> void:
	list.deselect_all()
	for row in list.item_count:
		if list.get_item_metadata(row) == id:
			list.select(row)
			list.multi_selected.emit(row, true)
			return


func _pick_file(maker: Maker, path: String) -> void:
	for child in maker.get_children():
		if child is FileDialog and child.visible:
			child.file_selected.emit(path)
			return


func _pick_files(maker: Maker, paths: Array) -> void:
	for child in maker.get_children():
		if child is FileDialog and child.visible:
			child.files_selected.emit(PackedStringArray(paths))
			return


func _press(parent: Node, id: String) -> bool:
	var button := parent.find_child(id, true, false) as Button
	if button == null or button.disabled:
		return false
	button.pressed.emit()
	return true


func _make_png(path: String, size: Vector2i, ink: Color, surface := Rect2i()) -> void:
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	if surface.has_area():
		image.fill_rect(surface, ink)
	else:
		image.fill(ink)
	image.save_png(path)


func _remove_folder(folder: String) -> void:
	for child in DirAccess.get_directories_at(folder):
		_remove_folder(folder.path_join(child))
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)


func _check(condition: bool, message: String) -> bool:
	if condition:
		_ok += 1
		print("OK  ", message)
	else:
		_ng += 1
		print("NG  ", message)
	return condition
