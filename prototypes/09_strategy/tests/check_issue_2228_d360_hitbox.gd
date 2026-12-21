extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const MARKER := "vt_d360_hitbox"
const Looks := preload("res://scripts/classic_shot_looks.gd")
const Renderer := preload("res://scripts/slope_renderer.gd")
var failed := 0

func _initialize() -> void:
	if not ClassDB.class_exists("BattleNative"):
		print("FAIL: BattleNative missing")
		quit(1)
		return
	_check_marker_scope()
	_trial("opt-in zero", {"vt_d360_hitbox": true, "d360_adj": 0}, 1)
	_trial("opt-in 90", {"vt_d360_hitbox": true}, 2)
	_trial("opt-in -90", {"vt_d360_hitbox": true, "d360_adj": -90}, 2)
	_trial("opt-in +45 NE", {"vt_d360_hitbox": true, "d360_adj": 45}, 4)
	_trial("opt-in -45 SE", {"vt_d360_hitbox": true, "d360_adj": -45}, 8)
	_trial("EX default", {}, 1)
	_trial("explicit off", {"vt_d360_hitbox": false}, 1)
	_trial("short d360", {"vt_d360_hitbox": true, "h": 56}, 0)
	_trial("not d360", {"vt_d360_hitbox": true, "d360": false}, 2)
	quit(0 if failed == 0 else 1)

func _trial(label: String, override: Dictionary, expected: int) -> void:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var heights := PackedInt32Array()
	var walk := PackedByteArray()
	var cost := PackedInt32Array()
	heights.resize(32 * 32)
	walk.resize(heights.size())
	walk.fill(1)
	cost.resize(heights.size())
	cost.fill(10)
	battle.set_map(32, 32, heights, walk, cost, heights)
	battle.set_vt_rules({"combat": "vt", "vt": {"damage_min": 1.0, "damage_max": 1.0}})
	var caster: int = battle.add_unit_type({"hp": 20000, "atk": 100, "def": 0, "speed": 0,
			"range": 10, "ranged": true, "cooldown": 100, "radius": 0.2})
	var target: int = battle.add_unit_type({"hp": 20000, "atk": 0, "def": 0, "speed": 0,
			"range": 0, "cooldown": 100, "radius": 0.2})
	battle.set_unit_type_vt(caster, {"action_speed": 4000})
	battle.set_unit_type_vt(target, {"action_speed": 0})
	var part := {"func": "missile", "w": 24, "h": 196, "d360": true,
			"d360_adj": 90, "bom": true, "hard": 20, "time": 8, "speed": 0, "range": 320,
			"str": {"type": "attack", "pct": 100}}
	part.merge(override, true)
	var data := {"kind": "classic", "name": "test", "entry": "beam", "parts": {"beam": part}}
	var resolved: Dictionary = Classic.resolve(data, "test", {"test": data})
	if resolved.is_empty():
		_fail(label + ": resolver rejected graph")
		return
	var native_part: Dictionary = Classic.native_part(resolved.parts[0], {})
	if native_part.get("d360_adj") != part.d360_adj or native_part.get("vt_d360_hitbox", false) != part.get("vt_d360_hitbox", false):
		_fail(label + ": native_part lost the opt-in or angle")
		return
	var index: int = battle.add_classic_part(native_part)
	var book: int = battle.add_classic_skill(index)
	if index < 0 or book < 0 or not battle.set_unit_type_classic_skill(caster, book, 0, 320):
		_fail(label + ": native registration failed")
		return
	battle.begin(7)
	battle.add_squad(0, caster, Vector2(10.5, 10.5), Vector2.RIGHT)
	battle.add_squad(1, target, Vector2(12.1, 10.5), Vector2.LEFT)
	battle.add_squad(1, target, Vector2(10.5, 8.8), Vector2.DOWN)
	battle.add_squad(1, target, Vector2(11.8, 9.2), Vector2.DOWN)
	battle.add_squad(1, target, Vector2(11.8, 11.8), Vector2.UP)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	battle.step()
	if not battle.has_method("get_classic_hitbox_axes"):
		_fail(label + ": native projected rendering input missing")
	else:
		var axes: Dictionary = battle.get_classic_hitbox_axes()
		var shot_data: PackedFloat32Array = battle.get_classic_shots()
		var effect: bool = part.get("vt_d360_hitbox", false) == true and part.d360 and part.h >= 64 and part.d360_adj != 0
		if effect and shot_data.size() >= Looks.SHOT_STRIDE and axes.has(0):
			var heading := Vector2(shot_data[3], shot_data[4])
			var axis: Vector2 = axes[0]
			var expected_axis := heading.rotated(-deg_to_rad(part.d360_adj))
			if not axis.is_equal_approx(expected_axis):
				_fail(label + ": native exported axis is not the corrected contact direction")
			# Renderer.proj uses distinct x/y scales. The candidate must preserve the projected
			# contact direction instead of rotating the already projected live heading.
			var renderer := Renderer.new()
			var projected := renderer.proj(axis.x, axis.y, 0) - renderer.proj(0, 0, 0)
			var projected_heading := renderer.proj(heading.x, heading.y, 0) - renderer.proj(0, 0, 0)
			var draw_angle := Looks.angle(Looks.style(part), projected_heading, 0.0, projected)
			var draw_axis := Vector2.UP.rotated(draw_angle)
			if not draw_axis.is_equal_approx(projected.normalized()):
				_fail(label + ": rendered axis did not match the projected contact direction")
			print("%s: projection render %.2f, contact %.2f" % [label, rad_to_deg(draw_axis.angle()), rad_to_deg(projected.angle())])
		elif effect or not axes.is_empty():
			_fail(label + ": sparse rendering input presence did not match opt-in bounds")
	var hp: PackedFloat32Array = battle.get_hp()
	var east := 20000.0 - hp[1]
	var north := 20000.0 - hp[2]
	var ne := 20000.0 - hp[3]
	var se := 20000.0 - hp[4]
	var mask := (1 if east > 0.0 else 0) | (2 if north > 0.0 else 0) | (4 if ne > 0.0 else 0) | (8 if se > 0.0 else 0)
	print("%s: HP deltas E %.2f N %.2f NE %.2f SE %.2f (mask %d)" % [label, east, north, ne, se, mask])
	if mask != expected:
		_fail(label + ": HP did not match the directional control")
	for delta: float in [east, north, ne, se]:
		if delta > 0.0 and not is_equal_approx(delta, 100.0):
			_fail(label + ": damage magnitude changed")


