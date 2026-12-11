# 返し潮の灯台を作品として開き、両勢力の野戦と現在の制作区間を確かめる。
extends SceneTree

const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const KEEP_COURT := Rect2(Vector2(23, 14), Vector2(23, 19))
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const CAMPAIGN := "res://data/strategy/returning_tide_campaign.json"
const SIEGE := "maps/siege_tide_keep.json"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.borderless = true
		root.size = Vector2i(1920, 1080)
	var work := Document.new()
	if not _check(work.open(CAMPAIGN) == OK, "作品を読み込める　%s" % work.problem):
		_finish()
		return
	var doc := work.data
	var roster: Dictionary = Loader.load_json("res://data/strategy/fixtures/returning_tide_roster.json")
	_check(doc.bases.size() == 10 and doc.factions.size() == 4 and doc.closed_roads.size() == 2,
		"台本の拠点10件、勢力4件、開通待ちの山道2件がある")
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
	for event: Dictionary in copy.data.events:
		for node: Dictionary in event.nodes:
			if node.kind == "shot":
				for track: Dictionary in node.shot.tracks:
					if track.kind == "background":
						track.source = ProjectSettings.globalize_path(track.source)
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
	var paths := {}
	for side: String in ["w", "e"]:
		var event := _event(reopened.data, side + "_ready")
		for node: Dictionary in event.nodes:
			if node.kind == "shot":
				for track: Dictionary in node.shot.tracks:
					if track.kind == "background":
						paths[track.source] = true
	_check(paths.size() == 2 and paths.keys().all(func(path: String) -> bool:
		return path.begins_with(moved) and FileAccess.file_exists(path)), "両勢力の浮上前後の絵も移設先で解決する")
	print("移設確認用の作品　", moved)


