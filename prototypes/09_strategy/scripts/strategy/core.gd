# 戦略の計算（画面なしで動く）。拠点・勢力・人材・お金・季節・天気・行動順・CPU の考え。
#   画面（strategy_main.gd）はこの中身を見て描き、命令はここの関数を呼ぶ。
#   乱数は自分の RandomNumberGenerator だけを使い、種と状態をセーブに入れる → 同じ種なら同じ流れになる。
#   一覧はいつもデータに書かれた順番で回す（辞書の並び順に結果を左右させない）。
extends RefCounted

const Equipment := preload("scenario_equipment.gd")
const ScenarioAssets := preload("scenario_assets.gd")
const StrategyLua := preload("strategy_lua.gd")
const DataLoader := preload("res://scripts/data_loader.gd")
const Growth := preload("res://scripts/growth.gd")
const UnitStats := preload("res://scripts/unit_stats.gd")
const CombatSkill := preload("res://scripts/combat_skill.gd")
const SummonForever := preload("res://scripts/summon_forever.gd")
const HIDDEN_FORTRESS := "hidden_until_revealed"
const FORTRESS_APPROACH := "revealed_from"
const CHAPTER_HIDDEN := "chapter_hidden"
const TOWN_APPEARANCES := {"town": "町・村", "city": "市街", "fort": "砦", "castle": "城", "forest": "森", "ruin": "遺跡"}
const TOWN_NAME_LIMIT := 32

var scenario := {}
var custom_scenario := false
var portable_work := {}
var story := {}
var _automatic_events_started := {}
var last_battle_facts := {}
var rules := {}
var skills := {}
var domestic: Array = []
var unit_defs := {}           # 戦闘の兵種（units.json）。強さの見積もりに使う

var rng := RandomNumberGenerator.new()
var seed_value := 0
var year := 1
var month := 3
var round_no := 0
var bases := {}               # id → 拠点
var base_order: Array[String] = []
var roads := {}               # id → つながった拠点の id の一覧
var active_road_pairs: Array = []
var _opened_roads: Array = []
var _blocked_roads: Array = []
var _added_roads: Array = []
var _retreat_routes: Array = []
var faction_relations: Array = []
var timed_truces: Array = []  # [出撃する勢力, 相手の勢力, 出撃を再開できる月の round_no]
const MAX_TRUCE_MONTHS := 120
const MAX_CONTRACT_MONTHS := 120
const MAX_SCRIPTED_FUNDS := 1000000000
const MAX_AUTHORED_PERSON_LEVEL := 999
const MAX_CHAPTER_VALUES := 128
const MAX_CHAPTER_KEY_BYTES := 64
const MAX_CHAPTER_TEXT_BYTES := 256
const MAX_SCRIPTED_BASE_INCOME := 1000000000
const DEFAULT_FORTIFICATION_PERCENT := 100
const MIN_FORTIFICATION_PERCENT := 25
const MAX_FORTIFICATION_PERCENT := 400
const MAX_GARRISON_CAPACITY := 1000
const RELATION_NAMES := {"hostile": "敵対", "truce": "停戦", "allied": "同盟"}
var factions: Array = []      # データの順
var persons := {}             # id → 人材
var person_order: Array[String] = []
var weather := {}             # 地方 → 天気の id
var regions: Array[String] = []
var turn_order: Array[String] = []
var turn_index := 0
var used_once := {}           # 「1ターンに1回」の内政：「コマンド|拠点」→ true
var log_lines: Array[String] = []
var player_person_id := ""
var person_turn := false
var game_over := ""           # "" / "win" / "lose"
var chapter_values := {}      # このプレイの章をまたぐ記録
var summon_forever := {}      # ⑨ forever の作品全体（field）の数え（段階 S6b、#1779）。人材・勢力の分はそれぞれの summon_forever
# 一覧の決まり（作品の list_rules。#1594）。保存しない（作品のデータから毎回作る）。
var _list_rules := {}         # 検査を通した本文：recruit・hire
var _lua_host: Variant = null
var list_rule_runs := 0        # 規則の Lua を動かした回数（計測用）
var list_rule_warnings: Array[String] = []   # 出した警告の文（規則・種類ごとに1回。試験でも読む）


# ---------- 始める・読み込む ----------
func setup_data(p_scenario: Dictionary, p_rules: Dictionary, p_skills: Dictionary, p_domestic: Array, p_units: Dictionary) -> void:
	scenario = p_scenario
	rules = p_rules
	skills = p_skills
	domestic = p_domestic
	# 原作と同じ能力の名前（attack・defense・move）も、強さの見積もりなどで使う名前にそろえる（unit_stats.gd）。
	unit_defs = UnitStats.units(p_units, UnitStats.vt_combat(p_scenario) or UnitStats.vt_combat(p_rules))
	_list_rules = {}
	if p_scenario.has("list_rules"):
		var problem := list_rules_problem(p_scenario["list_rules"])
		if problem.is_empty():
			_list_rules = p_scenario["list_rules"]
		else:
			push_warning("list_rules を使いません：" + problem)


func new_game(p_seed: int, person_id := "") -> void:
	player_person_id = person_id if person_id in scenario.get("person_starts", []) else ""
	chapter_values.clear()
	summon_forever = {}
	_automatic_events_started.clear()
	last_battle_facts.clear()
	seed_value = p_seed
	rng.seed = p_seed
	year = int(scenario["start"]["year"])
	month = int(scenario["start"]["month"])
	round_no = 0
	bases.clear()
	base_order.clear()
	regions.clear()
	for b in scenario["bases"]:
		var nb: Dictionary = b.duplicate(true)
		nb.erase("chapter_battlefield")
		bases[nb["id"]] = nb
		base_order.append(nb["id"])
		if not regions.has(String(nb["region"])):
			regions.append(String(nb["region"]))
	factions = []
	for f in scenario["factions"]:
		var nf: Dictionary = f.duplicate(true)
		nf["alive"] = not bool(nf.get("dormant", false))
		nf["money"] = int(nf.get("money", 0))
		factions.append(nf)
	persons.clear()
	person_order.clear()
	for p in scenario["persons"]:
		var np: Dictionary = p.duplicate(true)
		np.erase("mercenary_contract")
		np["acted"] = false
		np["level"] = int(np.get("level", 1))
		np["exp"] = 0
		persons[np["id"]] = np
		person_order.append(np["id"])
		sync_troop_ranks(np)
		_clean_person_passives(np)
		_clean_person_extra_skills(np)
	if not persons.has(player_person_id):
		player_person_id = ""
	_opened_roads.clear()
	_blocked_roads.clear()
	_added_roads.clear()
	_retreat_routes = scenario.get("retreat_routes", []).duplicate(true)
	faction_relations.clear()
	var initial_relations: Variant = scenario.get("faction_relations", [])
	if initial_relations is Array and not initial_relations.is_empty() \
			and faction_relation_problem(initial_relations, factions).is_empty():
		apply_faction_relations(faction_relations, initial_relations)
	timed_truces.clear()
	_build_roads()
	log_lines.clear()
	game_over = ""
	story.clear()
	used_once.clear()
	add_log("%d年%d月　%s が始まった" % [year, month, scenario.get("name", "")])
	start_round()


# 条件のない作品や、すべて開始済みの作品では条件用の世界情報を組み立てない。
func has_pending_automatic_events() -> bool:
	for event: Variant in scenario.get("events", []):
		if _pending_automatic_event(event):
			return true
	return false


# 優先度が同じイベントは、作品の一覧に並ぶ順に調べる。
func next_automatic_event(facts: Dictionary) -> String:
	var events: Array = scenario.get("events", [])
	var pending: Array[int] = []
	for index in events.size():
		if _pending_automatic_event(events[index]):
			pending.append(index)
	if pending.is_empty():
		return ""
	pending.sort_custom(func(a: int, b: int) -> bool:
		var first := int(events[a].get("trigger_priority", 0))
		var second := int(events[b].get("trigger_priority", 0))
		return a < b if first == second else first > second)
	# イベントの処理も Core を参照するので、必要になってから既存のLua評価を読み込む。
	var flow: Script = load("res://scripts/strategy/scenario_event.gd")
	for index in pending:
		var event: Dictionary = events[index]
		var result: Variant = flow.evaluate_condition(event.trigger_lua, facts)
		if result is bool and result:
			return event.id
	return ""


func mark_automatic_event_started(event: Dictionary) -> void:
	if _pending_automatic_event(event):
		_automatic_events_started[event.id] = true


func _pending_automatic_event(event: Variant) -> bool:
	if not event is Dictionary:
		return false
	var id: Variant = event.get("id")
	var source: Variant = event.get("trigger_lua")
	return id is String and not id.is_empty() and not _automatic_events_started.has(id) \
		and source is String and not source.strip_edges().is_empty() \
		and valid_automatic_event_priority(event.get("trigger_priority", 0))


static func valid_automatic_event_priority(value: Variant) -> bool:
	return _whole_number(value) and value >= -1000 and value <= 1000


# 表示と出撃の両方で、通れる道だけを使う。
func _build_roads() -> void:
	roads.clear()
	active_road_pairs.clear()
	var closed: Array = scenario.get("closed_roads", [])
	for id in base_order:
		roads[id] = []
	for pair: Array in road_pairs():
		if _blocked_roads.has(pair) or not is_base_visible(pair[0]) or not is_base_visible(pair[1]): continue
		var from: String = pair[0]
		var to: String = pair[1]
		if bases[from].get(HIDDEN_FORTRESS, false):
			from = pair[1]
			to = pair[0]
		if bases[to].get(HIDDEN_FORTRESS, false):
			if fortress_approach(from, to):
				active_road_pairs.append([from, to])
				roads[from].append(to)
			continue
		var index := _road_index(closed, pair)
		if index >= 0 and not _opened_roads.has(closed[index]):
			continue
		active_road_pairs.append(pair.duplicate())
		roads[pair[0]].append(pair[1])
		roads[pair[1]].append(pair[0])


# 非公開の城に対しては、公開時に決めた攻め口からだけ道を通す。
func fortress_approach(from: String, to: String) -> bool:
	var target: Dictionary = bases.get(to, {})
	return target.get(HIDDEN_FORTRESS, false) and target.get(FORTRESS_APPROACH) == from \
		and is_base_visible(from) and is_base_visible(to)


func is_road_active(from: String, to: String) -> bool:
	return roads.get(from, []).has(to)


# 初期地図と章で新設した道を、登録順に扱う。
func road_pairs() -> Array:
	return scenario["roads"] + _added_roads


# 初めから開通待ちの道を除き、章の指定で閉じている道を返す。
func blocked_road_pairs() -> Array:
	return _blocked_roads.duplicate(true)


# 拠点のIDは保持し、出現前の城を地図と命令の候補から除く。
func is_base_visible(id: String) -> bool:
	return bases.has(id) and _base_is_visible(bases[id])


# 作者の下見も、同じ条件で城が公開済みかを確かめる。
static func _base_is_visible(base: Dictionary) -> bool:
	return not base.get(CHAPTER_HIDDEN, false) \
		and (not base.get(HIDDEN_FORTRESS, false) or not String(base.get(FORTRESS_APPROACH, "")).is_empty())


# 開通待ちの道を宣言済みの順で返す。逆向きの指定も同じ道を指す。
static func _road_index(pairs: Array, pair: Variant) -> int:
	if not pair is Array or pair.size() != 2 or not pair[0] is String or not pair[1] is String or pair[0] == pair[1]:
		return -1
	var index := pairs.find(pair)
	return index if index >= 0 else pairs.find([pair[1], pair[0]])


# 下見と本番で、同じ開通待ちの道を検証する。
static func road_opening_problem(document: Dictionary, requested: Array) -> String:
	var closed: Array = document.get("closed_roads", [])
	for pair in requested:
		if not pair is Array or pair.size() != 2 or not pair[0] is String or not pair[1] is String:
			return "開通する道の両端に拠点IDを指定してください。"
		if _road_index(closed, pair) < 0:
			return "拠点「%s」と「%s」を結ぶ開通待ちの道が見つかりません。" % [pair[0], pair[1]]
	return ""


# 要求をすべて検証してから反映する。同じ道を再適用しても増やさない。
func open_roads(requested: Array) -> String:
	var problem := road_opening_problem(scenario, requested)
	if not problem.is_empty():
		return problem
	_apply_road_access(requested, [])
	return ""


static func road_access_problem(document: Dictionary, rows: Variant) -> String:
	if not rows is Array:
		return "道の開閉は一覧で指定してください。"
	if rows.is_empty():
		return ""
	var declared: Array = document.get("roads", []).duplicate()
	var sites := {}
	for row: Variant in rows:
		if not row is Array or row.size() != 3 or not row[0] is String or not row[1] is String:
			return "道の両端に異なる拠点IDを指定してください。"
		var pair := [row[0], row[1]]
		var index := _road_index(declared, pair)
		if row[2] is String and row[2] == "create":
			if sites.is_empty():
				sites = _road_sites(document)
			var problem := _new_road_problem(pair, sites)
			if not problem.is_empty():
				return problem
			if index < 0:
				declared.append(pair)
		elif not row[2] is bool:
			return "道を開通するか、真偽値を指定してください。"
		elif index < 0:
			return "拠点「%s」と「%s」を結ぶ道が見つかりません。" % [row[0], row[1]]
	return ""


static func _road_sites(document: Dictionary) -> Dictionary:
	var sites := {}
	for site: Dictionary in document.get("bases", []):
		sites[site.id] = site
	return sites


static func _new_road_problem(pair: Variant, sites: Dictionary) -> String:
	if not pair is Array or pair.size() != 2 or not _route_pair_valid(pair, sites):
		return "新しい道の両端に、作品内の異なる拠点IDを指定してください。"
	if sites[pair[0]].get(HIDDEN_FORTRESS, false) or sites[pair[1]].get(HIDDEN_FORTRESS, false):
		return "出現時に攻め口を選ぶ城の道は、作品の戦略地図に先に登録してください。"
	return ""


# 専用路は方向付きで、通常道や通行の状態とは別に扱う。
func retreat_route_status() -> Dictionary:
	var status := {}
	for pair: Array in _retreat_routes:
		status.get_or_add(pair[0], {})[pair[1]] = true
	return status


static func _route_pair_valid(row: Array, base_ids: Dictionary) -> bool:
	return row[0] is String and row[1] is String and row[0] != row[1] \
		and base_ids.has(row[0]) and base_ids.has(row[1])


static func _retreat_route_changes_problem(sites: Array, rows: Variant) -> String:
	if not rows is Array:
		return "退却専用路の変更は一覧で指定してください。"
	if rows.is_empty():
		return ""
	var base_ids := {}
	for site: Dictionary in sites:
		base_ids[site.id] = true
	for row: Variant in rows:
		if not row is Array or row.size() != 3 or not row[2] is bool \
				or not _route_pair_valid(row, base_ids):
			return "退却専用路は異なる二つの拠点IDと、開くかどうかの真偽値を指定してください。"
	return ""


# 章から渡すのは戦場のIDだけ。ファイルはこの作品で同じ拠点に登録したものを使う。
static func _battlefield_problem(document: Dictionary, sites: Array, rows: Variant) -> String:
	if not rows is Array:
		return "戦場の変更は一覧で指定してください。"
	for row: Variant in rows:
		if not row is Array or row.size() != 2 or not row[0] is String or not row[1] is String:
			return "戦場を変える拠点IDと戦場IDを指定してください。"
		var index := sites.find_custom(func(site): return site.id == row[0])
		if index < 0:
			return "戦場を変える拠点「%s」が見つかりません。" % row[0]
		var id: String = row[1]
		if id.is_empty(): continue
		if not id.is_valid_identifier():
			return "戦場ID「%s」の書き方を確認してください。" % id
		var originals: Array = document.get("bases", [])
		var source := originals.find_custom(func(site): return site.id == row[0])
		var key := "chapter:" + id
		var original_maps: Variant = originals[source].get("maps", {}) if source >= 0 else {}
		var maps: Variant = sites[index].get("maps", {})
		var path: Variant = original_maps.get(key) if original_maps is Dictionary else null
		if not path is String or path.strip_edges().is_empty() or not maps is Dictionary or maps.get(key) != path:
			return "拠点「%s」に戦場「%s」が登録されていません。" % [row[0], id]
		var file := DataLoader.battle_map_path(path)
		var problem := ScenarioAssets.exported_battle_map_problem(file)
		if problem.is_empty():
			problem = ScenarioAssets.new().replacement_map_problem(file)
		if not problem.is_empty():
			return "拠点「%s」の戦場「%s」を使えません。%s" % [row[0], id, problem]
	return ""


