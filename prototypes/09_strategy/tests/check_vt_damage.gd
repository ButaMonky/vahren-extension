# #1482 段階②a：新方式（"combat": "vt"）のダメージの式（BATTLE-VT-COMBAT.md §3・§3.1・§3.2）。
#   乱数の幅を 1.0 に固定して、威力の元5種＋固定・耐性 0／5／10・最低値・damage_range_adjust・高い所の補正・
#   回復の技の量が期待値どおりか、旧方式は新しい欄があっても今と同じ値かを確かめる。
# 使い方：godot --headless --path . --script res://tests/check_vt_damage.gd
extends SceneTree

const UnitStats := preload("res://scripts/unit_stats.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const SIZE := Vector2i(16, 10)
const ATTACKER := Vector2(4.5, 4.5)
const VT_RULES := {"tick_rate": 30, "damage_random": 0.1, "combat": "vt", "vt": {"damage_min": 1.0, "damage_max": 1.0}}
const OLD_RULES := {"tick_rate": 30, "damage_random": 0.0}
# 攻撃側：attack 30・magic 20・dext 10。守り側：defense 8・magdef 4。
const STATS := {"atk": 30, "magic": 20, "dext": 10}
const GUARD := {"def": 8, "magdef": 4}

var passed := 0
var failed := 0
var attr := {}


func _initialize() -> void:
	if not ClassDB.class_has_method("BattleNative", "set_unit_type_vt"):
		_check(false, "C++ の部品が新方式の欄を受け付ける")
	else:
		attr = UnitStats.attribute_index(UnitStats.load_attributes())
		_check_data()
		_check_kinds()
		_check_consti()
		_check_fixed_and_minimum()
		_check_range_adjust()
		_check_high_ground()
		_check_heal()
		_check_old_mode()
		_check_battle_sim()
	print("新方式のダメージの式　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 属性の一覧と、威力の元・耐性の読み方（GDScript 側）。
func _check_data() -> void:
	_check(attr.get("fire") == attr.get("火") and attr.get("fire") is int and attr.has("城壁") and attr.has("毒")
		and attr.has("cold"), "属性の一覧を ID と表示名の両方で番号にする（原作の属性・状態異常・effects の resist）")
	_check(UnitStats.parse_str({"type": "magic", "pct": 150}) == {"type": 1, "pct": 150.0}
		and UnitStats.parse_str("attack_dext*80") == {"type": 3, "pct": 80.0}
		and UnitStats.parse_str("fixed") == {"type": 5, "pct": 100.0}
		and UnitStats.parse_str({"type": "attack_magic", "pct": 100, "ratio": 70}) == {"type": 2, "pct": 100.0, "ratio": 70.0}
		and UnitStats.parse_str("sword*10").is_empty() and UnitStats.parse_str(null).is_empty(),
		"威力の元を辞書でも「種類*%」の文字でも読み、知らない種類は書いていない扱い")
	var native := UnitStats.vt_native({"magic": 20, "magdef": 4, "dext": 10, "consti": {"火": 0, "water": 10, "毒": 12},
		"str": "magic*50", "attr": "火", "damage_range_adjust": 2}, attr)
	var consti: PackedInt32Array = native.consti
	_check(native.magic == 20.0 and native.magdef == 4.0 and native.dext == 10.0 and native.str_type == 1
		and native.str_pct == 50.0 and native.attr == attr.fire and native.range_adjust == 2.0
		and consti.size() == attr.values().max() + 1 and consti[attr.fire] == 0 and consti[attr.water] == 10
		and consti[attr.poison] == 10 and consti[attr.wind] == 5, "能力・耐性の表（無い属性は5、0〜10に収める）・技の欄を C++ 用に並べる")
	var plain := UnitStats.vt_native({"atk": 5}, attr)
	_check(plain.str_type == UnitStats.STR_NONE and plain.attr == -1 and plain.str_ratio == -1.0,
		"str・attr が無ければ書いていない扱い（新方式では attack×100%・属性なし）")
	var unit := {"atk": 5, "str": "magic*50", "attr": "火"}
	var skilled := UnitStats.with_skill_damage(unit, {"kind": "homing_shot", "str": {"type": "attack", "pct": 120}})
	_check(skilled.str == {"type": "attack", "pct": 120} and not skilled.has("attr") and unit.attr == "火",
		"技を当てた型は技の威力の元・属性を使い、兵種の辞書は書き換えない")


# 威力の元5種（乱数 1.0 固定、耐性5 = 等倍）。
func _check_kinds() -> void:
	_check(_hit({"str": "attack"}) == 22.0, "attack：30 − 8 = 22")
	_check(_hit({}) == 22.0, "str を書かない技は attack×100%")
	_check(_hit({"str": "magic*150"}) == 26.0, "magic：20×150% − 4 = 26")
	_check(_hit({"str": "attack_magic"}) == 44.0, "attack_magic：(30＋20) − (8＋4)÷2 = 44")
	_check(_hit({"str": "attack_magic", "str_ratio": 70}) == 20.0, "attack_magic の割合 70%：round(27) − round(6.8) = 20")
	_check(_hit({"str": "attack_dext"}) == 32.0, "attack_dext：(30＋10) − 8 = 32")
	_check(_hit({"str": "magic_dext*50"}) == 11.0, "magic_dext：(20＋10)×50% − 4 = 11")
	_check(_hit({"str": "attack*0"}) == 0.0, "str 0 はダメージ 0（最低値なし）")


# 耐性の段階：0 は致死、5 は等倍、10 は 0、3 は 1.5 倍。属性なしの技は 5 として扱う。
func _check_consti() -> void:
	_check(_hit({"attr": "火"}, {"consti": {"火": 0}}) == 1000000.0, "耐性0：致死（lethal_damage）")
	_check(_hit({"attr": "火"}, {"consti": {"火": 5}}) == 22.0, "耐性5：等倍")
	_check(_hit({"attr": "火"}, {"consti": {"火": 10}}) == 0.0, "耐性10：0（最低値を適用しない）")
	_check(_hit({"attr": "fire"}, {"consti": {"火": 3}}) == 37.0, "耐性3：round(30×1.5) − 8 = 37（ID と表示名は同じ属性）")
	_check(_hit({}, {"consti": {"火": 0}}) == 22.0, "属性なしの技は耐性5として扱う")
	_check(_hit({"attr": "火"}, {"consti": {"火": 0}}, {"lethal_damage": 777}) == 777.0, "致死の量は rules.vt.lethal_damage")
	_check(_hit({"attr": "火"}, {"consti": {"火": 3}}, {"consti_rate": [0, 2.5, 2.0, 2.0]}) == 52.0, "倍率の表は rules.vt.consti_rate で変えられる")


# 固定と最低値。
func _check_fixed_and_minimum() -> void:
	_check(_hit({"str": "fixed*37"}, {"def": 100}) == 37.0, "固定：round(倍率×100)、守りを引かない")
	_check(_hit({"str": "fixed*37", "attr": "火"}, {"consti": {"火": 2}}) == 74.0, "固定にも耐性の倍率が掛かる")
	_check(_hit({"str": "fixed*0"}) == 0.0, "固定 0 は 0")
	_check(_hit({}, {"def": 100}) == 1.0, "守りが上回っても最低 btl_min_damage（既定1）")
	_check(_hit({}, {"def": 100}, {"btl_min_damage": 3}) == 3.0, "最低値は rules.vt.btl_min_damage")


# damage_range_adjust：射程 4・adjust 2・体の間 3 → (4 − 3) ÷ (4 − 2) = 0.5。
func _check_range_adjust() -> void:
	var far := {"range": 4.0, "ranged": true}
	_check(_hit(far.merged({"damage_range_adjust": 2}), {}, {}, 3.5) == 11.0, "遠い相手ほど弱まる：22×0.5 = 11")
	_check(_hit(far.merged({"damage_range_adjust": 2}), {}, {}, 2.0) == 22.0, "adjust より近ければ弱まらない")
	_check(_hit(far, {}, {}, 3.5) == 22.0, "damage_range_adjust 0 は使わない")


# 高い所の補正は原作の式の後に掛ける：段差 6（歩いて登れる上限、崖の上からは狙わない）→ 22×(1＋0.012×6)。
func _check_high_ground() -> void:
	var rules := {"high_ground_damage_per_step": 0.012, "high_ground_damage_max_steps": 25, "melee_max_height_diff": 16}
	var value := _hit({}, {}, {}, 1.0, 6, rules)
	_check(is_equal_approx(value, 22.0 * 1.072), "高い所の補正：22×1.072（%s）" % value)
	var minimum := _hit({}, {"def": 100}, {}, 1.0, 6, rules)
	_check(is_equal_approx(minimum, 1.072), "最低値の後に高い所の補正（%s）" % minimum)
	_check(_hit({"attr": "火"}, {"consti": {"火": 10}}, {}, 1.0, 6, rules) == 0.0, "無効（耐性10）は高い所でも 0")


# 回復の技：str があれば A×pct÷100、無ければ今の amount。
func _check_heal() -> void:
	_check(_heal({"str": "magic*50"}) == 10.0, "回復の技：magic 20×50% = 10")
	_check(_heal({}) == 20.0, "str の無い回復の技は今の amount")
	_check(_heal({"str": "magic*50"}, false) == 20.0, "旧方式の回復は str があっても今の amount")


# 旧方式：新しい欄・表があっても式も乱数も今と同じ。
func _check_old_mode() -> void:
	_check(_hit({"str": "magic*150", "attr": "火"}, {"consti": {"火": 0}}, {}, 1.0, 0, OLD_RULES, false) == 22.0,
		"旧方式は新しい欄を使わず今の式（30 − 8）")
	var plain := _trace(false, false)
	_check(plain == _trace(true, false) and plain == _trace(true, true),
		"旧方式は新しい欄・rules.vt の表を渡しても体力と照合値が同じ")
	_check(plain != _trace(true, true, true), "新方式に切り替えると結果が変わる（試験の確認）")


# 戦闘全体（battle_sim）：作品の combat と兵種の attr・consti（表示名）が C++ まで届く。
func _check_battle_sim() -> void:
	var data: Dictionary = Loader.load_all()
	var immune := _sim_damage(data, {"火": 10}, true)
	var normal := _sim_damage(data, {"火": 5}, true)
	var old_immune := _sim_damage(data, {"火": 10}, false)
	_check(immune == 0.0 and normal > 0.0 and old_immune > 0.0,
		"新方式の戦闘は耐性10の属性で傷つかず、耐性5や旧方式では傷つく（%s / %s / %s）" % [immune, normal, old_immune])
	_check_checkpoint(data)


# 新方式の戦闘を途中保存して別の戦闘へ読み戻しても、新方式の式のまま続く（表・欄は保存に入らず登録し直した値）。
func _check_checkpoint(data: Dictionary) -> void:
	var original := _sim_fixture(data, {"火": 3}, true)
	var restored := _sim_fixture(data, {"火": 3}, true)
	if not _check(original.prepare_checkpoint() and restored.prepare_checkpoint(), "新方式の戦闘も途中保存の準備ができる"):
		return
	original.order_attack(original.stage_squad_ids[0], original.stage_squad_ids[1])
	for i in 100:
		original.step()
	var bytes: PackedByteArray = original.capture_checkpoint()
	if not _check(restored.restore_checkpoint(bytes), "新方式の戦闘の途中保存を読み戻せる（%s）" % restored.checkpoint_problem):
		return
	for i in 120:
		original.step()
		restored.step()
	_check(original.hp == restored.hp and original.checksum() == restored.checksum(),
		"読み戻した後も同じ新方式のダメージで続く")


func _sim_damage(data: Dictionary, consti: Dictionary, vt: bool) -> float:
	var sim := _sim_fixture(data, consti, vt)
	var enemy: int = sim.squad_leader[sim.stage_squad_ids[1]]
	var start: float = sim.hp[enemy]
	sim.order_attack(sim.stage_squad_ids[0], sim.stage_squad_ids[1])
	for i in 150:
		sim.step()
	return start - float(sim.hp[enemy])


func _sim_fixture(data: Dictionary, consti: Dictionary, vt: bool) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["soldier"]["attr"] = "火"
	units["vt_dummy"] = data.units.soldier.merged({"name": "的", "hp": 5000, "consti": consti}, true)
	if vt:
		# 段階②b から新方式の speed は行動の速さ（原作の値の大きさ）。歩く速さは move に移す。
		units["soldier"].merge({"speed": 100, "move": data.units.soldier.speed, "movetype": data.units.soldier.move}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var stage := {"_owners": ["captain", "enemy"], "squads": [
		{"team": 0, "leader": "soldier", "x": 5.5, "y": 5.5, "facing": [1, 0], "troops": [{"type": "soldier", "count": 2}]},
		{"team": 1, "leader": "vt_dummy", "x": 12.0, "y": 5.5, "facing": [-1, 0], "hold": true, "troops": []}]}
	if vt:
		stage["combat"] = "vt"
	var sim := Sim.new()
	sim.setup(map, stage, units, data.rules, 41, [], data.effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


# 攻撃側の最初の命中の量を返す（動かない2人。命中が無ければ -1）。
func _hit(skill: Dictionary, guard := {}, vt_table := {}, distance := 1.0, height := 0, extra_rules := {}, vt := true) -> float:
	var attacker := {"hp": 100, "range": 1.0, "radius": 0.25, "cooldown": 1.0, "speed": 0.0}
	attacker.merge(STATS, true)
	attacker.merge(skill, true)
	var target := {"hp": 5000000, "atk": 0, "range": 0.0, "radius": 0.25, "speed": 0.0}
	target.merge(GUARD, true)
	target.merge(guard, true)
	var rules: Dictionary = (VT_RULES if vt else OLD_RULES).duplicate(true)
	rules.merge(extra_rules, true)
	if vt:
		(rules.vt as Dictionary).merge(vt_table, true)
	var battle := _battle(rules, height)
	var a: int = battle.add_unit_type(attacker)
	var b: int = battle.add_unit_type(target)
	battle.set_unit_type_vt(a, UnitStats.vt_native(attacker, attr))
	battle.set_unit_type_vt(b, UnitStats.vt_native(target, attr))
	battle.begin(8101)
	battle.add_squad(0, a, ATTACKER, Vector2.RIGHT)
	battle.add_squad(1, b, ATTACKER + Vector2(distance, 0), Vector2.LEFT)
	battle.finish_setup()
	for i in 90:
		battle.step()
		var events: PackedFloat32Array = battle.get_events()
		for k in range(0, events.size(), 5):
			if int(events[k]) == 0 and int(events[k + 1]) == 0 and int(events[k + 2]) == 1:
				return events[k + 4]
	return -1.0


# 回復の技の量（回復役・傷ついた味方・遠くの敵）。
func _heal(skill: Dictionary, vt := true) -> float:
	var caster := {"hp": 100, "atk": 35, "magic": 20, "range": 3.0, "radius": 0.25, "cooldown": 1.0, "ranged": true,
		"speed": 0.0, "ally_heal": {"amount": 20}}
	caster.merge(skill, true)
	var idle := {"hp": 100, "range": 0.0, "radius": 0.25, "ranged": true, "speed": 0.0}
	var battle := _battle(VT_RULES if vt else OLD_RULES)
	var c: int = battle.add_unit_type(caster)
	var i: int = battle.add_unit_type(idle)
	battle.set_unit_type_vt(c, UnitStats.vt_native(caster, attr))
	battle.set_unit_type_vt(i, UnitStats.vt_native(idle, attr))
	battle.begin(7501)
	battle.add_squad(0, c, ATTACKER, Vector2.RIGHT)
	battle.add_squad(0, i, ATTACKER + Vector2(1.25, 0), Vector2.RIGHT)
	battle.add_squad(1, i, Vector2(14.5, 8.5), Vector2.LEFT)
	battle.finish_setup()
	battle.add_hazard({"shape": "circle", "center": ATTACKER + Vector2(1.25, 0), "radius": 0.1, "t0": 5, "t1": 6, "dps": 50.0 * 30.0})
	for k in 90:
		battle.step()
		var raw: PackedFloat32Array = battle.get_heal_events()
		if not raw.is_empty():
			return snappedf(raw[2], 0.0001)
	return -1.0


# 旧方式の照合：殴り合う2人を 120 刻み。with_vt で新しい欄を渡し、with_table で rules.vt の表を置く。
func _trace(with_vt: bool, with_table: bool, switch_vt := false) -> Array:
	var rules := {"tick_rate": 30, "damage_random": 0.1}
	if with_table:
		rules["vt"] = {"damage_min": 1.0, "damage_max": 1.0, "lethal_damage": 5, "btl_min_damage": 9}
	if switch_vt:
		rules["combat"] = "vt"
	var battle := _battle(rules)
	var fighter := {"hp": 300, "atk": 30, "def": 8, "range": 1.0, "radius": 0.25, "cooldown": 0.5, "speed": 0.0,
		"magic": 50, "str": "magic*200", "attr": "火", "consti": {"火": 1}}
	var t: int = battle.add_unit_type(fighter)
	if with_vt:
		battle.set_unit_type_vt(t, UnitStats.vt_native(fighter, attr))
	battle.begin(4242)
	battle.add_squad(0, t, ATTACKER, Vector2.RIGHT)
	battle.add_squad(1, t, ATTACKER + Vector2(1.0, 0), Vector2.LEFT)
	battle.finish_setup()
	for i in 120:
		battle.step()
	return [battle.get_hp(), battle.checksum()]


func _battle(rules: Dictionary, height := 0) -> Object:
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
	heights[int(ATTACKER.y) * SIZE.x + int(ATTACKER.x)] = height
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
