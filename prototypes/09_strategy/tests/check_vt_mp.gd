# #1482 段階③：新方式（"combat": "vt"）の魔力と回復（BATTLE-VT-COMBAT.md §3.2・§4）。
#   技の mp（消費）が足りなければ撃たず待つこと、行動の回ごとに mprec・hprec を足すこと（最大まで）、
#   戦闘開始時の魔力は最大であること、新方式の途中保存（版31）で魔力が戻ること、
#   旧方式は照合値・途中保存の中身が今と同じことを確かめる。
# 使い方：godot --headless --path . --script res://tests/check_vt_mp.gd
extends SceneTree

const UnitStats := preload("res://scripts/unit_stats.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const SIZE := Vector2i(20, 14)
const ATTACKER := Vector2(4.5, 4.5)
const VT_RULES := {"tick_rate": 30, "damage_random": 0.1, "combat": "vt", "vt": {"damage_min": 1.0, "damage_max": 1.0}}
const OLD_RULES := {"tick_rate": 30, "damage_random": 0.1}
# 旧方式の照合値：段階②b の C++（この変更の前の bin/libbattle）で _old_trace を回した値。
#   [体力, 照合値, 途中保存の版, 途中保存の中身の md5]。変わってよいのは仕様書に「変わる」と書いたときだけ。
const OLD_EXPECTED := {
	"fight": ["[77.2238235473633, 97.0243148803711]", "tick=150 winner=-1 hash=e867828f6d587cda", 1, "35344351d6cbe2c8fbf073c333dad68c"],
	"heal": ["[157.273315429688, 219.717529296875]", "tick=150 winner=-1 hash=b86e1e0ac1b40e4d", 1, "acbc3fcd08e9106edaf95713a8654e4e"],
}

var passed := 0
var failed := 0
var attr := {}


func _initialize() -> void:
	if not ClassDB.class_has_method("BattleNative", "get_vt_mp"):
		_check(false, "C++ の部品が魔力を持つ")
	else:
		attr = UnitStats.attribute_index(UnitStats.load_attributes())
		_check_data()
		_check_shortage()
		_check_mp_regen()
		_check_mp_gain()
		_check_hp_regen()
		_check_negative_regen()
		_check_checkpoint()
		_check_old_mode()
		_check_battle_sim()
	print("新方式の魔力と回復　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# GDScript 側：兵種の mp（最大）・hprec・mprec と、技の mp（消費 → skill_mp）が C++ へ渡る。
func _check_data() -> void:
	var unit := UnitStats.unit_def({"hp": 60, "attack": 14, "mp": 40, "hprec": 3, "mprec": 2}, true)
	var native := UnitStats.vt_native(unit, attr)
	_check(native.mp == 40.0 and native.hprec == 3.0 and native.mprec == 2.0 and native.skill_mp == 0.0,
		"兵種の mp 40・hprec 3・mprec 2 が C++ へ渡り、技の消費は 0（%s）" % native)
	var skilled := UnitStats.with_skill_damage(unit, {"kind": "homing_shot", "mp": 15})
	_check(skilled.mp == 40 and UnitStats.vt_native(skilled, attr).skill_mp == 15.0,
		"技の mp 15 は消費（skill_mp）として型へ写り、兵種の mp（最大 40）は変わらない")
	var free := UnitStats.with_skill_damage(skilled, {"kind": "homing_shot", "mp": -1})
	_check(UnitStats.vt_native(free, attr).skill_mp == -1.0, "技の mp -1 はそのまま渡る（C++ で使うと MP が 1 増える、#2092）")
	_check(not UnitStats.with_skill_damage(skilled, {"kind": "homing_shot"}).has(UnitStats.SKILL_MP),
		"mp を書かない技を当てると、前の技の消費は残らない")


# 魔力が足りなければ撃たない。ゲージ2も使わず待つ。足りる分だけ撃って止まる。
func _check_shortage() -> void:
	var none := _shooter(10.0, 30.0, 0.0, 300)
	_check(none.hits == 0 and is_equal_approx(none.mp, 10.0), "魔力 10 で消費 30 の技は撃たない（%d 回、魔力 %s）" % [none.hits, none.mp])
	_check(none.gauge >= 3999.0, "撃てない間、技のゲージ2は使わず境目で待つ（%s）" % none.gauge)
	var three := _shooter(30.0, 10.0, 0.0, 300)
	_check(three.hits == 3 and is_zero_approx(three.mp), "魔力 30・消費 10 は 3 回撃って止まる（%d 回、魔力 %s）" % [three.hits, three.mp])
	var free := _shooter(0.0, 0.0, 0.0, 300)
	_check(free.hits >= 22, "消費 0 の技は魔力 0 でもいつでも撃てる（%d 回）" % free.hits)


# mprec：行動の回ごとに魔力を足し、たまったらまた撃つ。最大を超えない。
func _check_mp_regen() -> void:
	var regen := _shooter(30.0, 30.0, 5.0, 300)
	# speed 100 で行動の回はおよそ 0.4 秒ごと。30 たまるのに 6 回 ≒ 2.4 秒 → 300 刻み（10 秒）で 1＋およそ 4 回。
	_check(regen.hits >= 3 and regen.hits <= 6, "mprec 5 で魔力がたまり、また撃てる（%d 回）" % regen.hits)
	var full := _shooter(30.0, 0.0, 50.0, 90)
	_check(is_equal_approx(full.mp, 30.0) and is_equal_approx(full.max, 30.0),
		"魔力は最大（30）を超えない（mprec 50 で %s / %s）" % [full.mp, full.max])
	var start := _shooter(25.0, 0.0, 0.0, 0)
	_check(is_equal_approx(start.mp, 25.0), "戦闘開始時の魔力は最大（%s）" % start.mp)


# 技の mp が負（#2092）：使うと MP が増え、最大を超えて貯まる（原作 MP −= mp）。最大 0 でも撃てる。
func _check_mp_gain() -> void:
	var gain := _shooter(0.0, -100.0, 0.0, 300)
	_check(gain.hits >= 22, "mp -100 の技は MP 0 でもいつでも撃てる（%d 回）" % gain.hits)
	_check(is_equal_approx(gain.mp, 100.0 * gain.hits) and is_zero_approx(gain.max),
		"撃つたびに MP が 100 増え、最大 0 を超えて貯まる（%d 回で %s / %s）" % [gain.hits, gain.mp, gain.max])
	var regen := _shooter(30.0, -100.0, 50.0, 90)
	_check(regen.mp > 30.0, "自然回復は最大を超えた MP を最大まで減らさない（%s / %s）" % [regen.mp, regen.max])


# hprec：行動の回ごとに体力を足す（最大まで）。倒れた兵・建物は回復しない。
func _check_hp_regen() -> void:
	var battle := _battle(VT_RULES)
	var body := {"hp": 200, "atk": 0, "range": 0.0, "radius": 0.25, "speed": 0.0, UnitStats.ACTION_SPEED: 100.0,
		"hprec": 7}
	var big := body.merged({"hprec": 1000}, true)
	var a: int = battle.add_unit_type(body)
	var b: int = battle.add_unit_type(big)
	battle.set_unit_type_vt(a, UnitStats.vt_native(body, attr))
	battle.set_unit_type_vt(b, UnitStats.vt_native(big, attr))
	battle.begin(7171)
	battle.add_squad(0, a, ATTACKER, Vector2.RIGHT)
	battle.add_squad(1, b, ATTACKER + Vector2(9.0, 0), Vector2.LEFT)
	battle.finish_setup()
	battle.adjust_unit_hp(0, -100.0)
	battle.adjust_unit_hp(1, -100.0)
	var low: float = battle.get_hp()[0]
	for i in 60:
		battle.step()
	var hp: PackedFloat32Array = battle.get_hp()
	var gained := hp[0] - low
	# 60 刻み（2 秒）で行動の回はおよそ 5 回（0.4 秒ごと）。足す量は 7 の倍数。
	_check(gained >= 28.0 and gained <= 42.0 and is_zero_approx(fmod(gained, 7.0)),
		"hprec 7 で行動の回ごとに 7 ずつ回復（2 秒で +%s）" % gained)
	_check(is_equal_approx(hp[1], 200.0), "体力は最大（200）を超えない（hprec 1000 で %s）" % hp[1])
	var old := _battle(OLD_RULES)
	var oa: int = old.add_unit_type(body)
	old.set_unit_type_vt(oa, UnitStats.vt_native(body, attr))
	old.begin(7171)
	old.add_squad(0, oa, ATTACKER, Vector2.RIGHT)
	old.finish_setup()
	old.adjust_unit_hp(0, -100.0)
	for i in 60:
		old.step()
	_check(is_equal_approx(old.get_hp()[0], 100.0), "旧方式は hprec を書いても回復しない（%s）" % old.get_hp()[0])


# 負の hprec・mprec（#2108、原作 0x57DF90）：行動の回ごとに減り、体力が 0 以下で倒れる。魔力は 0 で止まる。
func _check_negative_regen() -> void:
	var native := UnitStats.vt_native(UnitStats.unit_def({"hp": 60, "attack": 0, "hprec": -5, "mprec": -2}, true), attr)
	_check(native.hprec == -5.0 and native.mprec == -2.0, "負の hprec・mprec は 0 にせず C++ へ渡る（%s）" % native)
	var battle := _battle(VT_RULES)
	var body := {"hp": 30, "atk": 0, "range": 0.0, "radius": 0.25, "speed": 0.0, UnitStats.ACTION_SPEED: 100.0,
		"mp": 10, "hprec": -7, "mprec": -3}
	var still := body.merged({"hp": 200, "hprec": 0, "mprec": 0}, true)
	var a: int = battle.add_unit_type(body)
	var b: int = battle.add_unit_type(still)
	battle.set_unit_type_vt(a, UnitStats.vt_native(body, attr))
	battle.set_unit_type_vt(b, UnitStats.vt_native(still, attr))
	battle.begin(7171)
	battle.add_squad(0, a, ATTACKER, Vector2.RIGHT)
	battle.add_squad(1, b, ATTACKER + Vector2(9.0, 0), Vector2.LEFT)
	battle.finish_setup()
	var lowest := 30.0
	var died := -1
	for i in 240:
		battle.step()
		lowest = minf(lowest, battle.get_hp()[0])
		if died < 0 and battle.get_alive()[0] == 0:
			died = i
	_check(lowest < 30.0 and died > 0, "hprec −7 で体力が減り続け、やがて倒れる（最低 %s、%d 刻みで倒れた）" % [lowest, died])
	_check(battle.get_alive()[1] == 1 and is_equal_approx(battle.get_hp()[1], 200.0), "hprec 0 の兵は変わらない")


# 新方式の途中保存：版31で魔力が保存され、別の戦闘へ読み戻すと同じ値に戻り、同じ戦闘が続く。
func _check_checkpoint() -> void:
	var original := _duel()
	for i in 47:
		original.step()
	var bytes: PackedByteArray = original.capture_checkpoint()
	var mp: PackedFloat32Array = original.get_vt_mp()
	_check(bytes.size() > 8 and bytes.decode_u32(4) >= 31, "新方式の戦闘は途中保存の版 31 以上（魔力を書く）")
	_check(mp.size() == 4 and mp[0] < mp[1], "47 刻み後の魔力は最大より少ない（%s）" % mp)
	var restored := _duel()
	if not _check(restored.restore_checkpoint(bytes), "新方式の途中保存を読み戻せる"):
		return
	_check(restored.get_vt_mp() == mp, "読み戻すと魔力が同じ値に戻る（%s）" % restored.get_vt_mp())
	var same := true
	for i in 150:
		original.step()
		restored.step()
		same = same and original.get_vt_mp() == restored.get_vt_mp()
	_check(same and original.get_hp() == restored.get_hp() and original.checksum() == restored.checksum(),
		"読み戻した後も同じように魔力を使い、回復する（魔力・体力・照合値）")


# 旧方式：魔力・回復・技の消費を渡しても、計算・乱数・途中保存の中身が段階②b と同じ。
func _check_old_mode() -> void:
	for kind: String in OLD_EXPECTED:
		var plain := _old_trace(kind, false)
		var extra := _old_trace(kind, true)
		_check(plain == extra, "旧方式（%s）：魔力・回復の欄を渡しても同じ　%s / %s" % [kind, plain, extra])
		_check(plain == OLD_EXPECTED[kind], "旧方式（%s）：照合値・途中保存が段階②b と同じ　%s" % [kind, plain])


# 戦闘全体（battle_sim）：作品の兵種の mp・skill_mp が効く。魔力が足りない兵はダメージを与えない。
func _check_battle_sim() -> void:
	var data: Dictionary = Loader.load_all()
	var starved := _sim_damage(data, 0, 5)
	var stocked := _sim_damage(data, 1000, 5)
	_check(is_zero_approx(starved), "魔力 0 で消費 5 の兵は撃たない（ダメージ %s）" % starved)
	_check(stocked > 0.0, "魔力 1000 で消費 5 の兵は撃つ（ダメージ %s）" % stocked)


func _sim_damage(data: Dictionary, mp: int, cost: int) -> float:
	var units: Dictionary = data.units.duplicate(true)
	var soldier: Dictionary = data.units.soldier
	units["soldier"].merge({"speed": 100, "move": soldier.speed, "movetype": soldier.move, "mp": mp, "skill_mp": cost}, true)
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


# 動かない2人。攻撃側（行動の速さ 100、魔力の最大 mp・技の消費 cost・魔力回復 mprec）が ticks 刻みで当てた回数と、
#   最後の魔力・最大・技のゲージ2。
func _shooter(mp: float, cost: float, mprec: float, ticks: int) -> Dictionary:
	var battle := _battle(VT_RULES)
	var attacker := {"hp": 100, "atk": 30, "range": 1.0, "radius": 0.25, "cooldown": 1.0, "speed": 0.0,
		UnitStats.ACTION_SPEED: 100.0, "mp": mp, "mprec": mprec, UnitStats.SKILL_MP: cost}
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
	for i in ticks:
		battle.step()
		count += _count_hits(battle.get_events(), 0)
	var values: PackedFloat32Array = battle.get_vt_mp()
	return {"hits": count, "mp": values[0], "max": values[1], "gauge": battle.get_vt_gauges()[1]}


# 殴り合う2人（魔力 60、消費 20、mprec 4、hprec 2）。
func _duel() -> Object:
	var battle := _battle(VT_RULES)
	var fighter := {"hp": 3000, "atk": 30, "def": 8, "range": 1.0, "radius": 0.25, "cooldown": 0.5, "speed": 1.0,
		UnitStats.ACTION_SPEED: 150.0, "mp": 60, "mprec": 4, "hprec": 2, UnitStats.SKILL_MP: 20}
	var t: int = battle.add_unit_type(fighter)
	battle.set_unit_type_vt(t, UnitStats.vt_native(fighter, attr))
	battle.begin(6161)
	battle.add_squad(0, t, ATTACKER, Vector2.RIGHT)
	battle.add_squad(1, t, ATTACKER + Vector2(1.0, 0), Vector2.LEFT)
	battle.finish_setup()
	return battle


# 旧方式の照合：fight = 殴り合う2人 150 刻み、heal = 傷ついた2人が離れて置かれ、寄って戦う 150 刻み。
#   with_vt で魔力・回復・技の消費の欄を渡す。[体力, 照合値, 途中保存の版, 中身の md5]。
func _old_trace(kind: String, with_vt: bool) -> Array:
	var battle := _battle(OLD_RULES)
	var fighter := {"hp": 300, "atk": 30, "def": 8, "range": 1.0, "radius": 0.25, "cooldown": 0.5, "speed": 1.0}
	if with_vt:
		fighter.merge({"mp": 50, "hprec": 9, "mprec": 5, UnitStats.SKILL_MP: 100}, true)
	var t: int = battle.add_unit_type(fighter)
	if with_vt:
		battle.set_unit_type_vt(t, UnitStats.vt_native(fighter, attr))
	battle.begin(4242)
	battle.add_squad(0, t, ATTACKER, Vector2.RIGHT)
	battle.add_squad(1, t, ATTACKER + (Vector2(9.0, 0) if kind == "heal" else Vector2(1.0, 0)), Vector2.LEFT)
	battle.finish_setup()
	if kind == "heal":
		battle.adjust_unit_hp(0, -120.0)
		battle.adjust_unit_hp(1, -60.0)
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