# 地図の道は書き換えず、初期状態から変わった分だけを保存する。
func _apply_road_access(openings: Array, changes: Array) -> void:
	if openings.is_empty() and changes.is_empty(): return
	var closed: Array = scenario.get("closed_roads", [])
	for pair: Array in openings:
		var declared: Array = closed[_road_index(closed, pair)]
		if not _opened_roads.has(declared): _opened_roads.append(declared.duplicate())
		var blocked := _road_index(_blocked_roads, pair)
		if blocked >= 0: _blocked_roads.remove_at(blocked)
	var declared := road_pairs()
	for row: Array in changes:
		var pair := [row[0], row[1]]
		var existing := _road_index(declared, pair)
		if row[2] is String and row[2] == "create":
			if existing < 0:
				_added_roads.append(pair)
				declared.append(pair)
			continue
		pair = declared[existing]
		var index := _road_index(closed, pair)
		# 城の道は、開通待ちの登録よりも公開時の攻め口の指定が優先される。
		var fortress: bool = bases[pair[0]].get(HIDDEN_FORTRESS, false) or bases[pair[1]].get(HIDDEN_FORTRESS, false)
		if row[2]:
			_blocked_roads.erase(pair)
			if index >= 0 and not fortress and not _opened_roads.has(closed[index]):
				_opened_roads.append(closed[index].duplicate())
		else:
			if index >= 0: _opened_roads.erase(closed[index])
			if (index < 0 or fortress) and not _blocked_roads.has(pair):
				_blocked_roads.append(pair.duplicate())
	_build_roads()


# 記録のキーと値は章のLua・保存の両方で検査する。
static func _chapter_key_valid(key: Variant) -> bool:
	return key is String and not key.is_empty() and key == key.strip_edges() \
		and key.to_utf8_buffer().size() <= MAX_CHAPTER_KEY_BYTES


static func _chapter_value_valid(value: Variant) -> bool:
	return value is bool or (value is String and value.to_utf8_buffer().size() <= MAX_CHAPTER_TEXT_BYTES) \
		or (_whole_number(value) and value >= -MAX_SCRIPTED_FUNDS and value <= MAX_SCRIPTED_FUNDS)


# 仮の記録に変更を適用する。呼び出し側は検査が全部通るまで実際の記録と入れ替えない。
static func project_chapter_values(values: Dictionary, rows: Variant) -> String:
	if not rows is Array:
		return "章の記録の変更は一覧で指定してください。"
	for row: Variant in rows:
		if not row is Array or row.size() < 2 or not _chapter_key_valid(row[1]):
			return "記録の名前は両端に空白のない1〜64バイトの文字列にしてください。"
		if row[0] == "clear" and row.size() == 2:
			values.erase(row[1])
		elif row[0] == "set" and row.size() == 3 and _chapter_value_valid(row[2]):
			if values.size() >= MAX_CHAPTER_VALUES and not values.has(row[1]):
				return "一つのプレイで記録できる名前は%d件までです。" % MAX_CHAPTER_VALUES
			values[row[1]] = int(row[2]) if row[2] is float else row[2]
		else:
			return "記録する値は真偽値、±10億以内の整数、256バイト以内の文字列を指定してください。"
	return ""


# 開通、再開発、勢力をそろえて検査する。本番と下見で同じ判断を使う。
static func world_change_problem(document: Dictionary, current_bases: Array, requested: Dictionary,
		current_factions = null, current_persons = null, game_rules: Dictionary = {}, game_units: Dictionary = {}) -> String:
	var openings: Variant = requested.get("roads", [])
	var towns: Variant = requested.get("towns", [])
	var transfers: Variant = requested.get("faction_changes", [])
	var fortress_changes: Variant = requested.get("fortress_changes", [])
	if not openings is Array or not towns is Array or not transfers is Array or not fortress_changes is Array:
		return "戦略を変更する要求の形式が正しくありません。"
	var problem := road_opening_problem(document, openings)
	if not problem.is_empty():
		return problem
	var fortifications: Variant = requested.get("fortifications", [])
	if not fortifications is Array:
		return "城壁・門の耐久変更は一覧で指定してください。"
	for row: Variant in fortifications:
		if not row is Array or row.size() != 2 or not row[0] is String or not valid_fortification_percent(row[1]):
			return "城壁・門の耐久は拠点IDと%d〜%d%%の整数で指定してください。" % [MIN_FORTIFICATION_PERCENT, MAX_FORTIFICATION_PERCENT]
		if not current_bases.any(func(site): return site.id == row[0]):
			return "城壁・門の耐久を変える拠点「%s」が見つかりません。" % row[0]
	var garrisons: Variant = requested.get("garrisons", [])
	if not garrisons is Array:
		return "駐留上限の変更は一覧で指定してください。"
	var capacities := {}
	for row: Variant in garrisons:
		if not row is Array or row.size() != 2 or not row[0] is String or not valid_garrison_capacity(row[1]):
			return "駐留上限は拠点IDと0〜%dの整数で指定してください。" % MAX_GARRISON_CAPACITY
		if not current_bases.any(func(site): return site.id == row[0]):
			return "駐留上限を変える拠点「%s」が見つかりません。" % row[0]
		capacities[row[0]] = int(row[1])
	problem = road_access_problem(document, requested.get("road_access", []))
	if not problem.is_empty():
		return problem
	problem = _retreat_route_changes_problem(current_bases, requested.get("retreat_route_changes", []))
	if not problem.is_empty():
		return problem
	problem = _battlefield_problem(document, current_bases, requested.get("battlefields", []))
	if not problem.is_empty():
		return problem
	problem = _base_economy_problem(current_bases, requested.get("base_economy", []))
	if not problem.is_empty():
		return problem
	for request: Variant in towns:
		if not request is Array or request.size() != 3 or not request[0] is String \
				or not request[1] is String or not request[2] is String:
			return "再開発には拠点ID、表示名、外観を文字で指定してください。"
		var base_id: String = request[0]
		var base_index := current_bases.find_custom(func(base: Dictionary) -> bool: return base.id == base_id)
		if base_index < 0 or current_bases[base_index].get("kind") not in ["town", "village"]:
			return "再開発する町・村「%s」が見つかりません。" % base_id
		var label: String = request[1].strip_edges()
		if label.is_empty() or label.length() > TOWN_NAME_LIMIT or "\n" in label or "\r" in label or "\t" in label:
			return "街「%s」の名前は改行なしの1〜%d文字で指定してください。" % [base_id, TOWN_NAME_LIMIT]
		if not TOWN_APPEARANCES.has(request[2]):
			return "街「%s」の外観「%s」は使えません。" % [base_id, request[2]]
	var roster: Array = document.get("persons", []) if current_persons == null else current_persons
	var groups: Array = document.get("factions", []) if current_factions == null else current_factions
	if not transfers.is_empty():
		problem = _faction_change_problem(transfers, current_bases, groups, roster)
		if not problem.is_empty():
			return problem
	problem = faction_relation_problem(requested.get("relations", []), groups)
	if not problem.is_empty():
		return problem
	problem = _timed_truce_problem(requested.get("timed_truces", []), groups)
	if not problem.is_empty():
		return problem
	var economy: Variant = requested.get("economy", [])
	if not economy is Array:
		return "資金・雇用の変更は一覧で指定してください。"
	if not economy.is_empty():
		var ruleset: Dictionary = game_rules if not game_rules.is_empty() else DataLoader.load_json("res://data/strategy/rules.json")
		var units: Dictionary = game_units if not game_units.is_empty() else DataLoader.units_for(document)
		problem = _economy_problem(economy, groups, ruleset, units)
		if not problem.is_empty():
			return problem
	var person_economy: Variant = requested.get("person_economy", [])
	if not person_economy is Array:
		return "人材の所持金・戦功・信用の変更は一覧で指定してください。"
	if not person_economy.is_empty():
		problem = project_person_economy(person_economy_facts(roster), person_economy)
		if not problem.is_empty():
			return problem
	var battle_bonuses: Variant = requested.get("person_battle_bonuses", [])
	if not battle_bonuses is Array:
		return "人材の能力補正は一覧で指定してください。"
	if not battle_bonuses.is_empty():
		problem = project_person_battle_bonuses(person_battle_bonuses_facts(roster), battle_bonuses)
		if not problem.is_empty():
			return problem
	var level_changes: Variant = requested.get("person_level_changes", [])
	if not level_changes is Array:
		return "人材のレベル変更は一覧で指定してください。"
	if not level_changes.is_empty():
		problem = project_person_levels(person_level_facts(roster), level_changes)
		if not problem.is_empty():
			return problem
	var forms: Variant = requested.get("person_forms", [])
	if not forms is Array:
		return "人材の昇格は一覧で指定してください。"
	if not forms.is_empty():
		var units: Dictionary = game_units if not game_units.is_empty() else DataLoader.units_for(document)
		problem = _person_form_problem(forms, roster, units, document.get("battle_skills", {}))
		if not problem.is_empty():
			return problem
	var skill_changes: Variant = requested.get("person_skill_changes", [])
	if not skill_changes is Array:
		return "人材の技を覚える・忘れる変更は一覧で指定してください。"
	if not skill_changes.is_empty():
		problem = _person_skill_change_problem(skill_changes, roster, document.get("battle_skills", {}), forms if forms is Array else [])
		if not problem.is_empty():
			return problem
	problem = _fortress_change_problem(document, fortress_changes, current_bases, roster, groups, transfers)
	if not problem.is_empty():
		return problem
	return _contract_problem(requested.get("contracts", []), roster, groups, current_bases, transfers, fortress_changes, capacities)


static func _person_form_problem(forms: Array, roster: Array, units: Dictionary, battle_skills: Dictionary) -> String:
	var person_ids := {}
	for person: Dictionary in roster:
		person_ids[person.id] = true
	for row: Variant in forms:
		if not row is Array or row.size() != 4 or not row[0] is String or not person_ids.has(row[0]):
			return "昇格させる人材IDを確認してください。"
		if not row[1] is String or not units.has(row[1]):
			return "昇格後の兵種「%s」が見つかりません。" % str(row[1])
		if not row[2] is bool or not row[3] is String:
			return "昇格後の技IDを確認してください。"
		if row[2] and not row[3].is_empty() and not battle_skills.has(row[3]):
			return "昇格後の戦闘の技「%s」が見つかりません。" % row[3]
	return ""


# 章の Lua の learn_person_skill・forget_person_skill（#1112）：[人材ID, 技ID, 覚えるなら true]。
#   同じ章で先に行う昇格（forms）の技も考えて、順に当てたときに上限を超えないかまで確かめる。
static func _person_skill_change_problem(rows: Array, roster: Array, battle_skills: Dictionary, forms: Array) -> String:
	var people := {}
	for person: Dictionary in roster:
		people[person.id] = {"battle_skill": String(person.get("battle_skill", "")),
			"battle_extra_skills": CombatSkill.clean_person_extra_skills(person.get("battle_extra_skills", []), battle_skills,
				String(person.get("battle_skill", "")))}
	for row: Variant in forms:
		if row is Array and row.size() == 4 and people.has(row[0]) and row[2]:
			people[row[0]].battle_skill = row[3]
			CombatSkill.person_forget_skill(people[row[0]], row[3])
	for row: Variant in rows:
		if not row is Array or row.size() != 3 or not row[0] is String or not people.has(row[0]) \
				or not row[1] is String or not row[2] is bool:
			return "技を覚える・忘れる人材IDと技IDを確認してください。"
		var skill: Variant = battle_skills.get(row[1])
		if not skill is Dictionary:
			return "覚える・忘れる技「%s」が見つかりません。" % row[1]
		if row[2] and String(skill.get("kind", "")) in CombatSkill.EXTRA_SKIP_KINDS:
			return "「%s」は常に効く技・回復・補助の技なので、learn_person_skill では覚えられません。" % row[1]
		var shape: Dictionary = people[row[0]]
		if row[2] and row[1] != shape.battle_skill and not row[1] in shape.get("battle_extra_skills", []) \
				and shape.get("battle_extra_skills", []).size() >= CombatSkill.PERSON_EXTRA_LIMIT:
			return "人材「%s」が覚えられるほかの攻撃の技は %d 件までです。" % [row[0], CombatSkill.PERSON_EXTRA_LIMIT]
		if row[2]:
			CombatSkill.person_learn_skill(shape, row[1], battle_skills)
		else:
			CombatSkill.person_forget_skill(shape, row[1])
	return ""


static func valid_person_money(amount: Variant) -> bool:
	return _whole_number(amount) and amount >= 0 and amount <= MAX_SCRIPTED_FUNDS


const PERSON_ECONOMY_LABELS := {"money": "所持金", "merits": "戦功", "trust": "信用"}


# 作品の初期値・保存値から、章のLuaが読む毎回の状態を作る。
static func person_economy_facts(roster: Array) -> Dictionary:
	var fields := {"money": {}, "merits": {}, "trust": {}}
	for person: Dictionary in roster:
		for field: String in fields:
			fields[field][person.id] = int(person.get(field, 0))
	return fields


# 章の分岐と反映前の検査で、同じ順番で本人の値を求める。
static func project_person_economy(fields: Dictionary, changes: Array) -> String:
	for change: Variant in changes:
		if not change is Array or change.size() not in [3, 4] or not change[1] is String:
			return "変更する人材IDを確認してください。"
		var field: Variant = change[3] if change.size() == 4 else "money"
		if not field is String or not PERSON_ECONOMY_LABELS.has(field):
			return "人材の所持金・戦功・信用から変更項目を指定してください。"
		var label: String = PERSON_ECONOMY_LABELS[field]
		var values: Dictionary = fields.get(field, {})
		if not values.has(change[1]):
			return "%sを変更する人材IDを確認してください。" % label
		if change[0] not in ["set", "add"] or not _whole_number(change[2]):
			return "人材の%sは整数で指定してください。" % label
		var before: int = values[change[1]] if change[0] == "add" else 0
		if (field == "money" and change[2] < -before) or change[2] > MAX_SCRIPTED_FUNDS - before:
			return "変更後の人材の%sは0〜10億にしてください。" % label
		values[change[1]] = before + int(maxf(change[2], -before))
	return ""


# 章には本人の辞書を渡さず、能力補正の値だけを渡す。
static func person_battle_bonuses_facts(roster: Array) -> Dictionary:
	var facts := {}
	for person: Dictionary in roster:
		var stats: Variant = person.get("battle_bonuses", {})
		facts[person.id] = stats.duplicate() if Equipment.bonuses_problem(stats).is_empty() else {}
	return facts


# 下見と章の反映前に、同じ能力名と範囲で検査して補正を更新する。
static func project_person_battle_bonuses(values: Dictionary, changes: Array) -> String:
	for row: Variant in changes:
		if not row is Array or row.size() != 3 or not row[0] is String or not values.has(row[0]):
			return "能力補正を変更する人材IDを確認してください。"
		if not row[1] is String:
			return "能力補正の項目を文字列で指定してください。"
		var problem := Equipment.bonuses_problem({row[1]: row[2]})
		if not problem.is_empty():
			return problem
		var stats: Dictionary = values[row[0]]
		if row[2] == 0:
			stats.erase(row[1])
		else:
			stats[row[1]] = row[2]
	return ""


# 章と作者の下見が読む現在レベル。旧作品では省略した場合を1とする。
static func person_level_facts(roster: Array) -> Dictionary:
	var levels := {}
	for person: Dictionary in roster:
		levels[person.id] = int(person.get("level", 1))
	return levels


static func valid_person_level(value: Variant) -> bool:
	return _whole_number(value) and value >= 1 and value <= 9_007_199_254_740_991


# 作者による指定だけを上限で制限し、通常の経験値による成長は維持する。
static func project_person_levels(levels: Dictionary, changes: Array) -> String:
	for row: Variant in changes:
		if not row is Array or row.size() != 2 or not row[0] is String or not levels.has(row[0]):
			return "レベルを変更する人材IDを確認してください。"
		if not valid_person_level(row[1]) or row[1] > MAX_AUTHORED_PERSON_LEVEL:
			return "人材のレベルは1〜%dの整数で指定してください。" % MAX_AUTHORED_PERSON_LEVEL
		levels[row[0]] = int(row[1])
	return ""


static func valid_fortification_percent(value: Variant) -> bool:
	return _whole_number(value) and value >= MIN_FORTIFICATION_PERCENT and value <= MAX_FORTIFICATION_PERCENT


static func valid_garrison_capacity(value: Variant) -> bool:
	return _whole_number(value) and value >= 0 and value <= MAX_GARRISON_CAPACITY


static func _can_employ(group: Dictionary) -> bool:
	return not group.is_empty() and group.get("alive", true) and not group.get("dormant", false) and not group.get("neutral", false)


