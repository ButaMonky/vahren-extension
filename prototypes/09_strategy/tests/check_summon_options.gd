# 召喚の設定（BATTLE-SUMMON-SKILLS §1.1〜§1.3・§12 S2、段階 S2a）を、画面なしで確かめる。
#   欄の検査・① 並べた兵種を並べた順に・② join／new_player・③ つなぐ・④ 消える（倒れた扱いにしない）・
#   ⑤ 強さ・⑥ 出る場所・⑧ 陣営（敵・中立）と経験値・途中保存と巻き戻しの後の印。
#   ⑨ 限度数（limits・summon_count・summon_limit_add）は段階 S2b（tests/check_summon_limits.gd）。
# 使い方：godot --headless --path . --script res://tests/check_summon_options.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Growth := preload("res://scripts/growth.gd")
const EffectData := preload("res://scripts/effect_data.gd")
var main_script: GDScript = null
const CASTER := Vector2(6.5, 6.5)
const DUMMY := Vector2(10.5, 6.5)
const FRIEND := Vector2(3.5, 20.5)
const FOE := Vector2(24.5, 20.5)

var passed := 0
var failed := 0
var data := {}
var effects := {}


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "summon_units"), "戦闘コアに summon_units がある"):
		main_script = load("res://scripts/main.gd")
		data = Loader.load_all()
		effects = EffectData.effects_v2(data.effects)
		_check_fields()
		_check_compat()
		_check_list_order()
		_check_squads()
		_check_follow()
		_check_vanish()
		_check_level()
		_check_place()
		_check_sides()
		_check_growth_rule()
		_check_checkpoint()
		_check_rewind()
	print("召喚の設定　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, message: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", message)
	return ok


func _skill(summon: Variant = {}, unit: Variant = "sm_a", count := 1, cap := 3) -> Dictionary:
	var skill := {"name": "呼ぶ", "kind": "summon_wave", "unit": unit, "count": count, "alive_cap": cap, "reach": 6.0, "windup": 0.1}
	if summon != null:
		skill["summon"] = summon
	return skill


func _units() -> Dictionary:
	var units: Dictionary = data.units.duplicate(true)
	units["sm_caller"] = data.units.soldier.merged({"name": "呼び手", "hp": 5000, "atk": 0, "speed": 0.0}, true)
	units["sm_dummy"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "speed": 0.0}, true)
	units["sm_a"] = data.units.soldier.merged({"name": "呼ばれる甲", "hp": 100, "atk": 5, "speed": 1.5}, true)
	units["sm_b"] = data.units.archer.merged({"name": "呼ばれる乙", "hp": 80, "atk": 5, "speed": 1.5}, true)
	return units


