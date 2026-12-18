# #1584 原作式の技 段階6：能力を上げる技（func status：リーダー・個人・部隊・アシスト）。自作の数値だけを使う。
# 使い方：godot --headless --path . --script res://tests/check_classic_status.gd
extends SceneTree

const Status := preload("res://scripts/classic_status.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const EffectData := preload("res://scripts/effect_data.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_rules()
	_battle()
	print("check_classic_status: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _rules() -> void:
	var base := {"hp": 100.0, "atk": 20.0, "def": 10.0, "magic": 8.0, "action_speed": 50.0, "speed": 2.0, "consti": {"poi": 3}}
	var scaled := {"classic_move_scale": 0.015, "speed": 0.0, "action_speed": 0, "atk": 25, "def": 10}
	var direct := Status.apply(scaled, [{"attr": "move", "time": 20, "direct": true}, {"attr": "speed", "time": 12, "direct": true}])
	_check(is_equal_approx(direct.speed, 0.3) and direct.action_speed == 12, "元値0にも固定加算")
	var ratio := Status.apply(scaled, [{"attr": "move", "time": 50}, {"attr": "speed", "time": 20}])
	_check(ratio.speed == 0 and ratio.action_speed == 0, "元値0は割合では増えない")
	var repeated := Status.apply(scaled, [{"attr": "defense", "add2": "attack,attack", "time": 10}])
	_check(repeated.def == 10 and repeated.atk == 31, "対象を置換し25→28→31")
	_check(Status.apply(scaled, [{"attr": "attack", "time": -10}]).atk == 23, "負補正も+0.5後に切り捨て")
	var up := Status.apply(base, [{"attr": "attack", "time": 50}], true)
	_check(is_equal_approx(up.atk, 30.0) and is_equal_approx(base.atk, 20.0), "time は上げる %（50 なら 1.5 倍）、元の辞書は変えない")
	_check(is_equal_approx(Status.apply(base, [{"attr": "attack", "time": -100}], true).atk, 0.0) and
		is_equal_approx(Status.apply(base, [{"attr": "attack", "time": -300}], true).atk, 0.0), "−100 で 0、それより下も 0")
	_check(is_equal_approx(Status.apply(base, [{"attr": "attack", "time": 7, "direct": "on"}], true).atk, 27.0), "direct なら足す数")
	var many := Status.apply(base, [{"attr": "attack", "add2": "magic, defense", "time": 100, "yorozu": "magic*200"}], true)
	_check(is_equal_approx(many.atk, 40.0) and is_equal_approx(many.def, 20.0) and is_equal_approx(many.magic, 24.0),
		"add2 で並べた能力にも効き、yorozu の能力はその値")
	_check(is_equal_approx(Status.apply(base, [{"attr": "speed", "time": 100}], true).action_speed, 100.0) and
		is_equal_approx(Status.apply(base, [{"attr": "move", "time": 50}], true).speed, 3.0), "speed は行動の速さ、move は移動の速さ")
	_check(Status.apply(base, [{"attr": "poi", "time": 2}], true).consti.poi == 5.0 and
		Status.apply(base, [{"attr": "poi", "time": 100}], true).consti.poi == 10.0 and
		Status.apply(base, [{"attr": "fire", "time": -105}], true).consti.fire == 0.0, "耐性は足す数（足して 100 以上で 10、−100 以下で 0、無ければ 5 から）")
	# 原作（0x55E642、#1976）：足した結果を 1〜9 に収める。direct なら足さずにその数。最大のまま下げない数なら変えない。
	_check(Status.apply(base, [{"attr": "fire", "time": -100}], true).consti.fire == 1.0, "足して −95 は 1（0 にはならない）")
	_check(Status.apply(base, [{"attr": "fire", "time": 7}], true).consti.fire == 9.0, "足して 12 は 9")
	_check(Status.apply(base, [{"attr": "fire", "time": 3, "direct": "on"}], true).consti.fire == 3.0, "direct ならその数")
	var top := Status.apply(base, [{"attr": "fire", "time": 100}], true)
	_check(Status.apply(top, [{"attr": "fire", "time": 2}], true).consti.fire == 10.0, "最大のまま足しても 10")
	_check(Status.apply(base, [{"attr": "summon_max", "time": 3}], true).summon_max == 3, "summon_max は足す数")
	_check(is_same(Status.apply(base, [], true), base) and Status.apply(base, [{"attr": "training", "time": 5}], true).atk == 20.0,
		"部品が無ければ同じ辞書、training は読み飛ばす")
	var both := Status.apply(base, [{"attr": "attack", "time": 50}, {"attr": "attack", "time": 100}], true)
	_check(is_equal_approx(both.atk, 60.0), "% の部品が2つなら掛け合わせる")
	var own := [{"type": 0, "attr": "attack"}, {"type": 1, "attr": "hp"}, {"type": 2, "attr": "magic"}, {"type": 3, "attr": "dext"}]
	_check(Status.leader_parts(own, own).map(func(p: Dictionary) -> String: return p.attr) == ["hp", "magic", "dext"],
		"隊長に効くのは自分の個人・部隊と、部下のアシスト")
	_check(Status.troop_parts(own, own).map(func(p: Dictionary) -> String: return p.attr) == ["attack", "magic", "hp"],
		"部下に効くのは隊長のリーダー・部隊と、自分の個人")


func _battle() -> void:
	var data := Loader.load_all()
	var units: Dictionary = data.units.duplicate(true)
	units["st_lead"] = data.units.soldier.merged({"name": "能力を上げる隊長", "hp": 100, "atk": 20, "def": 10, "speed": 0.0,
		"classic_status": [{"type": 0, "attr": "attack", "time": 50}, {"type": 1, "attr": "defense", "time": 100},
			{"type": 2, "attr": "magic", "time": 50, "direct": "on"}]}, true)
	units["st_troop"] = data.units.soldier.merged({"name": "支える兵", "hp": 40, "atk": 10, "def": 4, "speed": 0.0,
		"classic_status": [{"type": 3, "attr": "hp", "time": 100}, {"type": 1, "attr": "poi", "time": 100}]}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(24, 20), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "st_lead", "x": 6, "y": 8, "facing": [1, 0], "hold": true, "troops": [{"type": "st_troop", "count": 2}]},
		{"team": 0, "leader": "st_troop", "x": 6, "y": 14, "facing": [1, 0], "hold": true, "troops": [{"type": "st_troop", "count": 1}]},
		{"team": 1, "leader": "soldier", "x": 18, "y": 8, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["st_a", "st_b"], "_attack_team": 0, "squads": squads, "combat": "vt"}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["combat"] = "vt"
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 5, [], EffectData.effects_v2(data.effects), data.move_types)
	var lead: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var members: PackedInt32Array = sim.native.get_squad_members(sim.stage_squad_ids[0])
	var lt: Dictionary = sim.types[sim.utype[lead]]
	_check(is_equal_approx(float(lt.atk), 20.0) and is_equal_approx(float(lt.def), 20.0) and is_equal_approx(float(lt.magic), 50.0),
		"隊長：リーダーの部品は自分に効かず、個人・部隊の部品は効く（atk %.1f、def %.1f、magic %.1f）" % [lt.atk, lt.def, lt.magic])
	_check(is_equal_approx(float(lt.hp), 200.0), "隊長：部下のアシストで体力 200%%（%.1f）" % lt.hp)
	_check(is_equal_approx(sim.max_hp[lead], 200.0), "戦闘の最大体力にも入る（%.1f）" % sim.max_hp[lead])
	if _check(members.size() == 3, "部下が2人いる"):
		var tt: Dictionary = sim.types[sim.utype[members[1]]]
		_check(is_equal_approx(float(tt.atk), 15.0) and is_equal_approx(float(tt.magic), 50.0) and float(tt.consti.poi) == 10.0,
			"部下：隊長のリーダー・部隊の部品と自分の個人の部品が効く（atk %.1f、magic %.1f）" % [tt.atk, tt.magic])
		_check(is_equal_approx(float(tt.def), 4.0) and is_equal_approx(float(tt.hp), 40.0), "部下：隊長の個人の部品と自分のアシストは効かない")
		_check(sim.utype[members[1]] == sim.utype[members[2]], "同じ組の部下は1つの型を分け合う")
	var other: PackedInt32Array = sim.native.get_squad_members(sim.stage_squad_ids[1])
	if _check(other.size() == 2, "別の部隊"):
		_check(is_equal_approx(float(sim.types[sim.utype[other[1]]].atk), 10.0), "別の部隊の同じ兵種には効かない")
	var foe: int = sim.squad_leader[sim.stage_squad_ids[2]]
	_check(not sim.types[sim.utype[foe]].has("classic_status") and is_equal_approx(float(sim.types[sim.utype[foe]].atk),
		float(data.units.soldier.get("atk", 0))), "部品の無い兵種は変わらない")