# 所属・配置を変える操作と雇い入れが同じ人を取り合わないよう、実行前に確かめる。
static func _contract_problem(rows: Variant, roster: Array, groups: Array, sites: Array,
		transfers: Array, fortress: Array, capacities: Dictionary) -> String:
	if not rows is Array:
		return "傭兵契約は一覧で指定してください。"
	if rows.is_empty():
		return ""
	var people := {}
	var employers := {}
	var locations := {}
	var final_owners := {}
	var ceded := {}
	for person: Dictionary in roster: people[person.id] = person.duplicate()
	for group: Dictionary in groups: employers[group.id] = group
	for site: Dictionary in sites:
		locations[site.id] = site
		final_owners[site.id] = site.owner
	for change: Array in transfers:
		if change[0] == "base":
			ceded[final_owners[change[1]]] = true
			final_owners[change[1]] = change[3]
		elif change[0] == "union":
			for id: String in final_owners:
				if final_owners[id] == change[2]:
					final_owners[id] = change[1]
	var stationed := _contract_garrison_counts(roster, final_owners, transfers, fortress)
	for row: Variant in rows:
		if not row is Array or row.size() != 3 or not row[0] is String or not row[1] is String \
				or not _whole_number(row[2]) or row[2] < 0 or row[2] > MAX_CONTRACT_MONTHS:
			return "傭兵契約には人材ID、勢力ID、0〜120の整数月を指定してください。"
		var person: Dictionary = people.get(row[0], {})
		var employer: String = row[1]
		var group: Dictionary = employers.get(employer, {})
		var site: Dictionary = locations.get(person.get("base", ""), {})
		if person.is_empty() or not person.get("alive", true) or site.is_empty() or not _can_employ(group):
			return "傭兵契約には、地図にいる人材と活動中の非中立勢力を指定してください。"
		if ceded.has(employer) and not final_owners.values().has(employer):
			return "最後の拠点を手放す勢力「%s」は傭兵と契約できません。" % employer
		if group.get("leader_person", "") == row[0]:
			return "勢力の指揮役「%s」は傭兵契約の対象にできません。" % row[0]
		for change: Array in transfers:
			if (change[0] == "person" and change[1] == row[0]) or (change[0] == "leader" and change[2] == row[0]) \
					or (change[0] == "union" and change[2] == employer) or (change[0] == "base" and change[1] == site.id):
				return "「%s」の傭兵契約と所属・拠点の移管は別々の場面で指定してください。" % row[0]
		for change: Array in fortress:
			if (change[0] == "move" and change[1] == row[0]) \
					or (change[0] in ["reveal", "show", "hide"] and change[1] == site.id):
				return "「%s」の傭兵契約と本人の移動・拠点の公開は別々の場面で指定してください。" % row[0]
		var former: String = person.get("mercenary_contract", {}).get("employer", "")
		if not former.is_empty():
			if former != employer or person.faction != employer:
				return "「%s」の契約を更新・解除できるのは現在の雇い主だけです。" % row[0]
		elif row[2] == 0 or person.faction != "" or site.owner != employer or not _base_is_visible(site):
			return "新しい傭兵契約には、自勢力の公開済み拠点にいる在野の人材を指定してください。"
		if row[2] == 0:
			if final_owners[site.id] == person.faction:
				stationed[site.id] -= 1
			person.erase("mercenary_contract")
			person.faction = ""
		else:
			if former.is_empty():
				var limit: int = capacities.get(site.id, site.get("garrison_capacity", 0))
				if limit > 0 and stationed[site.id] >= limit:
					return "拠点「%s」の駐留枠に空きがありません。" % site.id
				stationed[site.id] += 1
			person.mercenary_contract = {"employer": employer}
			person.faction = employer
	return ""


# 配置と所属変更は契約より先に反映される。契約の検査でも同じ配置を使う。
static func _contract_garrison_counts(roster: Array, owners: Dictionary, transfers: Array, fortress: Array) -> Dictionary:
	var bases_by_person := {}
	var factions_by_person := {}
	for person: Dictionary in roster:
		bases_by_person[person.id] = person.base
		factions_by_person[person.id] = person.faction
	for row: Array in fortress:
		if row[0] == "move":
			bases_by_person[row[1]] = row[3]
	for row: Array in transfers:
		if row[0] == "person":
			factions_by_person[row[1]] = row[3]
		elif row[0] == "union":
			for person_id: String in factions_by_person:
				if factions_by_person[person_id] == row[2]:
					factions_by_person[person_id] = row[1]
	var counts := {}
	for id: String in owners:
		counts[id] = 0
	for person_id: String in bases_by_person:
		var base_id: String = bases_by_person[person_id]
		var group: String = factions_by_person[person_id]
		if not group.is_empty() and owners.get(base_id) == group:
			counts[base_id] += 1
	return counts


# 複数の資金変更は、同じ勢力のそれまでの変更額を引き継いで検査する。
static func _economy_problem(changes: Array, groups: Array, ruleset: Dictionary, units: Dictionary) -> String:
	var balances := {}
	for group: Dictionary in groups:
		balances[group.id] = int(group.get("money", 0))
	for row: Variant in changes:
		if not row is Array or row.size() < 2 or not row[1] is String or not balances.has(row[1]):
			return "資金・雇用を変更する勢力IDを確認してください。"
		if row[0] == "hire" and row.size() == 4:
			var problem := _hire_rule_problem(row[2], row[3], ruleset, units)
			if not problem.is_empty():
				return problem
			continue
		if row[0] not in ["set_money", "add_money"] or row.size() != 3 or not _whole_number(row[2]):
			return "資金の指定には整数が必要です。"
		var base: int = balances[row[1]] if row[0] == "add_money" else 0
		if row[2] < -base or row[2] > MAX_SCRIPTED_FUNDS - base:
			return "変更後の勢力資金は0〜10億にしてください。"
		balances[row[1]] = base + int(row[2])
	return ""


# 書き込む前に、同じ拠点への変更を指定順にすべて検査する。
static func _base_economy_problem(current_bases: Array, changes: Variant) -> String:
	if not changes is Array:
		return "拠点の収入変更は一覧で指定してください。"
	if changes.is_empty():
		return ""
	var incomes := {}
	for site: Dictionary in current_bases:
		incomes[site.id] = site.get("income", 0)
	for row: Variant in changes:
		if not row is Array or row.size() != 3 or row[0] not in ["set_income", "add_income"] \
				or not row[1] is String or not incomes.has(row[1]):
			return "収入の変更方法と拠点IDを確認してください。"
		var amount: Variant = row[2]
		if not _whole_number(amount) or amount < -MAX_SCRIPTED_BASE_INCOME or amount > MAX_SCRIPTED_BASE_INCOME:
			return "指定する拠点収入・増減額はマイナス10億から10億までの整数にしてください。"
		var value := int(amount)
		if row[0] == "add_income":
			var previous: Variant = incomes[row[1]]
			# 古い作品の値が非常に大きくても、加算する前に判定できる。
			if not _whole_number(previous) or previous < -MAX_SCRIPTED_BASE_INCOME - value \
					or previous > MAX_SCRIPTED_BASE_INCOME - value:
				return "変更後の拠点収入はマイナス10億から10億までにしてください。"
			value += int(previous)
		incomes[row[1]] = value
	return ""


static func _hire_rule_problem(unit: Variant, policy: Variant, ruleset: Dictionary, units: Dictionary) -> String:
	if not unit is String or not units.has(unit):
		return "雇用を変更する兵種IDを確認してください。"
	if policy not in ["allow", "block", "standard"]:
		return "雇用の指定は allow・block・standard のいずれかです。"
	if policy == "allow" and ruleset.get("troops", {}).get(unit, {}).get("special", false):
		return "内政専用の兵種を通常の雇用に追加できません。"
	return ""


# 公開先・進軍元・戦場を先に揃え、指定した守備隊も同じ変更で配置できるようにする。
static func _fortress_change_problem(document: Dictionary, changes: Array, current_bases: Array,
		roster: Array, groups: Array, transfers: Array) -> String:
	if changes.is_empty():
		return ""
	var by_id := {}
	var locations := {}
	var reveals := {}
	var visibility := {}
	var moves := {}
	for base: Dictionary in current_bases:
		by_id[base.id] = base
	for person: Dictionary in roster:
		locations[person.id] = person.base
	for row: Variant in changes:
		if not row is Array or row.size() < 3 or not row.all(func(value): return value is String):
			return "城の公開と部隊の配置にはIDを文字で指定してください。"
		if row[0] == "move" and row.size() == 4:
			continue
		if row[0] in ["show", "hide"] and row.size() == 3 and row[2].is_empty():
			if not by_id.has(row[1]):
				return "公開状態を変える拠点「%s」が見つかりません。" % row[1]
			visibility[row[1]] = row[0] == "show"
			continue
		if row[0] != "reveal" or row.size() != 3:
			return "城の公開操作が正しくありません。"
		var castle: Dictionary = by_id.get(row[1], {})
		var approach: Dictionary = by_id.get(row[2], {})
		if castle.get("kind") != "castle" or not castle.get(HIDDEN_FORTRESS, false):
			return "初期非公開の城「%s」が見つかりません。" % row[1]
		if approach.is_empty() or approach.get(HIDDEN_FORTRESS, false) \
				or _road_index(document.get("roads", []), [row[2], row[1]]) < 0:
			return "拠点「%s」から城「%s」への道を戦略地図に引いてください。" % [row[2], row[1]]
		var previous: String = reveals.get(row[1], castle.get(FORTRESS_APPROACH, ""))
		if not previous.is_empty() and previous != row[2]:
			return "城「%s」の攻め口はすでに「%s」に決まっています。" % [row[1], previous]
		var problem := _fortress_map_problem(castle)
		if not problem.is_empty():
			return problem
		reveals[row[1]] = row[2]

	for id: String in visibility:
		var site: Dictionary = by_id[id]
		if visibility[id] and site.get(HIDDEN_FORTRESS, false) \
				and not reveals.has(id) and String(site.get(FORTRESS_APPROACH, "")).is_empty():
			return "城「%s」は reveal_fortress で先に攻め口を決めてください。" % id
	if not visibility.is_empty():
		var problem := _base_visibility_problem(current_bases, groups, transfers, visibility, reveals)
		if not problem.is_empty():
			return problem

	for row: Array in changes:
		if row[0] != "move":
			continue
		var id: String = row[1]
		var from: String = row[2]
		var to: String = row[3]
		if not locations.has(id) or not by_id.has(from) or not by_id.has(to) or from == to:
			return "部隊「%s」の配置元「%s」と配置先「%s」を確認してください。" % [id, from, to]
		if not bool(visibility.get(to, _base_is_visible(by_id[to]) or (reveals.has(to) and not by_id[to].get(CHAPTER_HIDDEN, false)))):
			return "部隊を配置する拠点「%s」はまだ公開されていません。" % to
		if locations[id] not in [from, to] or (moves.has(id) and moves[id] != [from, to]):
			return "部隊「%s」の現在地と配置元を確認してください。" % id
		moves[id] = [from, to]
	return ""


# 普通の攻城で使う既存の戦場ファイルを、既定と季節別の指定ごとに検査する。
static func _fortress_map_problem(castle: Dictionary) -> String:
	var maps: Variant = castle.get("maps", {})
	if not maps is Dictionary or not maps.get("default") is String or String(maps.default).strip_edges().is_empty():
		return "城「%s」にゲーム用の戦場を指定してください。" % castle.id
	for reference: Variant in maps.values():
		if not reference is String or reference.strip_edges().is_empty():
			return "城「%s」の戦場の指定を確認してください。" % castle.id
		var problem := ScenarioAssets.new().replacement_map_problem(DataLoader.battle_map_path(reference))
		if not problem.is_empty():
			return "城「%s」の戦場　%s" % [castle.id, problem]
	return ""


# 所有と所属の仮の一覧で、変更順と最終的な指揮役を検査する。
static func _faction_change_problem(changes: Array, current_bases: Array, current_factions: Array,
		current_persons: Array) -> String:
	var active := {}
	var dormant := {}
	var neutral := {}
	var activated_capitals := {}
	var leaders := {}
	var base_owners := {}
	var person_factions := {}
	var transfers := {}
	for entry: Dictionary in current_factions:
		dormant[entry.id] = bool(entry.get("dormant", false))
		neutral[entry.id] = bool(entry.get("neutral", false))
		active[entry.id] = bool(entry.get("alive", not dormant[entry.id]))
		if not String(entry.get("leader_person", "")).is_empty():
			leaders[entry.id] = entry.leader_person
	for entry: Dictionary in current_bases:
		base_owners[entry.id] = entry.owner
	for entry: Dictionary in current_persons:
		person_factions[entry.id] = entry.faction

	for row: Variant in changes:
		if not row is Array or row.size() < 3 or not row.all(func(value): return value is String):
			return "勢力の変更にはIDを文字で指定してください。"
		if row[0] == "activate" and row.size() == 3:
			if active.get(row[1], false) or not dormant.get(row[1], false):
				return "勢力「%s」は途中登場の待機中ではありません。" % row[1]
			if not base_owners.has(row[2]):
				return "新しい本拠地「%s」が見つかりません。" % row[2]
			active[row[1]] = true
			dormant[row[1]] = false
			activated_capitals[row[1]] = row[2]
			continue
		if row[0] == "union" and row.size() == 3:
			var survivor: String = row[1]
			var absorbed: String = row[2]
			if survivor == absorbed or not active.get(survivor, false) or not active.get(absorbed, false) \
					or neutral[survivor] or neutral[absorbed]:
				return "併合する二勢力には、登場済みの異なる非中立勢力を指定してください。"
			if activated_capitals.has(absorbed) and base_owners[activated_capitals[absorbed]] != absorbed:
				return "同じ変更で登場した勢力を併合する前に、本拠地を移管してください。"
			activated_capitals.erase(absorbed)
			active[absorbed] = false
			for id: String in base_owners:
				if base_owners[id] == absorbed:
					base_owners[id] = survivor
					transfers.erase("base|" + id)
			for id: String in person_factions:
				if person_factions[id] == absorbed:
					person_factions[id] = survivor
					transfers.erase("person|" + id)
			continue
		if row[0] == "leader" and row.size() == 3:
			if not active.get(row[1], false):
				return "指揮を変更する勢力「%s」が見つかりません。" % row[1]
			for person: Dictionary in current_persons:
				if person.id == row[2] and person.get("mercenary_contract", {}).get("employer") == row[1]:
					return "契約中の傭兵「%s」は指揮役に指定できません。" % row[2]
			leaders[row[1]] = row[2]
			continue
		if row[0] not in ["base", "person"] or row.size() != 4:
			return "勢力の変更操作が正しくありません。"
		var holdings: Dictionary = base_owners if row[0] == "base" else person_factions
		var id: String = row[1]
		var from: String = row[2]
		var to: String = row[3]
		if not holdings.has(id):
			return "移管する対象「%s」が見つかりません。" % id
		if not active.has(from) or not active.get(to, false) or from == to:
			return "移管する二つの勢力「%s」と「%s」を確認してください。" % [from, to]
		var key: String = row[0] + "|" + id
		if transfers.has(key) and transfers[key] != [from, to]:
			return "「%s」の移管を一度の変更に複数指定できません。" % id
		transfers[key] = [from, to]
		if holdings[id] not in [from, to]:
			return "「%s」は移管元の勢力「%s」に属していません。" % [id, from]
		holdings[id] = to

	for id: String in activated_capitals:
		var capital: String = activated_capitals[id]
		if base_owners[capital] != id:
			return "本拠地「%s」を同じ変更で勢力「%s」に移管してください。" % [capital, id]
	for id: String in leaders:
		if active[id] and person_factions.get(leaders[id]) != id:
			return "指揮役「%s」は勢力「%s」の人材にしてください。" % [leaders[id], id]
	return ""


static func faction_relation_problem(changes: Variant, groups: Array) -> String:
	if not changes is Array:
		return "勢力の関係は指定の一覧にしてください。"
	var ids := {}
	for group: Dictionary in groups:
		var id: Variant = group.get("id")
		if id is String and not id.is_empty():
			ids[id] = true
	for row: Variant in changes:
		if not row is Array or row.size() != 3 or not row.all(func(value): return value is String):
			return "勢力IDを二つと関係を文字で指定してください。"
		if row[0] == row[1] or not ids.has(row[0]) or not ids.has(row[1]):
			return "関係を変える二勢力を確認してください。"
		if not RELATION_NAMES.has(row[2]):
			return "勢力の関係は hostile・truce・allied のいずれかです。"
	return ""


# 一組は一件とし、指定を戻したときは既定の敵対に戻る。
static func apply_faction_relations(relations: Array, changes: Array) -> void:
	for row: Array in changes:
		var pair := [row[0], row[1]]
		pair.sort()
		var index := relations.find_custom(func(entry: Array): return entry[0] == pair[0] and entry[1] == pair[1])
		if row[2] == "hostile":
			if index >= 0:
				relations.remove_at(index)
		elif index >= 0:
			relations[index][2] = row[2]
		else:
			relations.append(pair + [row[2]])


