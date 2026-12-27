# #2672 レベルで覚える技（兵種の欄 learn）。開始時・戦闘中のレベルアップ・置き換え・人材の技・部下・途中保存を画面なしで確かめる。
#   数値と技は自作。技は弾の幅で区別する（今の技 13、覚える技 23、人材の技 31）。
# 使い方：godot --headless --audio-driver Dummy --path . --script res://tests/check_issue_2672_learn_skills.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const Classic := preload("res://scripts/classic_skill.gd")
const Learn := preload("res://scripts/classic_learn.gd")
const Info := preload("res://scripts/battle_unit_info.gd")
const Profile := preload("res://scripts/unit_profile.gd")
const ProfilePanel := preload("res://scripts/unit_profile_panel.gd")
const NEXT_MAP := "maps/st_field.json"
const OLD := 13
const NEW := 23
const PERSON := 31
const SUB := 17

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	data = Loader.load_all()
	_check_order()
	for combat: String in ["vt", "ex"]:
		_check_start(combat)
		_check_troops(combat)
		_check_level_up(combat)
		_check_person(combat)
		_check_extras(combat)
		_check_checkpoint(combat)
		_check_switch(combat)
		_check_summon(combat)
	_check_plain()
	_check_info()
	print("check_issue_2672_learn_skills: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


# 情報の窓（#2786）：覚えた技の名前が出る。置き換えた技は一覧から外れる。
func _check_info() -> void:
	var sim := _make("vt", {"classic_skills": ["old"], "classic_level": 10,
		"learn": [{"level": 10, "skill": "new", "replace": "old"}]})
	var unit: int = sim.native.get_squad_members(sim.stage_squad_ids[0])[0]
	_check(sim.learned_skills(unit) == [{"id": "new", "name": "試験弾23"}], "覚えた技の一覧")
	_check(sim.replaced_skills(unit) == [{"id": "old", "name": "試験弾13"}], "置き換えた技の一覧")
	_check("覚えた技：試験弾23" in Info.info_text(sim, unit), "一時停止中の小窓に出る")
	var rows := [{"name": "試験弾13", "detail": {"id": "old__2"}}, {"name": "試験弾13"},
		{"name": "試験弾13", "detail": {"id": "other"}}]
	Profile.remove_skills(rows, sim.replaced_skills(unit))
	_check(rows.size() == 1 and rows[0].detail.id == "other", "置き換えた技だけを詳しい窓から外す")
	var panel := ProfilePanel.new()
	root.add_child(panel)
	panel.show_unit(sim.types[sim.utype[unit]], {}, data.rules,
		{"learned": sim.learned_skills(unit), "replaced": sim.replaced_skills(unit)})
	_check(panel.find_children("*", "Label", true, false).any(
		func(label: Label) -> bool: return label.text == "覚えた技：試験弾23"), "詳しい窓に出る")
	panel.free()


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _graph(width: int) -> Dictionary:
	return {"entry": "bolt", "kind": "classic", "name": "試験弾%d" % width, "parts": {
		"bolt": {"func": "missile", "check": 800, "range": 800, "str": {"type": "attack", "pct": 50}, "speed": 3, "w": width, "h": 7}}}


func _skills() -> Dictionary:
	return {"old": _graph(OLD), "new": _graph(NEW), "person": _graph(PERSON), "sub": _graph(SUB)}


# 味方の隊長（兵種 hero）1人と固い的。hero は兵種の欄の上書き、row は部隊の欄の上書き。
func _make(combat: String, hero: Dictionary, row := {}, extra_stage := {}, troop := {}) -> Sim:
	var defs := {
		"hero": data.units.archer.merged({"hp": 1000, "move": "foot", "speed": 0.0 if combat == "ex" else 80.0}.merged(hero, true), true),
		"foe": data.units.soldier.merged({"hp": 1000000, "atk": 0, "attack": 0, "speed": 0.0, "defense": 0, "def": 0}, true)}
	var squad := {"team": 0, "leader": "hero", "x": 8, "y": 16, "facing": [1, 0], "hold": true, "troops": []}
	if not troop.is_empty():
		defs["hand"] = data.units.archer.merged(troop, true)
		squad.troops = [{"type": "hand", "count": 2, "ranks": [[10, 0], [1, 0]]}]
	squad.merge(row, true)
	var stage := {"_owners": ["learn_a", "learn_b"], "_attack_team": 0, "_battle_transform_skills": _skills(),
		"squads": [squad, {"team": 1, "leader": "foe", "x": 16, "y": 16, "facing": [-1, 0], "hold": true, "troops": []}],
		"combat": combat, "vt": {"army_retreat": false, "frames_per_sec": 30}}
	stage.merge(extra_stage, true)
	var board := Map.new()
	board.setup(Map.blank_dict(32, 32), data.terrains, data.rules, data.objects)
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 600
	var sim := Sim.new()
	sim.setup(board, stage, defs, rules, 53, [], data.effects, data.move_types)
	sim.set_auto(0, true)
	sim.set_auto(1, false)
	return sim


# ユニット unit が撃った弾の幅の集まり。
func _fired(sim: Sim, unit: int, ticks := 400) -> Dictionary:
	var out := {}
	for tick in ticks:
		sim.step()
		var shots: PackedFloat32Array = sim.native.get_classic_shots()
		for i in range(0, shots.size(), 8):
			if int(shots[i + 7]) == unit:
				out[int(shots[i + 5])] = true
	return out


func _held(sim: Sim, unit: int) -> Array:
	return sim.types[sim.utype[unit]].get("classic_skills", [])


# 並びの決まり（同じ level は書いた順、同じ技は重ねない、置き換え、上限）と、誤った行。
func _check_order() -> void:
	var warnings: Array = []
	var rows := Learn.rows("u", {"learn": [{"level": 5, "skill": "c"}, {"level": 2, "skill": "b", "replace": "a"},
		{"level": 5, "skill": "b"}, {"level": 5, "skill": "d"}, {"level": 0, "skill": "c"}, "x",
		{"level": 3, "skill": "nai"}, {"level": 3, "skill": "c", "replace": 1}]},
		func(id: String) -> bool: return id != "nai", func(text: String) -> void: warnings.append(text))
	_check(warnings.size() == 4 and rows.size() == 4, "形の違う行と知らない技は飛ばして知らせる %s" % [warnings])
	_check(Learn.apply(["a"], rows, 1) == ["a"], "閾値未満は変わらない")
	_check(Learn.apply(["a"], rows, 2) == ["b"], "置き換え")
	_check(Learn.apply(["a"], rows, 9) == ["b", "c", "d"], "level の順・書いた順で足し、重ねない")
	_check(Learn.apply(["z", "b"], rows, 2) == ["z", "b"], "置き換える技が無く、持っている技は重ねない")
	_check(Learn.apply(["a", "b"], rows, 2) == ["b"], "覚え済みなら旧い技だけ外す")


func _check_start(combat: String) -> void:
	var learn := {"classic_skills": [], "learn": [{"level": 10, "skill": "new"}]}
	var high := _make(combat, learn, {"leader_level": 10})
	_check(_held(high, 0) == ["new"] and _fired(high, 0).has(NEW), "%s 開始時に閾値以上なら持って撃つ" % combat)
	var low := _make(combat, learn, {"leader_level": 9})
	_check(_held(low, 0).is_empty() and not _fired(low, 0).has(NEW), "%s 閾値未満は持たない" % combat)
	var own := _make(combat, learn.merged({"classic_level": 12}))
	_check(_held(own, 0) == ["new"], "%s leader_level が無ければ classic_level" % combat)
	var swap := _make(combat, {"classic_skills": ["old"], "learn": [{"level": 10, "skill": "new", "replace": "old"}]},
		{"leader_level": 10})
	var fired := _fired(swap, 0)
	_check(_held(swap, 0) == ["new"] and fired.has(NEW) and not fired.has(OLD), "%s replace で旧技が外れる %s" % [combat, fired])


func _check_troops(combat: String) -> void:
	var sim := _make(combat, {"classic_skills": ["old"]}, {}, {},
		{"hp": 1000, "move": "foot", "speed": 0.0 if combat == "ex" else 80.0, "classic_skills": [], "learn": [{"level": 10, "skill": "new"}]})
	_check(_held(sim, 1) == ["new"] and _held(sim, 2).is_empty(), "%s 兵は1人ずつのレベルで覚える" % combat)
	_check(_fired(sim, 1).has(NEW), "%s 覚えた兵が撃つ" % combat)


# 実際の命中の経験値でレベルが上がる。
func _level_stage() -> Dictionary:
	return {"_growth_on": true, "_growth_rules": Growth.rules_with({"exp": 3, "exp_mul": 1.0, "level_max": 5})}


func _check_level_up(combat: String) -> void:
	var hero := {"classic_skills": ["old"], "learn": [{"level": 2, "skill": "new", "replace": "old"}]}
	var sim := _make(combat, hero, {"leader_level": 1}, _level_stage())
	_check(_held(sim, 0) == ["old"], "%s レベル1は今の技" % combat)
	for tick in 900:
		sim.step()
		if sim.growth.level_of(0) >= 2:
			break
	_check(sim.growth.level_of(0) >= 2 and _held(sim, 0) == ["new"], "%s 戦闘中のレベルアップで覚える %s" % [combat, _held(sim, 0)])
	# 前の技の弾が消えるのを待ってから、撃つ技を調べる。
	for tick in 120:
		sim.step()
	var fired := _fired(sim, 0)
	_check(fired.has(NEW) and not fired.has(OLD), "%s レベルアップ後は新しい技だけ撃つ %s" % [combat, fired])
	var kind: int = sim.utype[0]
	var count: int = sim.types.size()
	sim._apply_level_ups([0])
	_check(sim.utype[0] == kind and sim.types.size() == count, "%s 2回目の処理で重ならない" % combat)
	# Lua の経験値と同じ道。体力は保つ。
	var raised := _make(combat, hero, {"leader_level": 1}, _level_stage())
	raised.native.adjust_unit_hp(0, -300)
	raised._pull()
	var ratio: float = raised.hp[0] / raised.max_hp[0]
	var list: Array = []
	raised.growth._gain(0, 100.0, "script", false, list)
	raised._apply_level_ups(list)
	_check(_held(raised, 0) == ["new"] and raised.hp[0] < raised.max_hp[0] and raised.hp[0] / raised.max_hp[0] >= ratio - 0.001,
		"%s 経験値を足しても覚え、体力は保つ" % combat)
	# 技の付け替え（兵種の攻撃へ戻す）をしても、覚えた技は残る。
	raised.unit_skills._change(raised, 0, "hero", "")
	_check(_held(raised, 0) == ["new"], "%s 付け替えの後も覚えた技を持つ" % combat)


func _person_row(level: int) -> Dictionary:
	var skills := _skills()
	return {"leader_level": level, "leader_skill_id": "person", "leader_skill": skills.person,
		"leader_classic": Classic.resolve(skills.person, "person", skills)}


func _check_person(combat: String) -> void:
	var add := {"classic_skills": ["old"], "learn": [{"level": 5, "skill": "new"}]}
	# 人材の技は届かない距離にして、足した技が実際に選ばれることを見る。
	var short := _skills()
	short.person.parts.bolt.check = 30
	short.person.parts.bolt.range = 30
	var far := _person_row(5)
	far.leader_skill = short.person
	far.leader_classic = Classic.resolve(short.person, "person", short)
	var sim := _make(combat, add, far, {"_battle_transform_skills": short})
	_check(_held(sim, 0) == ["person", "new"], "%s 人材の技へ覚えた技を足す %s" % [combat, _held(sim, 0)])
	var fired := _fired(sim, 0, 900)
	_check(fired.has(NEW) and not fired.has(OLD), "%s 人材の技が届かない所で覚えた技を撃つ %s" % [combat, fired])
	var swap := _make(combat, {"classic_skills": ["old"], "learn": [{"level": 2, "skill": "new", "replace": "person"}]},
		_person_row(1), _level_stage())
	_check(_held(swap, 0) != ["new"], "%s 覚える前は人材の技" % combat)
	var list: Array = []
	swap.growth._gain(0, 100.0, "script", false, list)
	swap._apply_level_ups(list)
	_check(_held(swap, 0) == ["new"] and swap.unit_skills.skills_of(swap, 0).attack == "new",
		"%s replace は人材の技にも当たる %s" % [combat, _held(swap, 0)])
	_check(_fired(swap, 0).has(NEW), "%s 置き換えた技を撃つ" % combat)


# #2834 A：兵種の主技・副技＋人材のほかの技（#1112）を持つ隊長が覚えても、人材のほかの技が抜けない。
func _check_extras(combat: String) -> void:
	var skills := _skills()
	var hero := {"classic_skills": ["old", "sub"], "learn": [{"level": 2, "skill": "new"}]}
	var extra := {"leader_extra_skills": [{"skill": skills.person, "classic": Classic.resolve(skills.person, "person", skills)}]}
	var want := ["old", "sub", "person", "new"]
	var low := _make(combat, hero, extra.merged({"leader_level": 1}), _level_stage())
	var list: Array = []
	low.growth._gain(0, 100.0, "script", false, list)
	low._apply_level_ups(list)
	_check(_held(low, 0) == want, "%s レベルアップで覚えても人材のほかの技が残る %s" % [combat, _held(low, 0)])
	var high := _make(combat, hero, extra.merged({"leader_level": 2}))
	_check(_held(high, 0) == want, "%s 開始時に覚えていても人材のほかの技が残る %s" % [combat, _held(high, 0)])


func _check_checkpoint(combat: String) -> void:
	var hero := {"classic_skills": ["old"], "learn": [{"level": 2, "skill": "new", "replace": "old"}]}
	var sim := _make(combat, hero, {"leader_level": 1}, _level_stage())
	var other := _make(combat, hero, {"leader_level": 1}, _level_stage())
	if not _check(sim.prepare_checkpoint() and other.prepare_checkpoint(), "%s 保存の準備 %s" % [combat, sim.checkpoint_problem]):
		return
	var list: Array = []
	sim.growth._gain(0, 100.0, "script", false, list)
	sim._apply_level_ups(list)
	for tick in 5:
		sim.step()
	var saved := sim.capture_checkpoint()
	_check(not saved.is_empty() and other.restore_checkpoint(saved), "%s 途中保存を読み戻す %s" % [combat, other.checkpoint_problem])
	var hero_unit: int = other.native.get_squad_members(other.stage_squad_ids[0])[0]
	_check(other.learned_skills(hero_unit) == [{"id": "new", "name": "試験弾23"}]
		and other.replaced_skills(hero_unit) == [{"id": "old", "name": "試験弾13"}], "%s 再開後も覚えた技を出す（#2786）" % combat)
	_check(_held(other, 0) == ["new"] and other.utype[0] == sim.utype[0], "%s 読み戻しても同じ技" % combat)
	_check(_fired(other, 0).has(NEW), "%s 読み戻した戦闘で撃つ" % combat)


# 地図の切替の後の途中保存（開始時の型と、後から足した型の両方を覚えた形で読み戻す）。
func _check_switch(combat: String) -> void:
	var hero := {"classic_skills": ["old"], "learn": [{"level": 2, "skill": "new", "replace": "old"}]}
	var extra := _level_stage()
	extra.merge({"map": "maps/st_field.json", "events": [{"when": {"type": "time", "t": 0.3},
		"do": [{"type": "switch_map", "map": NEXT_MAP, "delay": 1.0}]}]})
	var sim := _make(combat, hero, {"leader_level": 1}, extra)
	var other := _make(combat, hero, {"leader_level": 1}, extra)
	if not _check(sim.prepare_checkpoint() and other.prepare_checkpoint(), "%s 切替つきの保存の準備 %s" % [combat, sim.checkpoint_problem]):
		return
	for tick in 90:
		sim.step()
	var list: Array = []
	sim.growth._gain(0, 100.0, "script", false, list)
	sim._apply_level_ups(list)
	# 後から足す型（技の無い攻撃へ付け替えた人材の型の代わりに、兵種の型を足す）。
	var late: int = sim.form_type("hero", "new", "")
	sim.step()
	var saved := sim.capture_checkpoint()
	_check(sim.map_switches == 1 and late >= 0 and not saved.is_empty(), "%s 地図を切り替えて保存 %d %s" % [combat,
		sim.map_switches, sim.checkpoint_problem])
	_check(other.restore_checkpoint(saved), "%s 切替の後の保存を読み戻す %s" % [combat, other.checkpoint_problem])
	_check(_held(other, 0) == ["new"] and other.types.size() == sim.types.size(), "%s 切替の後も同じ技と型" % combat)


# 召喚されたユニットは、呼ばれたときのレベルで覚えた技を持つ（transform_unit は使えないので技の型だけ替える）。
func _check_summon(combat: String) -> void:
	var hero := {"classic_skills": ["old"], "learn": [{"level": 10, "skill": "new", "replace": "old"}]}
	var sim := _make(combat, hero, {"leader_level": 1})
	for level: int in [10, 9]:
		var made: Array[int] = sim.summons.spawn(sim, 0, {"units": ["hero"], "count": 1, "side": "ally", "level": {"fixed": level}})
		_check(made.size() == 1 and _held(sim, made[0]) == (["new"] if level == 10 else ["old"]),
			"%s Lv%d の召喚物の技 %s" % [combat, level, made])


# learn の無い兵種は型も技も増えず、レベルが上がっても変わらない。
func _check_plain() -> void:
	var sim := _make("vt", {"classic_skills": ["old"]}, {"leader_level": 1}, _level_stage())
	var kind: int = sim.utype[0]
	var count: int = sim.types.size()
	var list: Array = []
	sim.growth._gain(0, 100.0, "script", false, list)
	sim._apply_level_ups(list)
	_check(sim.utype[0] == kind and sim.types.size() == count and sim._learn_chains.is_empty() and _held(sim, 0) == ["old"],
		"learn が無ければ変わらない")
