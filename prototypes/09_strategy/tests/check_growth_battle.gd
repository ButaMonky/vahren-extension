# #1359 成長①：出撃時に隊長と兵へ「レベル分＋兵ごとの伸ばした分」が戦闘の計算（C++ の加算）へ入ることを確かめる。
#   Lv1・伸ばし無しなら従来の戦闘と同じ結果、Lv で与えるダメージが増える、途中保存の往復で値が残る。
# 使い方：godot --headless --path . --script res://tests/check_growth_battle.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "set_unit_growth"), "戦闘コアが個別の加算に対応"):
		data = Loader.load_all()
		_verify()
	print("成長の戦闘反映　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 兵種に成長の欄を足した兵種表（growth を持たない元の表は変えない）。
func _units(with_growth: bool) -> Dictionary:
	var units: Dictionary = data.units.duplicate(true)
	# 倒れずにダメージを受け続ける的（成長の欄なし）。
	units["growth_dummy"] = data.units.soldier.merged({"name": "的", "hp": 5000}, true)
	if with_growth:
		units.soldier["growth"] = {"hp": 10, "atk": 3, "def": 1}
	return units


# 青の隊長（兵2人つき）と、動かない赤の的を向かい合わせる。
func _fixture(units: Dictionary, leader_level: Variant, ranks: Variant, extra := {}) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var blue := {"team": 0, "leader": "soldier", "x": 5.5, "y": 5.5, "facing": [1, 0], "hold": true,
		"troops": [{"type": "soldier", "count": 2}]}
	if leader_level != null:
		blue["leader_level"] = leader_level
	if ranks != null:
		blue.troops[0]["ranks"] = ranks
	blue.merge(extra, true)
	var stage := {"_owners": ["captain", "enemy"], "squads": [blue,
		{"team": 1, "leader": "growth_dummy", "x": 7.0, "y": 5.5, "facing": [-1, 0], "hold": true, "troops": []}]}
	var sim := Sim.new()
	sim.setup(map, stage, units, data.rules, 41, [], data.effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


# 青が赤の隊長を攻め続け、赤の隊長が受けたダメージを返す。
func _damage(sim: Sim, ticks: int) -> float:
	var enemy: int = sim.squad_leader[sim.stage_squad_ids[1]]
	var start: float = sim.hp[enemy]
	sim.order_attack(sim.stage_squad_ids[0], sim.stage_squad_ids[1])
	for i in ticks:
		if sim.winner != -1:
			break
		sim.step()
	return start - float(sim.hp[enemy])


func _verify() -> void:
	# Lv1・伸ばし無しなら、成長の欄があっても無くても同じ戦闘になる。
	var plain := _fixture(_units(false), null, null)
	var lv1 := _fixture(_units(true), 1, [[1, 0], [1, 0]])
	var d_plain := _damage(plain, 90)
	var d_lv1 := _damage(lv1, 90)
	_check(d_plain > 0.0 and d_plain == d_lv1 and plain.checksum() == lv1.checksum(), "Lv1・伸ばし無しは従来と同じ結果")
	# 隊長 Lv5 → atk +12・hp +40・def +4。兵 Lv3 → atk +6・hp +20、2人目は伸ばした分 atk +5 も足す。
	var grown := _fixture(_units(true), 5, [[3, 0], [1, 0, {"atk": 5, "hp": 7}]])
	var blue: PackedInt32Array = grown.native.get_squad_members(grown.stage_squad_ids[0])
	var base_hp := float(data.units.soldier.hp)
	_check(blue.size() == 3 and grown.max_hp[blue[0]] == base_hp + 40.0 and grown.hp[blue[0]] == base_hp + 40.0,
		"隊長の最大体力と体力にレベル分が入る")
	_check(grown.max_hp[blue[1]] == base_hp + 20.0 and grown.max_hp[blue[2]] == base_hp + 7.0,
		"兵1人ずつにレベル分・伸ばした分が入る")
	var d_grown := _damage(grown, 90)
	_check(d_grown > d_plain * 1.3, "Lv の加算で与えるダメージが増える（%.1f → %.1f）" % [d_plain, d_grown])
	# 人材の growth の上書きも隊長に効く。
	var personal := _fixture(_units(true), 5, null, {"leader_growth": {"growth": {"hp": 0}}})
	var leader: int = personal.squad_leader[personal.stage_squad_ids[0]]
	_check(personal.max_hp[leader] == base_hp, "人材の growth は兵種の値を項目ごとに上書きする")
	# 装備・本人の補正（battle_bonuses）は兵種へ入り、レベル分はその上に重ねる（二重に足さない）。
	var bonus := _fixture(_units(true), 5, null, {"leader_person": "captain", "leader_battle_bonuses": {"hp": 30}})
	var bonus_leader: int = bonus.squad_leader[bonus.stage_squad_ids[0]]
	_check(bonus.max_hp[bonus_leader] == base_hp + 30.0 + 40.0, "本人の補正とレベル分はそれぞれ1回ずつ足す")
	# 途中保存の往復：加算は保存され、復元後も同じ進み方をする。
	var saving := _fixture(_units(true), 5, [[3, 0], [1, 0, {"atk": 5, "hp": 7}]])
	var restored := _fixture(_units(true), 5, [[3, 0], [1, 0, {"atk": 5, "hp": 7}]])
	if not _check(saving.prepare_checkpoint() and restored.prepare_checkpoint(), "途中保存を準備"):
		return
	# 復元先の加算を先に 0 へ戻し、加算が途中保存から読めたことを確かめる。
	for unit in restored.native.unit_count():
		restored.native.set_unit_growth(unit, 0.0, 0.0, 0.0, 0.0)
	_damage(saving, 20)
	var bytes := saving.capture_checkpoint()
	if not _check(not bytes.is_empty() and restored.restore_checkpoint(bytes), "加算のある戦闘を保存して復元"):
		return
	var members: PackedInt32Array = restored.native.get_squad_members(restored.stage_squad_ids[0])
	_check(restored.max_hp[members[0]] == base_hp + 40.0 and restored.max_hp[members[2]] == base_hp + 7.0,
		"復元後も最大体力の加算が残る")
	for i in 60:
		saving.step()
		restored.step()
	_check(saving.checksum() == restored.checksum(), "復元後も同じ進み方")


func _check(ok: bool, title: String) -> bool:
	print(("ok " if ok else "NG ") + title)
	if ok:
		passed += 1
	else:
		failed += 1
	return ok
