# 戦略と戦闘のつなぎ役。「部隊と地図を渡すと結果が返る」部品として戦闘を使う。
#   build_stage：出撃の中身から、戦闘の設定（stage）を作る（季節で地図、天気でマップギミックを選ぶ）
#   run_auto：画面を出さずに戦闘の計算だけ回す（おまかせ）
#   collect：戦い終わった戦闘の計算から、生き残りを戦略の形に直す
extends RefCounted

const PersonQuery := preload("res://scripts/person_query.gd")
const UnitStats := preload("res://scripts/unit_stats.gd")
const DataLoader := preload("res://scripts/data_loader.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const BattleSim := preload("res://scripts/battle_sim.gd")
const BattleTime := preload("res://scripts/battle_time.gd")
const BattleObjectives := preload("res://scripts/battle_objectives.gd")
const BattleAiScript := preload("res://scripts/battle_ai_script.gd")
const SquadAuthoring := preload("squad_authoring.gd")
const Equipment := preload("scenario_equipment.gd")
const Growth := preload("res://scripts/growth.gd")
const SummonForever := preload("res://scripts/summon_forever.gd")

const MAX_TICKS := 20000     # 念のための上限（ふつうは戦闘の決まりの時間切れ 300 秒で終わる。時間切れは守り側の勝ち）


# 章で選んだ戦場を優先する。指定がない月は季節の地図、次に標準の地図を使う。
static func map_for_base(base: Dictionary, season: String) -> String:
	var maps: Dictionary = base.get("maps", {})
	var variant_id: String = base.get("chapter_battlefield", "")
	if not variant_id.is_empty():
		return String(maps["chapter:" + variant_id])
	return String(maps.get(season, maps.get("default", "maps/st_field.json")))


# player_side："attack" / "defend" / ""（プレイヤーが関わらない）。プレイヤー側をいつも青（0）にする
static func build_stage(core, a: Dictionary, player_side: String) -> Dictionary:
	var to: Dictionary = core.bases[a["to"]]
	var from: Dictionary = core.bases[a["from"]]
	var map_path := map_for_base(to, String(core.season()["id"]))
	var w: String = core.weather_of_base(a["to"])
	var weather_events: Array = core.rules["weathers"].get(w, {}).get("gimmicks", [])
	var base_events: Array = to.get("battle_gimmicks", [])
	var extra := weather_events + base_events
	var att_team := 1 if player_side == "defend" else 0
	# 攻め手の来る向き：戦略マップの上で、攻め先から見た出撃元の向き
	var dx := float(from["x"]) - float(to["x"])
	var dy := float(from["y"]) - float(to["y"])
	var dir := ("west" if dx < 0 else "east") if absf(dx) > absf(dy) else ("north" if dy < 0 else "south")
	# 地図に攻め口（配置区域）があって向きが合わないときは、地図の攻め口を使う
	var md = DataLoader.load_json(DataLoader.battle_map_path(map_path))
	if md != null:
		var dirs: Array = []
		for d in md.get("deploy", []):
			if String(d.get("role", "")) == "attack":
				dirs.append(String(d.get("dir", "any")))
		if not dirs.is_empty() and not dirs.has(dir) and not dirs.has("any"):
			dir = dirs[0]
	var squads: Array = []
	var owners: Array = []      # 部隊の番号 → 人材の id
	var skills: Dictionary = core.scenario.get("battle_skills", {})
	var equipment: Dictionary = core.scenario.get("equipment_defs", {})
	var catalog := {} if skills.is_empty() else DataLoader.effects_for(core.scenario)
	for side in ["attackers", "defenders"]:
		var team := att_team if side == "attackers" else 1 - att_team
		for id in a[side]:
			var p: Dictionary = core.persons[id]
			var troops: Array = []
			if int(p["troops"]) > 0:
				# 兵1人ずつの [レベル, 経験値(, 伸ばした分)] も渡す（戦闘でレベルの能力を足す）。
				# 全員が Lv1・経験値0・伸ばし無しなら省く（戦闘側は省略を Lv1 として読むので結果は同じ）。
				core.sync_troop_ranks(p)
				troops = troop_rows(p)
			var squad := {"team": team, "leader": String(p["leader"]), "troops": troops}
			if troops.size() > 1 or (troops.size() == 1 and troops[0].type != String(p["troop"])):
				# 転職した兵が混ざる部隊：戦果で兵を人材の troop と比べて4つ目を付け直すため、人材の troop を渡す。
				squad["_base_troop"] = String(p["troop"])
			SquadAuthoring.apply_person(squad, p, skills, equipment, catalog)
			if core.growth_enabled():
				# 戦闘中の経験値の材料：隊長の今の経験値、教育補正（兵の取得量にかける）、本人の撃破倍率。
				squad["leader_exp"] = p.get("exp", 0)
				if p.has("exp_teach"):
					squad["exp_teach"] = p["exp_teach"]
				if p.has("boss"):
					squad["leader_boss"] = p["boss"]
			squads.append(squad)
			owners.append(id)
	var sides := {}
	sides[str(att_team)] = {"role": "attack", "dir": dir}
	sides[str(1 - att_team)] = {"role": "defend"}
	var stage := {
		"id": "strategy_battle", "name": "%s の戦い（%s・%s）" % [to["name"], core.season()["name"], core.weather_name(w)],
		"map": map_path, "sides": sides, "squads": squads, "extra_gimmicks": extra, "weather": w, "season": String(core.season()["id"]),
		"_owners": owners, "_attack_team": att_team, "_seed": int(a["seed"]),
		"_growth_rules": core.growth_rules(),
	}
	if core.growth_enabled():
		stage["_growth_on"] = true
	_add_ai_scripts(core, a, to, att_team, player_side, stage)
	if not core.player_person_id.is_empty() and not player_side.is_empty():
		stage["_player_person"] = core.player_person_id
	if not core.chapter_values.is_empty():
		stage["_chapter_values"] = core.chapter_values.duplicate()
	var fortification := int(to.get("fortification_percent", 100))
	if fortification != 100:
		stage["_defender_fortification_percent"] = fortification
	var switch: Variant = to.get("battle_map_switch")
	var limit := BattleTime.authored_seconds(to.get(BattleTime.BASE_FIELD))
	if limit > 0:
		stage[BattleTime.RULE_FIELD] = limit
	var objectives := BattleObjectives.clean(to.get(BattleObjectives.BASE_FIELD))
	if not objectives.is_empty():
		stage[BattleObjectives.RULE_FIELD] = objectives
	if switch is Dictionary and not String(switch.get("map", "")).is_empty():
		stage["events"] = [{"when": {"type": "time", "t": switch.after_sec},
			"do": [{"type": "switch_map", "map": switch.map, "mode": "keep", "resolve_map_assets": true}]}]
	var private_units: Variant = core.scenario.get("unit_defs", {})
	if private_units is Dictionary and not private_units.is_empty():
		stage["unit_defs"] = private_units.duplicate(true)
	# 新方式の作品（"combat": "vt"）なら、戦闘でも兵種の speed を移動の速さとして読まない（unit_stats.gd）。
	if UnitStats.vt_combat(core.scenario) or UnitStats.vt_combat(core.rules):
		stage["combat"] = "vt"
	var private_effects: Variant = core.scenario.get("effect_defs", {})
	if private_effects is Dictionary and not private_effects.is_empty():
		stage["effect_defs"] = private_effects.duplicate(true)
	if not skills.is_empty():
		stage["_battle_transform_skills"] = skills.duplicate(true)
	# ⑨ forever の戦闘の前までの数えと、陣営の番号 → 勢力ID（段階 S6b、#1779）。
	stage["_summon_forever"] = _summon_forever_stage(core, a, att_team)
	# 技の Lua の find_persons・person_get が読む全人材の写し（#1721 段階Q4。person_order の順）。
	stage["_person_snapshot"] = PersonQuery.snapshot(core)
	# 人材を呼ぶ技（写し）がある戦闘だけ、型を作る欄（成長の上書き・装備・見た目）を足す（BATTLE-SUMMON-SKILLS §2.2）。
	if PersonQuery.needs_copies(skills, core.scenario.get("effect_defs", {})):
		var gear := {}
		for id: String in core.person_order:
			gear[id] = Equipment.resolve(core.persons[id].get("equipment", {}), equipment)
		PersonQuery.add_copy_fields(stage["_person_snapshot"], core, gear)
	return stage


# 戦闘の AI の Lua（#2438 段階2）。攻め手・守り手それぞれ「拠点の戦闘の設定（ai_script_attack / ai_script_defend）→
#   その軍の勢力の ai_script」の順で決め、stage の ai_scripts に陣営の番号で入れる。どちらも空なら入れない（組み込みの作戦だけ）。
#   プレイヤーが操作する側には入れない（台本は CPU の軍だけを動かす。プレイヤーの部隊を勝手に動かさないため）。
static func _add_ai_scripts(core, a: Dictionary, to: Dictionary, att_team: int, player_side: String, stage: Dictionary) -> void:
	var scripts := {}
	for side in ["attack", "defend"]:
		if side == player_side:
			continue
		var path := String(to.get("ai_script_" + side, "")).strip_edges()
		if path.is_empty():
			var faction_id := String(a.get("attacker" if side == "attack" else "defender", ""))
			var faction: Dictionary = core.faction(faction_id) if not faction_id.is_empty() else {}
			path = String(faction.get("ai_script", "")).strip_edges()
		if not path.is_empty():
			scripts[str(att_team if side == "attack" else 1 - att_team)] = {"path": path}
	if scripts.is_empty():
		return
	stage[BattleAiScript.FIELD] = scripts
	# 相対パスの元：作品フォルダー（作品を開いたときの場所）。無ければ本体の data。
	var work_file := String(core.portable_work.get("path", ""))
	if not work_file.is_empty():
		stage[BattleAiScript.ROOT_FIELD] = work_file.get_base_dir()


# 出撃する人材・両方の勢力・作品全体の forever の数え（無い持ち主は書かない）。sides_factions は陣営 → 勢力ID。
static func _summon_forever_stage(core, a: Dictionary, att_team: int) -> Dictionary:
	var persons := {}
	for id: String in a["attackers"] + a["defenders"]:
		var holder: Dictionary = SummonForever.clean(core.persons[id].get("summon_forever"), "person")
		if not holder.is_empty():
			persons[id] = holder
	var sides := {}
	var factions := {str(att_team): String(a.get("attacker", "")), str(1 - att_team): String(a.get("defender", ""))}
	for team: String in factions:
		var faction: Dictionary = core.faction(factions[team]) if not factions[team].is_empty() else {}
		if not faction.is_empty():
			var holder: Dictionary = SummonForever.clean(faction.get("summon_forever"), "faction")
			if not holder.is_empty():
				sides[team] = holder
	var value := {"sides_factions": factions}
	if not persons.is_empty():
		value["persons"] = persons
	if not sides.is_empty():
		value["sides"] = sides
	var field: Dictionary = SummonForever.clean(core.summon_forever, "field")
	if not field.is_empty():
		value["field"] = field
	return value


# 人材の兵を戦闘の squad.troops（[{type, count, ranks}]）にする。兵の並び（先に雇った順）を保ったまま、
#   続けて同じ兵種の兵を1つの塊にまとめる（転職した兵は troop_ranks の4つ目の兵種）。
#   ranks は4つ目を外した [レベル, 経験値(, 伸ばした分)]。塊の全員が Lv1・経験値0・伸ばし無しなら省く。
static func troop_rows(p: Dictionary) -> Array:
	var rows: Array = []
	var base := String(p["troop"])
	var ranks: Array = p.get("troop_ranks", [])
	for i in mini(ranks.size(), int(p["troops"])):
		var unit := Growth.rank_troop(ranks[i], base)
		var rank: Array = Growth.with_rank_troop(ranks[i], base, base)
		if rows.is_empty() or rows[-1].type != unit:
			rows.append({"type": unit, "count": 0, "ranks": []})
		rows[-1].count += 1
		rows[-1].ranks.append(rank)
	for row: Dictionary in rows:
		if not row.ranks.any(func(r: Array) -> bool: return r != [1, 0]):
			row.erase("ranks")
	return rows


# 画面なしで最後まで回す
static func run_auto(stage: Dictionary) -> Dictionary:
	var data := DataLoader.load_all(stage)
	var m := BattleMap.new()
	m.setup(data["map"], data["terrains"], data["rules"], data["objects"])
	var seed_value := int(stage["_seed"]) & 0x7fffffff
	preload("../terrain_lua.gd").battle_start(m, stage, seed_value, data.effects)
	var sim := BattleSim.new()
	sim.setup(m, data["stage"], data["units"], data["rules"], seed_value, data["gimmicks"], data["effects"], data["move_types"])
	var safety_limit := maxi(MAX_TICKS, sim.time_limit_ticks())
	sim.process_automatic_awakenings()
	while sim.winner == -1 and (sim.tick < safety_limit or sim.native_tick < sim.time_limit_ticks()):
		sim.step()
		sim.process_automatic_awakenings()
	return collect(sim, stage)


static func collect(sim, stage: Dictionary) -> Dictionary:
	var att_team := int(stage["_attack_team"])
	var owners: Array = stage["_owners"]
	var res := {"winner": "attack" if sim.winner == att_team else "defend", "survivors": {}, "ticks": sim.tick}
	var signals: Array = sim.battle_signals()
	if not signals.is_empty():
		res["battle_signals"] = signals
	# ⑨ forever のこの戦闘で増えた分（段階 S6b、#1779）。倒れた人材の分も返す。
	if "summons" in sim and not sim.summons.forever_added.is_empty():
		var forever: Dictionary = sim.summons.forever_result(stage.get("_summon_forever", {}).get("sides_factions", {}))
		if not forever.is_empty():
			res["summon_forever"] = forever
	var timed_out: bool = sim.winner == BattleTime.TIMEOUT_WINNER
	if sim.growth != null:
		sim.finish_growth()
	var pending: Array = []
	if timed_out:
		res["timeout"] = true
		# 相打ち（両軍が同じ刻みに全滅）の印（#1791）。勝敗・時間切れの扱いはそのままで、戦略画面の文言を分けるためだけに使う。
		#   相打ちのときだけ書く（無ければ相打ちではない）。おまかせ戦闘（run_auto）もここを通る。
		if BattleTime.is_mutual_destruction(sim.winner, sim.alive_count(0), sim.alive_count(1)):
			res["mutual"] = true
	# 元の出撃枠だけを集計する。召喚や地図の物に、戦略上の持ち主は割り当てない。
	for slot in mini(owners.size(), sim.stage_squad_ids.size()):
		var s: int = sim.stage_squad_ids[slot]
		if s < 0:
			if sim.pending_reserve(owners[slot]):
				pending.append(owners[slot])
			continue
		var person_state: String = sim.battle_person_state(owners[slot])
		if person_state != "absent":
			res.get_or_add("battle_people", {})[owners[slot]] = person_state
		var form: Dictionary = sim.returning_awakening(owners[slot])
		if not form.is_empty():
			res.get_or_add("awakenings", {})[owners[slot]] = form
		# ずっと残る技の変更（BATTLE-SUMMON-SKILLS §5.3、段階 S6）：倒れた人材にも返す。
		if sim.has_method("returning_skill_change"):
			var change: Dictionary = sim.returning_skill_change(owners[slot])
			if not change.is_empty():
				res.get_or_add("skill_changes", {})[owners[slot]] = change
		# 離脱した兵とまだ戦場にいる兵の両方を帰還させる。全員が離脱する前に決着する場合もある。
		var withdrawal := PackedInt32Array()
		if sim.squad_alive[s] == 0 or sim.has_method("squad_withdrawal"):
			withdrawal = sim.squad_withdrawal(s)
		if sim.squad_alive[s] == 0 and not withdrawal.is_empty():
			res.survivors[owners[slot]] = {"leader": withdrawal[0] != 0, "troops": withdrawal[1], "withdrawn": true}
			_collect_growth(sim, res, owners[slot], s, true, withdrawal[1])
			continue
		# 元の隊長は部隊の先頭に登録され、戦闘中に後任が立っても変わらない。
		var leader: int = sim.squad_members[s][0]
		var left := 0
		for u in sim.squad_members[s]:
			if u != leader and sim.alive[u] == 1:
				left += 1
		var leader_safe: bool = sim.alive[leader] == 1
		if not withdrawal.is_empty():
			left += withdrawal[1]
			leader_safe = leader_safe or withdrawal[0] != 0
		res["survivors"][owners[slot]] = {"leader": leader_safe, "troops": left}
		_collect_growth(sim, res, owners[slot], s, not withdrawal.is_empty(), left)
	if not pending.is_empty():
		res["undeployed_reserves"] = pending
	return res


# 成長が有効な戦闘だけ、人材の戦果（レベル・経験値・生き残った兵の troop_ranks・転職の印）を res.growth に入れる。
#   兵は元の並び順のまま、倒れた兵を抜く。退却した部隊は倒れた記録の無い兵を生き残りとし、兵数を戦果にそろえる。
static func _collect_growth(sim, res: Dictionary, person: String, squad: int, withdrawn: bool, troop_count: int) -> void:
	if sim.growth == null:
		return
	var members: PackedInt32Array = sim.squad_members[squad]
	var troop_units: Array = []
	var survived: Array = []
	for i in range(1, members.size()):
		var u: int = members[i]
		troop_units.append(u)
		var dead: bool = sim.growth.has(u) and sim.growth.units[u].dead
		survived.append((not dead) if withdrawn else sim.alive[u] == 1)
	var row: Dictionary = sim.growth.person_result(members[0], troop_units, survived, troop_count)
	if not row.is_empty():
		res.get_or_add("growth", {})[person] = row
