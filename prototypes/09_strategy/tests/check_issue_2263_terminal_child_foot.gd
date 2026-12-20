extends SceneTree
const Classic := preload("res://scripts/classic_skill.gd")

func _initialize() -> void:
	var failed := 0
	for mode: String in ["expire", "expire_text_off", "expire_chain_clock", "center_on", "center_end", "omitted", "d360", "direct", "periodic", "slide_stamp", "joint_skill", "joint_sibling",
			"parent_rotate", "child_rotate", "lifetime", "marker_gds_text", "marker_gds_int", "marker_native_text", "marker_native_int"]:
		var stock := observe(mode, false)
		var picked := observe(mode, true)
		var ok: bool
		if mode.begins_with("expire"):
			ok = stock.tall.y == 0.0 and picked.tall.y == -48.0 and stock.short.y == 0.0 and picked.short.y == 8.0
			ok = ok and stock.tall.x == picked.tall.x and stock.short.x == picked.short.x
			ok = ok and stock.parent == picked.parent and stock.parent.is_equal_approx(Vector2(14, 0))
			ok = ok and stock.north == 5000.0 and picked.north < 5000.0 and stock.south < 5000.0 and picked.south == 5000.0
		elif mode == "joint_sibling":
			ok = stock.short == picked.short and picked.short.is_equal_approx(Vector2(170, 0))
			ok = ok and stock.tall.y == 0.0 and picked.tall.y == -48.0
			ok = ok and stock.north == 5000.0 and picked.north < 5000.0 and stock.south < 5000.0 and picked.south == 5000.0
		else:
			ok = stock == picked and not stock.tall.is_equal_approx(Vector2.INF)
		print("%s %s stock=%s picked=%s" % ["OK" if ok else "NG", mode, stock, picked])
		if mode in ["slide_stamp", "joint_skill"]:
			ok = ok and stock.short.x > 140.0 and stock.short.y == 0.0
		if mode == "lifetime":
			ok = ok and stock.tall.is_equal_approx(Vector2(48, 0)) and stock.short.is_equal_approx(Vector2(48, 0))
		if not ok:
			failed += 1
	quit(failed)

func observe(mode: String, opt: bool) -> Dictionary:
	var b: Object = ClassDB.instantiate("BattleNative")
	var heights := PackedInt32Array()
	var walk := PackedByteArray()
	var cost := PackedInt32Array()
	heights.resize(1024)
	walk.resize(1024)
	cost.resize(1024)
	walk.fill(1)
	cost.fill(10)
	b.set_map(32, 32, heights, walk, cost, heights)
	b.set_rules({"tick_rate": 30})
	b.set_vt_rules({"combat": "vt", "vt": {"frames_per_sec": 30.0}})
	var caster: int = b.add_unit_type({"hp": 5000, "atk": 100, "range": 0, "speed": 0, "radius": 0.125})
	var witness: int = b.add_unit_type({"hp": 5000, "atk": 0, "range": 0, "speed": 0, "radius": 0.125})
	b.set_unit_type_vt(caster, {"action_speed": 0})
	b.set_unit_type_vt(witness, {"action_speed": 0})
	var carrier := {"func": "missile", "vt_chain": true, "speed": 14, "range": 140,
		"w": 32, "h": 32, "next_last": true, "damage": -2}
	if mode == "expire_chain_clock":
		carrier["time"] = 0
	elif mode == "periodic":
		carrier["next_interval"] = 2
	elif mode == "slide_stamp":
		carrier["slide"] = 30
		carrier["slide_stamp"] = true
	elif mode == "parent_rotate":
		carrier["rotate"] = 5
	elif mode == "lifetime":
		carrier["time"] = 2
		carrier["resize_s"] = 1
	var tall := {"func": "missile", "speed": 0, "w": 128, "h": 128, "time": 4,
		"bom": true, "str": {"type": "attack", "pct": 90}, "center": false}
	var short := {"func": "missile", "speed": 0, "w": 128, "h": 16, "time": 4, "damage": -3, "center": false}
	if mode in ["slide_stamp", "joint_skill", "joint_sibling"]:
		short["range"] = 30
	if mode in ["joint_skill", "joint_sibling"]:
		short["joint_skill"] = true
		short["vt_chain"] = true
	for part: Dictionary in [tall, short]:
		if opt and (mode != "joint_skill" or is_same(part, short)):
			part["vt_child_foot_anchor"] = true
			if mode == "marker_gds_text":
				part["vt_child_foot_anchor"] = "on"
			elif mode == "marker_gds_int":
				part["vt_child_foot_anchor"] = 1
		if mode == "child_rotate":
			part["rotate"] = 5
		if mode == "center_on":
			part["center"] = true
		elif mode == "center_end":
			part["center"] = "end"
		elif mode == "expire_text_off":
			part["center"] = "off"
		elif mode == "omitted":
			part.erase("center")
		elif mode == "d360":
			part["d360"] = true
	var parent: int = b.add_classic_part(Classic.native_part(carrier, {}))
	var native_tall := Classic.native_part(tall, {})
	var native_short := Classic.native_part(short, {})
	if opt and mode.begins_with("marker_native"):
		for native: Dictionary in [native_tall, native_short]:
			native["vt_child_foot_anchor"] = "on" if mode.ends_with("text") else 1
	var tall_id: int = b.add_classic_part(native_tall)
	var short_id: int = b.add_classic_part(native_short)
	b.set_classic_part_next(parent, 2, PackedInt32Array([tall_id, short_id]))
	b.begin(92)
	var start := Vector2(10, 10)
	b.add_squad(0, caster, start, Vector2.RIGHT)
	b.add_squad(1, witness, start + Vector2(250, 0) / 32, Vector2.LEFT)
	b.add_squad(1, witness, start + Vector2(140, -100) / 32, Vector2.LEFT)
	b.add_squad(1, witness, start + Vector2(140, 44) / 32, Vector2.LEFT)
	b.finish_setup()
	b.set_auto_team(0, false)
	b.set_auto_team(1, false)
	b.fire_classic_part(tall_id if mode == "direct" else parent, 0, 1, -1, true)
	var parent_pos := Vector2.INF
	var tall_pos := Vector2.INF
	var short_pos := Vector2.INF
	for update: int in range(1, 26):
		b.step()
		var rows: PackedFloat32Array = b.get_classic_shots()
		for k: int in range(0, rows.size(), 8):
			var pos := (Vector2(rows[k+1], rows[k+2])-start)*32.0
			if int(rows[k]) == parent and parent_pos == Vector2.INF:
				parent_pos = pos
			if int(rows[k]) == tall_id and tall_pos == Vector2.INF:
				tall_pos = pos
			if int(rows[k]) == short_id and short_pos == Vector2.INF:
				short_pos = pos
	return {"parent": parent_pos, "tall": tall_pos, "short": short_pos, "north": b.get_hp()[2], "south": b.get_hp()[3]}