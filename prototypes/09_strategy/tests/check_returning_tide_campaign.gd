# 返し潮の灯台を作品として開き、両勢力の野戦と現在の制作区間を確かめる。
extends SceneTree

const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const CAMPAIGN := "res://data/strategy/returning_tide_campaign.json"
const SIEGE := "maps/siege_tide_keep.json"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var work := Document.new()
	if not _check(work.open(CAMPAIGN) == OK, "作品を読み込める　%s" % work.problem):
		_finish()
		return
	var doc := work.data
	var roster: Dictionary = Loader.load_json("res://data/strategy/fixtures/returning_tide_roster.json")
	_check(doc.bases.size() == 10 and doc.factions.size() == 4 and doc.closed_roads.size() == 4,
		"台本の拠点10件、勢力4件、開通待ち4件がある")
	_check(doc.persons == roster.persons and doc.unit_defs == roster.unit_defs and doc.battle_skills == roster.battle_skills,
		"#642 の人材、兵種と技がそのまま作品に入る")
	_check(_base(doc, "tide_keep").maps.default == SIEGE, "本体担当の攻城地図を参照")
	var available := FileAccess.file_exists(Loader.battle_map_path(SIEGE))
	_check_assets(work, available)
	_check_branches(doc)
	await _play_routes()
	_finish()