# 0：呼び手（陣営0）、1：的（陣営1、4マス先）、2：遠くの味方（人材 sm_friend）、3：遠くの敵。
func _battle(skill: Dictionary, options := {}) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var caster := {"team": 0, "leader": "sm_caller", "x": CASTER.x, "y": CASTER.y, "facing": [1, 0], "hold": true,
		"troops": [], "leader_skill": skill, "leader_level": int(options.get("level", 1))}
	var squads := [caster,
		{"team": 1, "leader": "sm_dummy", "x": DUMMY.x, "y": DUMMY.y, "facing": [-1, 0], "hold": true, "troops": []},
		{"team": 0, "leader": "sm_dummy", "x": FRIEND.x, "y": FRIEND.y, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "sm_dummy", "x": FOE.x, "y": FOE.y, "facing": [-1, 0], "hold": true, "troops": []}]
	var stage := {"_owners": ["sm_hero", "", "sm_friend", ""], "_attack_team": 0, "squads": squads}
	if options.get("growth", false):
		stage["_growth_on"] = true
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 600
	var sim := Sim.new()
	sim.want_events = true
	sim.setup(map, stage, _units(), rules, 51, [], effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _leader(sim: Sim, slot: int) -> int:
	return sim.squad_leader[sim.stage_squad_ids[slot]]


# 最初に召喚物が出るまで進める（出なければ空）。
func _until_summoned(sim: Sim, limit := 240) -> Array[int]:
	var guard := 0
	while sim.summons.rows.is_empty() and guard < limit and sim.winner == -1:
		sim.step()
		guard += 1
	var out: Array[int] = []
	for row: Dictionary in sim.summons.rows:
		out.append(int(row.unit))
	return out


func _summoned_ids(sim: Sim, units: Array[int]) -> Array:
	return units.map(func(u: int) -> String: return sim.type_ids[sim.utype[u]])


func _check_fields() -> void:
	_check(Skill.valid(_skill()) and Skill.valid(_skill(null)), "欄 summon の有り無しのどちらも正しい技")
	_check(Skill.valid(_skill({}, ["sm_a", "sm_b"])) and not Skill.valid(_skill(null, ["sm_a", "sm_b"])),
		"兵種の配列は欄 summon がある技だけ")
	_check(not Skill.valid(_skill({"pick": "random"})) and not Skill.valid(_skill({"units": ["sm_a"]})),
		"以前の案の pick・units は誤り")
	_check(not Skill.valid(_skill({}, ["sm_a", "sm_a", "sm_a", "sm_a", "sm_a", "sm_a", "sm_a", "sm_a", "sm_a"])),
		"兵種の配列は8件まで")
	_check(not Skill.valid(_skill({"squad": "join", "side": "enemy"})) and not Skill.valid(_skill({"squad": "new_player", "side": "neutral"})),
		"join・new_player は味方だけ")
	_check(not Skill.valid(_skill({"place": "person"})) and Skill.valid(_skill({"place": "person", "place_person": "sm_friend"}))
		and not Skill.valid(_skill({"place_person": "sm_friend"})), "place_person は place が person のときだけ")
	_check(Skill.valid(_skill({"follow": {"to": "caster", "radius": 3}})) and not Skill.valid(_skill({"follow": {"to": "caster", "radius": 20}}))
		and not Skill.valid(_skill({"follow": {"to": "person", "radius": 3}})), "follow の形と範囲")
	_check(Skill.valid(_skill({"level": {"fixed": 5}})) and not Skill.valid(_skill({"level": {"percent": 0}}))
		and not Skill.valid(_skill({"level": {"percent": 20, "fixed": 3}})) and not Skill.valid(_skill({"seconds": -1})),
		"level・seconds の範囲")
	_check(Skill.valid(_skill({"limits": []})) and Skill.valid(_skill({"grant": ["x"]})),
		"limits（⑨）と grant（S5。詳しくは tests/check_summon_grant.gd）を受け付ける")
	_check(Skill.summon_unit_exists(["sm_a", "archer"], _units()) and not Skill.summon_unit_exists(["sm_a", "無い"], _units()),
		"兵種の配列は全部があるか確かめる")


# 互換：欄 summon の無い技は今の C++ の道（溜めの後に C++ が出し、係は何も覚えない）。
func _check_compat() -> void:
	var sim := _battle(_skill(null))
	var caster := _leader(sim, 0)
	var guard := 0
	var units_before := sim.n
	while sim.n == units_before and guard < 240:
		sim.step()
		guard += 1
	_check(sim.n > units_before and sim.summons.rows.is_empty() and sim.summon_sources[sim.n - 1] == caster
		and not sim.types[sim.utype[caster]].summon_wave.get("deferred", false), "欄 summon の無い技は今の道で出る")


# ① 並べた兵種を並べた順に、それぞれ count 体。
func _check_list_order() -> void:
	var sim := _battle(_skill({}, ["sm_a", "sm_b"], 2, 6))
	var caster := _leader(sim, 0)
	_check(sim.types[sim.utype[caster]].summon_wave.get("deferred") == true, "欄 summon の技は溜めの後に知らせだけ出す型")
	var units := _until_summoned(sim)
	_check(_summoned_ids(sim, units) == ["sm_a", "sm_a", "sm_b", "sm_b"], "a を2体・b を2体の順に出す（%s）" % [_summoned_ids(sim, units)])
	_check(units.all(func(u: int) -> bool: return sim.summon_sources[u] == caster and sim.team[u] == 0), "呼び手の味方として出る")
	var squad := sim.squad_of[units[0]]
	_check(squad != sim.squad_of[caster] and units.all(func(u: int) -> bool: return sim.squad_of[u] == squad), "new は新しい部隊1つ")
	# 同じ技の同時の数（alive_cap）の残りで切る。
	var capped := _battle(_skill({}, ["sm_a", "sm_b"], 2, 3))
	_check(_until_summoned(capped).size() == 3, "同時に居られる数（この技）の残りで出る数を切る")


func _check_squads() -> void:
	var sim := _battle(_skill({"squad": "join"}, "sm_a", 2, 4))
	var caster := _leader(sim, 0)
	var units := _until_summoned(sim)
	var squad := sim.squad_of[caster]
	_check(units.size() == 2 and units.all(func(u: int) -> bool: return sim.squad_of[u] == squad)
		and sim.squad_members[squad].has(units[0]) and sim.squad_members[squad].has(units[1]), "join は使い手の部隊の兵になる")
	var player := _battle(_skill({"squad": "new_player"}))
	var caster2 := _leader(player, 0)
	var made := _until_summoned(player)
	var own := player.squad_of[made[0]]
	_check(player.summons.player_source(own) == caster2 and not player.summons.cpu_squad(own), "new_player は呼び手を覚える")
	# 人材プレイ：自分の人材（sm_hero）が呼んだ new_player の部隊は指示でき、new の部隊はできない。
	var game = main_script.new()
	game.sim = player
	game.data = {"stage": {"_player_person": "sm_hero", "_owners": ["sm_hero", "", "sm_friend", ""]}}
	_check(game._player_owns_squad(own) and game._player_owns_squad(player.squad_of[caster2])
		and not game._player_owns_squad(player.stage_squad_ids[2]), "人材プレイで自分の人材の new_player の部隊を指示できる")
	var plain := _battle(_skill({}))
	var made2 := _until_summoned(plain)
	game.sim = plain
	_check(not game._player_owns_squad(plain.squad_of[made2[0]]), "人材プレイでは new の召喚物は指示できない（今と同じ）")
	game.data = {"stage": {"_owners": ["sm_hero", "", "sm_friend", ""]}}
	_check(game._player_owns_squad(plain.squad_of[made2[0]]), "人材プレイでなければ new の召喚物も指示できる（今と同じ）")
	game.free()


# ③ つないだ先（使い手）から半径の外へ出ない（的を追っても戻る）。
func _check_follow() -> void:
	var sim := _battle(_skill({"follow": {"to": "caster", "radius": 2}}, "sm_a", 2, 2))
	var caster := _leader(sim, 0)
	var units := _until_summoned(sim)
	var row: Dictionary = sim.summons.rows[0]
	_check(int(row.leash_to) == caster and is_equal_approx(float(row.leash_radius), 2.0), "つなぐ先と半径を覚える")
	var free := _battle(_skill({}, "sm_a", 2, 2))
	var loose := _until_summoned(free)
	var far := 0.0
	var free_far := 0.0
	for i in 240:
		sim.step()
		free.step()
		far = maxf(far, sim.pos[units[0]].distance_to(sim.pos[caster]))
		free_far = maxf(free_far, free.pos[loose[0]].distance_to(free.pos[_leader(free, 0)]))
	_check(far <= 2.0 + 1.6 and free_far > far, "つないだ召喚物は使い手のそばに留まる（%.2f、つながない %.2f）" % [far, free_far])


# ④ 使い手が倒れた刻みに消え（倒れた扱いにしない）、秒数で消え、vanish_with_caster: false なら残る。
func _check_vanish() -> void:
	var sim := _battle(_skill({}, "sm_a", 2, 2), {"growth": true})
	var caster := _leader(sim, 0)
	var units := _until_summoned(sim)
	sim.native.adjust_unit_hp(caster, -1e7)
	sim.step()
	var deaths: Array = sim.events.filter(func(ev: Dictionary) -> bool: return ev.type == "death").map(func(ev: Dictionary) -> int: return ev.id)
	_check(sim.alive[caster] == 0 and units.all(func(u: int) -> bool: return sim.alive[u] == 0 and not deaths.has(u)),
		"使い手が倒れた刻みに消え、倒れた知らせは出ない（%s）" % [deaths])
	var stay := _battle(_skill({"vanish_with_caster": false}, "sm_a", 1, 1))
	var kept := _until_summoned(stay)
	stay.native.adjust_unit_hp(_leader(stay, 0), -1e7)
	stay.step()
	stay.step()
	_check(stay.alive[kept[0]] == 1, "vanish_with_caster: false なら残る")
	var timed := _battle(_skill({"seconds": 2}, "sm_a", 1, 1))
	var made := _until_summoned(timed)
	var until := int(timed.summons.rows[0].until)
	_check(until == timed.native_tick + 60, "2秒で消える刻みを覚える（%d）" % until)
	while timed.native_tick < until - 1:
		timed.step()
	_check(timed.alive[made[0]] == 1, "時刻の前は居る")
	timed.step()
	_check(timed.alive[made[0]] == 0, "時刻の刻みに消える")


# ⑤ 使い手 Lv30・20％で Lv6。fixed。成長の無い戦闘でも部隊のレベルで決まる。
func _check_level() -> void:
	var def: Dictionary = _units().sm_a
	for growth: bool in [true, false]:
		var sim := _battle(_skill({}), {"growth": growth, "level": 30})
		var units := _until_summoned(sim)
		var want := float(def.hp) + float(Growth.stat_bonus(def, 6, {}, sim._growth_rules_all).hp)
		_check(sim.caster_level(_leader(sim, 0)) == 30 and is_equal_approx(sim.max_hp[units[0]], want),
			"使い手 Lv30・20％で Lv6 の体力（成長%s、%.1f と %.1f）" % ["あり" if growth else "なし", sim.max_hp[units[0]], want])
	var fixed := _battle(_skill({"level": {"fixed": 3}}), {"level": 30})
	var made := _until_summoned(fixed)
	_check(is_equal_approx(fixed.max_hp[made[0]], float(def.hp) + float(Growth.stat_bonus(def, 3, {}, fixed._growth_rules_all).hp)),
		"fixed のレベル")
	var low := _battle(_skill({}), {"level": 2})
	var weak := _until_summoned(low)
	_check(is_equal_approx(low.max_hp[weak[0]], float(def.hp)), "Lv2 の20％は Lv1（兵種の素の強さ）")


# ⑥ 狙った相手のそば・指定の人材のそば・居なければ使い手のそば。
func _check_place() -> void:
	var target := _battle(_skill({"place": "target"}))
	var units := _until_summoned(target)
	_check(target.pos[units[0]].distance_to(DUMMY) < 3.6 and target.pos[units[0]].distance_to(DUMMY) < target.pos[units[0]].distance_to(CASTER),
		"place: target は狙った相手のそば（%s）" % target.pos[units[0]])
	var person := _battle(_skill({"place": "person", "place_person": "sm_friend"}))
	var near := _until_summoned(person)
	_check(person.pos[near[0]].distance_to(FRIEND) < 3.6, "place: person は指定の人材のそば（%s）" % person.pos[near[0]])
	var missing := _battle(_skill({"place": "person", "place_person": "居ない人"}))
	var home := _until_summoned(missing)
	_check(missing.pos[home[0]].distance_to(CASTER) < 3.6, "指定の人材が居なければ使い手のそば")


# ⑧ 敵は相手の陣営に出て CPU が動かす。中立は team 2 で勝敗に数えない。
func _check_sides() -> void:
	var enemy := _battle(_skill({"side": "enemy"}))
	var foes := _until_summoned(enemy)
	var squad := enemy.squad_of[foes[0]]
	_check(enemy.team[foes[0]] == 1 and enemy.summons.cpu_squad(squad) and enemy.summon_sources[foes[0]] == _leader(enemy, 0),
		"side: enemy は相手の陣営に出て CPU が動かす")
	var attacks := 0
	for i in 60:
		enemy.step()
		for ev: Dictionary in enemy.events:
			if ev.type == "hit" and ev.from == foes[0]:
				attacks += 1
	_check(attacks > 0, "陣営の自動が切れていても敵の召喚物は使い手を攻める（cpu_always）")
	var game = main_script.new()
	game.sim = enemy
	game.data = {"stage": {"_owners": ["sm_hero", "", "sm_friend", ""]}}
	_check(not game._player_owns_squad(squad), "敵・中立の召喚物は指示できない")
	game.free()
	var neutral := _battle(_skill({"side": "neutral"}))
	var middle := _until_summoned(neutral)
	_check(neutral.team[middle[0]] == 2 and neutral.summons.cpu_squad(neutral.squad_of[middle[0]])
		and neutral._hit_lua_read("unit_side", middle[0], "") == 2, "side: neutral は team 2（unit_side は 2）")
	var hit_teams := {}
	for i in 240:
		neutral.step()
		for ev: Dictionary in neutral.events:
			if ev.type == "hit" and ev.from == middle[0]:
				hit_teams[neutral.team[ev.to]] = true
	_check(not hit_teams.is_empty(), "中立の召喚物が青・赤を攻撃する（%s）" % [hit_teams.keys()])
	neutral.native.adjust_unit_hp(_leader(neutral, 1), -1e7)
	neutral.native.adjust_unit_hp(_leader(neutral, 3), -1e7)
	neutral.step()
	_check(neutral.winner == 0 and neutral.alive[middle[0]] == 1, "中立は勝敗に数えない（赤が全滅すれば決まる）")


# ⑧ 経験値：呼び手の味方に当てた分は呼び手に入らず、相手の陣営に当てた分は入る。
func _check_growth_rule() -> void:
	var sim := _battle(_skill({"side": "neutral"}), {"growth": true})
	var caster := _leader(sim, 0)
	var middle := _until_summoned(sim)
	var before: float = sim.growth.earned(caster, "summon")
	sim.growth.count_events(PackedFloat32Array([0, middle[0], _leader(sim, 2), 0, 30]), sim)
	_check(is_equal_approx(sim.growth.earned(caster, "summon"), before), "中立の召喚物が呼び手の味方に当てても呼び手に入らない")
	sim.growth.count_events(PackedFloat32Array([0, middle[0], _leader(sim, 1), 0, 30]), sim)
	_check(sim.growth.earned(caster, "summon") > before, "相手の陣営に当てると呼び手に入る")


func _plain_capture() -> PackedByteArray:
	var plain := _battle(_skill({}))
	plain.prepare_checkpoint()
	plain.step()
	return plain.capture_checkpoint()


func _payload(bytes: PackedByteArray) -> Dictionary:
	var state: Variant = bytes_to_var(bytes.slice(0, bytes.size() - 32))
	return state if state is Dictionary else {}


func _resign(sim: Sim, payload: Dictionary) -> PackedByteArray:
	var bytes := var_to_bytes(payload)
	bytes.append_array(sim._checkpoint_hash(bytes))
	return bytes


# 途中保存：召喚物の表（消える時刻・つなぎ・cpu_always）が読み込んだ後も同じに効く。
func _check_checkpoint() -> void:
	var skill := _skill({"side": "enemy", "seconds": 6, "follow": {"to": "caster", "radius": 3}}, "sm_a", 2, 2)
	var sim := _battle(skill)
	_check(sim.prepare_checkpoint(), "途中保存を準備する " + sim.checkpoint_problem)
	var foes := _until_summoned(sim)
	sim.step()
	var bytes := sim.capture_checkpoint()
	var payload := _payload(bytes)
	_check(payload.get("summons", []).size() == 2 and not _payload(_plain_capture()).has("summons"),
		"召喚物があるときだけ summons を保存する")
	var loaded := _battle(skill)
	_check(loaded.prepare_checkpoint() and loaded.restore_checkpoint(bytes), "読み込む " + loaded.checkpoint_problem)
	_check(loaded.summons.rows == sim.summons.rows and loaded.summons.cpu_squad(loaded.squad_of[foes[0]]), "召喚物の表が戻る")
	for i in 200:
		sim.step()
		loaded.step()
	_check(loaded.native.get_positions() == sim.native.get_positions() and loaded.alive == sim.alive,
		"読み込んだ戦闘はつなぎ・cpu_always・消える時刻が同じに効く")
	_check(sim.alive[foes[0]] == 0 and loaded.alive[foes[0]] == 0, "6秒で消える（読み込んだ側も）")
	var broken := payload.duplicate(true)
	broken.summons = [[9999, 0, 0, -1, true, -1, -1, 0.0, false, false]]
	var bad := _battle(skill)
	_check(bad.prepare_checkpoint() and not bad.restore_checkpoint(_resign(bad, broken)), "範囲外の召喚物の記録は読まない")
	var shaped := payload.duplicate(true)
	shaped.summons = [["x"]]
	var bad2 := _battle(skill)
	_check(bad2.prepare_checkpoint() and not bad2.restore_checkpoint(_resign(bad2, shaped)), "形の違う記録は読まない")


# 巻き戻しの後も cpu_always が効く（召喚は区切りなので戻り先は召喚の後）。
func _check_rewind() -> void:
	var sim := _battle(_skill({"side": "enemy"}, "sm_a", 1, 1))
	sim._start_rewind()
	var foes := _until_summoned(sim)
	sim.step()
	var holder := _leader(sim, 2)
	_check(sim.request_rewind_save(holder), "巻き戻しの保存を頼む")
	sim.step()
	var start := sim.pos[foes[0]]
	for i in 20:
		sim.step()
	sim.native.adjust_unit_hp(holder, -1e7)
	var guard := 0
	while sim._rewound_ticks == 0 and guard < 30:
		sim.step()
		guard += 1
	_check(sim._rewound_ticks > 0 and sim.alive[holder] == 1, "持ち主が倒れて戻る")
	var back := sim.pos[foes[0]]
	var attacks := 0
	for i in 60:
		sim.step()
		for ev: Dictionary in sim.events:
			if ev.type == "hit" and ev.from == foes[0]:
				attacks += 1
	_check(back.distance_to(start) < 0.01 and attacks > 0, "戻った後も敵の召喚物は CPU が動かす（cpu_always を入れ直す）")
