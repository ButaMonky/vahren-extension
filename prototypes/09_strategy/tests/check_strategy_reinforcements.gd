extends SceneTree

const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const Active := preload("res://scripts/strategy/active_battle_save.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Map := preload("res://scripts/battle_map.gd")
const Loader := preload("res://scripts/data_loader.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var core = StrategyData.make_core()
	core.new_game(980)
	if not _check(core.has_method("reinforcement_origins") and core.has_method("with_reinforcements"),
			"出撃に別拠点の援軍を追加できる"):
		_finish()
		return
	var at: Dictionary = core.make_attack(["p01"], "b15")
	var fixture := _fixture(core, at)
	var blue: Array = fixture.attack
	var red: Array = fixture.defend
	var offered: Dictionary = core.reinforcement_origins(at, "attack")
	var options: Dictionary = core.reinforcement_options(at, "attack")
	_check(options.get(fixture.acted, {}).get("problem") == "行動済み", "行動済みの援軍には候補外の理由がある")
	_check(not options.has(at.attackers[0]) and not options.has(red[0]), "戦場や出撃元と敵勢力の部隊は候補一覧に混ぜない")
	_check(blue.all(func(id): return offered.has(id)) and not offered.has(fixture.acted), "隣接した同勢力の未行動部隊だけを選べる")
	var ready: Dictionary = core.with_reinforcements(at, "attack", blue.slice(0, 3))
	_check(ready.get("reinforcements", {}).size() == 3 and ready.seed == at.seed
		and ready.attackers == at.attackers + blue.slice(0, 3) and not at.has("reinforcements"), "三拠点の援軍を追加し、元の出撃は維持")
	_check(core.with_reinforcements(at, "attack", blue).is_empty(), "四つ目の拠点からの追加を拒否")
	_check(core.with_reinforcements(at, "attack", [blue[0], blue[0]]).is_empty(), "同じ部隊の二重登録を拒否")
	_check(core.with_reinforcements(at, "attack", red).is_empty(), "敵の部隊の追加を拒否")
	var both: Dictionary = core.with_reinforcements(ready, "defend", red)
	_check(both.get("defenders", []).has(red[0]) and both.get("reinforcements", {}).size() == 4, "攻めと守りの両方の援軍を保持")
	_check(Active._valid_attack(core, both), "保存データの出発地も検査できる")
	var broken := both.duplicate(true)
	broken.reinforcements[blue[0]] = at.from
	_check(not Active._valid_attack(core, broken), "保存データの出発地が本人の拠点と違う場合は拒否")
	var stage := Battle.build_stage(core, both, "attack")
	_check(stage._owners.has(blue[0]) and stage._owners.has(red[0]), "両軍の援軍が戦闘の編成に入る")
	if DisplayServer.get_name() != "headless":
		await _author(core, at, blue)
	_play(core, both, blue[0])
	var own_base: String = core.persons[blue[0]].base
	var defended_base: String = core.persons[red[0]].base
	core.apply_battle(both, {"winner": "attack", "survivors": {
		blue[0]: {"leader": true, "troops": 2}, red[0]: {"leader": true, "troops": 1}},
		"undeployed_reserves": [blue[2]]})
	_check(core.persons[blue[0]].base == own_base and core.persons[blue[0]].troops == 2 and core.persons[blue[0]].acted,
		"勝った攻めの援軍も出発地へ帰る")
	_check(core.persons[red[0]].base == defended_base and core.persons[red[0]].troops == 1 and core.persons[red[0]].acted,
		"守備側の援軍は敗北時も出発地を保つ")
	_check(not core.persons[blue[2]].acted, "未到着の援軍は行動済みにならない")
	_check_lost_origins()
	_check_diplomatic_eligibility()
	_check_sortie_limits()
	_finish()


func _check_sortie_limits() -> void:
	var core = StrategyData.make_core()
	core.new_game(980)
	var attack: Dictionary = core.make_attack(["p01"], "b15")
	var fixture := _fixture(core, attack)
	var main: String = fixture.attack[3]
	core.persons[main].base = attack.from
	var support: Array = fixture.attack.slice(0, 3)
	core.persons[support[1]].base = core.persons[support[0]].base
	var too_many_main: Dictionary = core.make_attack(["p01", main], attack.to)
	var too_many_support: Dictionary = core.with_reinforcements(attack, "attack", support)
	_check(core.can_attack(["p01", main], attack.to).is_empty() and Active._valid_attack(core, too_many_support),
		"設定のない作品では今までどおり出撃して再開できる")
	core.scenario.main_sortie_limit = 1
	core.scenario.reinforcement_origin_limit = 1
	_check(not core.can_attack(["p01", main], attack.to).is_empty()
		and core.can_attack(["p01"], attack.to).is_empty(), "攻めの本隊にだけ本隊上限を適用する")
	_check(not Active._valid_attack(core, too_many_main), "戦闘再開時に本隊上限を検査する")
	_check(core.with_reinforcements(attack, "attack", support).is_empty()
		and not Active._valid_attack(core, too_many_support), "派遣元の上限を出撃時と再開時に検査する")
	var separate: Dictionary = core.with_reinforcements(attack, "attack", [support[0], support[2]])
	_check(not separate.is_empty() and Active._valid_attack(core, separate),
		"別拠点からの援軍は別々に数え、本隊の上限を消費しない")
	var defense: String = fixture.defend[0]
	var another: Dictionary = core.persons[defense].duplicate()
	another.id = "second_defense_support"
	core.persons[another.id] = another
	core.person_order.append(another.id)
	_check(core.with_reinforcements(attack, "defend", [defense, another.id]).is_empty()
		and not core.with_reinforcements(attack, "defend", [defense]).is_empty(),
		"守備の援軍にも派遣元ごとの上限を適用する")
	another.base = attack.to
	var defense_main: Dictionary = core.make_attack(["p01"], attack.to)
	_check(defense_main.defenders.size() > 1 and Active._valid_attack(core, defense_main),
		"攻めの上限があっても、守備拠点の常駐部隊は全員出る")

	core.bases[attack.to].owner = ""
	core.roads[attack.from] = [attack.to]
	core.faction(attack.attacker).money = 0
	for person: Dictionary in core.faction_persons(attack.attacker):
		person.acted = person.id not in [main, "p01"]
	core.persons[main].troops = 7
	core.persons.p01.troops = 7
	var limited: Dictionary = core.cpu_next(attack.attacker)
	core.scenario.erase("main_sortie_limit")
	var unlimited: Dictionary = core.cpu_next(attack.attacker)
	_check(limited.get("type") == "attack" and limited.get("persons", []).size() == 1
		and unlimited.get("type") == "attack" and unlimited.get("persons", []).size() == 2,
		"CPUも本隊の上限内で出撃し、省略時は従来どおり出撃する")


func _check_diplomatic_eligibility() -> void:
	var core = StrategyData.make_core()
	core.new_game(980)
	var attack: Dictionary = core.make_attack(["p01"], "b15")
	var fixture := _fixture(core, attack)
	var id: String = fixture.attack[0]
	var person: Dictionary = core.persons[id]
	var ally: String = core.factions.filter(func(f): return f.id not in [attack.attacker, attack.defender] and not f.get("neutral", false))[0].id
	person.faction = ally
	core.bases[person.base].owner = ally
	core.apply_world_changes({"relations": [[ally, attack.attacker, "allied"]]})
	var valid: Dictionary = core.with_reinforcements(attack, "attack", [id])
	_check(not valid.is_empty() and Active._valid_attack(core, valid), "攻め手と同盟し、攻撃先と敵対する援軍は出撃して再開できる")
	_check(not core.with_reinforcements(valid, "attack", [id]).is_empty(), "同じ側で選んだ援軍は選び直せる")
	for relation: String in ["truce", "allied"]:
		core.apply_world_changes({"relations": [[ally, attack.defender, relation]]})
		_check(not core.reinforcement_origins(attack, "attack").has(id)
			and core.with_reinforcements(attack, "attack", [id]).is_empty(),
			"攻撃先と%sの第三勢力は攻めの援軍に参加できない" % relation)
		_check(not Active._valid_attack(core, valid), "外交上無効になった攻めの援軍を再開検査でも拒否する")
		var options: Dictionary = core.reinforcement_options(attack, "attack")
		var reason := "攻撃先と停戦中" if relation == "truce" else "攻撃先と同盟中"
		_check(options.get(id, {}).get("problem") == reason, "停戦と同盟の候補外理由を区別する")
	var defense: Dictionary = core.with_reinforcements(attack, "defend", [id])
	_check(not defense.is_empty() and Active._valid_attack(core, defense), "両陣営と同盟する勢力も守備の援軍には参加して再開できる")
	_check(not core.reinforcement_origins(valid, "defend").has(id)
		and core.with_reinforcements(valid, "defend", [id]).is_empty(),
		"攻め側に登録済みの部隊を守備側に二重登録しない")
	var options: Dictionary = core.reinforcement_options(valid, "defend")
	_check(options.get(id, {}).get("problem") == "相手側の編成に参加済み", "相手側で参加済みと分かる")


func _check_lost_origins() -> void:
	for mode: String in ["captured", "closed", "relocated", "waiting"]:
		var core = StrategyData.make_core()
		core.new_game(980)
		var attack: Dictionary = core.make_attack(["p01"], "b15")
		var fixture := _fixture(core, attack)
		var id: String = fixture.attack[0]
		var person: Dictionary = core.persons[id]
		var origin: String = person.base
		var refuge: String = core.persons[fixture.attack[1]].base
		var ready: Dictionary = core.with_reinforcements(attack, "attack", [id])
		# 戦果を受け取る時点では、章で出撃元の持ち主が変わっている。
		core.bases[origin].owner = attack.defender
		if mode == "captured":
			core.roads[origin] = [refuge]
		elif mode == "relocated":
			person.base = refuge
			core.roads[origin] = []
		else:
			core.roads[origin] = []
		var result := {"winner": "defend", "timeout": true,
			"survivors": {id: {"leader": true, "troops": 2}}}
		if mode == "waiting":
			result.survivors.clear()
			result.undeployed_reserves = [id]
		core.apply_battle(ready, result)
		match mode:
			"captured":
				_check(person.base == refuge and person.faction == attack.attacker and person.troops == 2 and person.acted,
					"出撃元を失った援軍は、つながった自領へ兵を連れて帰る")
				var loaded = StrategyData.make_core()
				var problem: String = loaded.from_dict(JSON.parse_string(JSON.stringify(core.to_dict())))
				var saved_person: Dictionary = loaded.persons.get(id, {})
				_check(problem.is_empty() and saved_person.get("base") == refuge
					and saved_person.get("troops") == 2 and saved_person.get("acted", false),
					"戦闘結果を保存して開き直しても帰還先と兵数が残る")
			"closed":
				_check(person.base == origin and person.faction.is_empty() and person.troops == 2,
					"退却路がなければ遠い自領へ飛ばず、既存の在野扱いになる")
			"relocated":
				_check(person.base == refuge and person.faction == attack.attacker,
					"章で有効な自領へ異動済みなら、その配置を尊重する")
			"waiting":
				_check(person.base == origin and person.faction == attack.attacker and not person.acted,
					"未到着の援軍は戦果で異動させない")


func _fixture(core, at: Dictionary) -> Dictionary:
	var attackers: Array = []
	var defenders: Array = []
	var candidates: Array = core.base_order.filter(func(id): return id != at.from and id != at.to)
	for i in 5:
		var base: String = candidates[i]
		var team: String = at.attacker if i < 4 else at.defender
		core.bases[base].owner = team
		if not core.roads[at.to].has(base):
			core.roads[at.to].append(base)
		if not core.roads[base].has(at.to):
			core.roads[base].append(at.to)
		core.bases[base].erase(core.HIDDEN_FORTRESS)
		var donor: String = at.attackers[0] if i < 4 else at.defenders[0]
		var person: Dictionary = core.persons[donor].duplicate(true)
		person.merge({"id": "reserve_%d" % i, "base": base, "faction": team, "acted": false}, true)
		core.persons[person.id] = person
		core.person_order.append(person.id)
		(attackers if i < 4 else defenders).append(person.id)
	var acted: Dictionary = core.persons[attackers[0]].duplicate()
	acted.id = "already_acted"
	acted.name = "先発隊"
	acted.acted = true
	core.persons[acted.id] = acted
	core.person_order.append(acted.id)
	return {"attack": attackers, "defend": defenders, "acted": acted.id}


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL ", label)
	return ok


func _finish() -> void:
	print("戦略の援軍　成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)

func _author(core, attack: Dictionary, blue: Array) -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var bridge := root.get_node("Bridge")
	bridge.core = core
	var view = load("res://scenes/strategy.tscn").instantiate()
	root.add_child(view)
	await process_frame
	view._open_battle_dialog(attack, "attack", false)
	var choose := view.dialog.find_child("SortieChooseReinforcements", true, false) as Button
	if not _check(choose != null, "戦略画面の出撃確認に援軍のボタンがある"):
		view.queue_free()
		bridge.core = null
		return
	choose.pressed.emit()
	var blocked := view.dialog.find_child("Reinforcement_already_acted", true, false) as CheckBox
	var reason := view.dialog.find_child("ReinforcementReason_already_acted", true, false) as Label
	_check(blocked != null and blocked.disabled and reason != null and reason.text.contains("行動済み"),
		"援軍の一覧で行動済みの部隊と理由が見え、その部隊は選べない")
	var picks: Array[CheckBox] = []
	for id: String in blue:
		var item := view.dialog.find_child("Reinforcement_" + id, true, false) as CheckBox
		if item != null:
			picks.append(item)
	if not _check(picks.size() == 4 and not view.dialog.find_children("FormationStrip*", "", true, false).is_empty(),
		"出発地とユニットチップを見ながら部隊を選べる"):
		view.queue_free()
		bridge.core = null
		return
	for item in picks:
		item.button_pressed = true
	var apply := view.dialog.find_child("SortieApplyReinforcements", true, false) as Button
	_check(apply.disabled, "四拠点を選ぶと確定できない")
	picks[-1].button_pressed = false
	_check(not apply.disabled, "三拠点に戻すと確定できる")
	await process_frame
	await RenderingServer.frame_post_draw
	var capture := OS.get_environment("VAHREN_STRATEGY_REINFORCEMENT_CAPTURE")
	if not capture.is_empty():
		var scroller: Node = reason
		while scroller != null and not scroller is ScrollContainer:
			scroller = scroller.get_parent()
		if scroller is ScrollContainer:
			scroller.ensure_control_visible(reason)
			await process_frame
			await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "参加できない理由の画面写真を保存する")
	apply.pressed.emit()
	var columns: Node = view.dialog.find_child("SortieSquadColumns", true, false)
	var badges := 0
	for label: Label in columns.find_children("*", "Label", true, false):
		if label.text.begins_with("援軍　"):
			badges += 1
	_check(badges == 3, "確定すると出撃確認の編成と出発地に表示")
	choose = view.dialog.find_child("SortieChooseReinforcements", true, false) as Button
	choose.pressed.emit()
	var prior := view.dialog.find_child("Reinforcement_" + blue[0], true, false) as CheckBox
	_check(prior != null and prior.button_pressed, "選び直しで元の援軍を保持")
	var eligible: Dictionary = core.reinforcement_origins(attack, "attack")
	for id: String in eligible:
		core.persons[id].acted = true
	view._open_battle_dialog(attack, "attack", false)
	var reasons := view.dialog.find_child("SortieChooseReinforcements", true, false) as Button
	_check(reasons != null and "理由" in reasons.text, "選べる援軍が0でも出撃確認から理由を開ける")
	if reasons != null:
		reasons.pressed.emit()
		reason = view.dialog.find_child("ReinforcementReason_" + blue[0], true, false) as Label
		var all: Node = view.dialog.find_child("ReinforcementSelectBase_" + String(core.persons[blue[0]].base), true, false)
		var apply_without_choices: Control = view.dialog.find_child("SortieApplyReinforcements", true, false)
		_check(reason != null and reason.text.contains("行動済み") and all == null
			and (apply_without_choices == null or not apply_without_choices.visible),
			"候補外だけなら理由を表示し、選択の操作を出さない")
	for id: String in eligible:
		core.persons[id].acted = false
	var neighbors: Array = core.roads[attack.to]
	core.roads[attack.to] = []
	view._open_battle_dialog(attack, "attack", false)
	var empty := view.dialog.find_child("SortieNoReinforcements", true, false) as Label
	_check(empty != null and empty.text.contains("戦場につながる"), "つながる派遣元がなければ出撃確認に説明が出る")
	core.roads[attack.to] = neighbors
	view.queue_free()
	bridge.core = null
	await process_frame


func _play(core, attack: Dictionary, reinforcement: String) -> void:
	var path := OS.get_temp_dir().path_join("vahren-coalition-%s.json" % Time.get_ticks_usec())
	var fixture := Map.blank_dict(52, 36)
	fixture.areas = {"entry": [[26, 17], [28, 19]]}
	fixture.gimmicks = ["reserve"]
	fixture.gimmick_scripts = {"reserve": {"name": "援軍到着", "tracks": [
		{"type": "person_arrival", "at": 0.2, "person": reinforcement, "area": "entry"}]}}
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(Map.dict_to_text(fixture))
	file.close()
	var target: Dictionary = core.bases[attack.to]
	var original_maps: Dictionary = target.maps
	target.maps = {"default": path}
	target.battle_time_limit_sec = 1
	var stage := Battle.build_stage(core, attack, "attack")
	var seed := int(stage._seed) & 0x7fffffff
	var sim := Active.make_sim(Loader.load_all(stage), seed, stage)
	var ready := sim.prepare_checkpoint()
	_check(ready and sim.battle_person_state(reinforcement) == "absent", "選んだ援軍が作者指定の予備隊として待つ")
	for i in 5:
		sim.step()
	var saved := {"version": Active.VERSION, "id": "0123456789abcdef0123456789abcdef",
		"checkpoint": Marshalls.raw_to_base64(sim.capture_checkpoint()), "attack": attack,
		"seed": seed, "tick": sim.tick}
	var restored := Active.restore(core, JSON.parse_string(JSON.stringify(saved)))
	if _check(restored.get("problem", "不明").is_empty(), "別拠点の援軍を含む出撃を通常の途中セーブから復元"):
		sim.step()
		restored.sim.step()
		_check(restored.sim.battle_person_state(reinforcement) == "alive" and
			restored.sim.checksum() == sim.checksum(), "再開した通常の戦闘で同じ刻みに援軍が到着")
		var auto := Battle.run_auto(stage)
		_check(auto.get("timeout", false) and auto.survivors.has(reinforcement),
			"通常の時間切れ集計に到着した援軍が含まれる")
	target.maps = original_maps
	target.erase("battle_time_limit_sec")
	DirAccess.remove_absolute(path)
