# #2834 系統F：人材のほかの攻撃の技（#1112、leader_extra_skills）に置いた召喚の技も、主技と同じ「この技」の鍵（技ID）で
#   ずっと数える召喚の限度数（⑨ の forever・by skill）を見ることを、画面なしで確かめる。
#   今までは、ほかの技の型に技IDが付かず "#型番号" で数えたため、forever × skill の行を見ずに上限を越えて呼べた。
#   条件：同じ召喚の技 sm_call（by skill・forever・max 1）。本人はこの技を前の戦闘で1回使った（skill:sm_call = 1）。
#     主技に置く（陽性対照）・主技は届かない別の技で sm_call をほかの技に置く（本題）、どちらも呼べない（0 回）。
#     対照：数えが 0 ならほかの技でも1回呼べる。by caster の forever 行はほかの技でも効く。人材でない使い手は forever を見ない。
#   戦場の作りは tests/check_summon_limits_forever.gd（その元の tests/check_summon_options.gd）を使う。
# 使い方：godot --headless --path . --script res://tests/check_issue_2834_extra_summon_key.gd
extends "res://tests/check_summon_limits_forever.gd"


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "summon_units"), "戦闘コアに summon_units がある"):
		data = Loader.load_all()
		effects = EffectData.effects_v2(data.effects)
		_check_extra_key()
	print("ほかの技の召喚の forever の鍵（#2834 F）　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 1回の戦闘で1回まで（battle）、by の forever 行（max 1）を持つ召喚の技。
func _forever_skill(by: String) -> Dictionary:
	return _skill({"seconds": 1, "limits": [{"what": "uses", "by": "caster", "max": 1},
		{"what": "uses", "by": by, "span": "forever", "max": 1}]}, "sm_a", 1, 24)


# 主技に置くなら as_extra = false。ほかの技に置くなら、主技は届かない召喚の技（技ID sm_near）にする。
func _extra_battle(summon: Dictionary, forever: Dictionary, as_extra: bool, owner := "sm_hero") -> Sim:
	if not as_extra:
		return _forever_battle(summon, forever, owner)
	var near := _skill({}, "sm_a", 1, 24)
	near["reach"] = 0.5
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var stage: Dictionary = _stage_of(summon, forever, owner)
	var caster: Dictionary = stage.squads[0]
	caster["leader_skill"] = near
	caster["leader_skill_id"] = "sm_near"
	caster["leader_extra_skills"] = [{"id": "sm_call", "skill": summon}]
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 600
	var out := Sim.new()
	out.want_events = true
	out.setup(map, stage, _units(), rules, 51, [], effects, data.move_types)
	out.set_auto(0, false)
	out.set_auto(1, false)
	return out


# _forever_battle と同じステージの形。
func _stage_of(skill: Dictionary, forever: Dictionary, owner: String) -> Dictionary:
	var caster := {"team": 0, "leader": "sm_caller", "x": CASTER.x, "y": CASTER.y, "facing": [1, 0], "hold": true,
		"troops": [], "leader_skill": skill, "leader_skill_id": "sm_call", "leader_level": 1}
	var squads := [caster,
		{"team": 1, "leader": "sm_dummy", "x": DUMMY.x, "y": DUMMY.y, "facing": [-1, 0], "hold": true, "troops": []},
		{"team": 0, "leader": "sm_dummy", "x": FRIEND.x, "y": FRIEND.y, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "sm_dummy", "x": FOE.x, "y": FOE.y, "facing": [-1, 0], "hold": true, "troops": []}]
	var value := forever.duplicate(true)
	value["sides_factions"] = SIDES
	return {"_owners": [owner, "", "sm_friend", ""], "_attack_team": 0, "squads": squads, "_summon_forever": value}


# 型のうち、召喚の欄を持ち「この技」の鍵が sm_call の型があるか。
func _has_key(sim: Sim, key: String) -> bool:
	for kind in sim.types.size():
		if sim.types[kind].get("summon_options") is Dictionary and sim.summon_skill_key(kind) == key:
			return true
	return false


func _check_extra_key() -> void:
	var used := {"persons": {"sm_hero": {"uses": {"skill:sm_call": 1, "caster": 1}}}}
	var by_skill := _forever_skill("skill")
	var main := _extra_battle(by_skill, used, false)
	_check(_uses(main) == 0, "陽性対照：主技の sm_call は、前に1回使ったので forever × skill の上限で呼べない")
	var extra := _extra_battle(by_skill, used, true)
	_check(_has_key(extra, "sm_call"), "ほかの技の召喚の型にも技ID sm_call の鍵が付く")
	_check(_uses(extra) == 0, "本題：ほかの技の sm_call も、forever × skill の上限で呼べない")
	_check(_uses(_extra_battle(by_skill, {}, true)) == 1, "対照：数えが 0 ならほかの技の sm_call を1回呼べる")
	_check(_uses(_extra_battle(_forever_skill("caster"), used, true)) == 0, "対照：by caster の forever 行はほかの技でも効く")
	_check(_uses(_extra_battle(by_skill, used, true, "")) == 1, "対照：人材でない使い手（写しなど）は forever の行を見ない")
	var fresh := _extra_battle(by_skill, {}, true)
	_uses(fresh)
	var result: Dictionary = fresh.summons.forever_result(SIDES)
	_check(result.get("persons", {}).get("sm_hero", {}).get("uses", {}).get("skill:sm_call", 0) == 1,
		"戦果：ほかの技で呼んだ分も skill:sm_call に数える（%s）" % str(result))
