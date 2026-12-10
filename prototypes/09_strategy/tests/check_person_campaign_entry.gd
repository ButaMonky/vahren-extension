extends SceneTree

const Data := preload("res://scripts/strategy/strategy_data.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Active := preload("res://scripts/strategy/active_battle_save.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const PERSON := "p01"
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var source: Dictionary = Loader.load_json("res://data/strategy/scenario.json")
	var entry: Dictionary = source.persons.filter(func(person): return person.id == PERSON)[0]
	var home: String = entry.base
	var employer: String = entry.faction
	entry.faction = ""
	entry.money = 20
	entry.merits = 4
	source.person_starts = [PERSON]
	var core = Data.make_core(source)
	core.new_game(1021)
	if not _check(core.has_method("player_person"), "人材本人をプレイヤーに指定できる"):
		_finish()
		return
	core.call("new_game", 1021, PERSON)
	_check(core.is_player_turn() and core.player_faction().is_empty() and core.player_person().base == home,
		"作者の指定位置で在野本人の手番から始まる")
	_check(not core.can_attack([PERSON], "b15").is_empty(), "在野のまま領地を攻めない")
	var save: Dictionary = JSON.parse_string(JSON.stringify(core.to_dict()))
	var reopened = Data.make_core(source)
	_check(reopened.from_dict(save).is_empty() and reopened.is_player_turn() and reopened.player_person().money == 20,
		"通常セーブの再開で在野本人と所持金が戻る")
	save.player_person = "missing"
	_check(not reopened.from_dict(save).is_empty() and reopened.player_person().id == PERSON, "不明な人物IDの再開は現在の作品を保つ")
	_check(core.join_as_player().is_empty() and core.player_faction() == employer and core.player_person().acted,
		"現在地の勢力へ本人が仕官できる")
	core.end_player_turn()
	_check(not core.is_player_turn(), "本人の番を終えると各勢力の番へ進む")
	while not core.is_player_turn():
		var act: Dictionary = core.cpu_next(core.current_faction())
		_check(act.get("person") != PERSON and PERSON not in act.get("persons", []), "CPUは本人に内政・移動・出撃を命令しない")
		core.end_faction_turn()
	var same: Dictionary = core.faction_persons(employer).filter(func(person): return person.id != PERSON)[0]
	_check(not core.can_move([same.id], home).is_empty() and not core.can_attack([same.id], "b15").is_empty(),
		"本人の手番で同勢力の別部隊を命令できない")
	_check(core.can_attack([PERSON], "b15").is_empty(), "翌月に本人の部隊から通常出撃できる")
	var attack: Dictionary = core.make_attack([PERSON], "b15")
	_check(Active._valid_attack(core, attack), "本人が出撃した編成は再開条件を満たす")
	same.base = home
	attack.attackers = [same.id]
	_check(not Active._valid_attack(core, attack), "本人がいない同勢力の戦闘を再開できない")
	var defense: Dictionary = core.make_attack(["m04"], home)
	var stage := Battle.build_stage(core, defense, "defend")
	var data := Loader.load_all(stage)
	if _check(not data.is_empty() and Active._valid_attack(core, defense), "本人のいる守備隊は通常戦闘と再開に入れる"):
		var sim := Active.make_sim(data, 1021, stage)
		var own_slot: int = stage._owners.find(PERSON)
		var ally_slot: int = stage._owners.find(same.id)
		_check(own_slot >= 0 and ally_slot >= 0 and not sim.player_locked_squads.has(own_slot)
			and sim.player_locked_squads.has(ally_slot), "守備戦では同じ陣営にいても味方の部隊への命令を無効にする")
		var screen: Script = load("res://scripts/main.gd")
		# 未到着部隊の配置枠を飛ばすと、配置枠と実際の部隊番号がずれる。
		sim.stage_squad_ids[own_slot] = ally_slot
		sim.stage_squad_ids[ally_slot] = -1
		_check(screen._personal_squad_is_owned(data.stage, sim.stage_squad_ids, ally_slot)
			and not screen._personal_squad_is_owned(data.stage, sim.stage_squad_ids, own_slot),
			"未到着の配置枠があっても実際の部隊番号で本人を特定する")
	var wanderer = Data.make_core(source)
	wanderer.new_game(1021, PERSON)
	_check(wanderer.move([PERSON], "b15").is_empty() and wanderer.player_person().base == "b15"
		and not wanderer.join_as_player().is_empty(), "在野でも道で移動でき、移動した月は仕官できない")
	entry.faction = employer
	var vassal = Data.make_core(source)
	vassal.new_game(1021, PERSON)
	_check(vassal.is_player_turn() and vassal.player_person().base == home
		and vassal.can_attack([PERSON], "b15").is_empty(), "家臣として開始すれば最初の手番に本人が通常出撃できる")
	var legacy = Data.make_core()
	legacy.new_game(1021)
	_check(not legacy.to_dict().has("player_person") and not legacy.to_dict().has("person_turn"), "勢力プレイのセーブに人物開始の項目を加えない")
	_finish()


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


func _finish() -> void:
	print("人材本人から始める　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
