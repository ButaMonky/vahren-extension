# 作品で決めた勢力の関係が、新規開始と戦略セーブの再開に届くかを調べる。
extends SceneTree

const Author := preload("res://scripts/strategy/scenario_authoring.gd")
const Data := preload("res://scripts/strategy/strategy_data.gd")
const Loader := preload("res://scripts/data_loader.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var original: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	_check(not original.has("faction_relations") and Author.validate(original).is_empty(), "旧作品は関係を省略できる")
	var legacy = Data.make_core(original)
	legacy.new_game(153)
	_check(legacy.faction_relation("blue", "red") == "hostile", "旧作品の初期関係は敵対")

	var authored := original.duplicate(true)
	authored["faction_relations"] = [["red", "blue", "allied"]]
	authored.factions[0]["flag"] = "user://試作/旗.png"
	authored.factions[0]["crest"] = "./assets/紋章.PNG"
	authored.factions[0]["description"] = "川を守る勢力。"
	_check(Author.validate(authored).is_empty(), "旗・紋章・説明・初期同盟を保存できる")
	var core = Data.make_core(authored)
	core.new_game(153)
	_check(core.faction_relation("blue", "red") == "allied" and core.faction_relation("red", "blue") == "allied",
		"作品から始めた最初の手番で同盟が双方向に有効")
	_check(not core.can_target_faction("blue", "red"), "開始時の同盟は出撃側でも敵対として扱わない")

	var saved: Dictionary = core.to_dict()
	var resumed = Data.make_core(authored)
	_check(resumed.from_dict(JSON.parse_string(JSON.stringify(saved))).is_empty()
		and resumed.faction_relation("blue", "red") == "allied", "戦略セーブから再開しても開始時の同盟が残る")
	core.apply_world_changes({"relations": [["blue", "red", "hostile"]]})
	saved = core.to_dict()
	_check(resumed.from_dict(JSON.parse_string(JSON.stringify(saved))).is_empty()
		and resumed.faction_relation("blue", "red") == "hostile", "章で解消した同盟は再開しても復活しない")
	core.new_game(153)
	_check(core.faction_relation("blue", "red") == "allied", "新しく始めると作品の同盟に戻る")

	var edits := Author.new()
	edits.data = authored.duplicate(true)
	var slot := edits.add_faction()
	var removed_id: String = edits.data.factions[slot].id
	edits.data.faction_relations.append([removed_id, "red", "truce"])
	_check(edits.remove_faction(removed_id) and edits.data.faction_relations == [["red", "blue", "allied"]]
		and Author.validate(edits.data).is_empty(), "勢力を削除するとその初期関係だけ消す")

	for invalid: Variant in [
		"allied", [["blue", "red"]], [["blue", "blue", "allied"]], [["blue", "none", "truce"]],
		[["red", "blue", "federated"]], [["blue", "red", "allied"], ["red", "blue", "truce"]]]:
		var broken := authored.duplicate(true)
		broken["faction_relations"] = invalid
		_check(not Author.validate(broken).is_empty(), "無効な初期関係を拒否する %s" % str(invalid))
	for field: Array in [["flag", 42], ["flag", "icon.jpg"], ["crest", "badge.svg"],
		["description", 42], ["description", "あ".repeat(1001)]]:
		var broken := authored.duplicate(true)
		broken.factions[0][field[0]] = field[1]
		_check(not Author.validate(broken).is_empty(), "無効な勢力の項目を拒否する %s" % field[0])

	print("戦略の初期関係　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
