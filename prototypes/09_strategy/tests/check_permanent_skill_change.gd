# ずっと残る技の変更（BATTLE-SUMMON-SKILLS §5.3・§13 S6、#1773）。
#   人材の常に効く技の一覧 battle_passives を出撃時に隊長へ付け、"permanent" の付与・削除を戦闘の後に人材へ書く。
#   倒れた人材にも反映し（§15-3）、戦闘の途中保存・戦略の保存で残る。写し・兵・召喚物には false。区切りになる。
# 使い方：godot --headless --path . --script res://tests/check_permanent_skill_change.gd
extends "res://tests/check_chapter_economy.gd"

const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const WORK := "res://data/strategy/rebuilt_pass.json"


func _run() -> void:
	var doc: Dictionary = Loader.load_json(WORK)
	var example: Dictionary = Loader.load_json("res://data/strategy/b04_skill_sample/scenario.json")
	doc.battle_skills = example.battle_skills
	doc.effect_defs = example.effect_defs
	var core = Strategy.make_core(doc)
	core.new_game(951)
	core.persons.mio.battle_skill = "b04_heal"
	core.persons.mio.battle_passives = ["b04_guard_lesson"]
	var attack: Dictionary = core.make_attack(["mio"], "pass")
	var stage := Battle.build_stage(core, attack, "attack")
	_check(stage.squads[0].get("leader_passives") == ["b04_guard_lesson"], "人材の常に効く技を部隊へ渡す")
	var sim := _battle(stage)
	var resumed := _battle(stage)
	_check(sim.prepare_checkpoint() and resumed.prepare_checkpoint(), "途中保存を準備する")
	var leader: int = sim.squad_members[sim.stage_squad_ids[0]][0]
	var held: Dictionary = sim.unit_skills.skills_of(sim, leader)
	_check(held.attack == "b04_heal" and held.passives == ["b04_guard_lesson"], "出撃時に隊長が攻撃の技と常に効く技を持つ（%s）" % held)
	var soldier: int = sim.squad_members[sim.stage_squad_ids[0]][1]
	_check(not sim.unit_skills.accept(sim, soldier, {"op": "grant", "skill": "b04_true_form", "scope": "permanent"})
		and sim.unit_skills.accept(sim, soldier, {"op": "grant", "skill": "b04_true_form", "scope": "battle"}),
		"兵にはずっと残る変更を付けられない（戦闘中だけなら付けられる）")
	_check(sim.unit_skills.accept(sim, leader, {"op": "grant", "skill": "b04_true_form", "scope": "permanent"}),
		"本人の隊長にはずっと残る変更を付けられる")
	sim.unit_skills.apply(sim, [["grant", leader, "b04_true_form", "permanent"], ["remove", leader, "b04_guard_lesson", "ずっと"],
		["grant", leader, "b04_mark", "permanent"], ["grant", leader, "b04_song", "battle"]])
	held = sim.unit_skills.skills_of(sim, leader)
	var shape := {"battle_skill": "b04_mark", "battle_passives": ["b04_true_form"]}
	_check(held.attack == "b04_song" and held.passives == ["b04_true_form"], "戦闘の中ではすぐ効く（%s）" % held)
	_check(sim.returning_skill_change("mio") == shape, "戦闘の後の形は permanent の変更だけ（%s）" % sim.returning_skill_change("mio"))
	_check(sim._rewind == null or String(sim._rewind.last_cut).contains("技の変更（ずっと）"), "ずっと残る変更は巻き戻しの区切り")
	_check(resumed.restore_checkpoint(sim.capture_checkpoint()) and resumed.returning_skill_change("mio") == shape,
		"途中保存から再開しても戦闘の後の形が残る（%s）" % resumed.checkpoint_problem)
	# 本人が倒れても反映する（§15-3）。b04_true_form は1回踏みとどまるので、続けて当てる。
	resumed.native.add_hazard({"shape": "circle", "center": resumed.pos[leader], "radius": 0.1, "t0": 1, "t1": 40, "dps": 30000})
	for step in 30:
		resumed.step()
	var result := Battle.collect(resumed, stage)
	_check(resumed.battle_person_state("mio") == "defeated" and result.get("skill_changes", {}).get("mio") == shape,
		"倒れた人材の変更も戦果に入る（%s）" % result.get("skill_changes"))
	core.apply_battle(attack, result)
	var person: Dictionary = core.persons.mio
	_check(person.get("battle_skill") == "b04_mark" and person.get("battle_passives") == ["b04_true_form"],
		"戦闘の後、人材の技が変わる")
	var reopened = Strategy.make_core(doc)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(core.to_dict()))
	_check(reopened.from_dict(saved).is_empty() and reopened.persons.mio.get("battle_passives") == ["b04_true_form"]
		and Battle.build_stage(reopened, reopened.make_attack(["mio"], "pass"), "attack").squads[0].get("leader_passives") == ["b04_true_form"],
		"戦略の保存→読み込みで残り、次の出撃にも付く")
	var old_save: Dictionary = saved.duplicate(true)
	for row: Dictionary in old_save.persons:
		row.erase("battle_passives")
		if row.id == "mio":
			row.battle_passives = ["b04_true_form", "missing_skill", "b04_mark"]
	var older = Strategy.make_core(doc)
	_check(older.from_dict(old_save).is_empty() and older.persons.mio.get("battle_passives") == ["b04_true_form"]
		and not older.persons.toki.has("battle_passives"), "古い保存も読め、知らない技と攻撃の技は捨てる")
	_authoring(doc)
	print("ずっと残る技の変更　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _authoring(doc: Dictionary) -> void:
	var work: Dictionary = doc.duplicate(true)
	for id: String in ["b04_spirit_call", "b04_other_self", "b04_paradox_touch"]:
		work.battle_skills.erase(id)
	work.persons[0].battle_passives = ["b04_guard_lesson", "b04_true_form"]
	_check(Skill.person_passives_problem(work.persons[0].battle_passives, work.battle_skills).is_empty()
		and not Document.validate(work, true).contains("常に効く技"), "常に効く技の一覧は作品の検査を通る")
	work.persons[0].battle_passives = ["b04_mark"]
	_check(Document.validate(work, true).contains("常に効く技「b04_mark」"), "攻撃の技を一覧に入れると知らせる")
	work.persons[0].battle_passives = ["b04_guard_lesson", "b04_guard_lesson"]
	_check(Document.validate(work, true).contains("重なって"), "重なりを知らせる")


func _battle(stage: Dictionary) -> Sim:
	var data := Loader.load_all(stage)
	var map := Map.new()
	map.setup(Map.blank_dict(36, 24), data.terrains, data.rules, data.objects)
	var setup := stage.duplicate(true)
	for i in setup.squads.size():
		setup.squads[i].merge({"x": 4.5 if i == 0 else 31.5, "y": 8.5, "facing": [1, 0] if i == 0 else [-1, 0], "hold": true}, true)
	var sim := Sim.new()
	sim.setup(map, setup, data.units, data.rules, 951, [], data.effects, data.move_types)
	return sim