func _check_branches(doc: Dictionary) -> void:
	for chapter: String in ["w_field", "e_field", "w_siege", "e_siege"]:
		var source := _event(doc, chapter)
		var battle: Dictionary = source.nodes.filter(func(node: Dictionary) -> bool: return node.kind == "battle")[0]
		var faction := "boat_union" if chapter.begins_with("w_") else "beacon_watch"
		for result: String in ["win", "lose", "retreat", "timeout"]:
			var flow := Flow.new()
			flow.start(source, {"faction": faction, "world": {"base_owners": {battle.base: faction}}})
			flow.next()
			var routed: bool = flow.current_id == battle.id and flow.resolve_battle(
				result == "win", result == "retreat", result == "timeout")
			var expected := chapter + "_win_result" if result == "win" else battle[result] as String
			_check(routed and flow.current_id == expected, "%s/%s の専用の行き先" % [chapter, result])
	for side: String in ["w", "e"]:
		var event := _event(doc, side + "_ready")
		var rise: Dictionary = event.nodes.filter(func(node: Dictionary) -> bool: return node.kind == "shot")[0]
		var tracks: Array = rise.shot.tracks
		_check(Cuts.validate(rise.shot).is_empty() and tracks.size() == 5
			and tracks[1].keys.opacity[0][1] == 0 and tracks[1].keys.opacity[1][1] == 1
			and tracks[4].properties.text.contains("灯台城"), "%s の浮上に絵の切替と字幕がある" % side)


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
		_check(not game.core.is_base_visible("tide_keep") and not game.core.roads[field].has(slip)
			and not game.core.roads[slip].has("tide_keep") and not game.core.roads[other_slip].has("tide_keep"),
			"%s の開始時は城が非公開で、山道と城への道が使えない" % prefix)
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
		game = await _fight_and_return(game, attack, stage)
		if not _check(game != null and game.core.bases[field].owner == faction
				and _press(game._story_view, "閉じる"), "%s が通常戦闘で野戦に勝ち領有して再開発章に入る" % prefix):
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
				and _press(game._story_view, "次へ") and game._story_view.flow.current_id == prefix + "_fortress_rise"
				and not game.core.is_base_visible("tide_keep") and game.core.persons.razu.base == "shoal_mooring",
				"%s の浮上演出の間は城と攻城対象が公開されない" % prefix):
			return
		if west:
			await _capture_rise(game._story_view)
			game._story_view._process(float(game._story_view.flow.current().shot.duration))
		elif not _check(_press(game._story_view, "次へ"), "%s の浮上演出を次へで飛ばせる" % prefix):
			return
		if not _check(game._story_view.flow.current_id == prefix + "_landing_notice"
				and game.core.is_base_visible("tide_keep") and game.core.bases.tide_keep.revealed_from == slip
				and game.core.roads[slip].has("tide_keep") and not game.core.roads[other_slip].has("tide_keep")
				and game.core.persons.razu.base == "tide_keep" and game.core.persons.muro.base == "tide_keep",
				"%s の Lua で城と守備隊を公開し、選んだ陣営の桟橋だけを開く" % prefix):
			return
		var published = Strategy.make_core(game.core.scenario)
		var published_state: Dictionary = JSON.parse_string(JSON.stringify(game.core.to_dict()))
		if not _check(published.from_dict(published_state).is_empty()
				and published.is_base_visible("tide_keep") and published.roads[slip].has("tide_keep")
				and not published.roads[other_slip].has("tide_keep") and published.persons.muro.base == "tide_keep",
				"%s の公開した城と桟橋、守備隊が再開後も残る" % prefix):
			return
		bridge.core = published
		game._after_load()
		if not _check(game._story_view.flow.current_id == prefix + "_landing_notice"
				and _press(game._story_view, "次へ") and _press(game._story_view, "閉じる")
				and _press(game._story_view, "次へ") and _press(game._story_view, "戦略地図へ")
				and game.core.story.get("base") == "tide_keep", "%s が再開後、城攻めの出撃待ちへ進む" % prefix):
			return
		var army: Array = _prepare_siege(game, field, slip, main)
		if army.is_empty():
			return
		var sortie: Dictionary = game.core.make_attack(army, "tide_keep")
		sortie.seed = 643
		var siege := Battle.build_stage(game.core, sortie, "attack")
		if not _check(siege.map == SIEGE and siege.sides["0"].dir == ("west" if west else "east")
				and sortie.defenders == ["razu", "muro"], "%s の城攻めは正しい入り口と守備隊を使う" % prefix):
			return
		game = await _fight_and_return(game, sortie, siege, true)
		if not _check(game != null and game.core.bases.tide_keep.owner == faction
				and game._story_view.flow.current_id == prefix + "_siege_win_result"
				and _press(game._story_view, "閉じる")
				and game.core.story.event == ("w_end_open" if west else "e_end_three")
				and _press(game._story_view, "次へ") and _press(game._story_view, "閉じる")
				and game.core.story.is_empty(), "%s が城を取り、勢力固有の結末まで進む" % prefix):
			return
	bridge.core = null


# 実描画で保存先を渡した回だけ、浮上前後を同じ画面から記録する。
func _capture_rise(view: Node) -> void:
	var capture := OS.get_environment("VAHREN_TIDE_CAPTURE_DIR")
	if capture.is_empty() or DisplayServer.get_name() == "headless":
		return
	view.set_process(false)
	for frame: Array in [[0.8, "before"], [3.7, "after"]]:
		view._process(frame[0])
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		_check(image.get_size() == Vector2i(1920, 1080)
			and image.save_png(capture.path_join("returning-tide-" + frame[1] + ".png")) == OK,
			"浮上前後を1920×1080の実描画で記録")