# 章では期間と向き、保存では方向ごとの満了月を検査する。
static func _timed_truce_problem(rows: Variant, groups: Array, saved_round: int = -1) -> String:
	if not rows is Array:
		return "期限付き停戦は一覧で指定してください。"
	if rows.is_empty():
		return ""
	var ids := {}
	for group: Dictionary in groups:
		ids[group.id] = true
	var directions := {}
	for row: Variant in rows:
		if not row is Array or row.size() != (3 if saved_round >= 0 else 4):
			return "期限付き停戦の指定の形式が正しくありません。"
		if not row[0] is String or not row[1] is String or row[0] == row[1] or not ids.has(row[0]) or not ids.has(row[1]):
			return "期限付き停戦には異なる二つの勢力IDを指定してください。"
		if not _whole_number(row[2]):
			return "期限付き停戦の月は整数で指定してください。"
		if saved_round >= 0:
			var direction := [row[0], row[1]]
			if directions.has(direction) or row[2] <= saved_round or row[2] - saved_round > MAX_TRUCE_MONTHS:
				return "期限付き停戦の保存記録の向きまたは満了月が正しくありません。"
			directions[direction] = true
		elif row[2] < 0 or row[2] > MAX_TRUCE_MONTHS or not row[3] is bool:
			return "期限付き停戦には0〜120の月数と、片方向かどうかを真偽値で指定してください。"
	return ""


static func _whole_number(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and floorf(value) == value)


static func apply_timed_truces(records: Array, changes: Array, at_round: int) -> void:
	for row: Array in changes:
		var directions := [[row[0], row[1]]]
		if not row[3]:
			directions.append([row[1], row[0]])
		for pair: Array in directions:
			var index := records.find_custom(func(entry: Array): return entry[0] == pair[0] and entry[1] == pair[1])
			if row[2] == 0:
				if index >= 0:
					records.remove_at(index)
			elif index >= 0:
				records[index][2] = at_round + int(row[2])
			else:
				records.append(pair + [at_round + int(row[2])])


func truce_months_remaining(first: String, second: String) -> int:
	for row: Array in timed_truces:
		if row[0] == first and row[1] == second:
			return maxi(0, int(row[2]) - round_no)
	return 0


func faction_relation(first: String, second: String) -> String:
	if first == second:
		return "same"
	for row: Array in faction_relations:
		if (row[0] == first and row[1] == second) or (row[0] == second and row[1] == first):
			return row[2]
	return "hostile"


func can_target_faction(first: String, second: String) -> bool:
	return first != second and (timed_truces.is_empty() or truce_months_remaining(first, second) == 0) \
		and (faction_relations.is_empty() or faction_relation(first, second) == "hostile")


# 自動で進む場面の変更は、一つでも誤りがあれば何も反映しない。
func apply_world_changes(requested: Dictionary) -> String:
	var layout := scenario if _added_roads.is_empty() else scenario.merged({"roads": road_pairs()}, true)
	var problem := world_change_problem(layout, bases.values(), requested, factions, persons.values(), rules, unit_defs)
	if not problem.is_empty():
		return problem
	if requested.has("chapter_value_changes"):
		var projected := chapter_values.duplicate()
		problem = project_chapter_values(projected, requested.chapter_value_changes)
		if not problem.is_empty():
			return problem
		chapter_values = projected
	_apply_road_access(requested.get("roads", []), requested.get("road_access", []))
	for row: Array in requested.get("retreat_route_changes", []):
		var pair := [row[0], row[1]]
		if not row[2]:
			_retreat_routes.erase(pair)
		elif not _retreat_routes.has(pair):
			_retreat_routes.append(pair)
	for row: Array in requested.get("fortifications", []):
		if row[1] == DEFAULT_FORTIFICATION_PERCENT:
			bases[row[0]].erase("fortification_percent")
		else:
			bases[row[0]].fortification_percent = int(row[1])
	for row: Array in requested.get("garrisons", []):
		if row[1] == 0:
			bases[row[0]].erase("garrison_capacity")
		else:
			bases[row[0]].garrison_capacity = int(row[1])
	for row: Array in requested.get("base_economy", []):
		var site: Dictionary = bases[row[1]]
		var amount := int(row[2])
		site.income = int(site.get("income", 0)) + amount if row[0] == "add_income" else amount
	for row: Array in requested.get("battlefields", []):
		if row[1] == "":
			bases[row[0]].erase("chapter_battlefield")
		else:
			bases[row[0]].chapter_battlefield = row[1]
	for row: Array in requested.get("towns", []):
		var base: Dictionary = bases[row[0]]
		base["name"] = row[1].strip_edges()
		base["map_appearance"] = row[2]
	_apply_fortress_changes(requested.get("fortress_changes", []))
	var changed_factions: Array = requested.get("faction_changes", [])
	_apply_faction_changes(changed_factions)
	for row: Array in requested.get("contracts", []):
		var person: Dictionary = persons[row[0]]
		if row[2] == 0:
			_release_contract(person)
		else:
			var renewal := person.has("mercenary_contract")
			person.faction = row[1]
			person.mercenary_contract = {"employer": row[1], "expires_round": round_no + int(row[2])}
			if not renewal: person.acted = false
			add_log("%s は %s と%dか月の傭兵契約を%s" % [person.name, faction_name(row[1]), int(row[2]), "更新した" if renewal else "結んだ"])
	for row: Array in requested.get("person_battle_bonuses", []):
		var person: Dictionary = persons[row[0]]
		var bonuses: Dictionary = person.get("battle_bonuses", {})
		if row[2] == 0:
			bonuses.erase(row[1])
		else:
			bonuses[row[1]] = row[2]
		if bonuses.is_empty():
			person.erase("battle_bonuses")
		else:
			person.battle_bonuses = bonuses
	for row: Array in requested.get("person_level_changes", []):
		persons[row[0]].level = int(row[1])
	for row: Array in requested.get("person_forms", []):
		var person: Dictionary = persons[row[0]]
		var skill: String = row[3] if row[2] else person.get("battle_skill", "")
		_set_person_combat_form(person, row[1], skill)
	var battle_skills: Dictionary = scenario.get("battle_skills", {})
	for row: Array in requested.get("person_skill_changes", []):
		var person: Dictionary = persons[row[0]]
		var skill_name := String(battle_skills.get(row[1], {}).get("name", row[1]))
		if row[2] and CombatSkill.person_learn_skill(person, row[1], battle_skills):
			add_log("%s は %s を覚えた" % [person.name, skill_name])
		elif not row[2] and CombatSkill.person_forget_skill(person, row[1]):
			add_log("%s は %s を忘れた" % [person.name, skill_name])
	for row: Array in requested.get("person_economy", []):
		var person: Dictionary = persons[row[1]]
		var field: String = row[3] if row.size() == 4 else "money"
		var before := int(person.get(field, 0)) if row[0] == "add" else 0
		person[field] = before + int(maxf(row[2], -before))
	apply_faction_relations(faction_relations, requested.get("relations", []))
	apply_timed_truces(timed_truces, requested.get("timed_truces", []), round_no)
	for row: Array in requested.get("economy", []):
		var group := faction(row[1])
		match row[0]:
			"set_money": group.money = int(row[2])
			"add_money": group.money = int(group.money) + int(row[2])
			"hire":
				var policies: Dictionary = group.get("hire_rules", {})
				if row[3] == "standard":
					policies.erase(row[2])
				else:
					policies[row[2]] = row[3]
				if policies.is_empty():
					group.erase("hire_rules")
				else:
					group.hire_rules = policies
	var absorbed := {}
	for row: Array in changed_factions:
		if row[0] == "union":
			absorbed[row[2]] = true
	if not absorbed.is_empty():
		# 同じ章で追加された外交も含め、退場勢力との約束を他の勢力に引き継がない。
		for agreements: Array in [faction_relations, timed_truces]:
			for i in range(agreements.size() - 1, -1, -1):
				if absorbed.has(agreements[i][0]) or absorbed.has(agreements[i][1]):
					agreements.remove_at(i)
	if not absorbed.is_empty() or changed_factions.any(func(row: Array) -> bool: return row[0] == "activate"):
		# 戦闘直後や同じ章の外交を含む、最終状態の勢力で勝敗を判定する。
		game_over = ""
		_check_end()
	if not absorbed.is_empty():
		# いったん勝っても次の場面で新勢力が登場し得るので、次の手番は正規に始める。
		if game_over != "lose" and absorbed.has(current_faction()):
			end_faction_turn()
		for i in range(turn_order.size() - 1, -1, -1):
			if absorbed.has(turn_order[i]):
				turn_order.remove_at(i)
				if i < turn_index:
					turn_index -= 1
	return ""


# 地図の公開と台本による部隊の移動を、検査済みの指定どおり反映する。
func _apply_fortress_changes(changes: Array) -> void:
	var roads_changed := false
	for row: Array in changes:
		if row[0] == "reveal" and bases[row[1]].get(FORTRESS_APPROACH) != row[2]:
			bases[row[1]][FORTRESS_APPROACH] = row[2]
			add_log("%s が現れ、%s から進めるようになった" % [bases[row[1]].name, bases[row[2]].name])
			roads_changed = true
		elif row[0] in ["show", "hide"]:
			var site: Dictionary = bases[row[1]]
			var hidden: bool = row[0] == "hide"
			if bool(site.get(CHAPTER_HIDDEN, false)) != hidden:
				if hidden:
					site[CHAPTER_HIDDEN] = true
				else:
					site.erase(CHAPTER_HIDDEN)
				add_log("%s が%sになった" % [site.name, "非公開" if hidden else "公開"])
				roads_changed = true
	for row: Array in changes:
		if row[0] == "move" and persons[row[1]].base != row[3]:
			persons[row[1]].base = row[3]
			add_log("%s の部隊は %s に配置された" % [persons[row[1]].name, bases[row[3]].name])
	if roads_changed:
		_build_roads()


# 最後の公開拠点を隠して通常の手番を失わせない。移管や公開も含めた処理後の地図を調べる。
static func _base_visibility_problem(sites: Array, groups: Array, transfers: Array, visibility: Dictionary, reveals: Dictionary) -> String:
	var owners := {}
	var active := {}
	for group: Dictionary in groups:
		active[group.id] = bool(group.get("alive", not group.get("dormant", false))) and not group.get("neutral", false)
	for site: Dictionary in sites:
		owners[site.id] = site.get("owner", "")
	for change: Array in transfers:
		if change[0] == "base":
			owners[change[1]] = change[3]
		elif change[0] == "activate":
			active[change[1]] = true
		elif change[0] == "union":
			active[change[2]] = false
			for id: String in owners:
				if owners[id] == change[2]:
					owners[id] = change[1]
	var accessible := {}
	var removed := {}
	for site: Dictionary in sites:
		var owner: String = owners[site.id]
		var before: bool = _base_is_visible(site) or (reveals.has(site.id) and not site.get(CHAPTER_HIDDEN, false))
		var after: bool = visibility.get(site.id, before)
		if after:
			accessible[owner] = true
		elif before and visibility.has(site.id):
			removed[owner] = true
	for group: Dictionary in groups:
		if active.get(group.id, false) and removed.has(group.id) and not accessible.has(group.id):
			return "勢力「%s」の最後の公開拠点は非公開にできません。" % group.name
	return ""


# 指定された記録だけを変える。人材と配下は同じ部隊の記録を使い続ける。
func _apply_faction_changes(changes: Array) -> void:
	var old_owners := {}
	for row: Array in changes:
		match row[0]:
			"union":
				var survivor: String = row[1]
				var absorbed: String = row[2]
				for id in base_order:
					if bases[id].owner == absorbed:
						bases[id].owner = survivor
				for id in person_order:
					if persons[id].faction == absorbed:
						persons[id].faction = survivor
						persons[id].erase("mercenary_contract")
				var entry := faction(absorbed)
				entry.alive = false
				entry.dormant = false
				add_log("%s が %s を併合した" % [faction_name(survivor), entry.name])
			"activate":
				var entry := faction(row[1])
				entry.alive = true
				entry.dormant = false
				entry.capital = row[2]
				add_log("%s が成立した。本拠地は %s" % [entry.name, bases[row[2]].name])
			"leader":
				var entry := faction(row[1])
				if entry.get("leader_person") != row[2]:
					entry["leader_person"] = row[2]
					add_log("%s の指揮を %s が引き継いだ" % [entry.name, persons[row[2]].name])
			"base":
				var entry: Dictionary = bases[row[1]]
				if entry.owner != row[3]:
					old_owners[entry.owner] = true
					entry.owner = row[3]
					add_log("%s は %s へ移管された" % [entry.name, faction_name(row[3])])
			"person":
				var entry: Dictionary = persons[row[1]]
				if entry.faction != row[3]:
					entry.faction = row[3]
					entry.erase("mercenary_contract")
					add_log("%s の部隊は %s へ移った" % [entry.name, faction_name(row[3])])
	var ended := false
	for id: String in old_owners:
		var entry := faction(id)
		if entry.alive and not bool(entry.get("neutral", false)) and faction_bases(id).is_empty():
			entry.alive = false
			for person in faction_persons(id):
				if person.has("mercenary_contract"): _release_contract(person)
			add_log("%s は拠点を失った" % entry.name)
			ended = true
	if ended:
		_check_end()


# 期限切れ・解約では現在地や部隊の内容を変えず、今も雇い主に属している場合だけ在野に戻す。
func _release_contract(person: Dictionary) -> void:
	if person.faction == person.mercenary_contract.employer:
		person.faction = ""
		add_log("%s の傭兵契約が終了した" % person.name)
	person.erase("mercenary_contract")


# 古い地図や保存に外観の指定がなければ、これまでの拠点の絵を表示する。
static func base_appearance(base: Dictionary) -> String:
	var appearance: Variant = base.get("map_appearance")
	return appearance if TOWN_APPEARANCES.has(appearance) else String(base.get("kind", "town"))


func to_dict() -> Dictionary:
	# 兵1人ずつのレベルは、いつも兵の人数と同じ長さで保存する。
	for id: String in person_order:
		sync_troop_ranks(persons[id])
	var result := {
		"format": "vahren-strategy-save", "version": 1, "scenario_name": scenario.get("name", ""),
		"seed": seed_value, "rng_state": str(rng.state), "year": year, "month": month, "round": round_no,
		"bases": base_order.map(func(id): return bases[id]),
		"factions": factions, "persons": person_order.map(func(id): return persons[id]),
		"weather": weather, "turn_order": turn_order, "turn_index": turn_index, "used_once": used_once,
		"log": log_lines.slice(maxi(0, log_lines.size() - 60)), "game_over": game_over,
	}
	if not player_person_id.is_empty():
		result["player_person"] = player_person_id
		result["person_turn"] = person_turn
	if custom_scenario:
		result["scenario"] = scenario
	if not story.is_empty():
		result["story"] = story
	if not _automatic_events_started.is_empty():
		result["automatic_events_started"] = _automatic_events_started.keys()
	if not last_battle_facts.is_empty():
		result["last_battle_facts"] = last_battle_facts.duplicate(true)
	if not _opened_roads.is_empty():
		result["opened_roads"] = _opened_roads.duplicate(true)
	if not _blocked_roads.is_empty():
		result["blocked_roads"] = blocked_road_pairs()
	if not _added_roads.is_empty():
		result["added_roads"] = _added_roads.duplicate(true)
	if _retreat_routes != scenario.get("retreat_routes", []):
		result["retreat_routes"] = _retreat_routes.duplicate(true)
	if not faction_relations.is_empty():
		result["faction_relations"] = faction_relations.duplicate(true)
	if not timed_truces.is_empty():
		result["timed_truces"] = timed_truces.duplicate(true)
	if not chapter_values.is_empty():
		result["chapter_values"] = chapter_values.duplicate()
	if not summon_forever.is_empty():
		result["summon_forever"] = summon_forever.duplicate(true)
	return result


static func _saved_contract_problem(saved: Dictionary, registered: Array) -> String:
	var roster: Variant = saved.get("persons")
	if not roster is Array:
		return "保存した人材一覧を読み込めません。"
	var seen := {}
	var contracted := {}
	for person: Variant in roster:
		if not person is Dictionary or not person.get("id") is String:
			return "保存した人材のIDを確認してください。"
		if seen.has(person.id) and (contracted.has(person.id) or person.has("mercenary_contract")):
			return "保存した傭兵の人材IDが重複しています。"
		seen[person.id] = true
		if not person.has("mercenary_contract"): continue
		contracted[person.id] = true
		var record: Variant = person.mercenary_contract
		var month_no: Variant = saved.get("round")
		if not record is Dictionary or not record.get("employer") is String or not _whole_number(record.get("expires_round")) \
				or not _whole_number(month_no) or month_no < 0 or month_no >= 9223372036854775807 - MAX_CONTRACT_MONTHS \
				or record.expires_round <= month_no or record.expires_round - month_no > MAX_CONTRACT_MONTHS:
			return "保存した傭兵契約の雇い主または満了月が正しくありません。"
		var employer: String = record.employer
		var groups: Array = saved.factions
		var index := groups.find_custom(func(group): return group.id == employer)
		if index < 0 or not _can_employ(groups[index]) or groups[index].get("leader_person", "") == person.id \
				or person.get("faction") != employer or not person.get("alive", true) \
				or not registered.any(func(entry): return entry.id == person.id) \
				or not saved.get("bases", []) is Array or not saved.bases.any(func(site): return site is Dictionary and site.get("id") == person.get("base")):
			return "保存した傭兵の人材・所属・現在地を確認してください。"
	return ""


