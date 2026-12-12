# #1482 段階④：新方式（"combat": "vt"）の状態異常の掛かり方（BATTLE-VT-COMBAT.md §3.2・§5）。
#   耐性 α＝10 で掛からない、dext の差で掛かるまでの命中数が変わる、吸血・魔吸・即死、
#   毒の間は hprec なし、沈黙の間は mprec なし・魔力の技を撃てない、麻痺の間は行動しない、
#   掛かっている間は対応する Ex の効果がかかる（battle_sim）、新方式の途中保存（版33）で状態の値が戻ること、
#   旧方式は照合値・途中保存の中身が今と同じことを確かめる。
# 使い方：godot --headless --path . --script res://tests/check_vt_status.gd
extends SceneTree

const UnitStats := preload("res://scripts/unit_stats.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const SIZE := Vector2i(20, 14)
const ATTACKER := Vector2(4.5, 4.5)
# 量の乱数を固定する：量 = 攻め側の dext × 修正値 × 1.0 − 受け側の dext × 0.5。状態の値は戻さない。
const FIXED_VT := {"damage_min": 1.0, "damage_max": 1.0, "damage_min2": 1.0, "damage_max2": 1.0,
	"status_guard_min": 0.5, "status_guard_max": 0.5, "status_recover": 0.0}
const OLD_RULES := {"tick_rate": 30, "damage_random": 0.1}
# 旧方式の照合値：段階③の C++（この変更の前の bin/libbattle）で取った値（check_vt_mp と同じ戦闘）。
#   [体力, 照合値, 途中保存の版, 途中保存の中身の md5]。変わってよいのは仕様書に「変わる」と書いたときだけ。
const OLD_EXPECTED := {
	"fight": ["[77.2238235473633, 97.0243148803711]", "tick=150 winner=-1 hash=e867828f6d587cda", 1, "35344351d6cbe2c8fbf073c333dad68c"],
	"heal": ["[157.273315429688, 219.717529296875]", "tick=150 winner=-1 hash=b86e1e0ac1b40e4d", 1, "acbc3fcd08e9106edaf95713a8654e4e"],
}
const POISON := 0
const PARALYSIS := 1
const SILENCE := 2

var passed := 0
var failed := 0
var attr := {}


func _initialize() -> void:
	if not ClassDB.class_has_method("BattleNative", "get_vt_status"):
		_check(false, "C++ の部品が状態異常の値を持つ")
	else:
		attr = UnitStats.attribute_index(UnitStats.load_attributes())
		_check_data()
		_check_resist()
		_check_dext()
		_check_chance()
		_check_poison()
		_check_silence()
		_check_paralysis()
		_check_suck()
		_check_death()
		_check_checkpoint()
		_check_old_checkpoint()
		_check_old_mode()
		_check_battle_sim()
	print("新方式の状態異常　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# GDScript 側：技の add（ID・原作の名前・表示名）と add_per が型へ写り、C++ の種類の番号になる。
func _check_data() -> void:
	var unit := UnitStats.unit_def({"hp": 60, "attack": 14, "dext": 30}, true)
	var skilled := UnitStats.with_skill_damage(unit, {"kind": "homing_shot", "add": ["poi", "麻痺", "silence", "magsuck", "death", "nothing", "poison"], "add_per": 40})
	var native := UnitStats.vt_native(skilled, attr)
	_check(native.add_kind == PackedInt32Array([0, 1, 2, 8, 9]) and native.add_per == 40.0,
		"技の add（poi・麻痺・silence・magsuck・death）と add_per 40 が C++ の種類へ（読めない名前と重複は捨てる）%s" % native.add_kind)
	_check(native.add_attr[0] == int(attr.poison) and native.add_attr[1] == int(attr.paralysis),
		"状態ごとに耐性を見る属性の番号が付く（%s）" % native.add_attr)
	_check(not UnitStats.with_skill_damage(skilled, {"kind": "homing_shot"}).has("add"),
		"add を書かない技を当てると、前の技の add は残らない")
	_check(attr.has("fear"), "属性の一覧に恐怖（fear）がある")
	var index := UnitStats.status_effect_index({"vt": {"status_effects": {"para": "slow", "silence": "nothing"}}}, ["poison", "slow"])
	_check(index == [0, 1, -1, -1, -1, -1, -1], "状態 → 効果：既定は毒だけ、rules.vt.status_effects で足せる（%s）" % [index])


# 耐性 α＝10 の受け手には、量がどれだけ大きくても掛からない。
func _check_resist() -> void:
	var guarded := _hits_to_afflict({"poison": 10}, 600.0, 0.0, 30)
	_check(guarded.hits < 0 and guarded.count >= 20 and is_equal_approx(guarded.value, 100.0),
		"毒の耐性 10 は %d 回当てても掛からない（値 %s）" % [guarded.count, guarded.value])


# dext の差で掛かるまでの命中数が変わる（耐性 0・修正値 1 にして、量 = 60 − 受け側の dext × 0.5。
#   状態の値 100 から負になったら掛かる）。
func _check_dext() -> void:
	var weak := _hits_to_afflict({"poison": 0}, 60.0, 0.0, 30, {"status_rate": [1, 1, 1, 1, 1, 1, 1, 1, 1, 1]}, 0)
	var strong := _hits_to_afflict({"poison": 0}, 60.0, 80.0, 30, {"status_rate": [1, 1, 1, 1, 1, 1, 1, 1, 1, 1]}, 0)
	var wall := _hits_to_afflict({"poison": 0}, 60.0, 120.0, 30, {"status_rate": [1, 1, 1, 1, 1, 1, 1, 1, 1, 1]}, 0)
	_check(weak.hits == 2, "受け側の dext 0：量 60 で 2 回目に掛かる（%d 回目）" % weak.hits)
	_check(strong.hits == 6, "受け側の dext 80：量 20 で 6 回目に掛かる（%d 回目）" % strong.hits)
	_check(wall.hits < 0 and is_equal_approx(wall.value, 100.0), "受け側の dext 120：量 0 なので掛からない（値 %s）" % wall.value)
	var floor_case := _hits_to_afflict({"poison": 0}, 600.0, 0.0, 3)
	_check(is_equal_approx(floor_case.value, -500.0), "状態の値の下限は −500（%s）" % floor_case.value)


# add_per 0 は掛からない。耐性 9（α²＝81）は掛かるまでの命中が耐性 1 より多い。
func _check_chance() -> void:
	var never := _hits_to_afflict({"poison": 0}, 600.0, 0.0, 20, {}, -1, 0.0)
	_check(never.hits < 0, "add_per 0 は掛からない（%d 回当てて値 %s）" % [never.count, never.value])
	var low := _hits_to_afflict({"poison": 1}, 600.0, 0.0, 40, {"status_rate": [1, 1, 1, 1, 1, 1, 1, 1, 1, 1]})
	var high := _hits_to_afflict({"poison": 9}, 600.0, 0.0, 40, {"status_rate": [1, 1, 1, 1, 1, 1, 1, 1, 1, 1]})
	_check(low.hits == 1, "耐性 1（α²＝1%%）は最初の命中でほぼ掛かる（%d 回目）" % low.hits)
	_check(high.hits < 0 or high.hits > low.hits, "耐性 9（α²＝81%%）は掛かるまでの命中が多い（%d 回目）" % high.hits)


# 毒の間は hprec を足さない。毒の無い同じ兵は回復する。
func _check_poison() -> void:
	var poisoned := _regen_duel(["poison"], {"hprec": 7, "hp": 300})
	var plain := _regen_duel([], {"hprec": 7, "hp": 300})
	_check(poisoned.status[POISON] < 0.0, "毒が掛かった（値 %s）" % poisoned.status[POISON])
	_check(is_equal_approx(poisoned.hp, poisoned.hp_mid), "毒の間は hprec で回復しない（体力 %s → %s）" % [poisoned.hp_mid, poisoned.hp])
	_check(plain.hp > plain.hp_mid, "毒の無い兵は hprec で回復する（体力 %s → %s）" % [plain.hp_mid, plain.hp])


# 沈黙の間は mprec を足さず、魔力を使う技を撃てない（魔力が足りていても）。
func _check_silence() -> void:
	var silenced := _regen_duel(["silence"], {"mp": 100, "mprec": 5, UnitStats.SKILL_MP: 10, "atk": 30})
	var plain := _regen_duel([], {"mp": 100, "mprec": 5, UnitStats.SKILL_MP: 10, "atk": 30})
	_check(silenced.status[SILENCE] < 0.0, "沈黙が掛かった（値 %s）" % silenced.status[SILENCE])
	_check(silenced.late_hits == 0 and plain.late_hits > 0,
		"沈黙の間は魔力を使う技を撃たない（沈黙 %d 回、沈黙なし %d 回）" % [silenced.late_hits, plain.late_hits])
	_check(is_equal_approx(silenced.mp, silenced.mp_mid), "沈黙の間は mprec で魔力が増えない（%s → %s）" % [silenced.mp_mid, silenced.mp])
	var free := _regen_duel(["silence"], {"mp": 0, UnitStats.SKILL_MP: 0, "atk": 30})
	_check(free.late_hits > 0, "沈黙の間も魔力を使わない技は撃てる（%d 回）" % free.late_hits)


# 麻痺の間は行動しない（ゲージを止め、技を撃たない）。戻りがあれば治って動き出す。
func _check_paralysis() -> void:
	var stunned := _regen_duel(["paralysis"], {"atk": 30})
	_check(stunned.status[PARALYSIS] < 0.0 and stunned.late_hits == 0, "麻痺の間は技を撃たない（%d 回）" % stunned.late_hits)
	_check(is_equal_approx(stunned.gauge, stunned.gauge_mid), "麻痺の間はゲージが止まる（%s → %s）" % [stunned.gauge_mid, stunned.gauge])
	# 掛ける側は魔力 10・消費 10 で1回だけ当てる。
	var healing := _regen_duel(["paralysis"], {"atk": 30}, {"status_recover": 200.0}, {"mp": 10, UnitStats.SKILL_MP: 10})
	_check(healing.late_hits > 0, "状態の値が戻れば（1秒に 200）また動き出す（%d 回）" % healing.late_hits)


# 吸血は量だけ受け手の体力を奪って攻め側に足し、魔吸は魔力を奪って足す（最大まで）。
func _check_suck() -> void:
	var battle := _battle(FIXED_VT.merged({"status_rate": [1, 1, 1, 1, 1, 1, 1, 1, 1, 1]}, true))
	var leech := {"hp": 200, "atk": 0, "str": {"type": "attack", "pct": 0}, "range": 1.0, "radius": 0.25, "cooldown": 1.0,
		"speed": 0.0, UnitStats.ACTION_SPEED: 100.0, "dext": 30, "mp": 100, UnitStats.SKILL_MP: 40, "add": ["drain_hp", "drain_mp"]}
	var victim := {"hp": 500, "atk": 0, "range": 0.0, "radius": 0.25, "speed": 0.0, UnitStats.ACTION_SPEED: 0.0, "mp": 100,
		"consti": {"drain_hp": 0, "drain_mp": 0}}
	var a := _add_type(battle, leech)
	var b := _add_type(battle, victim)
	battle.begin(5151)
	battle.add_squad(0, a, ATTACKER, Vector2.RIGHT)
	battle.add_squad(1, b, ATTACKER + Vector2(1.0, 0), Vector2.LEFT)
	battle.finish_setup()
	battle.adjust_unit_hp(0, -100.0)
	# 近接の技は当てた後に消費を引く：1回目 100 +30（最大で頭打ち）−40 = 60、2回目 60 +30 −40 = 50。
	var hits := 0
	for i in 240:
		battle.step()
		hits += _count_hits(battle.get_events(), 0)
		if hits >= 2:
			break
	var hp: PackedFloat32Array = battle.get_hp()
	var mp: PackedFloat32Array = battle.get_vt_mp()
	_check(hits == 2 and is_equal_approx(hp[1], 440.0) and is_equal_approx(hp[0], 160.0),
		"吸血：2回で受け手の体力 −60、攻め側 +60（%s・%s）" % [hp[1], hp[0]])
	_check(is_equal_approx(mp[2], 40.0) and is_equal_approx(mp[0], 50.0),
		"魔吸：2回で受け手の魔力 −60、攻め側は消費 40×2 と +30（最大まで）で 50（%s・%s）" % [mp[2], mp[0]])


# 即死：量が 100 を超え、0〜10 の乱数が耐性以上なら倒れる。耐性 10・量 100 以下は倒れない。
func _check_death() -> void:
	var dead := _death_case({"death": 0}, 200.0, 0.0)
	var guarded := _death_case({"death": 10}, 200.0, 0.0)
	var weak := _death_case({"death": 0}, 200.0, 200.0)
	_check(not dead, "耐性 0・量 200 は最初の命中で即死する")
	_check(guarded, "耐性 10 は即死しない")
	_check(weak, "量 100（200 − 200×0.5）は境目を超えないので即死しない")


# 新方式の途中保存：版33で状態の値が保存され、別の戦闘へ読み戻すと同じ値に戻り、同じ戦闘が続く。
func _check_checkpoint() -> void:
	var original := _status_duel()
	for i in 47:
		original.step()
	var bytes: PackedByteArray = original.capture_checkpoint()
	var status: PackedFloat32Array = original.get_vt_status()
	_check(bytes.size() > 8 and bytes.decode_u32(4) == 33, "新方式の戦闘は途中保存の版 33（状態の値を書く）")
	_check(status.size() == 14 and Array(status).any(func(v: float) -> bool: return v < 100.0), "47 刻み後は状態の値が減っている（%s）" % status)
	var restored := _status_duel()
	if not _check(restored.restore_checkpoint(bytes), "新方式の途中保存を読み戻せる"):
		return
	_check(restored.get_vt_status() == status, "読み戻すと状態の値が同じに戻る")
	var same := true
	for i in 150:
		original.step()
		restored.step()
		same = same and original.get_vt_status() == restored.get_vt_status()
	_check(same and original.get_hp() == restored.get_hp() and original.checksum() == restored.checksum(),
		"読み戻した後も同じように掛かり、戻る（状態の値・体力・照合値）")


# 版32（状態の値なし。版32は原作式の技の弾 #1493 の版）の途中保存：版33の保存から各ユニットの状態の値（7×4バイト）を
# 取り除き、版を32に直して読む。
# 状態の値はユニットの記録の最後にあるので、get_vt_status() の値の並びを保存の中から探して取り除く。
func _check_old_checkpoint() -> void:
	var original := _status_duel()
	for i in 47:
		original.step()
	var bytes: PackedByteArray = original.capture_checkpoint()
	var status: PackedFloat32Array = original.get_vt_status()
	var gauges: PackedFloat32Array = original.get_vt_gauges()
	var mp: PackedFloat32Array = original.get_vt_mp()
	var cut := bytes.slice(0, bytes.size() - 8)  # 末尾8バイトは照合用のハッシュ（後で付け直す）
	var from := 0
	var found := 0
	for unit in status.size() / 7:
		var pattern := status.slice(unit * 7, unit * 7 + 7).to_byte_array()
		var at := _find_bytes(cut, pattern, from)
		if at < 0:
			break
		cut = cut.slice(0, at) + cut.slice(at + pattern.size())
		from = at
		found += 1
	if not _check(found == 2, "版33の保存から2人分の状態の値（7×4バイト）を取り除けた"):
		return
	cut.encode_u32(4, 32)
	cut.resize(cut.size() + 8)
	cut.encode_s64(cut.size() - 8, _fnv1a(cut.slice(0, cut.size() - 8)))
	var restored := _status_duel()
	if not _check(restored.restore_checkpoint(cut), "版32の新方式の途中保存を読める"):
		return
	var full := PackedFloat32Array()
	full.resize(status.size())
	full.fill(100.0)
	_check(restored.get_vt_status() == full, "版32の読み戻しは状態の値が全員満タン")
	_check(restored.get_vt_gauges() == gauges and restored.get_vt_mp() == mp, "ゲージ・魔力は保存した値のまま")


# 途中保存の末尾の照合用ハッシュ（FNV-1a 64bit。native/core/battle_checkpoint.cpp の checksum_bytes と同じ）。
func _fnv1a(data: PackedByteArray) -> int:
	var hash := -3750763034362895579  # 14695981039346656037 を符号付きで書いた値
	for b in data:
		hash = (hash ^ b) * 1099511628211
	return hash


func _find_bytes(data: PackedByteArray, pattern: PackedByteArray, from: int) -> int:
	for i in range(from, data.size() - pattern.size() + 1):
		var ok := true
		for k in pattern.size():
			if data[i + k] != pattern[k]:
				ok = false
				break
		if ok:
			return i
	return -1


# 旧方式：技の add・add_per を渡しても、計算・乱数・途中保存の中身が段階③と同じ。
func _check_old_mode() -> void:
	for kind: String in OLD_EXPECTED:
		var plain := _old_trace(kind, false)
		var extra := _old_trace(kind, true)
		_check(plain == extra, "旧方式（%s）：状態異常の欄を渡しても同じ　%s / %s" % [kind, plain, extra])
		_check(plain == OLD_EXPECTED[kind], "旧方式（%s）：照合値・途中保存が段階③と同じ　%s" % [kind, plain])


# 戦闘全体（battle_sim）：兵種の add が効き、毒の間は Ex の毒の効果（effects.json）がかかる。
func _check_battle_sim() -> void:
	var data: Dictionary = Loader.load_all()
	var units: Dictionary = data.units.duplicate(true)
	var soldier: Dictionary = data.units.soldier
	units["soldier"].merge({"speed": 100, "move": soldier.speed, "movetype": soldier.move, "dext": 600, "add": ["poison"]}, true)
	units["vt_dummy"] = soldier.merged({"name": "的", "hp": 50000, "atk": 0, "speed": 100, "move": 0.0, "movetype": soldier.move}, true)
	var rules: Dictionary = data.rules.duplicate(true)
	rules["combat"] = "vt"
	rules["vt"] = {"damage_min": 1.0, "damage_max": 1.0, "status_recover": 0.0}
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
	sim.order_attack(sim.stage_squad_ids[0], sim.stage_squad_ids[1])
	var poisoned := false
	for i in 450:
		sim.step()
		if sim.native.get_vt_status()[enemy * 7 + POISON] < 0.0:
			poisoned = true
			break
	_check(poisoned, "作品の兵種の add（毒）が敵に掛かる")
	sim.step()
	var effects: PackedInt32Array = sim.native.get_unit_effects(enemy)
	var poison_def := sim.effect_ids.find("poison")
	var found := false
	for k in range(0, effects.size(), 3):
		found = found or effects[k] == poison_def
	_check(poison_def >= 0 and found, "毒の間は effects.json の毒の効果がかかる（効果 %s、並び %s）" % [poison_def, effects])
	for i in 60:
		sim.step()
	effects = sim.native.get_unit_effects(enemy)
	found = false
	for k in range(0, effects.size(), 3):
		found = found or effects[k] == poison_def
	_check(found, "状態の値が負の間は効果がかかり続ける（2 秒後も）")


# 動かない2人。攻め側（dext、技は add の毒・ダメージ 0）が受け手（consti・dext）に当て、
#   状態の値が負になった命中の回数（掛からなければ −1）、当てた回数、最後の値。
func _hits_to_afflict(consti: Dictionary, attacker_dext: float, target_dext: float, max_hits: int,
		extra_vt := {}, seed_shift := 0, add_per := 100.0) -> Dictionary:
	var battle := _battle(FIXED_VT.merged(extra_vt, true))
	var attacker := {"hp": 100, "atk": 0, "str": {"type": "attack", "pct": 0}, "range": 1.0, "radius": 0.25, "cooldown": 1.0,
		"speed": 0.0, UnitStats.ACTION_SPEED: 300.0, "dext": attacker_dext, "add": ["poison"], "add_per": add_per}
	var target := {"hp": 5000, "atk": 0, "range": 0.0, "radius": 0.25, "speed": 0.0, UnitStats.ACTION_SPEED: 0.0,
		"dext": target_dext, "consti": consti}
	var a := _add_type(battle, attacker)
	var b := _add_type(battle, target)
	battle.begin(9101 + seed_shift)
	battle.add_squad(0, a, ATTACKER, Vector2.RIGHT)
	battle.add_squad(1, b, ATTACKER + Vector2(1.0, 0), Vector2.LEFT)
	battle.finish_setup()
	var count := 0
	var first := -1
	for i in 3000:
		battle.step()
		count += _count_hits(battle.get_events(), 0)
		if first < 0 and battle.get_vt_status()[7 + POISON] < 0.0:
			first = count
		if count >= max_hits:
			break
	return {"hits": first, "count": count, "value": battle.get_vt_status()[7 + POISON]}


# 状態を掛ける人（0）と受け手（1、body を足す）。受け手は先に体力 −100。
#   最初の命中から 30 刻み後を「途中」とし、その後 240 刻みの受け手の命中数・体力・魔力・ゲージを返す。
func _regen_duel(add: Array, body: Dictionary, extra_vt := {}, caster_extra := {}) -> Dictionary:
	var battle := _battle(FIXED_VT.merged(extra_vt, true))
	var caster := {"hp": 5000, "atk": 0, "str": {"type": "attack", "pct": 0}, "range": 1.0, "radius": 0.25, "cooldown": 1.0,
		"speed": 0.0, UnitStats.ACTION_SPEED: 100.0, "dext": 600, "add": add}.merged(caster_extra, true)
	var target := {"hp": 300, "atk": 0, "range": 1.0, "radius": 0.25, "cooldown": 0.5, "speed": 0.0,
		UnitStats.ACTION_SPEED: 150.0}.merged(body, true)
	var a := _add_type(battle, caster)
	var b := _add_type(battle, target)
	battle.begin(3131)
	battle.add_squad(0, a, ATTACKER, Vector2.RIGHT)
	battle.add_squad(1, b, ATTACKER + Vector2(1.0, 0), Vector2.LEFT)
	battle.finish_setup()
	battle.adjust_unit_hp(1, -100.0)
	var hit_tick := -1
	for i in 300:
		battle.step()
		if _count_hits(battle.get_events(), 0) > 0:
			hit_tick = i
			break
	for i in 30:
		battle.step()
	var mp_mid: float = battle.get_vt_mp()[2]
	var hp_mid: float = battle.get_hp()[1]
	var gauge_mid: float = battle.get_vt_gauges()[2]
	var late := 0
	for i in 240:
		battle.step()
		late += _count_hits(battle.get_events(), 1)
	var status: PackedFloat32Array = battle.get_vt_status()
	return {"hit_tick": hit_tick, "late_hits": late, "hp": battle.get_hp()[1], "hp_mid": hp_mid, "mp": battle.get_vt_mp()[2], "mp_mid": mp_mid,
		"gauge": battle.get_vt_gauges()[2], "gauge_mid": gauge_mid, "status": status.slice(7, 14)}


# 即死の技を1回当てる。受け手が生きていれば true。
func _death_case(consti: Dictionary, attacker_dext: float, target_dext: float) -> bool:
	# 修正値はすべて 1（量 = 攻め側の dext − 受け側の dext × 0.5）。
	var battle := _battle(FIXED_VT.merged({"status_rate": [1, 1, 1, 1, 1, 1, 1, 1, 1, 1]}, true))
	var attacker := {"hp": 100, "atk": 0, "str": {"type": "attack", "pct": 0}, "range": 1.0, "radius": 0.25, "cooldown": 1.0,
		"speed": 0.0, UnitStats.ACTION_SPEED: 100.0, "dext": attacker_dext, "add": ["death"]}
	var target := {"hp": 5000, "atk": 0, "range": 0.0, "radius": 0.25, "speed": 0.0, UnitStats.ACTION_SPEED: 0.0,
		"dext": target_dext, "consti": consti}
	var a := _add_type(battle, attacker)
	var b := _add_type(battle, target)
	battle.begin(2727)
	battle.add_squad(0, a, ATTACKER, Vector2.RIGHT)
	battle.add_squad(1, b, ATTACKER + Vector2(1.0, 0), Vector2.LEFT)
	battle.finish_setup()
	for i in 120:
		battle.step()
		if _count_hits(battle.get_events(), 0) > 0:
			break
	return battle.get_hp()[1] > 0.0


# 互いに毒・沈黙を掛け合う2人（戻りあり）。
func _status_duel() -> Object:
	var battle := _battle({"damage_min": 0.9, "damage_max": 1.1})
	var fighter := {"hp": 3000, "atk": 30, "def": 8, "range": 1.0, "radius": 0.25, "cooldown": 0.5, "speed": 1.0,
		UnitStats.ACTION_SPEED: 150.0, "dext": 40, "hprec": 2, "add": ["poison", "silence"], "add_per": 70}
	var t := _add_type(battle, fighter)
	battle.begin(6161)
	battle.add_squad(0, t, ATTACKER, Vector2.RIGHT)
	battle.add_squad(1, t, ATTACKER + Vector2(1.0, 0), Vector2.LEFT)
	battle.finish_setup()
	return battle


# 旧方式の照合（check_vt_mp と同じ戦闘）。with_vt で状態異常の欄を渡す。[体力, 照合値, 途中保存の版, 中身の md5]。
func _old_trace(kind: String, with_vt: bool) -> Array:
	var battle: Object = _plain_battle()
	battle.set_rules(OLD_RULES)
	var fighter := {"hp": 300, "atk": 30, "def": 8, "range": 1.0, "radius": 0.25, "cooldown": 0.5, "speed": 1.0}
	if with_vt:
		fighter.merge({"dext": 500, "add": ["poison", "paralysis", "drain_hp", "death"], "add_per": 100}, true)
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


func _add_type(battle: Object, def: Dictionary) -> int:
	var index: int = battle.add_unit_type(def)
	battle.set_unit_type_vt(index, UnitStats.vt_native(def, attr))
	return index


func _count_hits(events: PackedFloat32Array, attacker: int) -> int:
	var count := 0
	for k in range(0, events.size(), 5):
		if int(events[k]) == 0 and int(events[k + 1]) == attacker:
			count += 1
	return count


func _battle(vt: Dictionary) -> Object:
	var battle := _plain_battle()
	battle.set_rules({"tick_rate": 30, "damage_random": 0.1, "combat": "vt", "vt": vt})
	return battle


func _plain_battle() -> Object:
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
	return battle


func _check(ok: bool, message: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + message)
	return ok
