# #3206 通常攻撃とその派生の装飾を同じ刻みで取得。旧 API との対応を確認。
extends SceneTree

const Fixture := preload("res://tests/check_classic_shot_looks.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Classic := preload("res://scripts/classic_skill.gd")
const TICK_RATE := 30
const TARGET_HP := 100000.0


func _initialize() -> void:
	if not ClassDB.class_has_method("BattleNative", "get_classic_visual_frame"):
		print("SKIP classic_visual 旧版ライブラリ")
		quit()
		return
	if not check():
		quit(1)
	elif DisplayServer.get_name() == "headless":
		quit()
	else:
		check_pixels.call_deferred()


func check() -> bool:
	var skill := Fixture.lights("")
	var flat := Classic.resolve(skill, "cs_lights", {"cs_lights": skill})
	var board := Vector2i(16, 10)
	var caster := Vector2(2.5, 4)
	var target := Vector2(7, 4)
	var battle: Object = ClassDB.instantiate("BattleNative")
	var heights := PackedInt32Array()
	heights.resize(board.x * board.y)
	var walk := PackedByteArray()
	walk.resize(heights.size())
	walk.fill(1)
	var costs := PackedInt32Array()
	costs.resize(heights.size())
	costs.fill(10)
	var effects := PackedInt32Array()
	effects.resize(heights.size())
	battle.set_map(board.x, board.y, heights, walk, costs, effects)
	battle.set_rules({"tick_rate": TICK_RATE, "time_limit_sec": 1800, "max_step": 6})
	var shooter_def := Skill.apply({"hp": 1000, "atk": 30, "def": 0, "radius": 0.3, "speed": 0.0, "cooldown": 1.0}, skill)
	var shooter: int = battle.add_unit_type(shooter_def)
	var idle: int = battle.add_unit_type({"hp": TARGET_HP, "atk": 0, "def": 0, "radius": 0.3, "speed": 0.0, "range": 0.0})
	var numbers := PackedInt32Array()
	for part: Dictionary in flat.parts:
		var number: int = battle.add_classic_part(Classic.native_part(part, {}))
		numbers.append(number)
	for link: Array in flat.next:
		var targets := PackedInt32Array()
		for to: int in link[2]:
			targets.append(numbers[to])
		battle.set_classic_part_next(numbers[link[0]], link[1], targets)
	var skill_number: int = battle.add_classic_skill(numbers[0])
	if skill_number < 0 or not battle.set_unit_type_classic_skill(shooter, skill_number, float(flat.range_min), float(flat.check)):
		return false
	battle.begin(1497)
	battle.add_squad(0, shooter, caster, Vector2.RIGHT)
	battle.add_squad(1, idle, target, Vector2.LEFT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	var visible := [0, 0]
	for tick in 150:
		battle.step()
		var snapshot: Array = battle.get_classic_visual_frame()
		if snapshot.size() != 6 or snapshot[0] != battle.get_classic_shots() or snapshot[1] != battle.get_classic_shot_looks() or snapshot[2] != battle.get_classic_shot_rays() or snapshot[3] != battle.get_classic_shot_ids() or snapshot[4] != battle.get_classic_shot_activity() or snapshot[5].size() != snapshot[3].size():
			push_error("描画配列の不一致 %d" % tick)
			return false
		for i in snapshot[5].size():
			var role := int(snapshot[5][i])
			if role != int(snapshot[0][8 * i]):
				push_error("攻撃と装飾の分類が不一致 %d" % tick)
				return false
			visible[role] += 1
	print("classic_visual ", visible)
	return visible.min() > 0


# 画面がある時だけ、回転・左右反転・重なりを含む同じ絵を個別と一括で描く。
const Looks := preload("res://scripts/classic_shot_looks.gd")
const Gradients := preload("res://scripts/classic_visual.gd")


func check_pixels() -> void:
	root.size = Vector2i(720, 520)
	var image := Image.create(63, 54, false, Image.FORMAT_RGBA8)
	for x in 63:
		for y in 54:
			image.set_pixel(x, y, Color(x / 63.0, y / 54.0, 1.0, float((x + y) % 16) / 16.0))
	var tex := ImageTexture.create_from_image(image)
	var node := Node2D.new()
	root.add_child(node)
	var reference := PackedByteArray()
	for combined in [false, true]:
		var paint := draw_test.bind(node, tex, combined)
		node.draw.connect(paint)
		node.queue_redraw()
		await RenderingServer.frame_post_draw
		node.draw.disconnect(paint)
		var pixels := root.get_texture().get_image().get_data()
		if combined and (pixels.is_empty() or pixels != reference):
			push_error("装飾弾の画素が不一致")
			quit(1)
			return
		reference = pixels
		print("classic_visual GPU ", combined, " calls ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	quit()


func draw_test(node: Node2D, tex: Texture2D, combined: bool) -> void:
	var batch := Gradients.new()
	var look := {"alpha_tip": 7, "alpha_butt": 80}
	var dims := Vector2(46, 47)
	var src := Rect2(Vector2.ZERO, tex.get_size())
	for i in 512:
		var pos := Vector2(35 + (i % 32) * 21, 35 + (i / 32) * 29)
		if combined:
			batch.append(node, tex, src, pos, dims, i * 0.01, Color(1,1,1,0.8), look, i % 3 == 0)
		else:
			Looks.draw_image(node, tex, src, pos, dims, i * 0.01, Color(1,1,1,0.8), look, i % 3 == 0)
	batch.flush(node)