func _fail(reason: String) -> void:
	failed += 1
	print("FAIL: " + reason)


func _check_marker_scope() -> void:
	var parts := {
		"root": {"func":"missile", "next3":["effect","hit_a","control#hit_a","hit_b","image_only"]},
		"effect": {"func":"none", "w":10, "h":196, "d360":true, "d360_adj":90, "image":"fixture.png", MARKER:true},
		"hit_a": {"func":"none", "w":24, "h":196, "d360":true, "d360_adj":90, "bom":true, MARKER:true},
		"hit_b": {"func":"none", "w":24, "h":196, "d360":true, "d360_adj":90, "bom":true, MARKER:true},
		"image_only": {"func":"none", "w":24, "h":214, "d360":true, "d360_adj":180, "image":"other.png"},
	}
	var unrelated := {"func":"none", "w":24, "h":196, "d360":true, "d360_adj":90}
	var fixture := {"kind":"classic","name":"Fixture","entry":"root","parts":parts}
	var control := {"kind":"classic","name":"Control","entry":"hit_a","parts":{"hit_a":unrelated}}
	var resolved := Classic.resolve(fixture, "fixture", {"fixture":fixture, "control":control})
	var expected := ["fixture#root","fixture#effect","fixture#hit_a","control#hit_a","fixture#hit_b","fixture#image_only"]
	var has_marker := [false,true,true,false,true,false]
	if resolved.is_empty() or resolved.names != expected or resolved.parts.size() != expected.size() or resolved.next.size() != 1 or resolved.next[0][2] != [1,2,3,4,5]:
		_fail("2228 marker reference order: %s" % [resolved.get("names", [])])
		return
	var raw_count := 0
	var native_count := 0
	for i in expected.size():
		var raw: Dictionary = resolved.parts[i]
		var native := Classic.native_part(raw, {})
		if raw.has(MARKER) != has_marker[i] or raw.get(MARKER, false) != has_marker[i]:
			_fail("2228 resolved marker mismatch: " + expected[i])
			return
		if native.has(MARKER) != has_marker[i] or native.get(MARKER, false) != has_marker[i]:
			_fail("2228 native marker mismatch: " + expected[i])
			return
		raw_count += int(raw.has(MARKER))
		native_count += int(native.has(MARKER))
	var ok := raw_count == 3 and native_count == 3 and not unrelated.has(MARKER)
	print("2228 marker scope ", "PASS" if ok else "FAIL", " raw=", raw_count, " native=", native_count)
	if not ok:
		_fail("2228 marker count did not match")