static func _saved_battle_facts_problem(facts: Variant) -> String:
	if not facts is Dictionary:
		return "保存した直前の戦闘の記録を確認してください。"
	if facts.is_empty():
		return ""
	var outcome: Variant = facts.get("battle")
	if not outcome is String or outcome not in ["win", "lose"]:
		return "保存した直前の戦闘の勝敗を確認してください。"
	for flag: String in ["battle_withdrawn", "battle_timed_out"]:
		if not facts.get(flag, false) is bool:
			return "保存した直前の戦闘の撤退・時間切れの記録を確認してください。"
	var signals: Variant = facts.get("battle_signals", [])
	if not signals is Array or not signals.all(func(signal_id: Variant) -> bool: return signal_id is String):
		return "保存した直前の戦闘の合図を確認してください。"
	var people: Variant = facts.get("battle_people", {})
	if not people is Dictionary:
		return "保存した直前の戦闘の人材一覧を確認してください。"
	for id: Variant in people:
		var state: Variant = people[id]
		if not id is String or id.is_empty() or not state is String or state not in ["alive", "defeated", "withdrawn"]:
			return "保存した直前の戦闘の人材IDと状態を確認してください。"
	return ""


func from_dict(d: Dictionary) -> String:
	var saved_battle_facts: Variant = d.get("last_battle_facts", {})
	var battle_facts_problem := _saved_battle_facts_problem(saved_battle_facts)
	if not battle_facts_problem.is_empty():
		return battle_facts_problem
	var saved_events: Variant = d.get("automatic_events_started", [])
	if not saved_events is Array:
		return "保存した開始済みイベントの一覧を確認してください。"
	var opened_events := {}
	for id: Variant in saved_events:
		if not id is String or id.is_empty():
			return "保存した開始済みイベントのIDを確認してください。"
		opened_events[id] = true
	var saved_values: Variant = d.get("chapter_values", {})
	if not saved_values is Dictionary or saved_values.size() > MAX_CHAPTER_VALUES:
		return "保存した章の記録の形式を確認してください。"
	var opened_values := {}
	for key: Variant in saved_values:
		var value: Variant = saved_values[key]
		if not _chapter_key_valid(key) or not _chapter_value_valid(value):
			return "保存した章の記録に無効な名前や値があります。"
		opened_values[key] = int(value) if value is float else value
	if not d.get("bases") is Array:
		return "保存した拠点一覧を読み込めません。"
	var selected: Array = []
	var base_ids := {}
	for site: Variant in d.bases:
		if not site is Dictionary or not site.get("id") is String or base_ids.has(site.id):
			return "保存した拠点のIDを確認してください。"
		base_ids[site.id] = true
		if site.has(CHAPTER_HIDDEN) and not site[CHAPTER_HIDDEN] is bool:
			return "保存した拠点「%s」の公開状態を確認してください。" % site.id
		if not valid_fortification_percent(site.get("fortification_percent", DEFAULT_FORTIFICATION_PERCENT)):
			return "保存した拠点の城壁・門の耐久値を確認してください。"
		if site.has("garrison_capacity") and not valid_garrison_capacity(site.garrison_capacity):
			return "保存した拠点「%s」の駐留上限を確認してください。" % site.id
		if site.has("chapter_battlefield"):
			selected.append([site.id, site.chapter_battlefield])
	var saved_retreat_routes: Variant = d.get("retreat_routes", scenario.get("retreat_routes", []))
	if d.has("retreat_routes"):
		if not saved_retreat_routes is Array:
			return "保存した退却専用路の一覧を読めません。"
		var links := {}
		for row: Variant in saved_retreat_routes:
			if not row is Array or row.size() != 2 or not _route_pair_valid(row, base_ids) or links.has(row):
				return "保存した退却専用路の拠点ID、方向、重複を確認してください。"
			links[row] = true
	var map_problem := _battlefield_problem(scenario, d.bases, selected)
	if not map_problem.is_empty(): return map_problem
	if not d.get("factions") is Array:
		return "保存した勢力一覧を読み込めません。"
	for group: Variant in d.factions:
		if not group is Dictionary or not group.get("id") is String or not group.get("hire_rules", {}) is Dictionary:
			return "保存した勢力または兵の雇用記録が正しくありません。"
		for unit: Variant in group.get("hire_rules", {}):
			var policy: Variant = group.hire_rules[unit]
			if policy not in ["allow", "block"] or not _hire_rule_problem(unit, policy, rules, unit_defs).is_empty():
				return "保存した兵の雇用記録を確認してください。"
	var contract_problem := _saved_contract_problem(d, scenario.get("persons", []))
	if not contract_problem.is_empty():
		return contract_problem
	var saved_player: Variant = d.get("player_person", "")
	var saved_person_turn: Variant = d.get("person_turn", false)
	if not saved_player is String or not saved_person_turn is bool \
			or (saved_player.is_empty() and saved_person_turn):
		return "保存したプレイヤー人材または手番を確認してください。"
	if not saved_player.is_empty() and (saved_player not in scenario.get("person_starts", []) \
			or d.persons.filter(func(person): return person.id == saved_player).size() != 1):
		return "保存したプレイヤー人材が作品に登録されていません。"
	for person: Dictionary in d.persons:
		if not valid_person_level(person.get("level", 1)):
			return "保存した人材「%s」のレベルを確認してください。" % person.id
		var ranks_error := Growth.ranks_problem(person.get("troop_ranks"), troop_level_max(person))
		if not ranks_error.is_empty():
			return "保存した人材「%s」：%s" % [person.id, ranks_error]
		var bonus_error := Equipment.bonuses_problem(person.get("battle_bonuses", {}))
		if not bonus_error.is_empty():
			return "保存した人材「%s」：%s" % [person.id, bonus_error]
		for field: String in PERSON_ECONOMY_LABELS:
			if not valid_person_money(person.get(field, 0)):
				return "保存した人材「%s」の%sを確認してください。" % [person.id, PERSON_ECONOMY_LABELS[field]]
	var saved_roads: Variant = d.get("opened_roads", [])
	if not saved_roads is Array:
		return "開通した道の保存記録を読み込めません。"
	var route_problem := road_opening_problem(scenario, saved_roads)
	if not route_problem.is_empty():
		return route_problem
	var saved_added: Variant = d.get("added_roads", [])
	if not saved_added is Array:
		return "新設した道の保存記録を読み込めません。"
	var sites := _road_sites(scenario) if not saved_added.is_empty() else {}
	var saved_all: Array = scenario.roads.duplicate()
	for pair: Variant in saved_added:
		var problem := _new_road_problem(pair, sites)
		if not problem.is_empty():
			return problem
		if not base_ids.has(pair[0]) or not base_ids.has(pair[1]) or _road_index(saved_all, pair) >= 0:
			return "新設した道の保存記録に、拠点の欠損または重複があります。"
		saved_all.append(pair)
	var saved_blocked: Variant = d.get("blocked_roads", [])
	if not saved_blocked is Array:
		return "封鎖した道の保存記録を読み込めません。"
	var blocked: Array = []
	for pair: Variant in saved_blocked:
		var index := _road_index(saved_all, pair)
		if index < 0 or _road_index(blocked, pair) >= 0 or _road_index(saved_roads, pair) >= 0:
			return "封鎖した道の保存記録に、未登録・重複・開通との矛盾があります。"
		blocked.append(saved_all[index].duplicate())
	var saved_relations: Variant = d.get("faction_relations", [])
	var relation_problem := faction_relation_problem(saved_relations, d.get("factions", []))
	if not relation_problem.is_empty():
		return relation_problem
	var saved_truces: Variant = d.get("timed_truces", [])
	if not saved_truces is Array:
		return "期限付き停戦の保存記録を読み込めません。"
	if not saved_truces.is_empty():
		var saved_round: Variant = d.get("round")
		if not _whole_number(saved_round) or saved_round < 0 or saved_round > 9223372036854775807 - MAX_TRUCE_MONTHS:
			return "期限付き停戦の保存月が正しくありません。"
		var truce_problem := _timed_truce_problem(saved_truces, d["factions"], int(saved_round))
		if not truce_problem.is_empty():
			return truce_problem
	player_person_id = saved_player
	person_turn = saved_person_turn
	chapter_values = opened_values
	# 保存の版は上げない：無ければ 0、形の崩れた枠は捨てる（段階 S6b）。
	summon_forever = SummonForever.clean(d.get("summon_forever"), "field")
	_automatic_events_started = opened_events
	last_battle_facts = saved_battle_facts.duplicate(true)
	timed_truces.clear()
	for row: Array in saved_truces:
		timed_truces.append([row[0], row[1], int(row[2])])
	faction_relations.clear()
	apply_faction_relations(faction_relations, saved_relations)
	seed_value = int(d["seed"])
	rng.seed = seed_value
	rng.state = int(String(d["rng_state"]))
	year = int(d["year"])
	month = int(d["month"])
	round_no = int(d["round"])
	bases.clear()
	base_order.clear()
	regions.clear()
	for b in d["bases"]:
		bases[b["id"]] = b
		base_order.append(b["id"])
		if not regions.has(String(b["region"])):
			regions.append(String(b["region"]))
	factions = d["factions"]
	persons.clear()
	person_order.clear()
	for p in d["persons"]:
		persons[p["id"]] = p
		person_order.append(p["id"])
	# JSON から読むと数は小数になるので、整数に戻す
	for id in person_order:
		var p: Dictionary = persons[id]
		if p.has("mercenary_contract"): p.mercenary_contract.expires_round = int(p.mercenary_contract.expires_round)
		if p.has("money"): p.money = int(p.money)
		p.level = int(p.get("level", 1))
		for k in ["troops", "cost"]:
			p[k] = int(p.get(k, 0))
		# 経験値は小数で貯まることがあるので、整数のときだけ整数に戻す。
		p.exp = Growth.clean_exp(p.get("exp", 0))
		# 古い保存（troop_ranks が無い・長さが違う）は兵の人数にそろえて読む。
		sync_troop_ranks(p)
		_clean_person_passives(p)
		_clean_person_extra_skills(p)
		_clean_summon_forever(p, "person")
	for f in factions:
		f["money"] = int(f.get("money", 0))
		_clean_summon_forever(f, "faction")
	for id in base_order:
		bases[id]["income"] = int(bases[id]["income"])
		if bases[id].has("fortification_percent"):
			bases[id].fortification_percent = int(bases[id].fortification_percent)
		if bases[id].has("garrison_capacity"):
			bases[id].garrison_capacity = int(bases[id].garrison_capacity)
	weather = d["weather"]
	turn_order.assign(d["turn_order"])
	turn_index = int(d["turn_index"])
	used_once = d.get("used_once", {})
	log_lines.assign(d.get("log", []))
	game_over = String(d.get("game_over", ""))
	story = d.get("story", {}).duplicate(true)
	_opened_roads.clear()
	_blocked_roads = blocked
	_added_roads = saved_added.duplicate(true)
	_retreat_routes = saved_retreat_routes.duplicate(true)
	if saved_roads.is_empty():
		_build_roads()
	else:
		_apply_road_access(saved_roads, [])
	return ""


func state_hash() -> String:
	# 一度 JSON にして読み直してから比べる（整数と小数の違いで食い違わないように）
	return JSON.stringify(JSON.parse_string(JSON.stringify(to_dict())), "", true).sha256_text().substr(0, 16)


# ---------- 調べる ----------
func faction(id: String) -> Dictionary:
	for f in factions:
		if f["id"] == id:
			return f
	return {}


func faction_name(id: String) -> String:
	if id == "":
		return "空き地"
	return String(faction(id).get("name", id))


# 保存された指揮役の名前を返す。指定のない従来の勢力では空欄にする。
func faction_leader_name(id: String) -> String:
	var person_id: String = faction(id).get("leader_person", "")
	var person: Dictionary = persons.get(person_id, {})
	return String(person.get("name", "")) if person.get("faction") == id else ""


func faction_color(id: String) -> Color:
	if id == "":
		return Color(0.85, 0.85, 0.8)
	return Color(String(faction(id).get("color", "#888888")))


func player_person() -> Dictionary:
	return persons.get(player_person_id, {})


func player_faction() -> String:
	if not player_person_id.is_empty():
		return player_person().get("faction", "")
	for f in factions:
		if bool(f.get("player", false)):
			return f["id"]
	return ""


func current_faction() -> String:
	if turn_index < turn_order.size():
		return turn_order[turn_index]
	return ""


func is_player_turn() -> bool:
	if not player_person_id.is_empty():
		return game_over.is_empty() and person_turn
	return game_over == "" and current_faction() == player_faction()


func end_player_turn() -> void:
	if player_person_id.is_empty():
		end_faction_turn()
	else:
		person_turn = false


func join_as_player() -> String:
	var person := player_person()
	if person.is_empty() or not is_player_turn():
		return "本人の番に仕官できます。"
	if person.acted:
		return "この月はもう行動しました。"
	if not is_base_visible(person.base):
		return "非公開の拠点では仕官できません。"
	var employer: String = bases[person.base].owner
	if not _can_employ(faction(employer)):
		return "この拠点では仕官できる勢力がいません。"
	return recruit(player_person_id, employer)


func season() -> Dictionary:
	for s in rules["seasons"]:
		if (s["months"] as Array).has(month) or (s["months"] as Array).has(float(month)):
			return s
	return rules["seasons"][0]


func weather_of_base(bid: String) -> String:
	return String(weather.get(bases[bid]["region"], "clear"))


func weather_name(w: String) -> String:
	return String(rules["weathers"].get(w, {}).get("name", w))


func persons_in(bid: String, fid = null) -> Array:
	var out: Array = []
	if not is_base_visible(bid):
		return out
	for id in person_order:
		var p: Dictionary = persons[id]
		if p["base"] == bid and (fid == null or p["faction"] == fid) and not faction(p.faction).get("dormant", false):
			out.append(p)
	return out


func faction_bases(fid: String) -> Array:
	var out: Array = []
	for id in base_order:
		if bases[id]["owner"] == fid and is_base_visible(id):
			out.append(id)
	return out


func faction_persons(fid: String) -> Array:
	var out: Array = []
	for id in person_order:
		if persons[id]["faction"] == fid:
			out.append(persons[id])
	return out


func income_of(fid: String) -> int:
	var s := 0
	for id in faction_bases(fid):
		s += int(bases[id]["income"])
	return s


func garrison_capacity(base_id: String) -> int:
	return int(bases.get(base_id, {}).get("garrison_capacity", 0))


func garrison_count(base_id: String) -> int:
	var owner: String = bases.get(base_id, {}).get("owner", "")
	if owner.is_empty():
		return 0
	var count := 0
	for id: String in person_order:
		var person: Dictionary = persons[id]
		if person.base == base_id and person.faction == owner:
			count += 1
	return count


func garrison_room(base_id: String, extra := 1) -> bool:
	var limit := garrison_capacity(base_id)
	return bases.has(base_id) and extra >= 0 and (extra == 0 or limit == 0 or extra <= limit - garrison_count(base_id))


func max_troops(p: Dictionary) -> int:
	var mt: Dictionary = rules["max_troops"]
	var n := int(mt["base"]) + int(mt["per_level"]) * (int(p["level"]) - 1)
	for sk in p["skills"]:
		n += int(mt["skill_bonus"].get(sk, 0))
	return n


func troop_cost(type: String) -> int:
	return int(rules["troops"].get(type, {}).get("cost", 10))


func troop_name(type: String) -> String:
	return String(unit_defs.get(type, {}).get("name", type))


# 部隊の強さの見積もり（CPU の判断と、おまかせでない CPU 同士の戦いに使う）
func unit_strength(type: String) -> float:
	return _unit_strength(unit_defs.get(type, {}))


func _unit_strength(u: Dictionary) -> float:
	if u.is_empty():
		return 1.0
	var s := float(u["hp"]) / 60.0 * float(u["atk"]) / 14.0 * (1.0 + float(u["def"]) / 10.0)
	if bool(u.get("ranged", false)):
		s *= 1.15
	return s


