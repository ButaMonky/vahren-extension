# 章が変更した拠点の収入を保存し、現在の所有者の手番に反映する。
extends "res://tests/check_chapter_economy.gd"

const WORK := "res://data/strategy/bridge_repair.json"


func _run() -> void:
	var doc: Dictionary = Loader.load_json(WORK)
	var core = Strategy.make_core(doc)
	core.new_game(945)
	var old_income: int = core.bases.port.income
	var funds: int = core.faction("ferrymen").money
	var effect := 'set_base_income("port", 90)\nadd_base_income("port", 35)\nset_base_income("depot", -15)'
	_check(_event(core, effect) and core.bases.port.income == 125 and core.bases.depot.income == -15,
		"台本の指定順に収入を設定・加算し、支出も設定できる")
	_check(core.faction("ferrymen").money == funds and core.income_of("ferrymen") == 110,
		"次の手番からの見込みが変わり、現在の残高は変わらない")
	var facts := Flow.world_facts(core.bases.values(), [], {})
	var condition: Variant = Flow.evaluate_condition('return base_income("port") == 125 and base_income("depot") == -15 and base_income("missing") == nil', {"world": facts})
	_check(condition is bool and condition, "Lua条件から収入を読み、存在しない拠点は nil になる")
	_check(not _event(core, 'set_base_income("port", 4)\nadd_base_income("missing", 1)')
		and core.bases.port.income == 125, "不正な拠点を含めた変更は全件取り消す")
	_check(not _event(core, 'set_base_income("depot", 1.25)') and core.bases.depot.income == -15,
		"小数の支出設定は反映しない")
	_check(not _event(core, 'set_base_income("port", 1000000000)\nadd_base_income("port", 1)')
		and core.bases.port.income == 125, "上限を超える変更は途中も含めて反映しない")
	_check(doc.bases[0].income == old_income, "作品の初期値はそのまま")
	var reopened = Strategy.make_core(doc)
	_check(reopened.from_dict(JSON.parse_string(JSON.stringify(core.to_dict()))).is_empty()
		and reopened.bases.port.income == 125 and reopened.bases.depot.income == -15,
		"戦略のセーブを開いても変更した収入を維持する")
	_check(_event(reopened, 'transfer_base("depot", "ferrymen", "coast")')
		and reopened.income_of("ferrymen") == 125 and reopened.income_of("coast") == 110 - 15,
		"維持費は領有が変わると新しい所有者の月収に入る")
	var owner: String = reopened.current_faction()
	var balance: int = reopened.faction(owner).money
	while true:
		reopened.end_faction_turn()
		if reopened.current_faction() == owner:
			break
	_check(reopened.faction(owner).money == balance + reopened.income_of(owner),
		"次に所有者の手番が始まると変更後の収入が一度だけ入る")
	print("章の拠点収入 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
