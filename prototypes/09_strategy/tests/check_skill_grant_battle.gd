# 戦闘の中の攻撃の技の付与・削除・コピー（BATTLE-SUMMON-SKILLS §5.1・§5.2・§9・§12 S5、段階 S5a）を、画面なしで確かめる。
#   付与で型が替わってその技で攻撃し、削除で兵種の普通の攻撃に戻る。奪う例。召喚物・ずっと・常に効く技は受け付けない。
#   戦果・戦略側は変わらない。巻き戻しで戻り、途中保存の往復で同じになる。
#   常に効く技（段階 S5b）：付けると合図が動き状態がかかり、外すと止まって状態が外れる。召喚物にも付けられる。
#   常に効く技の隊長に攻撃の技を付けても常に効く技は残る。ずっと残る変更は段階 S6。
# 使い方：godot --headless --path . --script res://tests/check_skill_grant_battle.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const SkillHitLua := preload("res://scripts/skill_hit_lua.gd")

const OWNERS := ["sg_hero", "sg_foe", "", "", "sg_guardian"]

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
	print("技の付与（戦闘中）　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _run() -> void:
	_check_read()
	_check_grant_remove()
	_check_steal()
	_check_refused()
	_check_rewind()
	_check_checkpoint()
	_check_passive_status()
	_check_passive_hooks()
	_check_passive_born()
	_check_passive_summon()
	_check_passive_rewind()
	_check_passive_checkpoint()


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
		"sg_watch": {"name": "見張り", "kind": "passive", "hooks": [{"on": "攻撃を受けた", "lua": "local x = 1", "times": 9999}]},
	}


