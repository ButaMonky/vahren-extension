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
	_check_assets(work)
	_check_branches(doc)
	await _play_routes()
	_finish()


# 実作品に入った攻城地図と野戦地図を使って持ち運びを検査する。
func _check_assets(work: Document) -> void:
	_check(work.asset_issues().is_empty() and FileAccess.file_exists(Loader.battle_map_path(SIEGE)),
		"新しい攻城地図を含む作品の素材を解決できる")
	var copy := Document.new()
	copy.data = work.data.duplicate(true)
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
		and _base(reopened.data, "tide_keep").maps.default.begins_with(moved)
		and reopened.data.persons == work.data.persons, "移動先で背景、野戦、攻城と配属を解決する")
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
		var core = Strategy.make_core(doc)
		core.new_game(643)
		var flow := Flow.new()
		flow.apply_world_changes = core.apply_world_changes
		flow.world_state = func() -> Dictionary:
			return Flow.world_facts(core.bases.values(), core.persons.values(), {})
		if not _check(flow.start(gate) and flow.current_id == "watch_takeover_scene"
				and core.faction("shore_watch").leader_person == "haku"
				and core.bases.signal_post.owner == "sill_order" and core.persons.ren.faction == "sill_order",
				"%s の攻城前の章が実際に指揮交代と移管を行う" % side):
			continue
		_check(flow.next() and flow.current_id == side + "_siege_pending", "%s の攻城は浮上前に停止" % side)
		# #601 が今後適用する浮上後の状態だけを用意する。
		core.bases.tide_keep.owner = "sill_order"
		core.persons.razu.base = "tide_keep"
		core.persons.muro.base = "tide_keep"
		_check(flow.resume(gate, {"node": "watch_takeover_scene"}) and flow.next()
			and flow.chapter_exit(gate).get("event") == side + "_siege",
			"%s の浮上条件が揃った場合はその勢力の攻城へ進める" % side)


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
		_check(game.core.faction("shore_watch").get("leader_person") == "osagi"
			and game.core.bases.signal_post.owner == "shore_watch" and game.core.persons.ren.faction == "shore_watch",
			"%s の開始時はオサギが番衆を率い、合図塔とレンも番衆に属する" % prefix)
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
		var ren_expected: Dictionary = game.core.persons.ren.duplicate(true)
		ren_expected.faction = "sill_order"
		var tower_expected: Dictionary = game.core.bases.signal_post.duplicate(true)
		tower_expected.owner = "sill_order"
		var osagi_before: Dictionary = game.core.persons.osagi.duplicate(true)
		var salt_before: Dictionary = game.core.bases.salt_store.duplicate(true)
		if not _check(_press(game._story_view, "道を開く") and _press(game._story_view, "次へ")
				and _press(game._story_view, "閉じる")
				and game._story_view.flow.current_id == "watch_takeover_scene",
				"%s が開通後に実際の乗っ取りへ進む" % prefix):
			return
		_check(game.core.faction("shore_watch").leader_person == "haku"
			and game.core.persons.ren == ren_expected and game.core.bases.signal_post == tower_expected,
			"%s の章で指揮を交代し、合図塔とレンの隊だけを移管" % prefix)
		_check(game.core.persons.osagi == osagi_before and game.core.bases.salt_store == salt_before
			and game.core.bases[field].owner == faction, "%s の章でオサギ・塩倉番所・野戦の領有を保持" % prefix)
		var restore = Strategy.make_core(game.core.scenario)
		var state: Dictionary = JSON.parse_string(JSON.stringify(game.core.to_dict()))
		if not _check(restore.from_dict(state).is_empty(), "%s の戦略保存を読み直せる" % prefix):
			return
		bridge.core = restore
		game._after_load()
		_check(restore.bases[town].name == new_name and restore.roads[field].has(slip)
			and not restore.roads[other_field].has(other_slip) and not restore.roads[slip].has("tide_keep"),
			"%s の再開で改名と選んだ側の開通を保持" % prefix)
		_check(restore.faction("shore_watch").leader_person == "haku"
			and restore.persons.ren.faction == ren_expected.faction and restore.persons.ren.base == ren_expected.base
			and int(restore.persons.ren.troops) == int(ren_expected.troops)
			and restore.persons.ren.battle_skill == ren_expected.battle_skill
			and restore.bases.signal_post.owner == tower_expected.owner
			and restore.persons.osagi.faction == osagi_before.faction
			and restore.bases.salt_store.owner == salt_before.owner, "%s の再開でも指揮と隊・拠点の所属を保持" % prefix)
		_check(JSON.stringify(restore.log_lines) == JSON.stringify(state.log),
			"%s の再開で移管や指揮交代の記録を二重に残さない" % prefix)
		if not _check(game._story_view.flow.current_id == "watch_takeover_scene"
				and _press(game._story_view, "次へ") and _press(game._story_view, "次へ")
				and game._story_view.flow.current_id == prefix + "_blocked"
				and _press(game._story_view, "閉じる"), "%s は浮上前の区切りで戦略地図に戻る" % prefix):
			return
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
