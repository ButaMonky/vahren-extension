# #2312: the two imported Scorpion Body Press entries keep the previous
# base-sprite orientation without changing facing, movement or the hit.
# The asymmetric fixture is generated here; no original-game assets are needed.
extends "res://tests/check_classic_missile.gd"

const View := preload("res://scripts/battle_view.gd")
const Tile := preload("res://scripts/tileset.gd")
const Fx := preload("res://scripts/effect_data.gd")
const BOSS := "hk_ssrn_sw__525_ssrhm"
const WEAK := "hk_ssrn_sw_weak"
const UNMARKED := "hk_ssrn_sw"
const CHIP := "user://issue2312_synthetic_chip.png"


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	data = Loader.load_all()
	var art := Image.create(80, 64, false, Image.FORMAT_RGBA8)
	art.fill(Color.TRANSPARENT)
	art.fill_rect(Rect2i(3, 8, 32, 52), Color.DODGER_BLUE)
	art.fill_rect(Rect2i(35, 8, 37, 52), Color.CORAL)
	if not _check(art.save_png(CHIP) == OK, "generated asymmetric chip"):
		quit(1)
		return
	for dy in [0.0, 2.0, -2.0]:
		var ordinary := _case(UNMARKED, "ssrn_sw", dy, 120.0, 96.0)
		var boss := _case(BOSS, "ssrn_sw", dy, 120.0, 96.0)
		var weak := _case(WEAK, "ssrn_sw_weak", dy, 84.0, 60.0)
		for item in [ordinary, boss, weak]:
			_check(int(item.born) >= 1 and int(item.launch_sign) != 0, "natural attack and native sprite: %s" % dy)
		_check(int(ordinary.launch_sign) == -1, "same unmarked values still turn the sprite: %s" % dy)
		var expected := 1 if dy >= 0.0 else -1
		_check(int(boss.launch_sign) == expected and int(weak.launch_sign) == expected, "only the two exact refs keep previous art: %s" % dy)
		_check(ordinary.trace == boss.trace and ordinary.trace == weak.trace, "native aim/path/HP/hit events unchanged: %s" % dy)
		_check(ordinary.centres == boss.centres and ordinary.centres == weak.centres, "mirror leaves the native sprite centres unchanged: %s" % dy)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CHIP))
	print("check_issue_2312_ssrhm_mirror: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _case(skill_id: String, part_name: String, dy: float, width: float, height: float) -> Dictionary:
	var first := {"func": "missile", "check": 150, "range": 150, "w": 32, "h": 32,
		"time": 0, "speed": 0, "center": true, "start_degree": 180, "start_degree_type": 4,
		"start_degree_turnunit": true, "slide_speed": 30000, "slide": -400000, "damage": -3,
		"just_next": ["after"]}
	var follow := {"func": "missile", "speed": 5, "time": 30, "range": 200, "w": 32,
		"h": 32, "damage": 0, "str": {"type": "attack", "pct": 100}, "center": true}
	var graph := {"name": "Synthetic body press", "kind": "classic", "entry": part_name,
		"parts": {part_name: first, "after": follow}}
	var resolved := Classic.resolve(graph, skill_id, {skill_id: graph})
	var chip := {"image": CHIP, "w": 80, "h": 64, "draw_w": width, "draw_h": height,
		"foot_x": 40, "foot_y": 62}
	var attacker: Dictionary = data.units.archer.merged({"hp": 30000, "mp": 1000, "atk": 100,
		"magic": 100, "def": 0, "speed": 50, "move": 0, "ranged": true, "chip": chip}, true)
	var defender: Dictionary = data.units.soldier.merged({"hp": 10000000, "atk": 0, "def": 0,
		"speed": 0, "move": 0}, true)
	var stage := {"_owners": ["a", "b"], "_attack_team": 0, "combat": "vt", "squads": [
		{"team": 0, "leader": "caster", "x": 7, "y": 12, "facing": [1, 0] if dy >= 0.0 else [-1, 0],
			"hold": true, "troops": [], "leader_skill": graph, "leader_classic": resolved},
		{"team": 1, "leader": "target", "x": 9.0 if dy >= 0.0 else 5.0, "y": 12.0 + dy,
			"facing": [-1, 0], "hold": true, "troops": []}], "_growth_rules": Growth.rules_with(NO_LEVEL)}
	var map := Map.new()
	map.setup(Map.blank_dict(32, 24), data.terrains, data.rules, data.objects)
	var rules: Dictionary = data.rules.duplicate()
	rules["combat"] = "vt"
	var sim := Sim.new()
	sim.setup(map, stage, {"caster": attacker, "target": defender}, rules, 149, [],
		Fx.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var ts := Tile.new()
	ts.setup(data.tileset)
	var view := View.new()
	root.add_child(view)
	view.setup(sim, ts)
	var trace := []
	var centres := []
	var launch_sign := 0
	var born := -1
	for t in 150:
		sim.step()
		var shots: PackedFloat32Array = sim.native.get_classic_shots()
		trace.append([sim.pos[0], sim.facing[0], sim.hp.duplicate(), shots, sim.native.get_events()])
		if born < 0 and not shots.is_empty():
			born = t
		if born < 0 or t > born + 4:
			continue
		view.advance(0.0)
		var mesh: MultiMesh = view._sprite_mm
		var drawn: PackedInt32Array = view.batcher.update(Rect2(-10000, -10000, 20000, 20000),
			0.0, mesh.get_rid(), view._bar_mm.get_rid())
		RenderingServer.force_sync()
		var buffer := RenderingServer.multimesh_get_buffer(mesh.get_rid())
		for i in mini(drawn[0], buffer.size() / 16):
			var j := i * 16
			if not is_equal_approx(absf(buffer[j]), width):
				continue
			# At this point only the caster has this width. Recover its foot from the
			# signed rectangle and scaled foot; rounding skips Float32 offset noise.
			centres.append(Vector2(buffer[j + 3] + buffer[j] * 0.5,
				buffer[j + 7] + height * 62.0 / 64.0).snapped(Vector2(0.001, 0.001)))
			if t == born:
				launch_sign = int(signf(buffer[j]))
			break
	view.free()
	return {"born": born, "launch_sign": launch_sign, "trace": trace, "centres": centres}