func _units() -> Dictionary:
	var units: Dictionary = data.units.duplicate(true)
	units["sg_man"] = data.units.soldier.merged({"name": "的", "hp": 5000, "atk": 0, "speed": 0.0}, true)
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
		{"team": 1, "leader": "sg_man", "x": 24.5, "y": 20.5, "facing": [-1, 0], "hold": true, "troops": []},
		{"team": 0, "leader": "sg_man", "x": 2.5, "y": 20.5, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": skills.sg_guard, "leader_skill_id": "sg_guard"}]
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


func _check_read() -> void:
	var sim := _battle()
	var hero := _leader(sim, 0)
	_check(_attack_of(sim, hero) == "sg_fire" and _attack_of(sim, _leader(sim, 1)) == "sg_ice" and _attack_of(sim, _leader(sim, 2)) == "",
		"出撃時の攻撃の技を型から読む")
	_check(_lua_bool(sim, hero, "s.attack == \"sg_fire\" and #s.passives == 0", "local s = unit_skills(hit_attacker())") == true,
		"Lua の unit_skills は攻撃の技と常に効く技の一覧を返す")
	_check(_lua_bool(sim, hero, "s.attack == nil", "local s = unit_skills(%d)" % _leader(sim, 2)) == true, "技なしの人の attack は nil")


func _check_grant_remove() -> void:
	var sim := _battle()
	var mate := _leader(sim, 2)
	var plain: int = sim.utype[mate]
	var hp_ratio: float = sim.hp[mate] / sim.max_hp[mate]
	_check(_lua_bool(sim, mate, "skill_grant(hit_attacker(), \"sg_ice\")") == true, "skill_grant は受け付けると true")
	_check(sim.utype[mate] != plain and _attack_of(sim, mate) == "sg_ice" and form_changes == [mate],
		"付与で型が替わり、姿が替わったと知らせる（%s）" % [form_changes])
	_check(is_equal_approx(sim.hp[mate] / sim.max_hp[mate], hp_ratio) and sim.squad_leader[sim.stage_squad_ids[2]] == mate,
		"付与の後も体力の割合と部隊はそのまま")
	_check(sim.types[sim.utype[mate]].has("homing_shot"), "付与した技の型（追尾弾）で攻撃する")
	_check(_lua_bool(sim, mate, "skill_grant(hit_attacker(), \"sg_ice\")") == false, "同じ技をもう一度付けるのは false")
	_check(_lua_bool(sim, mate, "skill_remove(hit_attacker(), \"sg_fire\")") == false, "持っていない技の削除は false")
	_check(_lua_bool(sim, mate, "skill_remove(hit_attacker(), \"sg_ice\", \"戦闘中\")") == true and sim.utype[mate] == plain
		and _attack_of(sim, mate) == "", "削除で兵種の普通の攻撃（元の型）に戻る（日本語の範囲も読む）")
	# 攻撃の技の置き換え：本人の火球を氷の矢に替える（攻撃の技は1つだけ）。
	var hero := _leader(sim, 0)
	_check(_lua_bool(sim, hero, "skill_grant(hit_attacker(), \"sg_ice\")") == true and _attack_of(sim, hero) == "sg_ice",
		"攻撃の技を付与すると前の技は置き換わる")
	_check(sim.returning_awakening("sg_hero").is_empty(), "戦闘中だけの付与は戦果（戦略へ渡す変身）に入らない")


func _check_steal() -> void:
	var sim := _battle()
	var foe := _leader(sim, 1)
	var mate := _leader(sim, 2)
	var body := "local foe, ally = %d, %d\nlocal s = unit_skills(foe)\nlocal ok = false\n" % [foe, mate] \
		+ "if s.attack and skill_copy(foe, ally, \"battle\") then ok = skill_remove(foe, s.attack, \"battle\") end"
	_check(_lua_bool(sim, _leader(sim, 0), "ok", body) == true, "奪う例を書ける")
	_check(_attack_of(sim, mate) == "sg_ice" and _attack_of(sim, foe) == "", "敵の攻撃の技が味方に移り、敵は普通の攻撃になる")
	_check(_lua_bool(sim, mate, "not skill_copy(%d, hit_attacker(), \"battle\")" % foe) == true, "攻撃の技の無い人からのコピーは false")
	_check(_lua_bool(sim, foe, "not skill_copy(%d, hit_attacker(), \"battle\", \"sg_fire\")" % mate) == true,
		"持っていない技を名指しでコピーすると false")


func _check_refused() -> void:
	var sim := _battle()
	var hero := _leader(sim, 0)
	var mate := _leader(sim, 2)
	_check(_lua_bool(sim, mate, "not skill_grant(hit_attacker(), \"sg_ice\", \"permanent\")") == true and _attack_of(sim, mate) == "",
		"ずっと残る付与（S6）はまだ false")
	_check(_lua_bool(sim, mate, "not skill_grant(hit_attacker(), \"no_such\")") == true, "作品に無い技は false")
	_check(_lua_bool(sim, mate, "not skill_grant(9999, \"sg_ice\")") == true, "居ない人は false")
	var got: Variant = _lua_bool(sim, hero, "c[1] ~= nil and not skill_grant(c[1], \"sg_ice\")",
		"local c = summon_unit{unit = \"sg_man\", place = \"near\", near = hit_attacker()}")
	_check(got == true, "召喚物への攻撃の技の付与は false（%s）" % [got])
	_check(String(_lua(sim, mate, "skill_grant(hit_attacker(), \"sg_ice\", \"いつも\")").get("problem", "")).contains("範囲"),
		"知らない範囲の名前は誤り")
	_check(sim.n > 4 and _attack_of(sim, mate) == "", "誤りで止まった Lua の要求は使わない")
	var runner := SkillHitLua.new()
	runner.compile("t", "unit_heal(hit_attacker(), skill_grant(hit_attacker(), \"sg_ice\") and 1 or 2)")
	var preview := runner.evaluate("t", 0.0, 0, [], mate, -1)
	_check(String(preview.problem).is_empty() and float(preview.hp[0][2]) == 2.0 and not preview.has("skill_changes"),
		"戦闘につながっていないとき（エディターの下見）は false で要求を出さない")


# 巻き戻し：保存の後の付与が、戻った後に元へ戻り、姿が戻ったと知らせる。
func _check_rewind() -> void:
	var sim := _battle(true)
	var hero := _leader(sim, 0)
	var mate := _leader(sim, 2)
	var plain: int = sim.utype[mate]
	sim._rewind.request(hero)
	sim.step()
	if not _check(sim._rewind.saves.has(hero), "巻き戻しの保存ができる"):
		return
	_lua_bool(sim, mate, "skill_grant(hit_attacker(), \"sg_ice\")")
	_lua_bool(sim, hero, "skill_grant(hit_attacker(), \"sg_ice\")")
	_check(sim.utype[mate] != plain and _attack_of(sim, hero) == "sg_ice", "保存の後に付与した")
	form_changes.clear()
	sim.native.add_hazard({"shape": "circle", "center": sim.pos[hero], "radius": 0.2, "t0": sim.native_tick,
		"t1": sim.native_tick + 2, "dps": 9999999.0})
	var rewound := false
	for i in 6:
		sim.view_events.clear()
		sim.step()
		if sim.view_events.any(func(ev: Dictionary) -> bool: return ev.type == "rewind"):
			rewound = true
			break
	if not _check(rewound, "持ち主が倒れて保存の時へ戻る"):
		return
	_check(sim.utype[mate] == plain and _attack_of(sim, mate) == "" and _attack_of(sim, hero) == "sg_fire",
		"戻った後は付与の前の技に戻る")
	_check(form_changes.has(mate) and form_changes.has(hero), "戻って姿が替わった人を知らせる（%s）" % [form_changes])


# 途中保存の往復：付与した型（後から足した型）と技が同じになる。
func _check_checkpoint() -> void:
	var sim := _battle()
	var restored := _battle()
	if not _check(sim.prepare_checkpoint() and restored.prepare_checkpoint(), "途中保存を準備"):
		return
	var mate := _leader(sim, 2)
	_lua_bool(sim, mate, "skill_grant(hit_attacker(), \"sg_fire\")")
	sim.step()
	var saved := sim.capture_checkpoint()
	if not _check(not saved.is_empty() and restored.restore_checkpoint(saved), "付与の後の途中保存を読める"):
		return
	_check(restored.utype[mate] == sim.utype[mate] and _attack_of(restored, mate) == "sg_fire",
		"読み込んだ後も付与した技のまま（型 %d）" % restored.utype[mate])
	_check(_lua_bool(restored, mate, "skill_remove(hit_attacker(), \"sg_fire\")") == true and _attack_of(restored, mate) == "",
		"読み込んだ後も外せる")


# 人 unit に効いている状態の番号の一覧（C++ の [番号, 重ね, 残り] の組から）。
func _effects(sim: Sim, unit: int) -> Array:
	var out: Array = []
	var list: PackedInt32Array = sim.native.get_unit_effects(unit)
	for row in range(0, list.size(), 3):
		if list[row + 1] > 0:
			out.append(list[row])
	return out


func _guard_effect(sim: Sim) -> int:
	return sim.effect_ids.find(String(_skills().sg_guard.statuses[0].id))


func _passives_of(sim: Sim, unit: int) -> Array:
	return sim.unit_skills.skills_of(sim, unit).passives


# §5.1：常に効く技の状態は付けるとかかり、外すと外れる。型は替わらない。
func _check_passive_status() -> void:
	var sim := _battle()
	var mate := _leader(sim, 2)
	var plain: int = sim.utype[mate]
	var guard := _guard_effect(sim)
	_check(_lua_bool(sim, mate, "skill_grant(hit_attacker(), \"sg_guard\")") == true, "常に効く技の付与は true")
	_check(_passives_of(sim, mate) == ["sg_guard"] and _attack_of(sim, mate) == "" and sim.utype[mate] == plain,
		"常に効く技は一覧に入り、型（攻撃）は替わらない")
	_check(_effects(sim, mate).has(guard), "付けた常に効く技の状態がかかる")
	_check(_lua_bool(sim, mate, "s.passives[1] == \"sg_guard\" and s.attack == nil", "local s = unit_skills(hit_attacker())") == true,
		"Lua の unit_skills に常に効く技が出る")
	_check(_lua_bool(sim, mate, "not skill_grant(hit_attacker(), \"sg_guard\")") == true, "同じ常に効く技を2回は付けられない")
	_check(_lua_bool(sim, mate, "skill_grant(hit_attacker(), \"sg_ice\")") == true and _passives_of(sim, mate) == ["sg_guard"]
		and _attack_of(sim, mate) == "sg_ice", "攻撃の技を付けても常に効く技は残る")
	_check(_lua_bool(sim, mate, "skill_remove(hit_attacker(), \"sg_guard\")") == true and _passives_of(sim, mate).is_empty()
		and not _effects(sim, mate).has(guard) and _attack_of(sim, mate) == "sg_ice", "外すと一覧から消え、状態も外れる")
	_check(_lua_bool(sim, mate, "not skill_remove(hit_attacker(), \"sg_guard\")") == true, "持っていない常に効く技は外せない")
	_check(_lua_bool(sim, mate, "not skill_grant(hit_attacker(), \"sg_guard\", \"permanent\")") == true,
		"ずっと残る付与（S6）はまだ false")


# §5.1：付けた常に効く技の合図が動き、外すと止まる（回数つきの行の「使った回数」で数える）。
func _hook_uses(sim: Sim, unit: int) -> int:
	var total := 0
	for key: Variant in sim._hooks.used:
		if key is Array and int(key[0]) == unit:
			total += int(sim._hooks.used[key])
	return total


func _check_passive_hooks() -> void:
	var sim := _battle()
	sim.prepare_checkpoint()
	var hero := _leader(sim, 0)
	_lua_bool(sim, hero, "skill_grant(hit_attacker(), \"sg_watch\")")
	for i in 150:
		sim.step()
	var fired := _hook_uses(sim, hero)
	_check(fired > 0, "付けた常に効く技の合図が攻撃を受けるたびに動く（%d 回）" % fired)
	var restored := _battle()
	if restored.prepare_checkpoint():
		var saved := sim.capture_checkpoint()
		_check(not saved.is_empty() and restored.restore_checkpoint(saved) and _hook_uses(restored, hero) == fired,
			"付けた常に効く技の合図の使った回数も途中保存で往復する")
	_lua_bool(sim, hero, "skill_remove(hit_attacker(), \"sg_watch\")")
	for i in 150:
		sim.step()
	_check(_hook_uses(sim, hero) == fired, "外した後は合図が動かない（%d 回のまま）" % fired)


# 常に効く技の隊長（型そのものが常に効く技）：攻撃の技を付けても合図・状態は残る。外すと兵種の普通の型へ。
func _check_passive_born() -> void:
	var sim := _battle()
	var guardian := _leader(sim, 4)
	var guard := _guard_effect(sim)
	_check(_passives_of(sim, guardian) == ["sg_guard"] and _effects(sim, guardian).has(guard), "隊長の常に効く技が一覧に出る")
	_check(_lua_bool(sim, guardian, "skill_grant(hit_attacker(), \"sg_fire\")") == true and _attack_of(sim, guardian) == "sg_fire"
		and _passives_of(sim, guardian) == ["sg_guard"] and _effects(sim, guardian).has(guard),
		"常に効く技の隊長に攻撃の技を付けても常に効く技と状態は残る")
	_check(_lua_bool(sim, guardian, "skill_remove(hit_attacker(), \"sg_guard\")") == true and _passives_of(sim, guardian).is_empty()
		and not _effects(sim, guardian).has(guard) and _attack_of(sim, guardian) == "sg_fire", "その後で常に効く技を外せる")
	var other := _battle()
	var holder := _leader(other, 4)
	var born: int = other.utype[holder]
	_check(_lua_bool(other, holder, "skill_remove(hit_attacker(), \"sg_guard\")") == true and other.utype[holder] != born
		and _passives_of(other, holder).is_empty() and not _effects(other, holder).has(guard),
		"型そのものの常に効く技を外すと兵種の普通の型になり、状態も外れる")
	_check(_lua_bool(other, holder, "transform(hit_attacker(), {unit = \"sg_man\", skill = \"sg_ice\"})") == true
		and _passives_of(other, holder).is_empty(), "外した後の変身で常に効く技は戻らない")
	var third := _battle()
	var keeper := _leader(third, 4)
	_check(_lua_bool(third, keeper, "transform(hit_attacker(), {skill = \"sg_ice\"})") == true and _passives_of(third, keeper) == ["sg_guard"]
		and _effects(third, keeper).has(guard), "変身しても常に効く技は持っていく")


# §5.2：召喚物にも常に効く技は付けられる（攻撃の技は false）。
func _check_passive_summon() -> void:
	var sim := _battle()
	var hero := _leader(sim, 0)
	var got: Variant = _lua_bool(sim, hero, "c[1] ~= nil and skill_grant(c[1], \"sg_guard\") and not skill_grant(c[1], \"sg_ice\")",
		"local c = summon_unit{unit = \"sg_man\", place = \"near\", near = hit_attacker()}")
	var summoned := sim.n - 1
	_check(got == true and _passives_of(sim, summoned) == ["sg_guard"] and _effects(sim, summoned).has(_guard_effect(sim)),
		"召喚物に常に効く技を付けられる（%s）" % [got])


# §9.2：保存の後に付けた常に効く技は、戻った後に外れている（状態も）。
func _check_passive_rewind() -> void:
	var sim := _battle(true)
	var hero := _leader(sim, 0)
	var mate := _leader(sim, 2)
	sim._rewind.request(hero)
	sim.step()
	if not _check(sim._rewind.saves.has(hero), "巻き戻しの保存ができる（常に効く技）"):
		return
	_lua_bool(sim, mate, "skill_grant(hit_attacker(), \"sg_guard\")")
	_check(_passives_of(sim, mate) == ["sg_guard"], "保存の後に常に効く技を付けた")
	sim.native.add_hazard({"shape": "circle", "center": sim.pos[hero], "radius": 0.2, "t0": sim.native_tick,
		"t1": sim.native_tick + 2, "dps": 9999999.0})
	var rewound := false
	for i in 6:
		sim.view_events.clear()
		sim.step()
		if sim.view_events.any(func(ev: Dictionary) -> bool: return ev.type == "rewind"):
			rewound = true
			break
	if not _check(rewound, "持ち主が倒れて保存の時へ戻る（常に効く技）"):
		return
	_check(_passives_of(sim, mate).is_empty() and not _effects(sim, mate).has(_guard_effect(sim)),
		"戻った後は常に効く技も状態も付ける前に戻る")


# §9.1：途中保存の往復で付けた常に効く技が同じになる。
func _check_passive_checkpoint() -> void:
	var sim := _battle()
	var restored := _battle()
	if not _check(sim.prepare_checkpoint() and restored.prepare_checkpoint(), "途中保存を準備（常に効く技）"):
		return
	var mate := _leader(sim, 2)
	var guardian := _leader(sim, 4)
	_lua_bool(sim, mate, "skill_grant(hit_attacker(), \"sg_guard\")")
	_lua_bool(sim, guardian, "skill_grant(hit_attacker(), \"sg_fire\")")
	sim.step()
	var saved := sim.capture_checkpoint()
	var payload: Variant = bytes_to_var(saved.slice(0, saved.size() - 32)) if saved.size() > 32 else {}
	_check(payload is Dictionary and (payload.get("unit_passives", []) as Array).size() == 2, "途中保存に unit_passives が入る")
	if not _check(not saved.is_empty() and restored.restore_checkpoint(saved), "常に効く技を付けた後の途中保存を読める"):
		return
	_check(_passives_of(restored, mate) == ["sg_guard"] and _effects(restored, mate).has(_guard_effect(restored))
		and _passives_of(restored, guardian) == ["sg_guard"] and _attack_of(restored, guardian) == "sg_fire",
		"読み込んだ後も常に効く技と状態が同じ")
	_check(_lua_bool(restored, mate, "skill_remove(hit_attacker(), \"sg_guard\")") == true and _passives_of(restored, mate).is_empty(),
		"読み込んだ後も外せる")
	var bad: Dictionary = payload.duplicate(true)
	bad.unit_passives = [[mate, [["sg_fire", 0]]]]
	var broken := var_to_bytes(bad)
	broken.append_array(sim._checkpoint_hash(broken))
	var third := _battle()
	third.prepare_checkpoint()
	_check(not third.restore_checkpoint(broken), "常に効く技でない技の付与の記録は読まない")
