# 駐留上限、章での変更、通常移動と戦後帰還を確認する。
extends "res://tests/check_chapter_economy.gd"

const WORK := "res://data/strategy/rebuilt_pass.json"


func _run() -> void:
	var doc: Dictionary = Loader.load_json(WORK)
	var depot: Dictionary = doc.bases[2]
	depot.garrison_capacity = 1
	var core = Strategy.make_core(doc)
	core.new_game(946)
	var funds: int = core.faction("ferrymen").money
	_check(not core.move(["mio", "ren"], "depot").is_empty()
		and core.persons.mio.base == "port" and core.persons.ren.base == "port",
		"空き1枠に2部隊を移動させると全員が元の拠点に残る")
	_check(core.move(["mio"], "depot").is_empty() and core.persons.mio.base == "depot"
		and not core.can_move(["ren"], "depot").is_empty(), "空きに入ると次の移動を拒む")
	_check(_event(core, 'set_garrison_capacity("depot", 2)') and core.can_move(["ren"], "depot").is_empty(),
		"台本で駐留枠を増やすと次の部隊が移動できる")
	var resumed = Strategy.make_core(doc)
	_check(resumed.from_dict(JSON.parse_string(JSON.stringify(core.to_dict()))).is_empty()
		and resumed.bases.depot.get("garrison_capacity") == 2 and resumed.move(["ren"], "depot").is_empty(),
		"上限と駐留部隊を保存から開いて移動する")
	var world := Flow.world_facts(resumed.bases.values(), resumed.persons.values(), {})
	var result: Variant = Flow.evaluate_condition('return garrison_capacity("depot") == 2 and garrison_count("depot") == 2 and garrison_capacity("port") == 0 and garrison_capacity("missing") == nil', {"world": world})
	_check(result is bool and result, "上限、使用枠、無制限、未登録を条件Luaで区別する")
	_check(_event(resumed, 'set_garrison_capacity("depot", 1)')
		and resumed.persons.mio.base == "depot" and resumed.persons.ren.base == "depot",
		"上限を下げてもすでに駐留する2部隊を追い出さない")
	_check(not _event(resumed, 'set_garrison_capacity("depot", 4)\nset_garrison_capacity("missing", 1)')
		and resumed.bases.depot.get("garrison_capacity") == 1, "後続の不正な変更で枠の更新を取り消す")
	var free: Dictionary = resumed.persons.toki
	free.base = "depot"
	free.faction = ""
	free.cost = 0
	_check(not resumed.recruit("toki", "ferrymen").is_empty() and free.faction == ""
		and resumed.faction("ferrymen").money == funds, "満員の拠点では在野を登用できず残高も変わらない")
	_check(_event(resumed, 'set_garrison_capacity("depot", 0)')
		and resumed.recruit("toki", "ferrymen").is_empty(), "無制限へ戻すと登用できる")
	_check_forced_arrivals(doc)
	_check_contract_admission(doc)
	print("章の駐留上限 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))

# 戦後に空きがあれば使い、空きがないときも生存した部隊を帰す。
func _check_forced_arrivals(doc: Dictionary) -> void:
	var draft := doc.duplicate(true)
	draft.retreat_routes = [["pass", "depot"], ["pass", "port"]]
	var core = Strategy.make_core(draft)
	core.new_game(946)
	core.move(["mio"], "depot")
	var survivor := {"id": "test_survivor", "faction": "ferrymen", "base": "pass"}
	core._retreat(survivor, "pass")
	_check(survivor.base == "port", "退却専用路の先が満員なら空いている拠点へ戻る")
	core.bases.port.garrison_capacity = 1
	survivor.base = "pass"
	core._retreat(survivor, "pass")
	_check(survivor.base == "depot" and survivor.faction == "ferrymen",
		"退却先に空きがなければ、上限を超えても優先する退却専用路へ帰る")
	var capture = Strategy.make_core(draft)
	capture.new_game(946)
	capture.bases.pass.garrison_capacity = 1
	var attack: Dictionary = capture.make_attack(["mio", "ren"], "pass")
	capture.apply_battle(attack, {"winner": "attack", "survivors": {}})
	_check(capture.bases.pass.owner == "ferrymen" and capture.garrison_count("pass") == 2,
		"占領では出撃した生存部隊を取り残さず、上限超過したまま結果を受け入れる")


func _check_contract_admission(doc: Dictionary) -> void:
	var draft := doc.duplicate(true)
	for id in ["free_a", "free_b"]:
		draft.persons.append(draft.persons[0].merged({"id": id, "faction": "", "base": "depot", "troops": 0}, true))
	var core = Strategy.make_core(draft)
	core.new_game(946)
	var contracts := 'set_mercenary_contract("free_a", "ferrymen", 1)\nset_mercenary_contract("free_b", "ferrymen", 2)'
	_check(not _event(core, contracts) and core.garrison_count("depot") == 0,
		"空き1枠に傭兵2部隊を同時に契約すると全件取り消す")
	_check(_event(core, 'set_garrison_capacity("depot", 2)\n' + contracts) and core.garrison_count("depot") == 2,
		"同じ場面で増枠すると兵数ゼロの隊もそれぞれ1枠で受け入れる")
	_check(_event(core, 'set_mercenary_contract("free_a", "ferrymen", 3)') and core.garrison_count("depot") == 2,
		"すでにいる傭兵の更新は満員でも可能")
