# Lua の transform（BATTLE-SUMMON-SKILLS §4・§9・§12 S5、段階 S5a）を、画面なしで確かめる。
#   兵種と攻撃の技を替え、体力の割合・部隊・人材はそのまま。倒れた人・召喚物・同じ姿は false。
#   "permanent" は人材の本人だけで、戦果（returning_awakening）に入り、巻き戻しの区切りになる。"battle" は戦果に入らない。
#   ずっと残る変身は途中保存の lua_lasting_forms で往復する。
# 使い方：godot --headless --path . --script res://tests/check_lua_transform.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const SkillHitLua := preload("res://scripts/skill_hit_lua.gd")

const OWNERS := ["sg_hero", "sg_foe", "", ""]

var passed := 0
var failed := 0
var data := {}
var effects := {}
var form_changes: Array[int] = []


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "summon_units") and ClassDB.class_exists("LuaAPI"),
			"戦闘コアに型の付け替えと Lua がある"):
		data = Loader.load_all()
		effects = EffectData.effects_v2(data.effects)
		_run()
	print("Lua の変身　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _run() -> void:
	_check_battle_scope()
	_check_permanent()
	_check_refused()
	_check_checkpoint()


func _check(ok: bool, message: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", message)
	return ok


func _skills() -> Dictionary:
	var timed := Skill.on_hit_effect_ids(effects)
	return {
		"sg_fire": Skill.homing_shot("火球").merged({"range": 6.0}, true),
		"sg_ice": Skill.homing_shot("氷の矢").merged({"range": 6.0}, true),
		"sg_guard": {"name": "守り", "kind": "passive", "statuses": [{"id": timed[0]}]},
	}


func _units() -> Dictionary:
	var units: Dictionary = data.units.duplicate(true)
	units["sg_man"] = data.units.soldier.merged({"name": "的", "hp": 5000, "atk": 0, "speed": 0.0}, true)
	units["sg_big"] = data.units.soldier.merged({"name": "大きな姿", "hp": 8000, "atk": 0, "speed": 0.0}, true)
	return units


# 0：本人 sg_hero（陣営0、火球）、1：敵の本人 sg_foe（陣営1、氷の矢）、2：味方の兵（技なし）、3：敵の兵（遠く）。
func _battle(rewind := false) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var skills := _skills()
	var squads := [
		{"team": 0, "leader": "sg_man", "x": 5.5, "y": 5.5, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": skills.sg_fire, "leader_skill_id": "sg_fire"},
		{"team": 1, "leader": "sg_man", "x": 9.5, "y": 5.5, "facing": [-1, 0], "hold": true, "troops": [],
			"leader_skill": skills.sg_ice, "leader_skill_id": "sg_ice"},
		{"team": 0, "leader": "sg_man", "x": 5.5, "y": 9.5, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "sg_man", "x": 24.5, "y": 20.5, "facing": [-1, 0], "hold": true, "troops": []}]
	var stage := {"_owners": OWNERS, "_attack_team": 0, "squads": squads, "_battle_transform_skills": skills}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 600
	var sim := Sim.new()
	sim.setup(map, stage, _units(), rules, 29, [], effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	form_changes.clear()
	sim.unit_form_changed.connect(func(unit: int) -> void: form_changes.append(unit))
	if rewind:
		sim._start_rewind()
	return sim


func _leader(sim: Sim, slot: int) -> int:
	return sim.squad_leader[sim.stage_squad_ids[slot]]


# 命中時の Lua を unit を hit_attacker として動かし、要求も適用する。
func _lua(sim: Sim, unit: int, source: String) -> Dictionary:
	var runner := SkillHitLua.new()
	var problem := runner.compile("t", source)
	if not problem.is_empty():
		return {"problem": problem}
	var result := runner.evaluate("t", 0.0, sim.tick, [], unit, -1, sim._hit_lua_read, sim._lua_context("hit", {}, sim.utype[unit]))
	if String(result.problem).is_empty():
		sim._apply_lua_result(result, unit, -1, sim.utype[unit], [])
	return result


# Lua の式 expression の真偽を読む（unit_heal の要求の量に入れて持ち帰る：真なら 1、偽なら 2。その要求は使わない）。
func _lua_bool(sim: Sim, unit: int, expression: String, body := "") -> Variant:
	var runner := SkillHitLua.new()
	var problem := runner.compile("t", body + "\nif " + expression + " then unit_heal(hit_attacker(), 1) else unit_heal(hit_attacker(), 2) end")
	if not problem.is_empty():
		return "compile: " + problem
	var result := runner.evaluate("t", 0.0, sim.tick, [], unit, -1, sim._hit_lua_read, sim._lua_context("hit", {}, sim.utype[unit]))
	if not String(result.problem).is_empty():
		return result.problem
	var rows: Array = result.get("hp", [])
	var answer: Variant = null
	if not rows.is_empty():
		answer = is_equal_approx(float(rows.back()[2]), 1.0)
	result.erase("hp")
	sim._apply_lua_result(result, unit, -1, sim.utype[unit], [])
	return answer


func _attack_of(sim: Sim, unit: int) -> String:
	return String(sim.unit_skills.skills_of(sim, unit).attack)


func _base_of(sim: Sim, unit: int) -> String:
	return String(sim.unit_skills.skills_of(sim, unit).base)


# "battle"：兵種を替えて技は保つ。体力の割合・部隊・人材はそのまま。戦果には入らない。
func _check_battle_scope() -> void:
	var sim := _battle()
	var hero := _leader(sim, 0)
	_lua(sim, hero, "unit_damage(hit_attacker(), 1000)")
	var ratio: float = sim.hp[hero] / sim.max_hp[hero]
	var before: int = sim.utype[hero]
	_check(_lua_bool(sim, hero, "transform(hit_attacker(), {unit = \"sg_big\"})") == true, "transform は受け付けると true")
	_check(sim.utype[hero] != before and _base_of(sim, hero) == "sg_big" and _attack_of(sim, hero) == "sg_fire",
		"兵種が替わり、技を省くと今の攻撃の技を保つ")
	_check(is_equal_approx(sim.hp[hero] / sim.max_hp[hero], ratio) and is_equal_approx(sim.max_hp[hero], 8000.0),
		"体力の割合を保って新しい兵種の最大体力になる（%s / %s）" % [sim.hp[hero], sim.max_hp[hero]])
	_check(sim.squad_leader[sim.stage_squad_ids[0]] == hero and sim._unit_person_id(hero) == "sg_hero" and form_changes == [hero],
		"部隊と人材はそのままで、姿が替わったと知らせる")
	_check(sim.returning_awakening("sg_hero").is_empty(), "戦闘中だけの変身は戦果に入らない")
	_check(_lua_bool(sim, hero, "transform(hit_attacker(), {unit = \"sg_big\"})") == false, "同じ姿への変身は false")
	_check(_lua_bool(sim, hero, "transform(hit_attacker(), {unit = \"sg_man\", skill = \"sg_ice\"})") == true
		and _base_of(sim, hero) == "sg_man" and _attack_of(sim, hero) == "sg_ice", "兵種と技を一緒に替えられる")
	var mate := _leader(sim, 2)
	_check(_lua_bool(sim, mate, "transform(hit_attacker(), {unit = \"sg_big\", scope = \"戦闘中\"})") == true
		and _base_of(sim, mate) == "sg_big", "人材でない兵も戦闘中は変身できる")


# "permanent"：本人だけ。戦果に入り、巻き戻しの区切りになる。
func _check_permanent() -> void:
	var sim := _battle(true)
	var hero := _leader(sim, 0)
	var mate := _leader(sim, 2)
	sim._rewind.request(hero)
	sim.step()
	if not _check(sim._rewind.saves.has(hero), "巻き戻しの保存ができる"):
		return
	_check(_lua_bool(sim, mate, "not transform(hit_attacker(), {unit = \"sg_big\", scope = \"permanent\"})") == true
		and _base_of(sim, mate) == "sg_man", "人材でない兵のずっと残る変身は false")
	_check(_lua_bool(sim, hero, "transform(hit_attacker(), {unit = \"sg_big\", scope = \"ずっと\"})") == true
		and _base_of(sim, hero) == "sg_big", "本人はずっと残る変身ができる")
	_check(sim.returning_awakening("sg_hero") == {"unit": "sg_big", "skill": "sg_fire"},
		"ずっと残る変身は戦果に入る（%s）" % [sim.returning_awakening("sg_hero")])
	_check(not sim._rewind.saves.has(hero), "ずっと残る変身は巻き戻しの区切りになる（前の保存を捨てる）")


func _check_refused() -> void:
	var sim := _battle()
	var hero := _leader(sim, 0)
	var far := _leader(sim, 3)
	var got: Variant = _lua_bool(sim, hero, "c[1] ~= nil and not transform(c[1], {unit = \"sg_big\"})",
		"local c = summon_unit{unit = \"sg_man\", place = \"near\", near = hit_attacker()}")
	_check(got == true, "召喚物の変身は false（%s）" % [got])
	_check(_lua_bool(sim, hero, "not transform(hit_attacker(), {unit = \"no_such\"})") == true, "作品に無い兵種は false")
	_check(_lua_bool(sim, hero, "not transform(hit_attacker(), {skill = \"no_such\"})") == true, "作品に無い技は false")
	_check(String(_lua(sim, hero, "transform(hit_attacker(), {unit = \"sg_big\", color = 1})").get("problem", "")) != "",
		"知らない項目は誤り")
	sim.native.add_hazard({"shape": "circle", "center": sim.pos[far], "radius": 0.2, "t0": sim.native_tick,
		"t1": sim.native_tick + 2, "dps": 9999999.0})
	for i in 4:
		sim.step()
	if _check(sim.alive[far] == 0, "遠くの敵が倒れた"):
		_check(_lua_bool(sim, hero, "not transform(%d, {unit = \"sg_big\"})" % far) == true, "倒れた人の変身は false")
	_check(_base_of(sim, hero) == "sg_man", "受け付けなかった変身では姿は替わらない")


# 途中保存の往復：ずっと残る変身（戦果）と姿が同じになる。
func _check_checkpoint() -> void:
	var sim := _battle()
	var restored := _battle()
	if not _check(sim.prepare_checkpoint() and restored.prepare_checkpoint(), "途中保存を準備"):
		return
	var hero := _leader(sim, 0)
	_lua_bool(sim, hero, "transform(hit_attacker(), {unit = \"sg_big\", skill = \"sg_ice\", scope = \"permanent\"})")
	sim.step()
	var saved := sim.capture_checkpoint()
	var payload: Variant = bytes_to_var(saved.slice(0, saved.size() - 32)) if saved.size() > 32 else {}
	_check(payload is Dictionary and payload.get("lua_lasting_forms", []) == [["sg_hero", "sg_big", "sg_ice"]],
		"途中保存に lua_lasting_forms が入る")
	if not _check(not saved.is_empty() and restored.restore_checkpoint(saved), "変身の後の途中保存を読める"):
		return
	_check(restored.utype[hero] == sim.utype[hero] and _base_of(restored, hero) == "sg_big" and _attack_of(restored, hero) == "sg_ice",
		"読み込んだ後も変身した姿のまま")
	_check(restored.returning_awakening("sg_hero") == {"unit": "sg_big", "skill": "sg_ice"}, "読み込んだ後も戦果に入る")
