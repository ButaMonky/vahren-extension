# 勢力を選んでから作品を選ぶときの対応と、既存の見本の内容を確かめる。
extends SceneTree

const Catalog := preload("res://scripts/strategy/game_catalog.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Loader := preload("res://scripts/data_loader.gd")
const DIR := "res://data/strategy/"

var passed := 0
var failed := 0


func _initialize() -> void:
	var records := Catalog.games()
	_check(records.map(func(row): return row.id) == ["standard", "examples"], "標準と見本を順に選べる")
	for entry in records:
		_check(not entry.name.is_empty() and not entry.description.is_empty() and not entry.music.is_empty()
				and FileAccess.file_exists(entry.background) and FileAccess.file_exists(entry.icon), "ゲームの題名・説明・絵・曲の指定 " + entry.id)
		var unique_roles := {}
		var unique_scenarios := {}
		for definition in entry.scenarios:
			_check(not unique_scenarios.has(definition.id), "同じゲームの作品IDが一意 " + definition.id)
			unique_scenarios[definition.id] = true
		for role in entry.factions:
			_check(not unique_roles.has(role.id), "同じゲームの勢力IDが一意 " + role.id)
			unique_roles[role.id] = true
			var choices := Catalog.choices(entry.id, role.id)
			_check(not choices.is_empty(), "勢力に選べる作品がある " + role.id)
			for choice in choices:
				var scenario := Catalog.load_scenario(entry.id, choice.id)
				var matches: Array = scenario.factions.filter(func(f): return f.id == choice.faction and not f.get("neutral", false) and not f.get("dormant", false))
				_check(choice.name == scenario.name and matches.size() == 1 and matches[0].name == role.name,
						"作品に実在する操作勢力 " + choice.id + "/" + role.id)
	var by_role := {"ferry_council": [["city", "blue"], ["bridge", "blue"], ["watergate", "blue"]],
			"road_guard": [["city", "red"], ["bridge", "red"], ["watergate", "red"]],
			"boat_union": [["harbor", "blue"], ["returning", "boat_union"]],
			"beacon_watch": [["harbor", "red"], ["returning", "beacon_watch"]]}
	for role: String in by_role:
		var mapped := Catalog.choices("examples", role).map(func(item): return [item.id, item.faction])
		_check(mapped == by_role[role], "作品ごとの明示的な所属先 " + role)
	for faction: String in ["blue", "red", "green", "purple"]:
		var choices := Catalog.choices("standard", faction)
		_check(choices.size() == 1 and choices[0].id == "standard" and choices[0].faction == faction, "標準の単一作品 " + faction)
	_check(Catalog.game("missing").is_empty() and Catalog.choices("examples", "blue").is_empty()
			and Catalog.load_scenario("standard", "city").is_empty() and Catalog.load_scenario("missing", "city").is_empty(), "不明なゲーム・勢力・作品を取り違えない")
	var ordinary: Dictionary = Loader.load_json(DIR + "scenario.json")
	_check(Catalog.load_scenario("standard", "standard") == ordinary, "標準作品は従来のデータそのまま")
	var city: Dictionary = Loader.load_json(DIR + "city_workshop.json")
	var bridge := city.duplicate(true)
	bridge.name += "（木橋の戦い）"
	for base in bridge.bases:
		if base.id == "workshop_city":
			base.maps.default = "maps/town_workshop_bridge.json"
	var watergate := city.duplicate(true)
	var intro: Dictionary = Loader.load_json(DIR + "watergate_night.json")
	watergate.name = intro.name
	watergate.events.push_front(intro)
	watergate.intro_events = {"blue": intro.id, "red": intro.id}
	var expected := {"city": city, "bridge": bridge, "watergate": watergate,
			"harbor": Loader.load_json(DIR + "harbor_field_and_siege.json"), "returning": Loader.load_json(DIR + "returning_tide_campaign.json")}
	for id: String in expected:
		var scenario := Catalog.load_scenario("examples", id)
		_check(scenario == expected[id], "従来の見本と全データが一致 " + id)
		_check(Document.validate(scenario).is_empty(), "作品検査を通る " + id)
		scenario.name = "試験で変更"
		_check(Catalog.load_scenario("examples", id) == expected[id], "遊び直すと元の作品から開始 " + id)
	print("ゲームカタログ　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
