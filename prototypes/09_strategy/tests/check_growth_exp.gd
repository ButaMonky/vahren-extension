# #1360 成長②：戦闘中の経験値とその場のレベルアップ、決着後の人材への書き戻しを確かめる。
#   命中（レベル差の倍率）・撃破（ボス倍率）・被弾・回復・召喚物の稼ぎが本人へ・教育補正・
#   届いた瞬間に能力が上がる・level_max で止まる・倒れた兵が列から抜ける・growth の無い作品は今と同じ・途中保存の往復。
# 使い方：godot --headless --path . --script res://tests/check_growth_exp.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const BattleGrowth := preload("res://scripts/battle_growth.gd")
const Growth := preload("res://scripts/growth.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
# 普通の試験ではレベルが上がらないよう、必要量をとても大きくした決まり。
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0}
var passed := 0
var failed := 0
var data := {}


# read_events が読む欄だけを持つ、戦闘の代わり（召喚・回復・教育補正を決まった出来事で確かめる）。
class FakeSim:
	var n := 0
	var team := PackedInt32Array()
	var alive := PackedByteArray()
	var summon_sources := PackedInt32Array()
	var utype := PackedInt32Array()
	var types: Array = []
	var native: FakeNative = null


class FakeNative:
	var fixed := PackedByteArray()
	func get_fixed_units() -> PackedByteArray:
		return fixed


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "set_unit_growth"), "戦闘コアが個別の加算に対応"):
		data = Loader.load_all()
		_hit_and_taken()
		_kill_boss()
		_fake_events()
		_level_up_in_battle()
		_level_max()
		_fallen_troops()
		_checkpoint()
		_strategy_writeback()
	print("戦闘中の経験値　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _units() -> Dictionary:
	var units: Dictionary = data.units.duplicate(true)
	units["growth_dummy"] = data.units.soldier.merged({"name": "的", "hp": 5000}, true)
	units["growth_weak"] = data.units.soldier.merged({"name": "弱い的", "hp": 1, "has_exp": 7, "boss": 3}, true)
	return units


# 青の隊長（兵 troop_count 人）と、動かない赤の部隊を向かい合わせる。
func _fixture(units: Dictionary, rules: Dictionary, growth_on := true, blue_extra := {}, red_extra := {},
		red_leader := "growth_dummy", troop_count := 0) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var blue := {"team": 0, "leader": "soldier", "x": 5.5, "y": 5.5, "facing": [1, 0], "hold": true, "troops": []}
	if troop_count > 0:
		blue.troops = [{"type": "soldier", "count": troop_count}]
	blue.merge(blue_extra, true)
	var red := {"team": 1, "leader": red_leader, "x": 7.0, "y": 5.5, "facing": [-1, 0], "hold": true, "troops": []}
	red.merge(red_extra, true)
	var stage := {"_owners": ["captain", "enemy"], "_attack_team": 0, "squads": [blue, red],
		"_growth_rules": Growth.rules_with(rules)}
	if growth_on:
		stage["_growth_on"] = true
	var sim := Sim.new()
	sim.setup(map, stage, units, data.rules, 41, [], data.effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


# 青が赤の隊長を攻め続け、赤の隊長が受けたダメージを返す。level_ups に通知の数を足す。
func _attack(sim: Sim, ticks: int, notices: Array = []) -> float:
	var enemy: int = sim.squad_leader[sim.stage_squad_ids[1]]
	var start: float = sim.hp[enemy]
	sim.order_attack(sim.stage_squad_ids[0], sim.stage_squad_ids[1])
	for i in ticks:
		if sim.winner != -1:
			break
		sim.step()
		for e: Dictionary in sim.events:
			if e.type == "level_up":
				notices.append(e)
	return start - float(sim.hp[enemy])


func _near(a: float, b: float) -> bool:
	return absf(a - b) <= maxf(0.01, absf(b) * 0.0001)


# 命中＝ダメージ×exp_hit×clamp(相手Lv/自分Lv)。被弾＝生きている被弾者へ ダメージ×exp_taken。
func _hit_and_taken() -> void:
	var sim := _fixture(_units(), NO_LEVEL, true, {}, {"leader_level": 4})
	var blue: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var red: int = sim.squad_leader[sim.stage_squad_ids[1]]
	var dmg := _attack(sim, 90)
	_check(dmg > 0.0 and sim.growth != null, "成長が有効な戦闘で攻撃が当たる（%.1f）" % dmg)
	_check(_near(sim.growth.earned(blue, "hit"), dmg * 2.0),
		"命中：相手 Lv4／自分 Lv1 は上限 2.0 倍（%.2f と %.2f）" % [sim.growth.earned(blue, "hit"), dmg * 2.0])
	_check(_near(sim.growth.earned(red, "taken"), dmg * 0.5), "被弾：受けたダメージ×0.5 が生きている的に入る")
	_check(_near(float(sim.growth.units[blue].exp), sim.growth.earned(blue)), "得た量は小数のまま貯まる")
	# 自分の方が高いレベルなら下限 0.5 倍。
	var low := _fixture(_units(), NO_LEVEL, true, {"leader_level": 4})
	var low_blue: int = low.squad_leader[low.stage_squad_ids[0]]
	var low_dmg := _attack(low, 90)
	_check(_near(low.growth.earned(low_blue, "hit"), low_dmg * 0.5), "命中：自分 Lv4／相手 Lv1 は下限 0.5 倍")
	# 成長が無効な作品：経験値を数えず、戦闘は今と同じ。
	var off := _fixture(_units(), NO_LEVEL, false, {}, {"leader_level": 4})
	var on_ref := _fixture(_units(), NO_LEVEL, true, {}, {"leader_level": 4})
	_attack(off, 90)
	_attack(on_ref, 90)
	_check(off.growth == null and off.checksum() == on_ref.checksum(), "growth の無い作品は数えず、戦闘の結果も同じ")


# 撃破＝相手の has_exp×相手Lv×boss（兵種、人材の leader_boss で上書き）。
func _kill_boss() -> void:
	for case: Array in [[{}, 3.0], [{"leader_boss": 5}, 5.0]]:
		var red_extra: Dictionary = {"leader_level": 2}
		red_extra.merge(case[0])
		var sim := _fixture(_units(), NO_LEVEL, true, {}, red_extra, "growth_weak")
		var blue: int = sim.squad_leader[sim.stage_squad_ids[0]]
		_attack(sim, 200)
		var expected: float = 7.0 * 2.0 * float(case[1])
		_check(sim.winner == 0 and _near(sim.growth.earned(blue, "kill"), expected),
			"撃破：7×Lv2×boss%d＝%d（%.1f）" % [int(case[1]), int(expected), sim.growth.earned(blue, "kill")])
		_check(_near(sim.growth.earned(blue, "win"), 20.0), "勝った側の生き残りに exp_win（20）")


# 決まった出来事で、回復・召喚物の稼ぎ・教育補正を確かめる。
func _fake_events() -> void:
	var g := BattleGrowth.new()
	g.setup(Growth.rules_with(NO_LEVEL))
	var def: Dictionary = data.units.soldier
	# 0：青の隊長、1：青の兵（教育補正 1.5）、2：赤の隊長、3：青の召喚物（0 が呼んだ）、4：召喚物の召喚物
	var row := {"squad": {"leader_level": 1, "exp_teach": 1.5}, "leader_def": def, "troops": [[def, 1, {}, 0]]}
	g.add_squad(0, PackedInt32Array([0, 1]), row, "captain")
	g.add_squad(1, PackedInt32Array([2]), {"squad": {}, "leader_def": def, "troops": []}, "enemy")
	var fake := FakeSim.new()
	fake.n = 5
	fake.team = PackedInt32Array([0, 0, 1, 0, 0])
	fake.alive = PackedByteArray([1, 1, 1, 1, 1])
	fake.summon_sources = PackedInt32Array([-1, -1, -1, 0, 3])
	fake.utype = PackedInt32Array([0, 0, 0, 0, 0])
	fake.types = [def]
	var ev := PackedFloat32Array([
		5, 0, 1, 0, 12,      # 回復：隊長が兵を 12
		0, 1, 2, 0, 10,      # 命中：兵が赤へ 10（教育補正 1.5）
		0, 4, 2, 0, 8,       # 命中：召喚物の召喚物が赤へ 8 → 一番上の本人（0）へ
	])
	g.read_events(ev, fake)
	_check(_near(g.earned(0, "heal"), 12.0), "回復：回復量×exp_heal が術者へ")
	_check(_near(g.earned(1, "hit"), 15.0), "教育補正：兵の取得量に exp_teach をかける（10×1.5）")
	_check(_near(g.earned(0, "summon"), 8.0) and not g.has(3) and not g.has(4), "召喚の召喚の稼ぎも一番上の本人へ（召喚物は持たない）")
	_check(_near(g.earned(2, "taken"), 9.0), "被弾は赤の隊長に（10＋8）×0.5")
	# 建物（C++ の fixed）を叩いても命中の経験値は入らず、壊しても has_exp を書いた物だけ撃破の経験値が入る。
	fake.n = 7
	fake.team = PackedInt32Array([0, 0, 1, 0, 0, 1, 1])
	fake.alive = PackedByteArray([1, 1, 1, 1, 1, 1, 1])
	fake.summon_sources = PackedInt32Array([-1, -1, -1, 0, 3, -1, -1])
	fake.utype = PackedInt32Array([0, 0, 0, 0, 0, 1, 2])
	fake.types = [def, {"hp": 300}, {"hp": 300, "has_exp": 40}]
	fake.native = FakeNative.new()
	fake.native.fixed = PackedByteArray([0, 0, 0, 0, 0, 1, 1])
	var before := g.earned(0)
	g.read_events(PackedFloat32Array([0, 0, 5, 0, 30, 1, 5, 0, 0, 0]), fake)
	_check(_near(g.earned(0), before), "建物を叩いて壊しても経験値は入らない（has_exp の無い物）")
	g.read_events(PackedFloat32Array([0, 0, 6, 0, 30, 1, 6, 0, 0, 0]), fake)
	_check(_near(g.earned(0) - before, 40.0), "has_exp を書いた物は壊した者に has_exp×1 だけ入る")


# 届いた瞬間に Lv+1、能力の加算が入り直して与えるダメージが増える。通知も出る。
func _level_up_in_battle() -> void:
	var units := _units()
	units.soldier["growth"] = {"atk": 20, "hp": 10}
	units.soldier["change"] = [{"unit": "archer", "level": 3}]
	var fast := {"exp": 5, "exp_mul": 1.0}
	var grown := _fixture(units, fast, true)
	var plain := _fixture(units, fast, false)
	var notices: Array = []
	var d_grown := _attack(grown, 90, notices)
	var d_plain := _attack(plain, 90)
	var blue: int = grown.squad_leader[grown.stage_squad_ids[0]]
	var level: int = grown.growth.level_of(blue)
	_check(level > 1 and grown.max_hp[blue] == float(units.soldier.hp) + float(level - 1) * 10.0,
		"その場で Lv%d、最大体力にレベル分が入る" % level)
	_check(d_grown > d_plain * 1.2, "レベルアップで与えるダメージが増える（%.1f → %.1f）" % [d_plain, d_grown])
	_check(not notices.is_empty() and notices[-1].id == blue and notices[-1].level == level, "level_up の通知が出る")
	_check(level < 3 or grown.growth.can_change(blue) == ["archer"], "change の条件に届くと転職の印")
	var shown: Array = grown.view_events.filter(func(e: Dictionary) -> bool: return e.type == "level_up" and e.id == blue)
	_check(not shown.is_empty() and shown[-1].level == level and shown[-1].can_change == (level >= 3),
		"表示側への知らせ（view_events）にもレベルと転職の印が入る")


func _level_max() -> void:
	var units := _units()
	units.soldier["level_max"] = 3
	var sim := _fixture(units, {"exp": 5, "exp_mul": 1.0}, true)
	var blue: int = sim.squad_leader[sim.stage_squad_ids[0]]
	_attack(sim, 120)
	_check(sim.growth.level_of(blue) == 3 and float(sim.growth.units[blue].exp) > 5.0, "level_max で止まり、経験値は貯まり続ける")


# 決着後の結果：倒れた兵は列から抜け、残りは元の並び順。
func _fallen_troops() -> void:
	var ranks := [[2, 1], [3, 2], [4, 3, {"atk": 5}]]
	var sim := _fixture(_units(), NO_LEVEL, true, {"troops": [{"type": "soldier", "count": 3, "ranks": ranks}]})
	var stage := {"_owners": ["captain", "enemy"], "_attack_team": 0}
	sim.step()
	var members: PackedInt32Array = sim.squad_members[sim.stage_squad_ids[0]]
	sim.alive[members[2]] = 0
	var res := Battle.collect(sim, stage)
	var row: Dictionary = res.get("growth", {}).get("captain", {})
	_check(res.survivors.captain.troops == 2 and row.get("troop_ranks") == [[2, 1], [4, 3, {"atk": 5}]],
		"倒れた2人目の兵が列から抜け、兵ごとの伸ばした分は残る（%s）" % str(row.get("troop_ranks")))
	var off := _fixture(_units(), NO_LEVEL, false)
	_check(not Battle.collect(off, stage).has("growth"), "growth の無い作品は結果に growth を入れない")


# 途中保存→復元で値が同じ。欄の無い古い途中保存は出撃時の値から。
func _checkpoint() -> void:
	var saving := _fixture(_units(), {"exp": 30, "exp_mul": 1.0}, true)
	var restored := _fixture(_units(), {"exp": 30, "exp_mul": 1.0}, true)
	if not _check(saving.prepare_checkpoint() and restored.prepare_checkpoint(), "途中保存を準備"):
		return
	_attack(saving, 40)
	var bytes := saving.capture_checkpoint()
	var saved: Dictionary = saving.growth.checkpoint_state()
	if not _check(not bytes.is_empty() and restored.restore_checkpoint(bytes), "経験値のある戦闘を保存して復元"):
		return
	_check(restored.growth.checkpoint_state() == saved and float(saved.units[0][3]) > 0.0, "復元後の経験値・レベルが保存時と同じ")
	for i in 40:
		saving.step()
		restored.step()
	_check(restored.growth.checkpoint_state() == saving.growth.checkpoint_state(), "復元後も同じように貯まる")
	# 欄を除いた古い途中保存。
	var state: Dictionary = bytes_to_var(bytes.slice(0, bytes.size() - 32))
	state.erase("growth")
	var old := var_to_bytes(state)
	old.append_array(restored._checkpoint_hash(old))
	var fresh := _fixture(_units(), {"exp": 30, "exp_mul": 1.0}, true)
	var start: Dictionary = fresh.growth.checkpoint_state()
	_check(restored.restore_checkpoint(old) and restored.growth.checkpoint_state() == start, "欄の無い古い途中保存は出撃時の値から")


# 戦略：実戦の結果で人材の level・exp・troop_ranks を書き換え、勝利分は重ねない。growth の無い作品は今と同じ。
func _strategy_writeback() -> void:
	for with_growth: bool in [true, false]:
		var doc: Dictionary = Loader.load_json("res://data/strategy/scenario.json")
		if with_growth:
			doc["growth"] = {"exp": 40, "exp_mul": 1.1}
		var core = Strategy.make_core(doc)
		core.new_game(4242)
		var p: Dictionary = core.persons.p01
		var target := ""
		for bid: String in core.base_order:
			if String(core.bases[bid].owner) != String(p.faction) and not core.persons_in(bid, core.bases[bid].owner).is_empty():
				target = bid
				break
		var attack: Dictionary = core.make_attack(["p01"], target)
		var stage: Dictionary = Battle.build_stage(core, attack, "")
		var res: Dictionary = Battle.run_auto(stage)
		var before_level: int = p.level
		var before_exp: Variant = p.exp
		core.apply_battle(attack, res)
		if with_growth:
			var row: Dictionary = res.get("growth", {}).get("p01", {})
			_check(stage.get("_growth_on") == true and not row.is_empty(), "growth のある作品は実戦の結果に growth が入る")
			_check(int(p.level) == int(row.get("level", -1)) and p.exp == row.get("exp")
				and p.troop_ranks == row.get("troop_ranks") and (p.troop_ranks as Array).size() == int(p.troops)
				and int(p.troops) == int(res.survivors.p01.troops),
				"人材の level・exp・troop_ranks が戦闘の値になり、兵数とそろう（Lv%d→%d）" % [before_level, int(p.level)])
		else:
			var expected_exp: int = int(before_exp)
			var won: bool = res.winner == "attack" and bool(res.survivors.get("p01", {}).get("leader", false))
			if won:
				expected_exp += 1
			_check(not stage.has("_growth_on") and not res.has("growth")
				and (int(p.exp) == expected_exp or (won and expected_exp >= 3 and int(p.exp) == 0)),
				"growth の無い作品は今と同じ（勝利で +1）")


func _check(ok: bool, title: String) -> bool:
	print(("ok " if ok else "NG ") + title)
	if ok:
		passed += 1
	else:
		failed += 1
	return ok