func person_power(p: Dictionary) -> float:
	var leader: Dictionary = unit_defs.get(p["leader"], {})
	var gear := Equipment.resolve(p.get("equipment", {}), scenario.get("equipment_defs", {}))
	if not leader.is_empty():
		leader = Equipment.apply(leader, gear, p.get("battle_bonuses", {}))
	# 転職した兵（troop_ranks の4つ目）は、その兵種の強さで数える。転職した兵が居なければ今までと同じ式。
	var base := String(p["troop"])
	var count := int(p["troops"])
	var others := {}
	var ranks: Variant = p.get("troop_ranks", [])
	if ranks is Array:
		for i in mini(ranks.size(), count):
			var unit := Growth.rank_troop(ranks[i], base)
			if unit != base and unit_defs.get(unit) is Dictionary:
				others[unit] = int(others.get(unit, 0)) + 1
				count -= 1
	var total := _unit_strength(leader) * (1.0 + 0.1 * float(p["level"])) + unit_strength(base) * float(count)
	for unit: String in others:
		total += unit_strength(unit) * float(others[unit])
	return total


func power_of(list: Array) -> float:
	var s := 0.0
	for p in list:
		s += person_power(p)
	return s


func defend_bonus(bid: String) -> float:
	var db: Dictionary = rules["defend_bonus"]
	return float(db.get(String(bases[bid]["kind"]), db["default"]))


func add_log(t: String) -> void:
	log_lines.append(t)
	if log_lines.size() > 300:
		log_lines = log_lines.slice(log_lines.size() - 300)


# ---------- ターンの流れ ----------
# 月のはじめ：天気を決め、行動順を決める
func start_round() -> void:
	round_no += 1
	for id in person_order:
		var person: Dictionary = persons[id]
		if person.has("mercenary_contract") and person.mercenary_contract.expires_round <= round_no:
			_release_contract(person)
	for index in range(timed_truces.size() - 1, -1, -1):
		if timed_truces[index][2] <= round_no:
			timed_truces.remove_at(index)
	var sid := String(season()["id"])
	weather.clear()
	for r in regions:
		weather[r] = _roll_weather(r, sid)
	# 行動順：行動順の値 ＋ ばらつき。同じなら乱数のくじ（データの順に引く）
	var list: Array = []
	var jitter := int(rules.get("initiative_jitter", 0))
	for f in factions:
		if not f["alive"] or bool(f.get("neutral", false)):
			continue
		var v := int(f.get("initiative", 50)) + (rng.randi_range(0, jitter) if jitter > 0 else 0)
		list.append([v, rng.randf(), f["id"]])
	list.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and a[1] > b[1]))
	turn_order.clear()
	for e in list:
		turn_order.append(e[2])
	turn_index = 0
	person_turn = not player_person_id.is_empty()
	if person_turn:
		player_person()["acted"] = false
	var names: Array = turn_order.map(func(id): return faction_name(id))
	add_log("―― %d年%d月（%s）　行動順：%s" % [year, month, season()["name"], " → ".join(names)])
	begin_faction_turn()


func _roll_weather(region: String, sid: String) -> String:
	var wt: Dictionary = rules["weather_table"]
	var table: Dictionary = wt.get(region, {}).get(sid, wt["default"].get(sid, {"clear": 1}))
	var total := 0
	var keys: Array = table.keys()
	keys.sort()   # 辞書の並び順に頼らない
	for k in keys:
		total += int(table[k])
	var r := rng.randi_range(1, maxi(1, total))
	for k in keys:
		r -= int(table[k])
		if r <= 0:
			return k
	return "clear"


# 勢力の番のはじめ：収入が入り、人材が行動できるようになる
func begin_faction_turn() -> void:
	var fid := current_faction()
	if fid == "":
		return
	var f := faction(fid)
	var inc := income_of(fid)
	f["money"] = int(f["money"]) + inc
	for p in faction_persons(fid):
		if p.id != player_person_id:
			p["acted"] = false
	used_once.clear()


func end_faction_turn() -> void:
	turn_index += 1
	while turn_index < turn_order.size() and not faction(turn_order[turn_index])["alive"]:
		turn_index += 1
	if turn_index >= turn_order.size():
		month += 1
		if month > 12:
			month = 1
			year += 1
		start_round()
	else:
		begin_faction_turn()


# ---------- 命令（成功なら ""、だめなら理由を返す） ----------
func _person_order_problem(ids: Array) -> String:
	if player_person_id.is_empty():
		return ""
	if person_turn and ids != [player_person_id]:
		return "人材プレイで命令できるのは本人の部隊だけです。"
	if not person_turn and ids.has(player_person_id):
		return "本人の手番まで命令できません。"
	return ""


func can_move(ids: Array, to: String) -> String:
	if ids.is_empty():
		return "人材を選んでください"
	var problem := _person_order_problem(ids)
	if not problem.is_empty():
		return problem
	var from := String(persons[ids[0]]["base"])
	if not is_base_visible(from) or not is_base_visible(to):
		return "公開されていない拠点へは進めません"
	var fid := String(persons[ids[0]]["faction"])
	for id in ids:
		var p: Dictionary = persons[id]
		if p["acted"]:
			return "%s はもう行動した" % p["name"]
		if p["base"] != from:
			return "同じ拠点の人材だけ選べます"
	if not (roads[from] as Array).has(to):
		return "道でつながっていません"
	if person_turn and fid.is_empty():
		return ""
	if bases[to]["owner"] != fid:
		return "自分の拠点にだけ移動できます"
	if not garrison_room(to, ids.size()):
		return "移動する部隊を受け入れる駐留枠が足りません。"
	return ""


func move(ids: Array, to: String) -> String:
	var err := can_move(ids, to)
	if err != "":
		return err
	for id in ids:
		persons[id]["base"] = to
		persons[id]["acted"] = true
	add_log("%s が %s へ移動した" % [_names(ids), bases[to]["name"]])
	return ""


func refill_cost(p: Dictionary) -> int:
	return maxi(0, max_troops(p) - int(p["troops"])) * troop_cost(String(p["troop"]))


func hire_types(faction_id: String) -> Array[String]:
	var available: Array[String] = []
	for unit: String in rules["troops"]:
		if not rules["troops"][unit].get("special", false):
			available.append(unit)
	var policies: Dictionary = faction(faction_id).get("hire_rules", {})
	for unit: String in policies:
		if policies[unit] == "allow" and unit_defs.has(unit) and not rules["troops"].has(unit):
			available.append(unit)
	available.sort()
	return available


func can_hire_type(p: Dictionary, type: String) -> String:
	var err := _can_hire_type_base(p, type)
	if err.is_empty() and _list_rules.has("hire") and hire_types(String(p.get("faction", ""))).has(type) \
			and not hire_types_for(String(p.get("id", ""))).has(type):
		return "一覧の決まりで雇えません"
	return err


func _can_hire_type_base(p: Dictionary, type: String) -> String:
	var t: Dictionary = rules["troops"].get(type, {})
	if t.get("special", false):
		return "この兵はここでは雇えません（内政の特別な傭兵）"
	var policy: String = faction(p.get("faction", "")).get("hire_rules", {}).get(type, "standard")
	if policy == "block":
		return "この勢力ではこの兵種を雇えません"
	if policy == "allow" and unit_defs.has(type):
		return ""
	if t.is_empty():
		return "この兵はここでは雇えません（内政の特別な傭兵）"
	var req := String(t.get("requires_skill", ""))
	if req != "" and not (p["skills"] as Array).has(req):
		return "技「%s」が要ります" % skills.get(req, {}).get("name", req)
	return ""


# 兵の補充：type を変えると、今の兵は解散して新しい兵を雇う
func hire_troops(pid: String, type: String) -> String:
	var p: Dictionary = persons[pid]
	if not is_base_visible(p.base):
		return "非公開の拠点にいる部隊は補充できません。"
	var f := faction(String(p["faction"]))
	var err := can_hire_type(p, type)
	if err != "":
		return err
	var current := int(p["troops"]) if type == p["troop"] else 0
	var need := maxi(0, max_troops(p) - current)
	if need == 0:
		return "兵はもう満員です"
	var per := troop_cost(type)
	var can := mini(need, int(f["money"]) / maxi(1, per))
	if can <= 0:
		return "お金が足りません"
	f["money"] = int(f["money"]) - can * per
	var new_type: bool = type != p["troop"]
	p["troop"] = type
	set_troop_count(p, current + can, new_type)
	add_log("%s が %s を %d 人雇った（%d 金）" % [p["name"], troop_name(type), can, can * per])
	return ""


const LIST_RULE_KEYS := ["recruit", "hire"]


# ---------- 一覧の決まり（作品の list_rules の Lua。#1594。絞る・並べるだけで、候補に無い物は足せない） ----------
# 作品の list_rules の検査（誤りなら理由の文、よければ ""）。
static func list_rules_problem(value: Variant) -> String:
	if not value is Dictionary:
		return "list_rules は表（recruit・hire）で書いてください。"
	var host: Variant = null
	for key: Variant in value:
		if not key is String or not LIST_RULE_KEYS.has(key):
			return "list_rules に知らないキー %s があります（recruit・hire だけ）。" % str(key)
		var source: Variant = value[key]
		if not source is String:
			return "list_rules の %s は Lua の本文（文字）で書いてください。" % key
		if source.to_utf8_buffer().size() > StrategyLua.SOURCE_LIMIT:
			return "list_rules の %s の本文の上限は64 KiBです。" % key
		if source.strip_edges().is_empty():
			return "list_rules の %s が空です。" % key
		if host == null:
			host = StrategyLua.new()
		var syntax: String = host.syntax_problem(source)
		if not syntax.is_empty():
			return "list_rules の %s の Lua に文法の誤りがあります：%s" % [key, syntax]
	return ""


func _list_warn(rule: String, kind: String, message: String) -> void:
	var key := rule + "|" + kind
	if list_rule_warnings.has(key):
		return
	list_rule_warnings.append(key)
	push_warning(message)


# 規則を候補にかける（候補は文字の ID の配列）。誤り・nil・配列でない返り値は候補のまま。
func _apply_list_rule(rule: String, candidates: Array, subject: String, context: Dictionary) -> Array:
	if not _list_rules.has(rule) or candidates.is_empty():
		return candidates
	if _lua_host == null:
		_lua_host = StrategyLua.new()
	var info := context.duplicate()
	info["candidates"] = candidates.duplicate()
	list_rule_runs += 1
	var result: Variant = _lua_host.run(self, String(_list_rules[rule]), "list:" + rule, subject, {"list": info})
	if result == null:
		return candidates
	if result is Dictionary and result.has("error"):
		_list_warn(rule, "error", "一覧の決まり %s の Lua が止まったので、今の一覧のままにします：%s" % [rule, str(result["error"])])
		return candidates
	if not result is Array:
		_list_warn(rule, "type", "一覧の決まり %s は配列か nil を返してください。今の一覧のままにします。" % rule)
		return candidates
	var out: Array = []
	var seen := {}
	var dropped := false
	for id: Variant in result:
		if id is String and candidates.has(id) and not seen.has(id):
			seen[id] = true
			out.append(id)
		else:
			dropped = true
	if dropped:
		_list_warn(rule, "dropped", "一覧の決まり %s が候補に無い物か重なりを返したので、捨てました。" % rule)
	return out


func _recruit_candidate_ids(bid: String, fid: String) -> Array:
	var ids: Array = []
	for p: Dictionary in recruit_candidates(bid, fid):
		ids.append(String(p["id"]))
	return ids


# 人材登用の一覧：拠点の在野の人材（persons_in(bid, "")）に recruit の規則をかけたもの。
func recruit_candidates(bid: String, fid: String) -> Array:
	var all: Array = persons_in(bid, "")
	if not _list_rules.has("recruit") or all.is_empty():
		return all
	var ids: Array = []
	for p: Dictionary in all:
		ids.append(String(p["id"]))
	var kept := _apply_list_rule("recruit", ids, bid, {"base": bid, "faction": fid})
	var out: Array = []
	for id: String in kept:
		out.append(persons[id])
	return out


# 兵の補充の一覧：勢力の雇える兵種（hire_types）に hire の規則をかけたもの。
func hire_types_for(pid: String) -> Array[String]:
	var p: Dictionary = persons[pid]
	var types: Array[String] = hire_types(String(p["faction"]))
	if not _list_rules.has("hire") or types.is_empty():
		return types
	var kept := _apply_list_rule("hire", types, pid, {"person": pid, "faction": String(p["faction"])})
	var out: Array[String] = []
	for t: Variant in kept:
		out.append(String(t))
	return out


func recruit(pid: String, fid: String) -> String:
	var p: Dictionary = persons[pid]
	if not is_base_visible(p.base):
		return "非公開の拠点にいる人材は雇えません。"
	if p["faction"] != "":
		return "在野の人材ではありません"
	if bases[p["base"]]["owner"] != fid:
		return "自分の拠点にいる在野の人材だけ雇えます"
	if _list_rules.has("recruit") and not _recruit_candidate_ids(String(p.base), fid).has(pid):
		return "一覧の決まりで登用できません"
	if not garrison_room(p.base):
		return "この拠点の駐留枠に空きがありません。"
	var f := faction(fid)
	if int(f["money"]) < int(p["cost"]):
		return "お金が足りません（%d 金）" % int(p["cost"])
	f["money"] = int(f["money"]) - int(p["cost"])
	p["faction"] = fid
	p["acted"] = true
	add_log("%s が %s に仕えた" % [p["name"], faction_name(fid)])
	return ""


# ---------- 内政（domestic.json のコマンドを読んで動かす） ----------
func domestic_for(target: String) -> Array:
	var out: Array = []
	for c in domestic:
		if String(c.get("target", "person")) == target:
			out.append(c)
	return out


func domestic_cost(c: Dictionary, p: Dictionary) -> int:
	var cost := int(c.get("cost", 0))
	if c.has("price_per_troop") and not p.is_empty():
		cost += max_troops(p) * troop_cost(String(c["price_per_troop"]))
	return cost


# 条件を満たすか（だめなら理由）。p は人材（拠点のコマンドなら空）
func domestic_check(c: Dictionary, p: Dictionary, bid: String, fid: String) -> String:
	if not is_base_visible(bid) or (not p.is_empty() and not is_base_visible(p.get("base", ""))):
		return "非公開の拠点では内政を行えません。"
	if not p.is_empty() and bool(c.get("uses_action", true)) and p["acted"]:
		return "%s はもう行動した" % p["name"]
	if bool(c.get("once_per_turn", false)) and used_once.has("%s|%s" % [c["id"], bid]):
		return "このターンはもう行いました"
	var b: Dictionary = bases[bid]
	for r in c.get("requires", []):
		match String(r["type"]):
			"skill":
				if p.is_empty() or not (p["skills"] as Array).has(r["skill"]):
					return "技「%s」が要ります" % skills.get(r["skill"], {}).get("name", r["skill"])
			"not_skill":
				if not p.is_empty() and (p["skills"] as Array).has(r["skill"]):
					return "もう覚えています"
			"base_tag":
				if not (b["tags"] as Array).has(r["tag"]):
					return "この拠点ではできません（%s が要る）" % _tag_name(String(r["tag"]))
			"not_base_tag":
				if (b["tags"] as Array).has(r["tag"]):
					return "もうあります"
			"min_level":
				if p.is_empty() or int(p["level"]) < int(r["value"]):
					return "レベル %d 以上が要ります" % int(r["value"])
			"season":
				if not (r["is"] as Array).has(season()["id"]):
					return "今の季節ではできません"
			"flag":
				if not (faction(fid).get("flags", {}) as Dictionary).has(r["flag"]):
					return "まだできません"
			"not_flag":
				if (faction(fid).get("flags", {}) as Dictionary).has(r["flag"]):
					return "もう行いました"
	if int(faction(fid)["money"]) < domestic_cost(c, p):
		return "お金が足りません（%d 金）" % domestic_cost(c, p)
	return ""


