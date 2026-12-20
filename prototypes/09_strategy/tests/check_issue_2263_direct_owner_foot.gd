extends SceneTree
const Classic := preload("res://scripts/classic_skill.gd")
const Renderer := preload("res://scripts/slope_renderer.gd")
const Looks := preload("res://scripts/classic_shot_looks.gd")

func _initialize() -> void:
	var failed := 0
	for mode: String in ["east", "east_text_off", "near", "diagonal", "south", "center_on", "center_end", "center_omitted", "marker_string", "marker_native_string", "homing_fix",
			"api", "point", "forward_off", "far"]:
		var stock := observe(mode, false)
		var marked := observe(mode, true)
		var ok: bool
		if mode in ["east", "east_text_off", "near", "diagonal", "south"]:
			var expected := Vector2(0, -52.5)
			ok = stock.first_update == Vector2.ZERO and marked.first_update.is_equal_approx(expected)
			ok = ok and stock.hp[2] == 5000.0 and marked.hp[2] < 5000.0
			ok = ok and stock.hp[3] < 5000.0 and marked.hp[3] == 5000.0
			var renderer = Renderer.new()
			var d: Vector2 = renderer.proj(expected.x / 32.0, expected.y / 32.0, 0.0) - renderer.proj(0, 0, 0.0)
			ok = ok and (marked.draw - stock.draw).is_equal_approx(d)
		elif mode == "center_end":
			ok = stock == marked and stock.first_update.is_equal_approx(Vector2(52.5, 0))
		elif mode == "far":
			ok = stock == marked and stock.first_update == Vector2.INF
		else:
			ok = stock == marked and stock.first_update.is_equal_approx(Vector2.ZERO)
		print("%s %s stock=%s marked=%s" % ["OK" if ok else "NG", mode, stock, marked])
		if not ok:
			failed += 1
	for phase: String in ["walk_then_stop", "target_defeated", "map_switch"]:
		var stock_motion := motion(phase, false)
		var opted_motion := motion(phase, true)
		var ok: bool = stock_motion.ok and opted_motion.ok and stock_motion.moved.is_equal_approx(opted_motion.moved)
		ok = ok and stock_motion.heading.is_equal_approx(opted_motion.heading)
		print("%s %s stock=%s marked=%s" % ["OK" if ok else "NG", phase, stock_motion, opted_motion])
		if not ok:
			failed += 1
	quit(failed)

func observe(mode: String, use_marker: bool) -> Dictionary:
	var b: Object = ClassDB.instantiate("BattleNative")
	var heights := PackedInt32Array()
	var walk := PackedByteArray()
	var cost := PackedInt32Array()
	heights.resize(4096)
	walk.resize(4096)
	cost.resize(4096)
	walk.fill(1)
	cost.fill(10)
	b.set_map(64, 64, heights, walk, cost, heights)
	b.set_rules({"tick_rate": 30})
	b.set_vt_rules({"combat": "vt", "vt": {"frames_per_sec": 30.0, "damage_min": 1.0, "damage_max": 1.0}})
	var caster_def := {"hp": 5000, "atk": 100, "def": 0, "speed": 0, "range": 20,
		"ranged": true, "cooldown": 100, "radius": 0.125}
	if mode == "point":
		# A native ranged profile is needed to make a ground order eligible.
		caster_def["piercing_shot"] = {"speed": 1.0, "distance": 10.0}
	var caster: int = b.add_unit_type(caster_def)
	var witness: int = b.add_unit_type({"hp": 5000, "atk": 0, "speed": 0, "range": 0,
		"cooldown": 100, "radius": 0.125})
	b.set_unit_type_vt(caster, {"action_speed": 0 if mode == "api" else 4000, "magic": 100})
	b.set_unit_type_vt(witness, {"action_speed": 0})
	var part := {"func": "missile", "center": false, "h": 105, "w": 135, "range": 200, "check": 600,
		"special": true, "bom": true, "forward": true, "homing": true, "hard": 64,
		"time": 80000, "str": {"type": "magic", "pct": 15}}
	if use_marker:
		part["vt_direct_owner_foot_anchor"] = true
	if mode == "center_on":
		part.center = true
	elif mode == "center_end":
		part.center = "end"
	elif mode == "homing_fix":
		part.homing = "fix"
	elif mode == "center_omitted":
		part.erase("center")
	elif mode == "marker_string" and use_marker:
		part["vt_direct_owner_foot_anchor"] = "true"
	elif mode == "east_text_off":
		part.center = "off"
	elif mode == "forward_off":
		part.forward = false
	var compiled := Classic.native_part(part, {})
	if mode == "marker_native_string" and use_marker:
		compiled["vt_direct_owner_foot_anchor"] = "true"
	var shot: int = b.add_classic_part(compiled)
	if mode != "api":
		var skill: int = b.add_classic_skill(shot)
		assert(b.set_unit_type_classic_skill(caster, skill, 0, 600))
	b.begin(17)
	var at := Vector2(10.25, 10.25)
	var aim := Vector2(192, 0)
	match mode:
		"near": aim = Vector2(96, 0)
		"far": aim = Vector2(650, 0)
		"south": aim = Vector2(0, 192)
		"diagonal": aim = Vector2(192, 40)
	var forward_witness := Vector2(0, -92)
	var behind_witness := Vector2(-20, 42)
	b.add_squad(0, caster, at, Vector2.RIGHT)
	b.add_squad(1, witness, at + aim / 32.0, Vector2.LEFT)
	if mode != "far":
		b.add_squad(1, witness, at + forward_witness / 32.0, Vector2.LEFT)
		b.add_squad(1, witness, at + behind_witness / 32.0, Vector2.LEFT)
	b.finish_setup()
	b.set_auto_team(0, false)
	b.set_auto_team(1, false)
	b.adjust_unit_hp(0, -2600)
	if mode == "api":
		b.fire_classic_part(shot, 0, 1, -1, true)
	elif mode == "point":
		b.queue_person_skill_at(0, at + aim / 32.0, -1)
	else:
		b.queue_person_skill(0, 1, -1)
	var first_update := Vector2.INF
	var draw := Vector2.INF
	var renderer = Renderer.new()
	for tick: int in range(1, 9):
		b.step()
		var points: PackedFloat32Array = b.get_classic_shots()
		var looks: PackedFloat32Array = b.get_classic_shot_looks()
		if first_update != Vector2.INF or points.is_empty():
			continue
		var center := Vector2(points[1], points[2])
		first_update = (center - at) * 32.0
		draw = renderer.proj(center.x, center.y, 0.0) - Vector2(0, 9.0) + Looks.lift(looks[0], int(looks[2]), looks[3])
	return {"first_update": first_update, "draw": draw, "hp": b.get_hp(), "aim": aim}