# 実作品の検査と、攻城地図を差し替えた確認用の持ち運びを区別する。
func _check_assets(work: Document, siege_available: bool) -> void:
	var missing := work.asset_issues()
	_check(missing.is_empty() if siege_available else (
		missing.size() == 1 and missing[0].original_path == SIEGE
	), "欠落は取り込み待ちの攻城地図だけ")
	var copy := Document.new()
	copy.data = work.data.duplicate(true)
	if not siege_available:
		_base(copy.data, "tide_keep").maps.default = "maps/st_castle.json"
	var notices := Inspector.inspect(copy.data)
	for entry: Dictionary in notices:
		print("作品検査　", entry.get("message", str(entry)))
	_check(notices.is_empty(), "参照と結末の作品検査")
	copy.data.map_image = ProjectSettings.globalize_path(Loader.battle_map_path(copy.data.map_image))
	for id: String in ["west_reed", "east_flat", "tide_keep"]:
		var base := _base(copy.data, id)
		base.maps.default = ProjectSettings.globalize_path(Loader.battle_map_path(base.maps.default))
	var folder := OS.get_temp_dir().path_join("returning-tide-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if not _check(copy.export_portable(folder) == OK, "背景と戦場を作品フォルダーへ同梱　%s" % copy.problem):
		return
	var moved := folder + "-moved"
	if not _check(DirAccess.rename_absolute(folder, moved) == OK, "別の場所へ作品フォルダーを移す"):
		return
	var reopened := Document.new()
	if not _check(reopened.open(moved.path_join(Document.Assets.FILE_NAME)) == OK,
			"移設した作品を開く　%s" % reopened.problem):
		return
	_check(reopened.data.get("portable_assets") == 1 and reopened.asset_issues().is_empty()
		and reopened.data.map_image.begins_with(moved) and _base(reopened.data, "east_flat").maps.default.begins_with(moved)
		and reopened.data.persons == work.data.persons, "移動先で背景、戦場と配属を解決する")
	print("移設確認用の作品　", moved)


func _check_branches(doc: Dictionary) -> void:
	for chapter: String in ["w_field", "e_field", "w_siege", "e_siege"]:
		var source := _event(doc, chapter)
		var battle: Dictionary = source.nodes.filter(func(node: Dictionary) -> bool: return node.kind == "battle")[0]
		for result: String in ["win", "lose", "retreat", "timeout"]:
			var flow := Flow.new()
			flow.start(source, {"faction": "boat_union", "world": {"base_owners": {battle.base: "boat_union"}}})
			flow.next()
			var routed: bool = flow.current_id == battle.id and flow.resolve_battle(
				result == "win", result == "retreat", result == "timeout")
			var expected := chapter + "_win_result" if result == "win" else battle[result] as String
			_check(routed and flow.current_id == expected, "%s/%s の専用の行き先" % [chapter, result])
	for side: String in ["w", "e"]:
		var gate := _event(doc, side + "_ready")
		var flow := Flow.new()
		_check(flow.start(gate) and flow.current_id == side + "_siege_pending", "%s の攻城は前提成立前に停止" % side)
		var state := {"world": {"base_owners": {"signal_post": "sill_order", "tide_keep": "sill_order"},
			"person_bases": {"razu": "tide_keep", "muro": "tide_keep"}}}
		_check(flow.start(gate, state) and flow.chapter_exit(gate).get("event") == side + "_siege",
			"%s の前提成立後はその勢力の攻城へ進める" % side)


# 作者画面の読み込みと試遊から勢力を選び、実際の野戦結果を章に戻す。
func _play_routes() -> void:
	var bridge := root.get_node("Bridge")
	bridge.core = null
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	for west: bool in [true, false]:
		var prefix := "w" if west else "e"
		var faction := "boat_union" if west else "beacon_watch"
		var name_prefix := "汐杭の舟組" if west else "岬守の烽火隊"
		var field := "west_reed" if west else "east_flat"
		var slip := "west_slip" if west else "east_slip"
		var other_field := "east_flat" if west else "west_reed"
		var other_slip := "east_slip" if west else "west_slip"
		var town := "west_quay" if west else "east_lodge"
		var new_name := "返し潮の船渠" if west else "三灯の詰所"
		var main := ["saya", "w_line"] if west else ["toma", "e_line"]
		var scout := "fumi" if west else "sui"
		game._open_strategy_workshop()
		var workshop: Editor
		for child: Node in game.get_children():
			if child is Editor and not child.is_queued_for_deletion():
				workshop = child
		if not _check(workshop != null, "%s の作者画面" % prefix):
			return
		workshop._load(CAMPAIGN)
		if not _check(_press(workshop, "試遊") and _press(game.dialog, name_prefix, true)
				and game.core.player_faction() == faction, "%s の試遊タイトルで勢力を選ぶ" % prefix):
			return
		_check(not game.core.roads[field].has(slip) and not game.core.roads[slip].has("tide_keep"),
			"%s の開始時は山道と城への道が閉じている" % prefix)
		if not _check(_press(game._story_view, "次へ") and _press(game._story_view, "戦略地図へ")
				and game.core.story.get("base") == field, "%s の章から野戦の出撃を待つ" % prefix):
			return
		var small_attack: Dictionary = game.core.make_attack([scout], field)
		small_attack.seed = 643
		var scout_result := Battle.run_auto(Battle.build_stage(game.core, small_attack, "attack"))
		_check(scout_result.winner == "defend" and not scout_result.get("timeout", false),
			"%s の伝令による単独出撃は野戦で敗北する" % prefix)
		var attack: Dictionary = game.core.make_attack(main, field)
		attack.seed = 643
		var stage := Battle.build_stage(game.core, attack, "attack")
		_check(stage.map == _base(game.core.scenario, field).maps.default
			and stage.sides["0"].dir == ("west" if west else "east") and stage.time_limit_sec == 180,
			"%s の作品地図・出撃方向・制限時間を使う" % prefix)
		var result := Battle.run_auto(stage)
		game._show_result(attack, result)
		game._close_dialog()
		game._process(0.0)
		if not _check(result.winner == "attack" and game.core.bases[field].owner == faction
				and _press(game._story_view, "閉じる"), "%s が野戦に勝ち領有して再開発章に入る" % prefix):
			return
		_check(game.core.bases[town].name == new_name and game.core.bases[town].map_appearance == "city",
			"%s の街が同じ拠点IDで改名し、外観が変わる" % prefix)
		_check(_press(game._story_view, "次へ") and _press(game._story_view, "地図を見直す")
			and _press(game._story_view, "次へ") and not game.core.roads[field].has(slip),
			"%s の見直しでは山道が閉じたまま" % prefix)
		if not _check(_press(game._story_view, "道を開く") and _press(game._story_view, "次へ")
				and _press(game._story_view, "閉じる") and _press(game._story_view, "次へ")
				and game._story_view.flow.current_id == prefix + "_blocked"
				and _press(game._story_view, "閉じる"), "%s が開通から制作中の区切りを経て戦略地図に戻る" % prefix):
			return
		var restore = Strategy.make_core(game.core.scenario)
		var state: Dictionary = JSON.parse_string(JSON.stringify(game.core.to_dict()))
		_check(restore.from_dict(state).is_empty() and restore.bases[town].name == new_name
			and restore.roads[field].has(slip) and not restore.roads[other_field].has(other_slip)
			and not restore.roads[slip].has("tide_keep"), "%s の再開で改名と選んだ側の開通を保持" % prefix)
		var moving: Array = restore.persons_in(field, faction).map(func(person: Dictionary) -> String:
			person.acted = false
			return person.id)
		_check(not moving.is_empty() and restore.move(moving, slip).is_empty(), "%s の開通後に山道を実際に移動できる" % prefix)
	bridge.core = null


func _base(document: Dictionary, id: String) -> Dictionary:
	return document.bases.filter(func(base: Dictionary) -> bool: return base.id == id)[0]


func _event(document: Dictionary, id: String) -> Dictionary:
	return document.events.filter(func(event: Dictionary) -> bool: return event.id == id)[0]


func _press(node: Node, label: String, prefix := false) -> bool:
	if node == null:
		return false
	if node is Button and not node.disabled and (node.text.begins_with(label) if prefix else node.text == label):
		node.pressed.emit()
		return true
	for child: Node in node.get_children():
		if _press(child, label, prefix):
			return true
	return false


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
	return ok


func _finish() -> void:
	print("返し潮の灯台　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))