func run_domestic(cid: String, pid: String, bid: String, fid: String) -> String:
	var c: Dictionary = {}
	for x in domestic:
		if x["id"] == cid:
			c = x
	if c.is_empty():
		return "そのコマンドはありません"
	var p: Dictionary = persons[pid] if pid != "" else {}
	var err := domestic_check(c, p, bid, fid)
	if err != "":
		return err
	var f := faction(fid)
	f["money"] = int(f["money"]) - domestic_cost(c, p)
	var b: Dictionary = bases[bid]
	for e in c.get("effects", []):
		match String(e["op"]):
			"add_skill":
				if not (p["skills"] as Array).has(e["skill"]):
					p["skills"].append(e["skill"])
			"remove_skill":
				p["skills"].erase(e["skill"])
			"set_troops":
				var changed_type: bool = String(e["type"]) != p["troop"]
				p["troop"] = String(e["type"])
				set_troop_count(p, max_troops(p) if String(e["count"]) == "max" else int(e["count"]), changed_type)
			"add_troops":
				set_troop_count(p, clampi(int(p["troops"]) + int(e["value"]), 0, max_troops(p)))
			"add_level":
				p["level"] = int(p["level"]) + int(e["value"])
			"add_base":
				b[e["key"]] = int(b.get(e["key"], 0)) + int(e["value"])
			"add_tag":
				if not (b["tags"] as Array).has(e["tag"]):
					b["tags"].append(e["tag"])
			"add_money":
				f["money"] = int(f["money"]) + int(e["value"])
			"set_flag":
				if not f.has("flags"):
					f["flags"] = {}
				f["flags"][e["flag"]] = true
			"log":
				add_log(String(e["text"]).replace("{person}", String(p.get("name", ""))).replace("{base}", String(b["name"])).replace("{faction}", faction_name(fid)))
			_:
				push_warning("内政の効果 %s はまだありません" % e["op"])
	if not p.is_empty() and bool(c.get("uses_action", true)):
		p["acted"] = true
	if bool(c.get("once_per_turn", false)):
		used_once["%s|%s" % [c["id"], bid]] = true
	return ""


func _tag_name(t: String) -> String:
	return {"school": "学校", "griffin_nest": "グリフォンの巣", "ruins": "古城"}.get(t, t)


# ---------- 出撃と戦闘の結果 ----------
const REINFORCEMENT_BASE_LIMIT := 3
const SORTIE_LIMIT_MAX := 1000


static func valid_sortie_limit(value: Variant) -> bool:
	return _whole_number(value) and value >= 0 and value <= SORTIE_LIMIT_MAX


# 省略と0は、従来どおり部隊数に上限を設けない。
func sortie_limit(reinforcements := false) -> int:
	var field := "reinforcement_origin_limit" if reinforcements else "main_sortie_limit"
	return int(scenario.get(field, 0))


func main_sortie_problem(count: int) -> String:
	var limit := sortie_limit()
	return "本隊は%d部隊まで出撃できます" % limit if limit > 0 and count > limit else ""


# 援軍の部隊数は、攻守ごとに実際の派遣元単位で数える。
func reinforcement_limit_problem(selected: Dictionary) -> String:
	var counts := {}
	var limit := sortie_limit(true)
	for origin: String in selected.values():
		counts[origin] = int(counts.get(origin, 0)) + 1
		if limit > 0 and counts[origin] > limit:
			return "%sの援軍は%d部隊までです" % [bases[origin].name, limit]
	if counts.size() > REINFORCEMENT_BASE_LIMIT:
		return "援軍を出す拠点を減らしてください"
	return ""


# 出撃・再開の判定は、画面と同じ候補を使う。
func reinforcement_origins(attack: Dictionary, side: String) -> Dictionary:
	var eligible := {}
	var options := reinforcement_options(attack, side)
	for id: String in options:
		if options[id].problem.is_empty():
			eligible[id] = options[id].origin
	return eligible


# 戦場へ通じる別拠点の同勢力・同盟の部隊と、参加できない理由を返す。
func reinforcement_options(attack: Dictionary, side: String) -> Dictionary:
	if side not in ["attack", "defend"]:
		return {}
	var is_attacking := side == "attack"
	var faction_id: String = attack.attacker if is_attacking else attack.defender
	if faction_id.is_empty():
		return {}
	var opposing_squads: Array = attack.get("defenders" if is_attacking else "attackers", [])
	var neighbors: Array = roads.get(attack.to, [])
	var options := {}
	for id: String in person_order:
		var person: Dictionary = persons[id]
		var origin: String = person.base
		if origin in [attack.from, attack.to] or not neighbors.has(origin) or not is_base_visible(origin) \
				or String(person.faction).is_empty() or bases[origin].owner != person.faction \
				or faction_relation(faction_id, person.faction) not in ["same", "allied"]:
			continue
		var problem := ""
		if opposing_squads.has(id):
			problem = "相手側の編成に参加済み"
		elif person.acted:
			problem = "行動済み"
		elif is_attacking and not can_target_faction(person.faction, attack.defender):
			var relation := faction_relation(person.faction, attack.defender)
			if relation == "allied":
				problem = "攻撃先と同盟中"
			elif relation == "truce" or truce_months_remaining(person.faction, attack.defender) > 0:
				problem = "攻撃先と停戦中"
			else:
				problem = "攻撃先へ出撃できません"
		options[id] = {"origin": origin, "problem": problem}
	return options


# 選び直しは自軍の援軍だけを差し替える。出撃の種と相手側の編成を保持する。
func with_reinforcements(attack: Dictionary, side: String, selected: Array) -> Dictionary:
	if side not in ["attack", "defend"]:
		return {}
	var candidates := reinforcement_origins(attack, side)
	var added := {}
	for id: Variant in selected:
		if not id is String or not candidates.has(id) or added.has(id):
			return {}
		added[id] = candidates[id]
	if not reinforcement_limit_problem(added).is_empty():
		return {}
	var result := attack.duplicate(true)
	var slots := "attackers" if side == "attack" else "defenders"
	var previous: Dictionary = result.get("reinforcements", {})
	var main: Array = []
	for id: String in result[slots]:
		if previous.has(id):
			previous.erase(id)
		else:
			main.append(id)
	result[slots] = main + selected
	previous.merge(added)
	if previous.is_empty():
		result.erase("reinforcements")
	else:
		result.reinforcements = previous
	return result


func can_attack(ids: Array, to: String) -> String:
	if ids.is_empty():
		return "出撃する人材を選んでください"
	var problem := _person_order_problem(ids)
	if not problem.is_empty():
		return problem
	if person_turn and player_faction().is_empty():
		return "在野の間は出撃できません。"
	problem = main_sortie_problem(ids.size())
	if not problem.is_empty():
		return problem
	var from := String(persons[ids[0]]["base"])
	if not is_base_visible(from) or not is_base_visible(to):
		return "公開されていない拠点へは進めません"
	var fid := String(persons[ids[0]]["faction"])
	for id in ids:
		var p: Dictionary = persons[id]
		if p["acted"]:
			return "%s はもう行動した" % p["name"]
		if p["base"] != from:
			return "同じ拠点の人材だけ選べます"
	if not (roads[from] as Array).has(to):
		return "道でつながっていません"
	if bases[to]["owner"] == fid:
		return "自分の拠点です（移動を使ってください）"
	if not can_target_faction(fid, bases[to].owner):
		var months := truce_months_remaining(fid, bases[to].owner)
		if months > 0:
			return "期限付き停戦中のため、この勢力にはあと%dか月出撃できません" % months
		return "同盟・停戦中の拠点には出撃できません"
	return ""


# 出撃の中身。defenders が空なら、戦わずに取れる
func make_attack(ids: Array, to: String) -> Dictionary:
	var from := String(persons[ids[0]]["base"])
	var att := String(persons[ids[0]]["faction"])
	var def_f := String(bases[to]["owner"])
	var defenders: Array = []
	for p in persons_in(to, def_f):
		if def_f != "":
			defenders.append(p["id"])
	return {"from": from, "to": to, "attacker": att, "defender": def_f, "attackers": ids.duplicate(), "defenders": defenders,
		"seed": rng.randi()}


# 画面を出さない簡単な戦い（CPU 同士）。結果の形は戦闘画面のものと同じ
func quick_battle(a: Dictionary) -> Dictionary:
	var ap := power_of(a["attackers"].map(func(id): return persons[id]))
	var dp := power_of(a["defenders"].map(func(id): return persons[id])) * defend_bonus(String(a["to"]))
	var r := ap / maxf(0.01, ap + dp)
	var p_win := r * r / maxf(0.0001, r * r + (1.0 - r) * (1.0 - r))
	var attack_wins := rng.randf() < p_win
	var res := {"winner": "attack" if attack_wins else "defend", "survivors": {}}
	var wl := (dp if attack_wins else ap) / maxf(0.01, ap if attack_wins else dp)
	for side in ["attackers", "defenders"]:
		var won: bool = (side == "attackers") == attack_wins
		for id in a[side]:
			var p: Dictionary = persons[id]
			var loss := clampf(wl * (0.35 + 0.3 * rng.randf()), 0.05, 0.9) if won else clampf(0.55 + 0.35 * rng.randf(), 0.0, 1.0)
			var left := int(round(float(p["troops"]) * (1.0 - loss)))
			var leader_ok := won or rng.randf() > 0.25
			# 簡易戦闘では従来どおり、隊長が倒れた部隊の兵は散る。
			res["survivors"][id] = {"leader": leader_ok, "troops": left if leader_ok else 0}
	return res


# 戦闘の結果を戦略に戻す
func apply_battle(a: Dictionary, res: Dictionary) -> void:
	var to := String(a["to"])
	var from := String(a["from"])
	var attack_wins := String(res["winner"]) == "attack"
	var timed_out := bool(res.get("timeout", false))
	var surv: Dictionary = res.get("survivors", {})
	var waiting: Array = res.get("undeployed_reserves", [])
	var reinforcements: Dictionary = a.get("reinforcements", {})
	# 実戦の成長の戦果（成長が有効な作品で戦闘を回したときだけある）。あれば勝利分も戦闘側で入っている。
	var grown: Variant = res.get("growth") if growth_enabled() else null
	var battle_growth: Dictionary = grown if grown is Dictionary else {}
	for id in a["attackers"] + a["defenders"]:
		var p: Dictionary = persons[id]
		if surv.has(id):
			# 簡易戦闘・実戦とも、減った兵は後ろ（新しい兵）から消す。
			set_troop_count(p, int(surv[id]["troops"]))
			if battle_growth.has(id):
				_apply_battle_growth(p, battle_growth[id])
			# 実戦で戻った兵数は、本人の生存や占領・経験値の扱いと別に残す。
			if surv[id].get("withdrawn", false) or not bool(surv[id]["leader"]):
				p["fled"] = true
		_apply_skill_change(p, res.get("skill_changes", {}).get(id))
		_apply_lasting_awakening(p, surv.get(id, {}), res.get("awakenings", {}).get(id, {}))
	_apply_summon_forever(res.get("summon_forever"))
	for id in a["attackers"] + reinforcements.keys().filter(func(id): return id in a["defenders"]):
		if id not in waiting:
			persons[id]["acted"] = true
	var tname := String(bases[to]["name"])
	if attack_wins:
		var old := String(bases[to]["owner"])
		bases[to]["owner"] = a["attacker"]
		for id in a["attackers"]:
			var p: Dictionary = persons[id]
			if id not in waiting and not p.get("fled", false):
				if not reinforcements.has(id):
					p["base"] = to
				if not grown is Dictionary:
					_gain_exp(p)
		for id in a["defenders"]:
			if not reinforcements.has(id):
				_retreat(persons[id], to)
		# 拠点に残っていた魔物（中立）は消える
		if old != "" and bool(faction(old).get("neutral", false)):
			for p in persons_in(to, old):
				p["base"] = ""
				set_troop_count(p, 0)
		add_log("%s が %s を攻め落とした" % [faction_name(a["attacker"]), tname])
		_check_fall(old)
	else:
		for id in a["defenders"]:
			if id not in waiting and not persons[id].get("fled", false) and not grown is Dictionary:
				_gain_exp(persons[id])
		if timed_out and bool(res.get("mutual", false)):
			# 相打ち（#1791）：扱いは時間切れと同じ（守り側の勝ち）。記録の文言だけ分ける。
			add_log("%s は %s で守り側と相打ちになり、拠点を取れなかった" % [faction_name(a["attacker"]), tname])
		elif timed_out:
			add_log("%s は時間切れで %s から引き上げた" % [faction_name(a["attacker"]), tname])
		else:
			add_log("%s は %s の守りを破れなかった" % [faction_name(a["attacker"]), tname])
	for id in a["attackers"] + a["defenders"]:
		var person: Dictionary = persons[id]
		if reinforcements.has(id) and id not in waiting:
			_return_reinforcement(person, reinforcements[id])
		person.erase("fled")
	if growth_enabled():
		_apply_class_changes(a["attackers"] + a["defenders"], res)
	_check_end()


# 章で出撃元の持ち主が変わっても、援軍は相手の拠点に所属したままにならない。
func _return_reinforcement(person: Dictionary, origin: String) -> void:
	var fid: String = person.faction
	if fid.is_empty() or not bases.has(origin):
		return
	var current: String = person.base
	if is_base_visible(current) and bases[current].owner == fid:
		return
	if is_base_visible(origin) and bases[origin].owner == fid:
		person.base = origin
		return
	_retreat(person, origin)


func _gain_exp(p: Dictionary) -> void:
	if growth_enabled():
		_gain_growth_exp(p)
		return
	# 作品に growth が無いときは従来どおり（勝利で exp_per_win、exp_per_level たまると Lv+1）。
	p["exp"] = int(p["exp"]) + int(rules.get("exp_per_win", 1))
	if int(p["exp"]) >= int(rules.get("exp_per_level", 3)):
		p["exp"] = 0
		p["level"] = int(p["level"]) + 1
		add_log("%s のレベルが %d になった" % [p["name"], p["level"]])


# 成長の新方式（作品に growth があるとき）：勝った部隊の隊長と生き残った兵に exp_win を足す。
#   必要量は growth.gd の式（round(exp × exp_mul^(L−1))）。届いたら何段でも上がり、上限で止まる。
#   段階1では戦闘中の経験値はまだ無いので、勝利の分だけを戦略で足す（実戦の分は段階2で戦闘側へ移す）。
func _gain_growth_exp(p: Dictionary) -> void:
	var g := growth_rules()
	var amount := float(g.exp_win)
	var leader_def: Dictionary = unit_defs.get(String(p.get("leader", "")), {})
	var lead := Growth.add_exp(int(p["level"]), float(p.get("exp", 0)), amount, leader_def, g)
	p["exp"] = lead.exp
	if int(lead.level) > int(p["level"]):
		p["level"] = int(lead.level)
		add_log("%s のレベルが %d になった" % [p["name"], p["level"]])
	sync_troop_ranks(p)
	for row: Array in p["troop_ranks"]:
		# 転職した兵は、その兵の兵種の必要量・上限で数える。
		var troop_def: Dictionary = unit_defs.get(Growth.rank_troop(row, String(p.get("troop", ""))), {})
		var next := Growth.add_exp(int(row[0]), float(row[1]), amount, troop_def, g)
		row[0] = int(next.level)
		row[1] = next.exp


# 実戦の成長の戦果で人材を書き換える：隊長のレベル・経験値と、生き残った兵の troop_ranks（倒れた兵は抜けている）。
#   兵の並びの長さは戦果の兵数（set_troop_count 済みの troops）と同じはず。違えば troops に合わせてそろえる。
func _apply_battle_growth(p: Dictionary, row: Variant) -> void:
	if not row is Dictionary:
		return
	var leader_def: Dictionary = unit_defs.get(String(p.get("leader", "")), {})
	var level := clampi(int(row.get("level", p.get("level", 1))), 1, Growth.level_cap(leader_def, growth_rules()))
	if level > int(p["level"]):
		add_log("%s のレベルが %d になった" % [p["name"], level])
	p["level"] = level
	p["exp"] = Growth.clean_exp(row.get("exp", 0))
	var ranks: Variant = row.get("troop_ranks")
	if ranks is Array:
		p["troop_ranks"] = _normalized_ranks(p, ranks)
	# can_change（転職できる兵種）は戦闘の結果に残すだけで、人材には保存しない。
	# 隊長の転職は今のレベルと兵種の change から求め直す（class_change_options）。


# ---- 転職（成長③ #1361） ----

# 戦闘の後の転職：兵は条件に届いた者が自動で先頭の転職先へ（さらに先があれば続けて）。
#   プレイヤー以外の勢力（CPU）の隊長は先頭の転職先へ自動で。プレイヤーの勢力の隊長は戦果の画面で選ぶ。
#   戦果の画面に出すため、res に troop_changes（人材ID → [[元の兵種, 新しい兵種, 人数], ...]）と
#   class_changes（人材ID → [元の兵種, 新しい兵種]）を書く。
func _apply_class_changes(ids: Array, res: Dictionary) -> void:
	var pf := player_faction()
	for id: String in ids:
		if not persons.has(id):
			continue
		var p: Dictionary = persons[id]
		var moved := auto_change_troops(p)
		if not moved.is_empty():
			res.get_or_add("troop_changes", {})[id] = moved
		if pf.is_empty() or String(p.get("faction", "")) != pf:
			var options := class_change_options(id)
			if not options.is_empty():
				var old := String(p.leader)
				change_person_class(id, String(options[0]))
				res.get_or_add("class_changes", {})[id] = [old, String(p.leader)]


