# 石の城を地図エディターから書き出して、移した作品の攻城戦と次章を確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const CASTLE := "res://data/maps/st_castle.json"
const CASTLE_BATTLE := "res://data/stage_siege.json"
const CITY := "res://data/strategy/city_workshop.json"
const TARGET := "workshop_city"
const SCENARIO_FILE := "シナリオ.json"
const TITLE := "石の城をめぐる戦い"
const COURT := Rect2(Rect2i(40, 14, 23, 25))
const FACTIONS := {
	"blue": {"capital": "workshop_west", "label": "渡し場の評議会"},
	"red": {"capital": "workshop_east", "label": "街道の守備隊"},
}

var _bridge: Node
var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_bridge = root.get_node("Bridge")
	var folder := "user://portable-fortress-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var package_path := await _author_package(ProjectSettings.globalize_path(folder))
	if not package_path.is_empty():
		for faction: String in FACTIONS:
			await _play_fortress(package_path, faction)
	_bridge.core = null
	_remove_tree(folder)
	print("石の城の攻城戦から次章まで　成功 %d、失敗 %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


# 地図の書き出しと、戦略地図からの作品の書き出しを通す。
func _author_package(folder: String) -> String:
	change_scene_to_file("res://scenes/editor.tscn")
	await scene_changed
	var map_editor := current_scene
	var map_path := folder.path_join("st_castle.json")
	if not _check(map_editor.open_tab(CASTLE) >= 0 and map_editor._export_map(map_path), "石の城を地図エディターからゲーム用に書き出す"):
		return ""
	_check(FileAccess.get_sha256(map_path) == FileAccess.get_sha256(CASTLE), "城壁、門、配置区域を含む元の地図の内容が一致する")
	var author := Editor.new()
	author.initial_data = _campaign()
	root.add_child(author)
	author.doc.get_base(TARGET).maps.default = map_path
	var out := folder.path_join("export")
	DirAccess.make_dir_recursive_absolute(out)
	author._export_portable_folder(out)
	author.queue_free()
	await process_frame
	var received := folder.path_join("受け取った攻城戦")
	if not _check(DirAccess.rename_absolute(out.path_join("作品-" + TITLE), received) == OK
			and DirAccess.rename_absolute(map_path, folder.path_join("offline.json")) == OK
			and not FileAccess.file_exists(map_path), "作品を移し、書き出し元の地図を読み込めなくする"):
		return ""
	return received.path_join(SCENARIO_FILE)


# 石の城の既存の合戦にいる部隊を、二つの勢力から出撃できるシナリオに組み直す。
func _campaign() -> Dictionary:
	var scenario: Dictionary = Loader.load_json(CITY)
	scenario.name = TITLE
	for base: Dictionary in scenario.bases:
		if base.id == TARGET:
			base.name = "石の城"
			base.kind = "castle"
			base.erase("battle_gimmicks")
	var stage: Dictionary = Loader.load_json(CASTLE_BATTLE)
	scenario.persons = []
	for slot: int in stage.squads.size():
		var squad: Dictionary = stage.squads[slot]
		var troop: Dictionary = squad.troops[0]
		if squad.team == 0:
			for faction: String in FACTIONS:
				_add_person(scenario.persons, faction, FACTIONS[faction].capital, slot, squad, troop)
		else:
			_add_person(scenario.persons, "wild", TARGET, slot, squad, troop)
	scenario.intro_events = {"blue": "fortress", "red": "fortress"}
	scenario.events = [
		{"id": "fortress", "name": "石の城への出撃", "start": "attack", "nodes": [
			{"id": "attack", "kind": "battle", "base": TARGET, "win": "won", "lose": "lost"},
			{"id": "won", "kind": "end", "text": "門を越えて石の城を取った。", "next_event": "inside"},
			{"id": "lost", "kind": "end", "text": "城を落とせず、部隊を戻した。", "next_event": "outside"},
		]},
		{"id": "inside", "name": "城を取った後", "start": "ending",
			"nodes": [{"id": "ending", "kind": "end", "text": "天守で次の作戦を立てる。"}]},
		{"id": "outside", "name": "退いた後", "start": "ending",
			"nodes": [{"id": "ending", "kind": "end", "text": "城の外で次の作戦を立てる。"}]},
	]
	return scenario


func _add_person(persons: Array, faction: String, base: String, slot: int, squad: Dictionary, troop: Dictionary) -> void:
	persons.append({"id": "%s_%02d" % [faction, slot], "name": "部隊 %d" % (slot + 1),
		"faction": faction, "base": base, "leader": squad.leader, "troop": troop.type,
		"troops": troop.count, "level": 1, "skills": [], "cost": 0})


# タイトルから実際に作品と勢力を選び、石の城の攻城戦を最後まで回す。
func _play_fortress(path: String, faction: String) -> void:
	var route: Dictionary = FACTIONS[faction]
	var label: String = route.label
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._open_strategy_workshop()
	var editor: Control = game.get_child(game.get_child_count() - 1)
	editor._load(path)
	if not _check(editor._path == path and String(editor.doc.get_base(TARGET).maps.default).begins_with(path.get_base_dir() + "/assets/"),
			label + "：移した作品の地図を開く"):
		return
	editor._play()
	if not _check(_press(game.dialog, label + "　（", true), label + "：通常のタイトルから勢力を選ぶ"):
		return
	var story: Control = game._story_view
	if not _check(story != null and _press(story._footer, "戦略地図へ")
			and game.core.story.get("base") == TARGET, label + "：作者の出撃指示を受ける"):
		return
	var core = game.core
	var units: Array = core.persons_in(route.capital, faction).map(func(p: Dictionary): return p.id)
	if not _check(core.can_attack(units, TARGET).is_empty(), label + "：道路と出撃先を確認"):
		return
	var attack: Dictionary = core.make_attack(units, TARGET)
	attack.seed = 12345
	core.weather["center"] = "clear"
	game._open_battle_dialog(attack, "attack")
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), label + "：通常の戦闘画面へ進む"):
		return
	await scene_changed
	var battle := current_scene
	battle.paused = true
	var sim = battle.sim
	var gates: Array = sim.structures.list.filter(func(item: Dictionary): return item.ob.id == "gate_wood")
	var actual_map = sim.map
	if not _check(gates.size() == 3 and actual_map.points.get("門") == Vector2(39.5, 26.5)
			and actual_map.points.get("天守") == Vector2(52.5, 26.5),
			label + "：三つの木の門と二つの地点を読む"):
		return
	var gate_squads: Array = gates.map(func(item: Dictionary): return item.squad)
	for gate: Dictionary in gates:
		_check(sim.team[gate.unit] == 1 and sim.max_hp[gate.unit] == 700.0
			and gate.ob.def.get("gate") == "own" and gate.ob.def.get("siege_target", false),
			label + "：守る側の木の門を元の設定で使う")
	var attack_ids: Array[int] = []
	var wall_defenders := 0
	for i: int in sim.stage_squad_ids.size():
		var squad: int = sim.stage_squad_ids[i]
		var unit: int = sim.squad_leader[squad]
		if sim.squad_team[squad] == 0:
			if sim.fly[unit] != 1:
				attack_ids.append(unit)
		elif floori(sim.pos[unit].x) == 39 and sim.pos[unit].y >= 14.0 and sim.pos[unit].y < 39.0:
			wall_defenders += 1
	_check(not attack_ids.is_empty() and floori(sim.pos[attack_ids[0]].x) in range(3, 13)
		and wall_defenders > 0, label + "：西から出撃し、守りの弓兵は城壁の上に並ぶ")

	var broken_at := -1
	var entered_at := -1
	while sim.winner == -1 and sim.tick < 10000:
		sim.step()
		if broken_at < 0 and gates.any(func(item: Dictionary): return item.state == "broken"):
			broken_at = sim.tick
		if entered_at < 0 and attack_ids.any(func(unit: int): return sim.alive[unit] and COURT.has_point(sim.pos[unit])):
			entered_at = sim.tick
	var targeted: bool = sim.siege.log.any(func(order: Array): return order[2] == "break_gate" and order[3] in gate_squads)
	print("%s　決着 %d 刻み 勝敗 %d、門が破損 %d、歩兵が入城 %d" % [label, sim.tick, sim.winner, broken_at, entered_at])
	_check(targeted, label + "：攻城の作戦が実際の門を選んだ")
	_check(broken_at > 0 and entered_at >= broken_at, label + "：元の体力の門が壊れ、歩兵が城内へ入った")
	if not _check(sim.winner in [0, 1], label + "：時間切れの扱いとは別に戦闘で決着した"):
		return
	var won: bool = sim.winner == 0
	battle._back_to_strategy()
	await scene_changed
	game = current_scene
	game.set_process(false)
	_check(game.core.bases[TARGET].owner == (faction if won else "wild"),
		label + "：城の持ち主に戦闘結果を反映した")
	game._close_dialog()
	game._process(0.0)
	story = game._story_view
	if not _check(story != null and story.flow.current_id == ("won" if won else "lost")
			and _press(story._footer, "閉じる"), label + "：戦闘の勝敗に合った結末を表示した"):
		return
	story = game._story_view
	_check(story != null and game.core.story.event == ("inside" if won else "outside")
		and story.flow.context.faction == faction and story.flow.context.battle == ("win" if won else "lose"),
		label + "：勢力と勝敗を次章へ引き継いだ")


func _press(parent: Node, title: String, prefix := false) -> bool:
	for button: Button in parent.find_children("*", "Button", true, false):
		if not button.disabled and (button.text == title or (prefix and button.text.begins_with(title))):
			button.pressed.emit()
			return true
	return false


func _remove_tree(path: String) -> void:
	for entry in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(entry))
	for entry in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(entry))
	DirAccess.remove_absolute(path)


func _check(ok: bool, text: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + text)
	return ok