# 通常の戦闘画面へ出て、エンジンの決着を戦略へ戻す。
func _fight_and_return(game: Node, attack: Dictionary, stage: Dictionary, siege := false) -> Node:
	game._open_battle_dialog(attack, "attack")
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "%s の通常戦闘を開始する" % attack.to):
		return null
	await scene_changed
	var battle := current_scene
	battle.paused = true
	var sim = battle.sim
	sim.set_auto(0, true)
	var gates: Array = sim.structures.list.filter(func(row: Dictionary) -> bool: return row.ob.id == "gate_wood")
	var direction: String = stage.sides["0"].dir
	var gate_x := 22 if direction == "west" else 46
	var selected: Array = gates.filter(func(row: Dictionary) -> bool: return floori(sim.pos[row.unit].x) == gate_x)
	if siege and not _check(selected.size() == 1 and sim.map.deploy[0 if direction == "west" else 1].rect.has_point(
			Vector2i(sim.pos[sim.squad_leader[sim.stage_squad_ids[0]]])), "%s の桟橋から攻城部隊を配置" % direction):
		return null
	var broken := -1
	var entered := -1
	var checked_checkpoint := false
	while sim.winner == -1 and sim.tick < 9000:
		sim.step()
		if siege:
			var gate: Dictionary = selected[0]
			if broken < 0 and gate.state == "broken":
				broken = sim.tick
			if entered < 0:
				for slot: int in attack.attackers.size():
					var leader: int = sim.squad_leader[sim.stage_squad_ids[slot]]
					if sim.alive[leader] == 1 and KEEP_COURT.has_point(sim.pos[leader]):
						entered = sim.tick
			if not checked_checkpoint and gate.state != "broken" and sim.hp[gate.unit] < sim.max_hp[gate.unit] and sim.winner == -1:
				checked_checkpoint = true
				var tick: int = sim.tick
				var health: float = sim.hp[gate.unit]
				var checkpoint: PackedByteArray = sim.capture_checkpoint()
				sim.step()
				_check(not checkpoint.is_empty() and sim.restore_checkpoint(checkpoint)
					and sim.tick == tick and is_equal_approx(sim.hp[gate.unit], health),
					"%s の攻城途中の保存で門の体力と刻みを復元" % direction)
	_check(sim.winner == 0, "%s の通常戦闘で攻め手が勝利（%d刻み、勝者%d）" % [attack.to, sim.tick, sim.winner])
	if siege:
		_check(checked_checkpoint and broken > 0 and entered >= broken,
			"%s の門を壊してから中庭へ入り、途中保存を通した" % direction)
		print("%s：門の破損 %d、入城 %d、決着 %d" % [direction, broken, entered, sim.tick])
	battle._back_to_strategy()
	await scene_changed
	var returned := current_scene
	returned.set_process(false)
	returned._close_dialog()
	returned._process(0.0)
	return returned


# 戦略の通常処理で行動を更新し、主力を予備隊の拠点（桟橋）へ集めて満員まで補充する。
# 野戦で元の隊長が倒れた隊は街へ下がるため、街→野戦の地点→桟橋と実際の移動で合流させる。
func _prepare_siege(game: Node, field: String, slip: String, main: Array) -> Array:
	var core = game.core
	var faction: String = core.player_faction()
	var gathered := true
	for turn: int in 4:
		var away: Array = main.filter(func(id: String) -> bool: return core.persons[id].base != slip)
		if away.is_empty():
			break
		gathered = _next_turn(core)
		for id: String in away:
			var step: String = _next_step(core, core.persons[id].base, slip, faction)
			gathered = gathered and not step.is_empty() and core.move([id], step).is_empty()
	if not _check(gathered and main.all(func(id: String) -> bool: return core.persons[id].base == slip),
			"%s の主力が道を通って開通した山道の桟橋へ集まる" % faction):
		return []
	if not _check(_next_turn(core), "%s の次の行動で主力と予備隊が出撃可能" % faction):
		return []
	var army: Array = core.persons_in(slip, faction).map(func(person: Dictionary) -> String:
		if person.troops < core.max_troops(person):
			core.hire_troops(person.id, person.troop)
		return person.id)
	_check(army.size() >= 3 and army.all(func(id: String) -> bool:
			return core.persons[id].troops == core.max_troops(core.persons[id]))
		and core.can_attack(army, "tide_keep").is_empty(),
		"%s の主力と予備隊が満員の実際の攻城候補になる" % faction)
	return army


# 自勢力の拠点だけを通る最短の道の、次の1歩を返す（無ければ空）。
func _next_step(core, from: String, goal: String, faction: String) -> String:
	var previous := {from: ""}
	var queue: Array = [from]
	while not queue.is_empty():
		var here: String = queue.pop_front()
		if here == goal:
			while previous[here] != from:
				here = previous[here]
			return here
		for next: String in core.roads[here]:
			if not previous.has(next) and core.bases[next].owner == faction:
				previous[next] = here
				queue.append(next)
	return ""


func _next_turn(core) -> bool:
	for turn: int in core.turn_order.size() + 1:
		core.end_faction_turn()
		if core.is_player_turn():
			return true
	return false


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
