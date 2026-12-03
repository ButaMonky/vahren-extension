# 発射点を描くための通知が、C++ が実際に弾を出した刻みと一致することを試す。
extends SceneTree

const SIZE := Vector2i(16, 14)
const START := Vector2(3.5, 5.5)
const AIM := Vector2(7.5, 5.5)
const OTHER_CASTER := Vector2(7.5, 9.5)
const MUZZLE := {"bone": "muzzle", "offset_x": 4.5, "offset_y": -2.0}
const VOLLEY := {"windup": 0.2, "shot_count": 3, "shot_interval": 0.4, "recovery": 0.5}
const SKILLS := {
	"homing_shot": {"speed": 2.0, "distance": 12.0},
	"piercing_shot": {"speed": 2.0, "distance": 12.0, "max_hits": 2},
	"ricochet_shot": {"speed": 2.0, "distance": 12.0, "max_bounces": 2},
	"chain_shot": {"speed": 2.0, "distance": 12.0, "hop_range": 3.0, "max_hops": 2},
}

var passed := 0
var failed := 0


func _initialize() -> void:
	if ClassDB.class_has_method("BattleNative", "get_projectile_launches"):
		_check_direct()
		_check_volley()
		_check_interruption()
		_check_clears()
		_check_eligibility()
		_check_order_and_facing()
		_check_physics()
	else:
		_check(false, "実際に発射した弾の通知が読める")
	print("発射点の戦闘通知：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _check_direct() -> void:
	for kind: String in SKILLS:
		var battle := _setup(kind)
		var starts := _first_projectile(battle, kind)
		var actual: PackedFloat32Array = battle.get_projectile_launches()
		var expected := _cue(0, SKILLS.keys().find(kind), START, Vector2.RIGHT)
		_check(starts > 0 and actual == expected and battle.get_projectile_launches() == actual,
			"%s：実際に弾が出た刻みだけ、発射者・弾種・場所・向きが分かる" % kind)
		battle.step()
		_check(battle.get_projectile_launches().is_empty() and _has_bolt(battle, kind),
			"%s：弾が飛び続けても、次の刻みに発射を再通知しない" % kind)


func _check_volley() -> void:
	var battle := _setup("piercing_shot", {"volley": VOLLEY})
	var started := _wait_for_windup(battle)
	var actual := []
	var clean: bool = started > 0 and battle.get_projectile_launches().is_empty()
	for elapsed in range(1, 31):
		battle.step()
		var cue: PackedFloat32Array = battle.get_projectile_launches()
		var born := _born(battle, "piercing_shot")
		if not cue.is_empty():
			actual.append(elapsed)
			clean = clean and cue == _cue(0, 1, START, Vector2.RIGHT) and born
		else:
			clean = clean and not born
	_check(clean and actual == [6, 18, 30],
		"溜めや硬直は発射として扱わず、実際に連射した三発と通知が同じ刻みに出る")


func _check_interruption() -> void:
	var battle := _setup("piercing_shot", {"volley": VOLLEY})
	var started := _wait_for_windup(battle)
	for i in 6:
		battle.step()
	var first: bool = battle.get_projectile_launches() == _cue(0, 1, START, Vector2.RIGHT)
	battle.add_hazard({"shape": "circle", "center": AIM, "radius": 0.1,
		"t0": started + 7, "t1": started + 8, "push": Vector2(0, -90)})
	var quiet := true
	for i in 24:
		battle.step()
		quiet = quiet and battle.get_projectile_launches().is_empty()
	_check(started > 0 and first and quiet and _has_bolt(battle, "piercing_shot"),
		"射程外で残弾を取り消したら発射を知らせず、先に出た弾は飛び続ける")


func _check_clears() -> void:
	var battle := _setup("homing_shot")
	var starts := _first_projectile(battle, "homing_shot")
	var had: bool = not battle.get_projectile_launches().is_empty()
	var map := _ground()
	battle.switch_map(SIZE.x, SIZE.y, map.heights, map.walk, map.cost, map.heights, battle.get_positions())
	_check(starts > 0 and had and battle.get_projectile_launches().is_empty(),
		"地図を切り替えたら前の発射通知をすぐ消す")
	battle = _setup("chain_shot")
	starts = _first_projectile(battle, "chain_shot")
	had = not battle.get_projectile_launches().is_empty()
	battle.begin(4423)
	_check(starts > 0 and had and battle.get_projectile_launches().is_empty(),
		"次の戦闘を始めたら前の発射通知をすぐ消す")


func _check_eligibility() -> void:
	for invalid: Variant in [null, {"bone": "  ", "offset_x": 4.0, "offset_y": 2.0},
			{"bone": "hand", "offset_x": INF, "offset_y": 2.0}, {"bone": "hand", "offset_x": 4.0}]:
		var battle := _setup("homing_shot", {"muzzle": invalid})
		_check(_first_projectile(battle, "homing_shot") > 0 and battle.get_projectile_launches().is_empty(),
			"発射点が未指定または不正な場合は、通常の弾だけを出す")
	var ordinary := _setup("", {"cooldown": 0.0})
	ordinary.step()
	_check(not ordinary.get_events().is_empty() and ordinary.get_projectile_launches().is_empty(),
		"飛び道具の型がない兵の通常の攻撃は発射通知を出さない")


func _check_order_and_facing() -> void:
	var battle := _setup("homing_shot", {"pair": true, "cooldown": 0.0})
	battle.step()
	var expected := _cue(0, 0, START, Vector2.RIGHT)
	expected.append_array(_cue(1, 2, OTHER_CASTER, Vector2.UP))
	_check(battle.get_projectile_launches() == expected,
		"同じ刻みに向きの異なる二人が撃ったとき、発射した順に二件を通知する")


func _check_physics() -> void:
	var plain := _setup("piercing_shot", {"muzzle": null})
	var decorated := _setup("piercing_shot", {"muzzle": {"bone": "arm", "offset_x": 10000.0, "offset_y": -8000.0}})
	var hit := _first_hit(plain)
	_check(not hit.is_empty() and hit == _first_hit(decorated),
		"骨の表示位置を大きくずらしても、弾が当たる刻み・相手・威力は変わらない")


func _first_hit(battle: Object) -> Array:
	for tick in range(1, 121):
		battle.step()
		var marks: PackedFloat32Array = battle.get_events()
		for i in range(0, marks.size(), 5):
			if int(marks[i]) == 0 and int(marks[i + 1]) == 0:
				return [tick, int(marks[i + 2]), marks[i + 4]]
	return []


func _setup(kind: String, options := {}) -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var map := _ground()
	battle.set_map(SIZE.x, SIZE.y, map.heights, map.walk, map.cost, map.heights)
	battle.set_rules({"tick_rate": 30, "damage_random": 0.0})
	var def := {"hp": 100, "atk": 20, "range": 4, "radius": 0.25,
		"cooldown": options.get("cooldown", 1.0), "ranged": true}
	if not kind.is_empty():
		def[kind] = SKILLS[kind]
	var origin: Variant = options.get("muzzle", MUZZLE)
	if origin != null:
		def["projectile_muzzle"] = origin
	if options.has("volley"):
		def["projectile_volley"] = options.volley
	var caster: int = battle.add_unit_type(def)
	var second: int = -1
	if options.get("pair", false):
		var other := def.duplicate(true)
		other.erase(kind)
		other["ricochet_shot"] = SKILLS.ricochet_shot
		second = battle.add_unit_type(other)
	var idle: int = battle.add_unit_type({"hp": 100, "range": 0, "radius": 0.25, "ranged": true})
	battle.begin(9017)
	battle.add_squad(0, caster, START, Vector2.RIGHT)
	if second >= 0:
		battle.add_squad(0, second, OTHER_CASTER, Vector2.LEFT)
	battle.add_squad(1, idle, AIM, Vector2.LEFT)
	if second < 0:
		battle.add_squad(1, idle, Vector2(3.5, 9.5), Vector2.LEFT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	return battle


func _ground() -> Dictionary:
	var heights := PackedInt32Array()
	var walk := PackedByteArray()
	var cost := PackedInt32Array()
	heights.resize(SIZE.x * SIZE.y)
	walk.resize(heights.size())
	cost.resize(heights.size())
	walk.fill(1)
	cost.fill(10)
	return {"heights": heights, "walk": walk, "cost": cost}


func _cue(unit: int, kind: int, at: Vector2, facing: Vector2) -> PackedFloat32Array:
	return PackedFloat32Array([unit, kind, at.x, at.y, facing.x, facing.y])


func _first_projectile(battle: Object, kind: String) -> int:
	for i in range(1, 40):
		battle.step()
		if _born(battle, kind):
			return i
	return 0


func _wait_for_windup(battle: Object) -> int:
	for i in range(1, 40):
		battle.step()
		if not battle.get_projectile_volleys().is_empty():
			return i
	return 0


func _has_bolt(battle: Object, kind: String) -> bool:
	return not battle.call("get_" + kind + "s").is_empty()


func _born(battle: Object, kind: String) -> bool:
	if kind == "homing_shot":
		return battle.get_homing_shots().has(START)
	var data: PackedFloat32Array = battle.call("get_" + kind + "s")
	var stride := 6 if kind == "chain_shot" else 4
	var offset := 2 if kind == "chain_shot" else 0
	for i in range(0, data.size(), stride):
		if Vector2(data[i + offset], data[i + offset + 1]) == START:
			return true
	return false


func _check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + message)
