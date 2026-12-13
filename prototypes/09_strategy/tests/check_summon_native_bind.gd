# 召喚 SA（BATTLE-SUMMON-SKILLS.md §7・§12 SA の9、#1717）：C++ の新しい口が Godot から呼べること。
# 発動条件の Callable は7引数なら使い手の番号を受け取り、6引数の今の Callable もそのまま動く。
extends SceneTree

var passed := 0
var failed := 0
var seen_casters: Array[int] = []
var six_calls := 0


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)


func _initialize() -> void:
	if not ClassDB.class_has_method("BattleNative", "summon_units"):
		_check(false, "summon_units を持つライブラリ")
		print("召喚 SA の口 成功 %d、失敗 %d" % [passed, failed])
		quit(1)
		return
	_cast_gate()
	_summon_calls()
	print("召喚 SA の口 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _battle() -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var w := 16
	var h := 16
	var heights := PackedInt32Array()
	heights.resize(w * h)
	var walk := PackedByteArray()
	walk.resize(w * h)
	walk.fill(1)
	var cost := PackedInt32Array()
	cost.resize(w * h)
	cost.fill(10)
	var bits := PackedInt32Array()
	bits.resize(w * h)
	battle.set_map(w, h, heights, walk, cost, bits)
	battle.set_rules({"tick_rate": 30, "damage_random": 0.0})
	return battle


func _cast_gate() -> void:
	for arity in [6, 7]:
		var battle := _battle()
		var striker: int = battle.add_unit_type({"hp": 100, "atk": 5, "range": 1.0, "speed": 0.0, "cooldown": 0.2})
		var idle: int = battle.add_unit_type({"hp": 1000, "speed": 0.0, "range": 0.0})
		battle.begin(5)
		battle.add_squad(0, striker, Vector2(5.5, 5.5), Vector2.RIGHT)
		battle.add_squad(1, idle, Vector2(6.2, 5.5), Vector2.LEFT)
		battle.finish_setup()
		battle.set_auto_team(0, false)
		battle.set_auto_team(1, false)
		var mask := PackedByteArray([1, 0])
		seen_casters.clear()
		six_calls = 0
		var gate := _gate7 if arity == 7 else _gate6
		for i in 30:
			battle.step_author_lua(PackedByteArray(), Callable(), mask, gate)
		if arity == 7:
			_check(not seen_casters.is_empty() and seen_casters.all(func(id: int) -> bool: return id == 0),
				"発動条件：7引数の Callable に使い手の番号が渡る")
		else:
			_check(six_calls > 0, "発動条件：6引数の Callable も今まで通り呼ばれる")
		_check(battle.get_hp()[1] < 1000.0, "発動条件：%d引数で許した攻撃が当たる" % arity)


func _gate6(_type: int, _tick: int, _hp: float, _max_hp: float, _target_hp: Variant, _target_max: Variant) -> bool:
	six_calls += 1
	return true


func _gate7(_type: int, _tick: int, _hp: float, _max_hp: float, _target_hp: Variant, _target_max: Variant,
		caster: int = -1) -> bool:
	seen_casters.append(caster)
	return true


func _summon_calls() -> void:
	var battle := _battle()
	var idle: int = battle.add_unit_type({"hp": 100, "speed": 0.0, "range": 0.0})
	var hidden: int = battle.add_effect_def({"stack": "refresh", "untargetable": true})
	battle.begin(8)
	battle.add_squad(0, idle, Vector2(3.5, 3.5), Vector2.RIGHT)
	battle.add_squad(1, idle, Vector2(12.5, 12.5), Vector2.LEFT)
	battle.finish_setup()
	var result: Dictionary = battle.summon_units(0, PackedInt32Array([idle, idle]), Vector2(8.5, 8.5), false, 2)
	var ids: PackedInt32Array = result.get("units", PackedInt32Array())
	_check(int(result.get("squad", -1)) == 2 and ids.size() == 2, "summon_units：部隊番号と出た番号を返す")
	var bad: Dictionary = battle.summon_units(0, PackedInt32Array([idle]), Vector2(8.5, 8.5), false, 3)
	_check(int(bad.get("squad", 0)) == -1 and PackedInt32Array(bad.get("units", PackedInt32Array([1]))).is_empty(),
		"summon_units：失敗は部隊番号 -1・空の配列")
	_check(battle.set_squad_cpu_always(2, true) and battle.set_squad_leash(2, 0, 4.0) and battle.set_unit_origin(ids[0], 3),
		"cpu_always・leash・origin を付けられる")
	_check(battle.set_effect_def_untargetable(hidden, false) and battle.set_effect_def_untargetable(hidden, true),
		"狙われないの印を付け外しできる")
	var r: int = battle.rng_index(5)
	_check(r >= 0 and r < 5 and battle.rng_index(0) == -1, "rng_index：0〜count-1、count 0 は -1")
	_check(battle.dismiss_unit(ids[1]) and not battle.dismiss_unit(ids[1]), "dismiss_unit：外せて、2回目は false")
