extends SceneTree

const SIZE := Vector2i(16, 14)
const CASTER := Vector2(2.5, 5.5)
const AIM := Vector2(6.5, 5.5)
const SKILLS := {
	"homing_shot": {"speed": 120.0, "distance": 12.0},
	"piercing_shot": {"speed": 120.0, "distance": 12.0, "max_hits": 2},
	"area_burst": {"radius": 1.1, "windup": 0.4},
	"fixed_strike": {"radius": 0.35, "duration": 0.8, "hit_start": 0.3, "hit_end": 0.4},
}

var passed := 0
var failed := 0


func _initialize() -> void:
	if ClassDB.class_has_method("BattleNative", "set_unit_type_on_hit_effect"):
		_check_projectile_hit()
		_check_piercing_hits()
		_check_pulses()
		_check_immunity()
		_check_chill()
		_check_miss()
		_check_varied_seeds()
	else:
		_check(false, "兵種に命中時の状態効果を設定できる")
	print("命中時の状態効果：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _check_projectile_hit() -> void:
	var battle := _setup("homing_shot")
	var held := true
	var hit: Array = []
	for i in 330:
		battle.step()
		hit = _hits(battle)
		if not hit.is_empty():
			break
		held = held and battle.get_unit_effects(1).is_empty()
	_check(held and not hit.is_empty() and battle.get_unit_effects(1) == PackedInt32Array([0, 1, 150]),
		"追尾弾の発射や飛行中には付かず、命中直後だけ毒が付く")
	var vanilla := _setup("homing_shot", {"effect": -1})
	_check(not hit.is_empty() and hit == _wait_for_hit(vanilla) and vanilla.get_unit_effects(1).is_empty(),
		"効果なしは従来どおりで、付与の有無で命中時の直接ダメージは変わらない")
	var before: float = battle.get_hp()[1]
	var until_period: int = 30 - (int(battle.get_tick()) % 30)
	for i in until_period:
		battle.step()
	_check(is_equal_approx(battle.get_hp()[1], before - 2.0), "毒は既存の周期に体力を2ずつ減らす")


func _check_piercing_hits() -> void:
	var battle := _setup("piercing_shot")
	_wait_for_hit(battle)
	var hits := []
	if not battle.get_unit_effects(1).is_empty():
		hits.append(1)
	for i in 6:
		battle.step()
		for pair: Array in _hits(battle):
			if not battle.get_unit_effects(pair[0]).is_empty():
				hits.append(pair[0])
	_check(hits == [1, 3] and battle.get_unit_effects(2).is_empty(),
		"貫通弾で別々に命中した敵に一回ずつ付き、隣にいる味方には付かない")


func _check_pulses() -> void:
	var battle := _setup("area_burst", {"pulse": true, "cap": 2})
	var started := _wait_for_launch(battle, &"get_area_bursts")
	var stacks := []
	for i in 30:
		battle.step()
		if not _hits(battle).is_empty():
			var effects: PackedInt32Array = battle.get_unit_effects(1)
			stacks.append(effects[1] if effects.size() == 3 else -1)
	_check(started and stacks == [1, 2, 2] and battle.get_unit_effects(2).is_empty(),
		"連続範囲技は実際に命中した回ごとに付き、既存の重なり上限を守る")


func _check_immunity() -> void:
	var battle := _setup("homing_shot", {"resistance": 1.0})
	_check(not _wait_for_hit(battle).is_empty() and battle.get_unit_effects(1).is_empty(),
		"耐性100%なら命中しても状態効果を受けない")
	battle = _setup("homing_shot", {"resistance": 0.5, "fly": true})
	_wait_for_hit(battle)
	var with_effect: bool = not battle.get_unit_effects(1).is_empty()
	var before: float = battle.get_hp()[1]
	var until_period: int = 30 - (int(battle.get_tick()) % 30)
	for i in until_period:
		battle.step()
	_check(with_effect and is_equal_approx(battle.get_hp()[1], before - 1.0),
		"直接当たった飛行兵にも付き、半分の耐性で毒のダメージも半分になる")
	battle = _setup("homing_shot", {"fixed": true})
	_check(not _wait_for_hit(battle).is_empty() and battle.get_unit_effects(1).is_empty(),
		"攻撃できる敵の建物に命中しても状態効果は付かない")
	battle = _setup("homing_shot", {"target_hp": 1.0})
	_check(not _wait_for_hit(battle).is_empty() and battle.get_hp()[1] == 0 and battle.get_unit_effects(1).is_empty(),
		"致命打で戦闘不能になった敵に状態効果を残さない")


func _check_chill() -> void:
	var battle := _setup("homing_shot", {"effect": 1})
	var landed := _wait_for_hit(battle)
	var present: bool = battle.get_unit_effects(1) == PackedInt32Array([1, 1, 60])
	battle.step()
	var slower := is_equal_approx(battle.get_unit_mods(1)[0], 0.85)
	for i in 59:
		battle.step()
	_check(not landed.is_empty() and present and slower and battle.get_unit_effects(1).is_empty()
		and is_equal_approx(battle.get_unit_mods(1)[0], 1.0), "冷えは既存の倍率を使い、2秒後に戻る")


func _check_miss() -> void:
	var battle := _setup("fixed_strike")
	var started := _wait_for_launch(battle, &"get_fixed_strikes")
	var t: int = int(battle.get_tick()) + 1
	battle.add_hazard({"shape": "circle", "center": AIM, "radius": 0.1, "t0": t, "t1": t + 1,
		"push": Vector2(0, -90)})
	var empty := started
	for i in 28:
		battle.step()
		empty = empty and _hits(battle).is_empty() and battle.get_unit_effects(1).is_empty()
	_check(empty, "始めた槍突きでも、相手が移動して空振りなら状態効果は付かない")


func _check_varied_seeds() -> void:
	var lawful := true
	for seed: int in [3, 21, 8715]:
		var battle := _setup("piercing_shot", {"seed": seed})
		lawful = _wait_for_launch(battle, &"get_piercing_shots") and lawful
		var contacted := {}
		for i in 8:
			battle.step()
			for hit: Array in _hits(battle):
				contacted[hit[0]] = true
				lawful = lawful and hit[0] in [1, 3]
			for id: int in [1, 2, 3]:
				var applied: bool = not battle.get_unit_effects(id).is_empty()
				lawful = lawful and applied == contacted.has(id)
		lawful = lawful and not contacted.is_empty()
	_check(lawful, "開始時の種が異なっても、実際に当たった敵にだけ状態効果が付く")


func _setup(kind: String, options := {}) -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var heights := PackedInt32Array()
	var walk := PackedByteArray()
	var cost := PackedInt32Array()
	heights.resize(SIZE.x * SIZE.y)
	walk.resize(heights.size())
	cost.resize(heights.size())
	walk.fill(1)
	cost.fill(10)
	battle.set_map(SIZE.x, SIZE.y, heights, walk, cost, heights)
	battle.set_rules({"tick_rate": 30, "damage_random": 0.1})
	var caster: int = battle.add_unit_type({"hp": 100, "atk": 12, "range": 4.0, "radius": 0.25,
		"cooldown": 10.0, "ranged": kind != "fixed_strike", kind: SKILLS[kind]})
	var target: int = battle.add_unit_type({"hp": options.get("target_hp", 100), "range": 0,
		"radius": 0.25, "ranged": true, "fly": options.get("fly", false)})
	var idle: int = battle.add_unit_type({"hp": 100, "range": 0, "radius": 0.25, "ranged": true})
	battle.add_effect_def({"stack": "add", "max_stacks": options.get("cap", 10), "duration_sec": 5.0,
		"period_sec": 1.0, "hp_per_period": -2.0, "resist": 0, "fly_immune": true})
	battle.add_effect_def({"stack": "refresh", "duration_sec": 2.0, "speed_mul": 0.85})
	battle.set_unit_type_resist(target, PackedFloat32Array([options.get("resistance", 0.0)]))
	if options.get("pulse", false):
		battle.set_area_burst_repeat(caster, 3, 0.25)
	var effect: int = options.get("effect", 0)
	if effect >= 0:
		var configured: bool = not battle.set_unit_type_on_hit_effect(-1, effect) \
			and not battle.set_unit_type_on_hit_effect(caster, 999) \
			and battle.set_unit_type_on_hit_effect(caster, effect)
		if not configured:
			push_error("有効な状態効果を登録できませんでした。")
	battle.begin(int(options.get("seed", 8715)))
	battle.add_squad(0, caster, CASTER, Vector2.RIGHT)
	battle.add_squad(1, target, AIM, Vector2.LEFT)
	battle.add_squad(0, idle, Vector2(6.5, 6.5), Vector2.LEFT)
	battle.add_squad(1, idle, Vector2(11.5, 5.5), Vector2.LEFT)
	battle.finish_setup()
	if options.get("fixed", false):
		battle.set_unit_flags(1, true, true)
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	return battle


func _wait_for_launch(battle: Object, getter: StringName) -> bool:
	for i in 310:
		battle.step()
		if not battle.call(getter).is_empty():
			return true
	return false


func _wait_for_hit(battle: Object) -> Array:
	for i in 330:
		battle.step()
		var hits := _hits(battle)
		if not hits.is_empty():
			return hits
	return []


func _hits(battle: Object) -> Array:
	var result := []
	var events: PackedFloat32Array = battle.get_events()
	for i in range(0, events.size(), 5):
		if int(events[i]) == 0 and int(events[i + 1]) == 0:
			result.append([int(events[i + 2]), events[i + 4]])
	return result


func _check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + message)