func motion(phase: String, use_marker: bool) -> Dictionary:
	var b: Object = ClassDB.instantiate("BattleNative")
	var heights := PackedInt32Array()
	var walk := PackedByteArray()
	var cost := PackedInt32Array()
	heights.resize(4096)
	walk.resize(4096)
	cost.resize(4096)
	walk.fill(1)
	cost.fill(10)
	b.set_map(64, 64, heights, walk, cost, heights)
	b.set_rules({"tick_rate": 30})
	b.set_vt_rules({"combat": "vt", "vt": {"frames_per_sec": 30.0, "damage_min": 1.0, "damage_max": 1.0}})
	var c: int = b.add_unit_type({"hp": 5000, "atk": 100, "def": 0, "speed": 9.0, "range": 20,
		"ranged": true, "cooldown": 100, "radius": 0.125})
	var e: int = b.add_unit_type({"hp": 5000, "atk": 0, "speed": 0, "range": 0, "cooldown": 100, "radius": 0.125})
	b.set_unit_type_vt(c, {"action_speed": 4000, "magic": 100})
	b.set_unit_type_vt(e, {"action_speed": 0})
	var part := {"func": "missile", "center": false, "h": 105, "w": 135, "range": 200, "check": 600,
		"special": true, "bom": true, "forward": true, "homing": true, "hard": 64,
		"time": 80000, "str": {"type": "magic", "pct": 15}}
	if use_marker:
		part["vt_direct_owner_foot_anchor"] = true
	var shot: int = b.add_classic_part(Classic.native_part(part, {}))
	var skill: int = b.add_classic_skill(shot)
	assert(b.set_unit_type_classic_skill(c, skill, 0, 600))
	b.begin(17)
	var start := Vector2(10.25, 10.25)
	var squad: int = b.add_squad(0, c, start, Vector2.RIGHT)
	b.add_squad(1, e, start + Vector2(6, 0), Vector2.LEFT)
	if phase == "target_defeated":
		b.add_squad(1, e, start + Vector2(13, -4), Vector2.LEFT)
	b.finish_setup()
	b.set_auto_team(0, false)
	b.set_auto_team(1, false)
	b.adjust_unit_hp(0, -2600)
	b.queue_person_skill(0, 1, -1)
	b.step()
	if phase == "target_defeated":
		b.adjust_unit_hp(1, -5000)
		assert(b.get_hp()[1] == 0.0 and b.get_hp()[2] == 5000.0)
	var before: Vector2 = b.get_positions()[0]
	var dest := before + Vector2(1.5, 4.0)
	b.order_move(squad, dest)
	var checked := 0
	var angle := Vector2.INF
	var ok := true
	var margin := Vector2(0, -52.5 if use_marker else 0)
	for tick: int in range(1, 90):
		b.step()
		var rows: PackedFloat32Array = b.get_classic_shots()
		if rows.size() != 8:
			ok = false
			break
		var feet: Vector2 = b.get_positions()[0]
		var offset := Vector2(rows[1], rows[2]) * 32.0 - feet * 32.0
		var heading := Vector2(rows[3], rows[4])
		if angle == Vector2.INF:
			angle = heading
		if not offset.is_equal_approx(margin) or not angle.is_equal_approx(heading):
			ok = false
		else:
			checked += 1
	var moved: Vector2 = b.get_positions()[0]
	if phase == "map_switch":
		var warp := moved + Vector2(4, 2)
		var positions: PackedVector2Array = b.get_positions()
		positions[0] = warp
		b.switch_map(64, 64, heights, walk, cost, heights, positions)
		var position: Vector2 = b.get_positions()[0]
		var removed: bool = b.get_classic_shots().is_empty()
		for tick: int in range(6):
			b.step()
			removed = removed and b.get_classic_shots().is_empty()
		return {"ok": ok and removed and position.distance_to(moved) > 3.0,
			"moved": moved - before, "warp": position - moved, "frames": checked, "heading": angle}
	# Stop on a real command and sample more than one stopped frame.
	b.order_move(squad, moved)
	for tick: int in range(8):
		b.step()
		var rows: PackedFloat32Array = b.get_classic_shots()
		var feet: Vector2 = b.get_positions()[0]
		if rows.size() != 8 or not (Vector2(rows[1], rows[2]) * 32.0 - feet * 32.0).is_equal_approx(margin):
			ok = false
	var stopped: Vector2 = b.get_positions()[0]
	return {"ok": ok and moved.distance_to(before) > 1.0 and stopped.distance_to(moved) <= 0.05,
		"moved": moved - before, "stopped_delta": stopped - moved, "frames": checked, "heading": angle}
