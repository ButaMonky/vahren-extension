# 通常の戦闘画面で、四隅を動かしたPNGの画素と地形の奥行き判定を確かめる。
extends SceneTree

const Data := preload("res://scripts/data_loader.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const FRONT := Color("#df37a9")
const BACK := Color("#f2a523")
const LOWER := Color("#4276e2")
const RIGID := Color("#2dac57")
# 中間の右端は 32 + 40 × 0.5³ × 0.9 = 36.5。元の32より外を調べる。
const EARLY := Vector2(35, -26)
const LINEAR_MIDPOINT := Vector2(47, -26)
const LATE := Vector2(56, -26)
const BOTTOM := Vector2(6, -12)
const OVER := Vector2(20, -18)

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("NG: 描画できる画面が必要です")
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	var folder := "user://battle-corner-pins-%d/" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder + "rig.json"
	var ready := _write_fixture(folder) and Rig.save_file(path, _motion()) == OK
	_check(ready, "試験用PNGと四隅のある動きを保存する")
	if not ready:
		_finish(folder)
		return

	var stage: Dictionary = Data.load_json("res://data/stage_motion.json")
	stage.map = folder + "map.json"
	stage["_seed"] = 9047
	stage["_attack_team"] = 0
	for squad: Dictionary in stage.squads:
		squad.leader_motion = path
		squad.leader = "workshop_spearman"
	var bridge: Node = root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	var game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	game.paused = true
	game.set_process(false)
	var rig_type: int = game.sim.utype[0]
	_check(game.sim.motion_rigs.get(rig_type, {}).get("path") == path
		and game.sim.motion_rigs[rig_type].data.parts[0].corner_bones[1] == "pull", "通常戦闘が保存した動きを読む")

	var view = game.view
	var front_foot: Vector2 = view.foot_of(0)
	var back_foot: Vector2 = view.foot_of(1)
	game.camera.position = (front_foot + back_foot) / 2.0 - Vector2(0, 20)
	game.camera.zoom = Vector2(3, 3)
	game.camera.force_update_scroll()
	view.cull_rect = Rect2(game.camera.position - Vector2(600, 400), Vector2(1200, 800))
	game.minimap.hide()
	game.hud.hide()
	game.end_label.hide()
	await process_frame
	var original: Image = await _frame(view, 0.0)
	_check(not _is_color(_at(original, view, front_foot + EARLY), FRONT)
		and _is_color(_at(original, view, front_foot + Vector2(11, -25)), FRONT),
		"開始時は元のPNG矩形だけに絵がある")
	var halfway: Image = await _frame(view, 0.5)
	_check(_is_color(_at(halfway, view, front_foot + EARLY), FRONT)
		and not _is_color(_at(halfway, view, front_foot + LINEAR_MIDPOINT), FRONT),
		"イーズインの中間は直線補間より手前で止まる")
	var extended: Image = await _frame(view, 0.5)
	_check(_is_color(_at(extended, view, front_foot + LATE), FRONT),
		"最後のキーでは元の四角からさらに離れた場所まで描く")
	var mirror := Vector2(-1, 1)
	_check(_is_color(_at(extended, view, back_foot + LATE * mirror), BACK),
		"奥向きの絵は別のPNGを使って反対側に変形する")
	_check(_is_color(_at(extended, view, front_foot + BOTTOM), LOWER),
		"対角線をまたいでも下側の三角形の画像位置が合う")
	_check(_is_color(_at(extended, view, front_foot + OVER), RIGID),
		"同じ部隊の硬いPNGは指定した順で変形する絵の上に重なる")

	# 最後に深度テクスチャの一部へ手前の地面と同じ値を置き、同じシェーダーを検査する。
	var depth_material := view._sprites.material as ShaderMaterial
	var terrain_depth := depth_material.get_shader_parameter("depth_tex") as Texture2D
	var depth := Image.create(terrain_depth.get_width(), terrain_depth.get_height(), false, Image.FORMAT_RGBA8)
	depth.fill(Color(0, 0, 0, 0))
	for world_point: Vector2 in [front_foot + LATE, front_foot + OVER]:
		depth.fill_rect(Rect2i(Vector2i(world_point.floor()) - Vector2i(3, 3), Vector2i(7, 7)), Color(1, 0, 1, 1))
	depth_material.set_shader_parameter("depth_tex", ImageTexture.create_from_image(depth))
	var shaded: Image = await _frame(view, 0.0)
	view._sprites.hide()
	var background: Image = await _frame(view, 0.0)
	view._sprites.show()
	var hidden_cloth := _at(shaded, view, front_foot + LATE)
	var hidden_badge := _at(shaded, view, front_foot + OVER)
	_check(not _is_color(hidden_cloth, FRONT) and not _is_color(hidden_badge, RIGID)
		and not _is_color(hidden_cloth, _at(background, view, front_foot + LATE))
		and not _is_color(hidden_badge, _at(background, view, front_foot + OVER))
		and _is_color(_at(shaded, view, front_foot + BOTTOM), LOWER),
		"地形の後ろに回った二種類のPNGだけを影絵にし、消し切らない")
	depth_material.set_shader_parameter("depth_tex", terrain_depth)
	var capture := OS.get_environment("VAHREN_BATTLE_PINS_CAPTURE")
	if not capture.is_empty():
		extended.save_png(capture)
	bridge.battle_request.clear()
	game.queue_free()
	await process_frame
	_finish(folder)


# 通常の水路の街を使い、色の観測点を遮らない平らな試験用地図とPNGを一時保存する。
func _write_fixture(folder: String) -> bool:
	for item: Array in [["cloth.png", FRONT], ["cloth_far.png", BACK], ["badge.png", RIGID]]:
		var ornament: bool = item[0] == "badge.png"
		var art := Image.create(8 if ornament else 32, 8 if ornament else 20, false, Image.FORMAT_RGBA8)
		art.fill(item[1])
		if not ornament:
			art.fill_rect(Rect2i(0, 10, 32, 10), LOWER)
		if art.save_png(folder + String(item[0])) != OK:
			return false
	var map: Dictionary = Data.load_json("res://data/maps/town_workshop.json")
	map.height.fill("04".repeat(int(map.size[0])))
	map.objects.clear()
	map.gimmicks.clear()
	var file := FileAccess.open(folder + "map.json", FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(map))
	var result := file.get_error()
	file.close()
	return result == OK


func _motion() -> Dictionary:
	return {
		"format": "vahren-motion", "version": 1, "name": "戦闘で伸びる旗の試験",
		"bones": [{"id": "root"}, {"id": "pull", "parent": "root"}],
		"parts": [
			{"id": "cloth", "bone": "root", "image": "cloth.png", "image_far": "cloth_far.png",
				"x": 0, "y": -28, "pivot": [0, 0], "corner_bones": ["", "pull", "", ""]},
			{"id": "badge", "bone": "root", "image": "badge.png",
				"x": 17, "y": -22, "pivot": [0, 0], "order_near": 1, "order_far": 1}],
		"clips": {"idle": {"duration": 1.0, "loop": false,
			"tracks": {"pull": {"x": [[0.0, 0.0, "in"], [1.0, 40.0]]}}}}}


func _frame(view, delta: float) -> Image:
	view.advance(delta)
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _at(image: Image, view, point: Vector2) -> Color:
	var screen: Vector2 = view.get_canvas_transform() * point
	var scale := Vector2(image.get_size()) / root.get_visible_rect().size
	var p := Vector2i((screen * scale).round())
	return image.get_pixelv(p) if Rect2i(Vector2i.ZERO, image.get_size()).has_point(p) else Color.TRANSPARENT


func _is_color(sampled: Color, expected: Color) -> bool:
	return Vector3(sampled.r, sampled.g, sampled.b).distance_to(
		Vector3(expected.r, expected.g, expected.b)) < 0.12


func _check(ok: bool, title: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + title)


func _finish(folder: String) -> void:
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder + file)
	DirAccess.remove_absolute(folder)
	print("通常戦闘の四隅：成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))