# 兵の自動転職。今の兵種の change に届いた兵を先頭の転職先へ移す。戻り値：[[元の兵種, 新しい兵種, 人数], ...]（起きた順）。
func auto_change_troops(p: Dictionary) -> Array:
	if not growth_enabled() or int(p.get("troops", 0)) <= 0:
		return []
	sync_troop_ranks(p)
	var base := String(p.get("troop", ""))
	var moved: Array = []
	var ranks: Array = p["troop_ranks"]
	for i in ranks.size():
		var from := Growth.rank_troop(ranks[i], base)
		var to := Growth.auto_change_unit(from, int(ranks[i][0]), unit_defs)
		if to == from:
			continue
		ranks[i] = Growth.with_rank_troop(ranks[i], to, base)
		var found := false
		for entry: Array in moved:
			if entry[0] == from and entry[1] == to:
				entry[2] = int(entry[2]) + 1
				found = true
		if not found:
			moved.append([from, to, 1])
	sync_troop_ranks(p)
	for entry: Array in moved:
		add_log("%s の%s%d人が%sになった" % [p["name"], troop_name(entry[0]), entry[2], troop_name(entry[1])])
	return moved


# 隊長が今転職できる兵種ID の一覧（今のレベルと今の兵種の change から求める。兵種の表に無い先は省く）。
func class_change_options(pid: String) -> Array:
	if not growth_enabled() or not persons.has(pid):
		return []
	var p: Dictionary = persons[pid]
	var def: Variant = unit_defs.get(String(p.get("leader", "")))
	if not def is Dictionary:
		return []
	return Growth.change_targets(def, int(p.get("level", 1)), unit_defs)


# 隊長を転職させる。person.leader を新しい兵種にするだけ（レベル・経験値・battle_bonuses・装備・battle_skill はそのまま）。
#   能力は毎回「今の兵種＋レベル分＋伸ばした分」で求めるので、伸ばした分はそのまま引き継がれる。
#   戻り値：誤りの文（転職できたら空）。
func change_person_class(pid: String, unit: String) -> String:
	if not class_change_options(pid).has(unit):
		return "その兵種には転職できません"
	var p: Dictionary = persons[pid]
	var old := String(p.leader)
	p.leader = unit
	add_log("%s が%sから%sに転職した" % [p["name"], troop_name(old), troop_name(unit)])
	return ""


# 作品が成長の新方式（growth）を使うか。作品（シナリオ）に "growth" の表があるときだけ新方式。
func growth_enabled() -> bool:
	return scenario.get("growth") is Dictionary


# 成長の決まり：既定値 ← rules.json の growth ← 作品の growth の順に重ねる。
func growth_rules() -> Dictionary:
	var shared := Growth.rules_with(rules.get("growth", {}))
	return Growth.rules_with(scenario.get("growth", {}), shared)


# 人材が連れている兵種の定義（無ければ空）。
func _troop_def(p: Dictionary) -> Dictionary:
	return unit_defs.get(String(p.get("troop", "")), {})


# 人材の兵が持てるレベルの上限。
func troop_level_max(p: Dictionary) -> int:
	return Growth.level_cap(_troop_def(p), growth_rules())


# troop_ranks を兵の人数（troops）と同じ長さにそろえる。足りない分は [1, 0]、余る分は後ろから切る。
func sync_troop_ranks(p: Dictionary) -> void:
	p["troop_ranks"] = _normalized_ranks(p, p.get("troop_ranks"))


# 人材の troop_ranks をそろえた形（4つ目の兵種は作品の兵種の表で確かめ、無い兵種・人材の troop と同じなら外す）。
func _normalized_ranks(p: Dictionary, ranks: Variant) -> Array:
	return Growth.normalize_ranks(ranks, int(p.get("troops", 0)), troop_level_max(p), unit_defs,
		String(p.get("troop", "")), growth_rules())


# 兵の人数を変え、troop_ranks も合わせる。増えた分は後ろに [new_troop_level, 0]、減る分は後ろから消す。
# new_type が true（兵種が変わった）なら、今までの兵のレベルは捨てて全員を新しく雇った扱いにする。
func set_troop_count(p: Dictionary, count: int, new_type := false) -> void:
	var cap := troop_level_max(p)
	var ranks: Array = [] if new_type else _normalized_ranks(p, p.get("troop_ranks"))
	var fill := clampi(int(growth_rules().new_troop_level), 1, cap)
	p["troops"] = maxi(0, count)
	p["troop_ranks"] = Growth.resize_ranks(ranks, int(p["troops"]), fill)


# ずっと残る技の変更（BATTLE-SUMMON-SKILLS §5.3、段階 S6）：戦闘の後の形を人材の battle_skill・battle_passives へ書く。
#   倒れた人材にも反映する（§15-3）。作品に無い技は捨てる。変身（覚醒）はこの後に当てるので、そちらの技が残る。
func _apply_skill_change(person: Dictionary, change: Variant) -> void:
	if not change is Dictionary:
		return
	var skills: Dictionary = scenario.get("battle_skills", {})
	var skill: Variant = change.get("battle_skill")
	if skill is String and (String(skill).is_empty() or skills.has(skill)):
		if String(skill).is_empty():
			person.erase("battle_skill")
		else:
			person.battle_skill = skill
			CombatSkill.person_forget_skill(person, skill)   # 1つ目にした技は、ほかの技（#1112）から外す
	if change.get("battle_passives") is Array:
		var passives := CombatSkill.clean_person_passives(change.battle_passives, skills)
		if passives.is_empty():
			person.erase("battle_passives")
		else:
			person.battle_passives = passives


# 戦果の forever の数え（{"persons": {人材ID: 表}, "factions": {勢力ID: 表}, "field": 表}）を足す。知らない人材・勢力は捨てる。
func _apply_summon_forever(value: Variant) -> void:
	if not value is Dictionary:
		return
	var people: Variant = value.get("persons", {})
	if people is Dictionary:
		for id: Variant in people:
			if id is String and persons.has(id):
				_set_summon_forever(persons[id], SummonForever.added(persons[id].get("summon_forever"), people[id], "person"))
	var sides: Variant = value.get("factions", {})
	if sides is Dictionary:
		for id: Variant in sides:
			var f: Dictionary = faction(String(id)) if id is String else {}
			if not f.is_empty():
				_set_summon_forever(f, SummonForever.added(f.get("summon_forever"), sides[id], "faction"))
	if value.has("field"):
		summon_forever = SummonForever.added(summon_forever, value.field, "field")


func _clean_summon_forever(holder: Dictionary, owner: String) -> void:
	if holder.has("summon_forever"):
		_set_summon_forever(holder, SummonForever.clean(holder.summon_forever, owner))


func _set_summon_forever(holder: Dictionary, value: Dictionary) -> void:
	if value.is_empty():
		holder.erase("summon_forever")
	else:
		holder["summon_forever"] = value


# 人材の battle_passives を、作品にある常に効く技だけにそろえる（古い保存・作品の技が消えた保存も読む）。捨てた技は警告。
func _clean_person_passives(person: Dictionary) -> void:
	if not person.has("battle_passives"):
		return
	var dropped: Array = []
	var passives := CombatSkill.clean_person_passives(person.battle_passives, scenario.get("battle_skills", {}), dropped)
	if not dropped.is_empty():
		push_warning("人材「%s」の常に効く技のうち、作品に無い技を外しました：%s" % [person.get("name", person.get("id", "")), ", ".join(dropped)])
	if passives.is_empty():
		person.erase("battle_passives")
	else:
		person.battle_passives = passives


# 人材のほかの攻撃の技 battle_extra_skills（#1112）も同じように、作品にある入れられる技だけにそろえる。捨てた技は警告。
func _clean_person_extra_skills(person: Dictionary) -> void:
	if not person.has("battle_extra_skills"):
		return
	var dropped: Array = []
	var extras := CombatSkill.clean_person_extra_skills(person.battle_extra_skills, scenario.get("battle_skills", {}),
		String(person.get("battle_skill", "")), dropped)
	if not dropped.is_empty():
		push_warning("人材「%s」のほかの攻撃の技のうち、使えない技を外しました：%s" % [person.get("name", person.get("id", "")), ", ".join(dropped)])
	if extras.is_empty():
		person.erase("battle_extra_skills")
	else:
		person.battle_extra_skills = extras


# 戦果に残った本人の兵種と戦闘技を更新する。
func _apply_lasting_awakening(person: Dictionary, survival: Dictionary, form: Variant) -> void:
	if not survival.get("leader", false) or not form is Dictionary:
		return
	var unit: Variant = form.get("unit")
	var skill: Variant = form.get("skill")
	if not unit is String or not unit_defs.has(unit) or not skill is String:
		return
	if not skill.is_empty() and not scenario.get("battle_skills", {}).has(skill):
		return
	_set_person_combat_form(person, unit, skill)


static func _set_person_combat_form(person: Dictionary, unit: String, skill: String) -> void:
	person.leader = unit
	if skill.is_empty():
		person.erase("battle_skill")
	else:
		person.battle_skill = skill
		CombatSkill.person_forget_skill(person, skill)   # 1つ目にした技は、ほかの技（#1112）から外す


# 手動退却と、敗北時の移動で同じ行き先を使う。
func retreat_destinations(from: String, fid: String) -> Array[String]:
	var destinations: Array[String] = []
	# 退却専用の道を台本に書いた順に優先する。
	for link: Array in _retreat_routes:
		var to: String = link[1]
		if link[0] == from and is_base_visible(to) and bases[to]["owner"] == fid:
			destinations.append(to)
	for nb in roads.get(from, []):
		if is_base_visible(nb) and bases[nb]["owner"] == fid:
			destinations.append(nb)
	return destinations


# 負けた人材は、道でつながった自領へ逃げる。なければその場で在野になる。
func _retreat(p: Dictionary, from: String) -> void:
	var fid := String(p["faction"])
	if bool(faction(fid).get("neutral", false)):
		return
	var destinations := retreat_destinations(from, fid)
	for id: String in destinations:
		if garrison_room(id):
			p["base"] = id
			return
	if not destinations.is_empty():
		p["base"] = destinations[0]
		return
	p["faction"] = ""
	p.erase("mercenary_contract")
	p["base"] = from
	p["cost"] = 100 + 30 * int(p["level"])


func _check_fall(fid: String) -> void:
	if fid == "" or bool(faction(fid).get("neutral", false)):
		return
	if faction_bases(fid).is_empty():
		faction(fid)["alive"] = false
		for p in faction_persons(fid):
			p["faction"] = ""
			p.erase("mercenary_contract")
			p["cost"] = 100 + 30 * int(p["level"])
		add_log("%s は滅んだ" % faction_name(fid))


func _check_end() -> void:
	if not player_person_id.is_empty():
		if not player_person().get("alive", true):
			game_over = "lose"
		return
	var pf := player_faction()
	if pf != "" and not faction(pf)["alive"]:
		game_over = "lose"
		return
	for f in factions:
		if f["id"] != pf and f["alive"] and not bool(f.get("neutral", false)) \
				and faction_relation(pf, f.id) != "allied":
			return
	game_over = "win"


func _names(ids: Array) -> String:
	return "・".join(ids.map(func(id): return persons[id]["name"]))


# 自分から出撃できなくても、相手から攻められる境目では守備を残す。
func _is_front_against(first: String, second: String) -> bool:
	return can_target_faction(first, second) or (not second.is_empty() and can_target_faction(second, first))


# ---------- CPU の考え（1回呼ぶごとに1つの行動を返す。なければ {"type":"end"}） ----------
func cpu_next(fid: String) -> Dictionary:
	var f := faction(fid)
	if not bool(f.get("alive", false)):
		return {"type": "end"}
	var mine := faction_bases(fid)
	# 1) 在野の人材を雇う
	for bid in mine:
		if not garrison_room(bid):
			continue
		for p in recruit_candidates(bid, fid):
			if p.id == player_person_id:
				continue
			if int(f["money"]) >= int(p["cost"]) + 100:
				return {"type": "recruit", "person": p["id"]}
	# 2) 兵の補充（お金が残る分だけ）
	for p in faction_persons(fid):
		if p.id == player_person_id or not is_base_visible(p["base"]):
			continue
		if not f.get("hire_rules", {}).is_empty():
			if int(p.troops) >= max_troops(p) or used_once.has("cpuhire|" + String(p.id)):
				continue
			var candidates: Array = [p.troop, "soldier"]
			# 一覧の決まりは、ほかの条件を通った兵種が出たときに人材ごとに1回だけ動かす（can_hire_type と同じ結果）
			var allowed: Array[String] = []
			var allowed_known := false
			for unit: String in candidates + hire_types(fid):
				if int(f.money) < troop_cost(unit) or not _can_hire_type_base(p, unit).is_empty():
					continue
				if _list_rules.has("hire") and hire_types(fid).has(unit):
					if not allowed_known:
						allowed = hire_types_for(String(p.id))
						allowed_known = true
					if not allowed.has(unit):
						continue
				return {"type": "hire", "person": p.id, "troop": unit}
			continue
		if int(p["troops"]) < max_troops(p) and int(f["money"]) >= troop_cost(String(p["troop"])) * 2 and not used_once.has("cpuhire|" + String(p["id"])):
			var type := String(p["troop"])
			if _can_hire_type_base(p, type) != "":
				type = "soldier"
			# 一覧の決まり（hire）は候補を絞るだけ：選んだ兵種が外れたときだけ、今の兵種→soldier の順で残る最初のものにする
			if _list_rules.has("hire"):
				var allowed: Array[String] = hire_types_for(String(p["id"]))
				if not allowed.has(type):
					type = ""
					for unit: String in [String(p["troop"]), "soldier"]:
						if allowed.has(unit) and _can_hire_type_base(p, unit).is_empty():
							type = unit
							break
					if type.is_empty():
						continue
			return {"type": "hire", "person": p["id"], "troop": type}
	# 3) 攻める：となりの敵・空き地のうち、勝てそうなところ
	var best := {}
	var best_score := 0.0
	for bid in mine:
		var ready: Array = []
		for p in persons_in(bid, fid):
			if p.id != player_person_id and not p["acted"] and int(p["troops"]) >= 3:
				ready.append(p)
		if ready.is_empty():
			continue
		# 前線なら1人は残す
		var front := false
		for nb in roads[bid]:
			if _is_front_against(fid, bases[nb].owner) and bases[nb].owner != "" and not bool(faction(String(bases[nb].owner)).get("neutral", false)):
				front = true
		ready.sort_custom(func(a, b): return person_power(a) > person_power(b))
		if front and ready.size() == persons_in(bid, fid).size() and ready.size() > 1:
			ready.pop_back()
		var limit := sortie_limit()
		if limit > 0 and ready.size() > limit:
			ready.resize(limit)
		var ap := power_of(ready)
		for nb in roads[bid]:
			if not can_target_faction(fid, bases[nb].owner):
				continue
			var dl: Array = persons_in(nb, bases[nb]["owner"]) if bases[nb]["owner"] != "" else []
			var dp := power_of(dl) * defend_bonus(nb)
			var ratio := ap / maxf(0.5, dp)
			if ratio < 1.3:
				continue
			var score := ratio + float(bases[nb]["income"]) / 100.0 + (3.0 if bases[nb]["owner"] == player_faction() else 0.0)
			if score > best_score:
				best_score = score
				best = {"type": "attack", "persons": ready.map(func(p): return p["id"]), "to": nb}
	if not best.is_empty():
		return best
	# 4) 開発（お金が余っていれば）
	for bid in mine:
		for c in domestic_for("base"):
			if c["id"] == "develop" and int(f["money"]) > 900 and domestic_check(c, {}, bid, fid) == "":
				return {"type": "domestic", "command": c["id"], "base": bid}
	# 5) 後ろの拠点にいる人材を、前線へ送る
	for bid in mine:
		var front := false
		for nb in roads[bid]:
			if _is_front_against(fid, bases[nb].owner):
				front = true
		if front:
			continue
		for p in persons_in(bid, fid):
			if p.id == player_person_id or p["acted"]:
				continue
			for nb in roads[bid]:
				if bases[nb]["owner"] == fid and garrison_room(nb):
					return {"type": "move", "persons": [p["id"]], "to": nb}
	return {"type": "end"}


# CPU の行動を実行する（出撃は呼び出し側が戦闘を解決してから apply_battle する）
func cpu_exec(fid: String, act: Dictionary) -> String:
	match String(act["type"]):
		"recruit":
			return recruit(String(act["person"]), fid)
		"hire":
			var err := hire_troops(String(act["person"]), String(act["troop"]))
			if err != "":
				used_once["cpuhire|" + String(act["person"])] = true   # このターンは二度と選ばない
			return err
		"move":
			var e2 := move(act["persons"], String(act["to"]))
			if e2 != "":
				for id in act["persons"]:
					persons[id]["acted"] = true
			return e2
		"domestic":
			return run_domestic(String(act["command"]), "", String(act["base"]), fid)
	return ""
