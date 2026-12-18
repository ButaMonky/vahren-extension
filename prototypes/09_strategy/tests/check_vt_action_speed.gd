# #1482 段階②b：新方式（"combat": "vt"）の行動の速さと歩く速さ（BATTLE-VT-COMBAT.md §2・§3.3）。
#   行動のゲージ2本（speed×(100÷tick_rate) を毎刻み足す、境目 rules.vt.action_border）で技の間隔が決まること、
#   技の cooldown を使わないこと、移動の命令で歩いている間は技を始めないこと、歩く速さに rules.vt.move_scale が
#   掛かること、新方式の途中保存でゲージが戻ること、旧方式は照合値・途中保存の中身が今と同じことを確かめる。
# 使い方：godot --headless --path . --script res://tests/check_vt_action_speed.gd
extends SceneTree

const UnitStats := preload("res://scripts/unit_stats.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const SIZE := Vector2i(20, 14)
const ATTACKER := Vector2(4.5, 4.5)
const VT_RULES := {"tick_rate": 30, "damage_random": 0.1, "combat": "vt", "vt": {"damage_min": 1.0, "damage_max": 1.0}}
const OLD_RULES := {"tick_rate": 30, "damage_random": 0.1}
# 旧方式の照合値：段階②a の C++（この変更の前の bin/libbattle）で _old_trace を回した値。
#   [体力, 照合値, 途中保存の版, 途中保存の中身の md5]。変わってよいのは仕様書に「変わる」と書いたときだけ。
const OLD_EXPECTED := {
	"fight": ["[77.2238235473633, 97.0243148803711]", "tick=150 winner=-1 hash=e867828f6d587cda", 1, "35344351d6cbe2c8fbf073c333dad68c"],
	"walk": ["[300.0, 300.0]", "tick=150 winner=-1 hash=cef97957bd4af71a", 1, "2fb026b0d23696ed524beca7ed2f25c5"],
}

var passed := 0
var failed := 0
var attr := {}


func _initialize() -> void:
	if not ClassDB.class_has_method("BattleNative", "get_vt_gauges"):
		_check(false, "C++ の部品が行動のゲージを持つ")
	else:
		attr = UnitStats.attribute_index(UnitStats.load_attributes())
		_check_data()
		_check_interval()
		_check_walking()
		_check_move_scale()
		_check_checkpoint()
		_check_old_mode()
		_check_battle_sim()
	print("新方式の行動の速さと歩く速さ　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# GDScript 側：作品の speed（行動の速さ）が C++ へ渡る。書いていなければ -1（今の cooldown と同じ間隔）。
func _check_data() -> void:
	var unit := UnitStats.unit_def({"hp": 60, "attack": 14, "speed": 150, "move": 2.0}, true)
	_check(UnitStats.vt_native(unit, attr).action_speed == 150.0 and unit.speed == 2.0,
		"新方式の兵種の speed 150 は行動の速さとして C++ へ、move 2.0 は歩く速さ")
	_check(UnitStats.vt_native(UnitStats.unit_def({"hp": 60, "attack": 14}, true), attr).action_speed == -1.0,
		"speed を書かない兵種は -1（今の cooldown と同じ間隔）")


# 技の間隔：speed 100 で 0.4 秒（30刻み/秒で 12 刻み）、200 でその半分。cooldown は使わない。
func _check_interval() -> void:
	# 初期の1回と、ゲージに加算できないため再発しないことを区別する。
	_check(_hits(0.0, 1.0) == 1, "素早さ0でも開始時は1回、消費後は増えない")
	var slow := _hits(100.0, 1.0)
	var fast := _hits(200.0, 1.0)
	_check(slow >= 22 and slow <= 27, "speed 100 は 0.4 秒ごと：300 刻みでおよそ 25 回（%d 回）" % slow)
	var ratio := float(fast) / maxf(1.0, float(slow))
	_check(ratio >= 1.8 and ratio <= 2.2, "speed 200 は攻撃の回数がおよそ 2 倍（%d / %d 回）" % [fast, slow])
	_check(_hits(100.0, 5.0) == slow, "新方式では技の cooldown を使わない（cooldown 5 秒でも同じ回数）")
	var default_hits := _hits(-1.0, 0.5)
	_check(default_hits >= 18 and default_hits <= 21, "speed を書かなければ今の cooldown（0.5 秒）と同じ間隔（%d 回）" % default_hits)
	var border := _hits(100.0, 1.0, {"action_border": 2000})
	_check(float(border) / float(slow) >= 1.8, "境目 rules.vt.action_border を半分にすると回数がおよそ 2 倍（%d 回）" % border)


# 移動の命令で歩いている間は、隣に敵がいても技を始めない。止まった後は狙って撃つ。旧方式は今どおり撃つ。
func _check_walking() -> void:
	var walked := _walk(true, 60)
	_check(walked.hits == 0 and walked.moved > 1.0,
		"新方式：歩いている間は撃たない（60 刻みで %d 回、%.2f マス歩いた）" % [walked.hits, walked.moved])
	var later := _walk(true, 400)
	_check(later.hits > 0, "新方式：着いて止まった後は敵を狙って撃つ（400 刻みで %d 回）" % later.hits)
	var old := _walk(false, 60)
	_check(old.hits > 0, "旧方式：移動の命令中でも隣の敵を撃つ（今どおり、%d 回）" % old.hits)


# 歩く速さ：新方式では move（C++ の速さ）に rules.vt.move_scale を掛ける。speed（行動の速さ）は入らない。
func _check_move_scale() -> void:
	var base: float = _walk(true, 30).moved
	var doubled: float = _walk(true, 30, {"move_scale": 2.0}).moved
	var quick: float = _walk(true, 30, {}, 400.0).moved
	_check(base > 0.5 and absf(doubled - base * 2.0) < 0.05, "move_scale 2 で歩く距離が 2 倍（%.3f / %.3f）" % [doubled, base])
	_check(is_equal_approx(quick, base), "行動の速さは歩く速さに入らない（speed 400 でも %.3f）" % quick)


# 新方式の途中保存：ゲージ2本が保存され、別の戦闘へ読み戻すと同じ値に戻り、同じ戦闘が続く。
func _check_checkpoint() -> void:
	var original := _duel(VT_RULES, 150.0)
	for i in 37:
		original.step()
	var bytes: PackedByteArray = original.capture_checkpoint()
	var gauges: PackedFloat32Array = original.get_vt_gauges()
	# 版30でゲージを書く。段階③で魔力を足して版31になった（ゲージは版30以上で書く）。
	_check(bytes.size() > 8 and bytes.decode_u32(4) >= 30, "新方式の戦闘は途中保存の版 30 以上（ゲージを書く。%d）" % bytes.decode_u32(4))
	var moved := false
	for value in gauges:
		moved = moved or value != 0.0
	_check(moved, "37 刻み後のゲージは 0 でない（%s）" % gauges)
	var restored := _duel(VT_RULES, 150.0)
	if not _check(restored.restore_checkpoint(bytes), "新方式の途中保存を読み戻せる"):
		return
	_check(restored.get_vt_gauges() == gauges, "読み戻すとゲージ2本が同じ値に戻る")
	var same := true
	for i in 120:
		original.step()
		restored.step()
		same = same and original.get_vt_gauges() == restored.get_vt_gauges()
	_check(same and original.get_hp() == restored.get_hp() and original.checksum() == restored.checksum(),
		"読み戻した後も同じ間隔で攻撃が続く（ゲージ・体力・照合値）")


# 旧方式：行動の速さ・新方式の表を渡しても、計算・乱数・途中保存の中身が段階②a と同じ。
func _check_old_mode() -> void:
	for kind: String in OLD_EXPECTED:
		var plain := _old_trace(kind, false)
		var extra := _old_trace(kind, true)
		_check(plain == extra, "旧方式（%s）：行動の速さ・rules.vt の表を渡しても同じ　%s / %s" % [kind, plain, extra])
		_check(plain == OLD_EXPECTED[kind], "旧方式（%s）：照合値・途中保存が段階②a と同じ　%s" % [kind, plain])


# 戦闘全体（battle_sim）：作品の speed が行動の速さとして効く（200 は 100 のおよそ 2 倍のダメージ）。
func _check_battle_sim() -> void:
	var data: Dictionary = Loader.load_all()
	var slow := _sim_damage(data, 100)
	var fast := _sim_damage(data, 200)
	var ratio := fast / maxf(1.0, slow)
	_check(slow > 0.0 and ratio >= 1.6 and ratio <= 2.4,
		"作品の speed 200 の兵は 100 のおよそ 2 倍のダメージを与える（%s / %s）" % [fast, slow])


func _sim_damage(data: Dictionary, speed: int) -> float:
	var units: Dictionary = data.units.duplicate(true)
	var soldier: Dictionary = data.units.soldier
	units["soldier"].merge({"speed": speed, "move": soldier.speed, "movetype": soldier.move}, true)
	units["vt_dummy"] = soldier.merged({"name": "的", "hp": 50000, "atk": 0, "speed": 100, "move": 0.0, "movetype": soldier.move}, true)
	var rules: Dictionary = data.rules.duplicate(true)
	rules["combat"] = "vt"
	rules["vt"] = {"damage_min": 1.0, "damage_max": 1.0}
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, rules, data.objects)
	var stage := {"_owners": ["captain", "enemy"], "squads": [
		{"team": 0, "leader": "soldier", "x": 9.5, "y": 5.5, "facing": [1, 0], "troops": [{"type": "soldier", "count": 2}]},
		{"team": 1, "leader": "vt_dummy", "x": 11.0, "y": 5.5, "facing": [-1, 0], "hold": true, "troops": []}]}
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 41, [], data.effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var enemy: int = sim.squad_leader[sim.stage_squad_ids[1]]
	var start: float = sim.hp[enemy]
	sim.order_attack(sim.stage_squad_ids[0], sim.stage_squad_ids[1])
	for i in 450:
		sim.step()
	return start - float(sim.hp[enemy])


# 動かない2人。攻撃側（行動の速さ action_speed、負 = 書かない）が 300 刻みで当てた回数。
func _hits(action_speed: float, cooldown: float, vt_table := {}) -> int:
	var rules: Dictionary = VT_RULES.duplicate(true)
	(rules.vt as Dictionary).merge(vt_table, true)
	var battle := _battle(rules)
	var attacker := {"hp": 100, "atk": 30, "range": 1.0, "radius": 0.25, "cooldown": cooldown, "speed": 0.0}
	if action_speed >= 0.0:
		attacker[UnitStats.ACTION_SPEED] = action_speed
	var target := {"hp": 5000000, "atk": 0, "range": 0.0, "radius": 0.25, "speed": 0.0, UnitStats.ACTION_SPEED: 0.0}
	var a: int = battle.add_unit_type(attacker)
	var b: int = battle.add_unit_type(target)
	battle.set_unit_type_vt(a, UnitStats.vt_native(attacker, attr))
	battle.set_unit_type_vt(b, UnitStats.vt_native(target, attr))
	battle.begin(9101)
	battle.add_squad(0, a, ATTACKER, Vector2.RIGHT)
	battle.add_squad(1, b, ATTACKER + Vector2(1.0, 0), Vector2.LEFT)
	battle.finish_setup()
	var count := 0
	for i in 300:
		battle.step()
		count += _count_hits(battle.get_events(), 0)
	return count


# 攻撃側（歩く速さ 1.0）の隣に動かない敵。下へ 4 マスの移動を命じ、ticks 刻みで当てた回数と歩いた距離を返す。
func _walk(vt: bool, ticks: int, vt_table := {}, action_speed := 100.0) -> Dictionary:
	var rules: Dictionary = (VT_RULES if vt else OLD_RULES).duplicate(true)
	if vt:
		(rules.vt as Dictionary).merge(vt_table, true)
	var battle := _battle(rules)
	var walker := {"hp": 100, "atk": 30, "range": 1.0, "radius": 0.25, "cooldown": 0.2, "speed": 1.0,
		UnitStats.ACTION_SPEED: action_speed}
	var target := {"hp": 5000000, "atk": 0, "range": 0.0, "radius": 0.25, "speed": 0.0, UnitStats.ACTION_SPEED: 0.0}
	var a: int = battle.add_unit_type(walker)
	var b: int = battle.add_unit_type(target)
	if vt:
		battle.set_unit_type_vt(a, UnitStats.vt_native(walker, attr))
		battle.set_unit_type_vt(b, UnitStats.vt_native(target, attr))
	battle.begin(5303)
	var squad: int = battle.add_squad(0, a, ATTACKER, Vector2.RIGHT)
	battle.add_squad(1, b, ATTACKER + Vector2(1.0, 0), Vector2.LEFT)
	battle.finish_setup()
	battle.order_move(squad, ATTACKER + Vector2(0, 4.0))
	var count := 0
	for i in ticks:
		battle.step()
		count += _count_hits(battle.get_events(), 0)
	var positions: PackedVector2Array = battle.get_positions()
	return {"hits": count, "moved": positions[0].distance_to(ATTACKER)}


# 殴り合う2人（action_speed 150）。
func _duel(rules: Dictionary, action_speed: float) -> Object:
	var battle := _battle(rules)
	var fighter := {"hp": 3000, "atk": 30, "def": 8, "range": 1.0, "radius": 0.25, "cooldown": 0.5, "speed": 1.0,
		UnitStats.ACTION_SPEED: action_speed}
	var t: int = battle.add_unit_type(fighter)
	battle.set_unit_type_vt(t, UnitStats.vt_native(fighter, attr))
	battle.begin(6161)
	battle.add_squad(0, t, ATTACKER, Vector2.RIGHT)
	battle.add_squad(1, t, ATTACKER + Vector2(1.0, 0), Vector2.LEFT)
	battle.finish_setup()
	return battle


# 旧方式の照合：fight = 殴り合う2人 150 刻み、walk = 移動の命令で歩く兵と離れた敵 150 刻み。
#   with_vt で行動の速さの欄と rules.vt の表（境目・換算）を渡す。[体力, 照合値, 途中保存の版, 中身の md5]。
func _old_trace(kind: String, with_vt: bool) -> Array:
	var rules: Dictionary = OLD_RULES.duplicate(true)
	if with_vt:
		rules["vt"] = {"action_border": 1000, "move_scale": 3.0, "action_reset_min": -100}
	var battle := _battle(rules)
	var fighter := {"hp": 300, "atk": 30, "def": 8, "range": 1.0, "radius": 0.25, "cooldown": 0.5, "speed": 1.0,
		UnitStats.ACTION_SPEED: 400.0}
	var t: int = battle.add_unit_type(fighter)
	if with_vt:
		battle.set_unit_type_vt(t, UnitStats.vt_native(fighter, attr))
	battle.begin(4242)
	var squad: int = battle.add_squad(0, t, ATTACKER, Vector2.RIGHT)
	# walk は相手を離して置き、移動の命令で歩く道のりも照合する。
	battle.add_squad(1, t, ATTACKER + (Vector2(8.0, 0) if kind == "walk" else Vector2(1.0, 0)), Vector2.LEFT)
	battle.finish_setup()
	if kind == "walk":
		battle.order_move(squad, ATTACKER + Vector2(3.0, 5.0))
	for i in 150:
		battle.step()
	var bytes: PackedByteArray = battle.capture_checkpoint()
	var hp: PackedFloat32Array = battle.get_hp()
	return [str(hp), battle.checksum(), bytes.decode_u32(4) if bytes.size() > 8 else -1, bytes.hex_encode().md5_text()]


func _count_hits(events: PackedFloat32Array, attacker: int) -> int:
	var count := 0
	for k in range(0, events.size(), 5):
		if int(events[k]) == 0 and int(events[k + 1]) == attacker:
			count += 1
	return count


func _battle(rules: Dictionary) -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var heights := PackedInt32Array()
	var walk := PackedByteArray()
	var costs := PackedInt32Array()
	var effects := PackedInt32Array()
	heights.resize(SIZE.x * SIZE.y)
	walk.resize(heights.size())
	costs.resize(heights.size())
	effects.resize(heights.size())
	walk.fill(1)
	costs.fill(10)
	battle.set_map(SIZE.x, SIZE.y, heights, walk, costs, effects)
	battle.set_rules(rules)
	return battle


func _check(ok: bool, message: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + message)
	return ok
