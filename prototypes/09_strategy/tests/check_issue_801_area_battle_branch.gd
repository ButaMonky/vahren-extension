# 区域に入った人数で地図ギミックが始まり、通常戦闘から章の結末へ合図が届くか調べる。
extends SceneTree

const MapModel := preload("res://scripts/battle_map.gd")
const MAP_EDITOR := preload("res://scenes/editor.tscn")
const CONDITION := 'return units_in_area(0) >= 4'
const Data := preload("res://scripts/data_loader.gd")
const BattleTime := preload("res://scripts/battle_time.gd")
const AREA := Rect2i(4, 4, 7, 6)
const STRATEGY_SCENE := "res://scenes/strategy.tscn"
const BATTLE_SCENE := "res://scenes/main.tscn"
const EVENT_ID := "bridge_promise"
var run_id := "%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
var game_path := "user://gimmick-area-%s.json" % run_id
var save_path := "user://gimmick-area-%s.work.json" % run_id
var recent_path := "user://gimmick-area-recent-%s.json" % run_id
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


# 作者画面で条件を保存し、同じ地図で合図を出す場合と出さない場合を比べる。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	if await _author_condition():
		await _battle(false)
		await _battle(true)
	for path: String in [save_path, game_path, recent_path]:
		if FileAccess.file_exists(path):
			_check(DirAccess.remove_absolute(path) == OK, "試験用ファイルを片付ける " + path.get_file())
	print("区域の条件を例から選んで書き出す試験 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 開始条件と合図を作者画面で設定し、作業地図を開き直して書き出す。
func _author_condition() -> bool:
	var map := MapModel.blank_dict(24, 18)
	map.deploy = [
		{"name":"西の出撃","role":"attack","dir":"west","rect":[[1,3],[3,5]]},
		{"name":"東の守備","role":"defend","rect":[[19,13],[21,15]]},
	]
	map.areas = {"Probe area": [[4, 4], [10, 9]]}
	map.gimmicks = [EVENT_ID]
	map.gimmick_scripts = {EVENT_ID: {"name": "約束の雨", "start": {"type": "time", "t": 0.5},
		"tracks": [{"type": "rain", "keys": [[0.0, 0.8], [5.0, 0.8]]}]}}
	var editor := MAP_EDITOR.instantiate()
	root.add_child(editor)
	editor.files.recent_path = recent_path
	await process_frame
	editor._open_dict(map)
	editor.set_mode("gimmick")
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	tool.select_event(0)
	await process_frame
	var signal_field := editor.find_child("GimmickResultSignal", true, false) as LineEdit
	if signal_field != null:
		signal_field.text = "AREA_SIGNAL"
		signal_field.text_submitted.emit(signal_field.text)
	_check(tool.doc().get("result_signal") == "AREA_SIGNAL", "作者画面から戦果への合図を設定する")
	var source := editor.find_child("GimmickTriggerLua", true, false) as CodeEdit
	var ok := _check(source != null, "ギミックの発生条件にLua欄がある")
	if ok:
		var fold := source.get_parent().get_parent() as FoldableContainer
		fold.folded = false
		var area := editor.find_child("GimmickTriggerArea", true, false) as OptionButton
		area.select(1)
		_check(area.get_selected_metadata() == "Probe area", "区域の名前を一覧から選ぶ")
		await process_frame
		ok = await _insert_reference(source)
	if ok:
		_check(source.text == CONDITION and not tool.doc().has("trigger"), "区域条件の例がそのまま入り、適用前は台本を変更しない")
		var apply_button := editor.find_child("GimmickTriggerApply", true, false) as Button
		apply_button.pressed.emit()
		ok = _check(tool.doc().get("trigger", {}).get("lua") == CONDITION and tool.doc().trigger.area == "Probe area", "区域の人数を読む条件を作者画面で適用する")
	if ok:
		ok = _check(editor._save(save_path) and editor._read_tab(save_path, false) >= 0,
			"作業地図を保存して開き直す")
	if ok:
		tool.select_event(0)
		await process_frame
		_check(preload("res://scripts/map_check.gd").run(editor.map).is_empty(), "地図検査の注意はゼロ")
		ok = _check(editor._export_map(game_path) and FileAccess.file_exists(game_path), "ゲーム用の地図を書き出す") and ok
		var reopened := editor.find_child("GimmickTriggerLua", true, false) as CodeEdit
		ok = _check(reopened != null and reopened.text == CONDITION and tool.doc().trigger.lua == CONDITION and tool.doc().trigger.area == "Probe area" and tool.doc().start.t == 0.5 and tool.doc().result_signal == "AREA_SIGNAL",
			"開き直した地図のLua欄と台本に条件が残る")
	editor.queue_free()
	await process_frame
	return ok


# Lua欄から開いたギミック用の一覧で、区域の人数を読む例を挿入する。
func _insert_reference(source: CodeEdit) -> bool:
	var help := source.get_parent().find_child("LuaSourceReference", true, false) as Button
	if not _check(help != null and help.is_visible_in_tree(), "展開したLua欄の関数一覧を開ける"):
		return false
	help.pressed.emit()
	await process_frame
	var reference := source.get_node_or_null("LuaAuthorReference")
	if not _check(reference != null, "Lua欄から関数一覧を開く"):
		return false
	var context := reference.find_child("LuaReferenceContext", true, false) as OptionButton
	var rows := reference.find_child("LuaReferenceEntries", true, false) as ItemList
	var example := reference.find_child("LuaReferenceExample", true, false) as TextEdit
	var insert := reference.find_child("LuaReferenceInsert", true, false) as Button
	if not _check(context.get_selected_metadata() == "gimmick", "ギミックの開始条件に使う関数を表示する"):
		return false
	for i in rows.item_count:
		if rows.get_item_text(i).begins_with("units_in_area(team)"):
			rows.select(i)
			rows.item_selected.emit(i)
			var snippet := example.text
			if not _check(snippet == CONDITION and not insert.disabled, "区域の人数を読む条件と挿入ボタンがある"):
				return false
			insert.pressed.emit()
			await process_frame
			return _check(source.text == snippet, "例をLua欄に挿入する")
	return _check(false, "ギミックの関数一覧から units_in_area(team) を選べる")


# 書き出した区域条件の地図を、合図あり・なしで分岐する章に組み込む。
func _area_scenario(map_source: String) -> Dictionary:
	var doc: Dictionary = Data.load_json("res://data/strategy/city_workshop.json")
	for base: Dictionary in doc.bases:
		if base.id == "workshop_city":
			base.maps.default = map_source
			base.battle_time_limit_sec = 5
			base.battle_gimmicks = []
	for person: Dictionary in doc.persons:
		match person.id:
			"pilot": person.troops = 2
			"escort", "keeper": person.troops = 0
	doc.events[0].start = "siege"
	doc.events[0].nodes = [
		{"id": "siege", "kind": "battle", "base": "workshop_city",
			"win": "signal", "lose": "signal", "timeout": "signal"},
		{"id": "signal", "kind": "branch", "lua": 'return battle_signal("AREA_SIGNAL")',
			"yes": "activated", "no": "waiting"},
		{"id": "activated", "kind": "end", "text": "区域に到達した。"},
		{"id": "waiting", "kind": "end", "text": "区域に到達していない。"},
	]
	return doc


# 通常の出撃で区域に3人を入れ、設定した待ち時間を過ぎても不発を保つことを確かめる。
func _enter_area_battle(game: Node, label: String) -> Dictionary:
	if not _check(game._story_view != null and _press(game._story_view, "戦略地図へ"),
			label + "で章の出撃待ちに進む"):
		return {}
	# 見本が選ぶ天気を固定し、試験対象以外の天候ギミックを除く。
	game.core.weather["center"] = "clear"
	var attack: Dictionary = game.core.make_attack(["pilot", "escort"], "workshop_city")
	attack.seed = 711
	game._open_battle_dialog(attack, "attack")
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), label + "で通常戦闘を選ぶ"):
		return {}
	var battle := await _wait_for_scene(BATTLE_SCENE)
	if not _check(battle != null, label + "で戦闘画面を開く"):
		return {}
	battle.set_process(false)
	var sim = battle.sim
	if not _check(sim.native != null and sim.map.areas.get("Probe area") == AREA,
		label + "で書き出した地図を開く"):
		return {}
	var bridge := root.get_node("Bridge")
	var stage: Dictionary = bridge.battle_request.stage
	var first_slot: int = stage._owners.find("pilot")
	var fourth_slot: int = stage._owners.find("escort")
	if not _check(stage.weather == "clear" and stage.extra_gimmicks.is_empty()
		and first_slot >= 0 and fourth_slot >= 0, label + "で試験対象の天気と出撃部隊を使う"):
		return {}
	var first: int = sim.stage_squad_ids[first_slot]
	var fourth: int = sim.stage_squad_ids[fourth_slot]
	if not _check(sim.squad_members[first].size() == 3 and sim.squad_members[fourth].size() == 1
		and _area_count(sim) == 0, label + "で3人と1人が区域の外に配置される"):
		print("positions ", sim.pos)
		return {}
	if sim.auto_teams[0]:
		_key(KEY_C)
	if not _check(not sim.auto_teams[0], label + "でCキーから手動指揮に切り替える"):
		return {}
	if not _move(battle, first, Vector2i(7, 7)):
		return {}
	while sim.tick < sim.time_limit_ticks() and _area_count(sim) < 3 and sim.winner == -1:
		sim.step()
	if not _check(_area_count(sim) == 3 and sim.battle_signals().is_empty(),
			label + "で移動命令により3人が入り、合図は出ない"):
		print("tick ", sim.tick, " positions ", sim.pos, " log ", sim.order_log)
		return {}
	for i in 16:
		sim.step()
	if not _check(_area_count(sim) == 3 and sim.gimmicks.gimmicks.is_empty(),
			label + "で0.5秒以上たっても3人では発生しない"):
		return {}
	return {"battle": battle, "fourth": fourth}


# 次の部隊を区域へ移動させ、人数が4人になった刻みを取得する。
func _send_fourth_to_area(battle: Node, fourth: int) -> int:
	if not _move(battle, fourth, Vector2i(9, 7)):
		return -1
	var sim = battle.sim
	while sim.tick < sim.time_limit_ticks() and _area_count(sim) < 4 and sim.winner == -1:
		sim.step()
	if not _check(_area_count(sim) == 4 and sim.battle_signals().is_empty(),
			"4人目が入った刻みでは合図はまだ出ない"):
		print("tick ", sim.tick, " positions ", sim.pos, " log ", sim.order_log)
		return -1
	return sim.tick


# 通常の出撃から2部隊に移動命令を出し、戦略で結末を確認する。
func _battle(send_fourth: bool) -> void:
	var branch := "activated" if send_fourth else "waiting"
	var label := "4人の戦闘" if send_fourth else "3人の戦闘"
	var bridge := root.get_node("Bridge")
	bridge.core = null
	if not _check(change_scene_to_file(STRATEGY_SCENE) == OK, label + "で戦略画面を起動する"):
		return
	var game := await _wait_for_scene(STRATEGY_SCENE)
	if not _check(game != null, label + "で戦略画面が開く"):
		return
	game._workshop_scenario = _area_scenario(game_path)
	game._start_new("blue")
	var started := await _enter_area_battle(game, label)
	if started.is_empty():
		return
	var battle: Node = started.battle
	var sim = battle.sim
	if send_fourth:
		var arrival := _send_fourth_to_area(battle, int(started.fourth))
		if arrival < 0:
			return
		while sim.tick < arrival + 17 and sim.battle_signals().is_empty():
			sim.step()
		print("4人目の到達 %d、合図 %d" % [arrival, sim.tick])
		# 区域判定は次の刻みで成立し、その後15刻み待つ。
		_check(sim.tick - arrival == 16 and sim.battle_signals() == ["AREA_SIGNAL"]
			and sim.gimmicks.gimmicks.size() == 1, "条件成立から15刻み後に一度だけ発生する")
	while sim.tick < sim.time_limit_ticks() and sim.winner == -1:
		sim.step()
	var expected_signals := ["AREA_SIGNAL"] if send_fourth else []
	var expected_events := 1 if send_fourth else 0
	print("%sの戦果 %d、刻み %d、合図 %s" % [label, sim.winner, sim.tick, sim.battle_signals()])
	if not _check(sim.winner == BattleTime.TIMEOUT_WINNER and sim.battle_signals() == expected_signals
		and sim.gimmicks.gimmicks.size() == expected_events,
			label + "で時間切れの時点に期待した合図だけが残る"):
		return
	_key(KEY_ENTER)
	game = await _wait_for_scene(STRATEGY_SCENE)
	if not _check(game != null and game.core.story.battle_timed_out
		and game.core.last_battle_facts.battle_signals == expected_signals,
		label + "でEnterから戦果と合図が戦略に届く"):
		return
	if not _check(_press(game.dialog, "閉じる [Esc]"), label + "で戦果画面を閉じる"):
		return
	var deadline := Time.get_ticks_msec() + 5000
	while game._story_view == null and Time.get_ticks_msec() < deadline:
		await process_frame
	var expected_text := "区域に到達した。" if send_fourth else "区域に到達していない。"
	_check(game._story_view != null and game._story_view.flow.current_id == branch
		and _displays(game._story_view, expected_text), label + "で合図の有無に応じた章の結末を表示する")


# シーンが開かない回帰を、試験の停止ではなく失敗として扱う。
func _wait_for_scene(path: String) -> Node:
	var deadline := Time.get_ticks_msec() + 5000
	while current_scene == null or current_scene.scene_file_path != path:
		if Time.get_ticks_msec() >= deadline:
			return null
		await process_frame
	return current_scene


# 戦場の座標から区域内の味方を数える。
func _area_count(sim) -> int:
	var count := 0
	for unit in sim.n:
		if sim.alive[unit] and sim.team[unit] == 0 and AREA.has_point(Vector2i(sim.pos[unit])):
			count += 1
	return count


# 通常の部隊選択と右クリックで指定マスへ移動させる。
func _move(battle: Node, squad: int, cell: Vector2i) -> bool:
	_key(KEY_ESCAPE)
	for i in range(battle.sim.squad_n):
		_key(KEY_E)
		if battle.view.selected.has(squad):
			break
	if not _check(battle.view.selected.has(squad), "Eキーで目的の部隊を選ぶ"):
		return false
	var height: float = battle.view.renderer.ground_at(cell.x, cell.y)
	var world: Vector2 = battle.view.world(cell.x, cell.y, height)
	var pixel := root.get_canvas_transform() * world
	if not _check(root.get_visible_rect().has_point(pixel), "移動先のクリック位置が戦場の画面内にある"):
		return false
	var before: int = battle.sim.order_log.size()
	for pressed: bool in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_RIGHT
		mouse.pressed = pressed
		mouse.position = pixel
		mouse.global_position = pixel
		root.push_input(mouse, true)
	var orders: Array = battle.sim.order_log
	return _check(orders.size() == before + 1 and orders.back()[1] == squad
		and orders.back()[2] == "move" and orders.back()[3].distance_to(Vector2(cell)) < 0.1, "右クリックで通常の移動命令を1件だけ発行する")


# 画面へキーの押下と解放を送る。
func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = pressed
		root.push_input(key, true)


# 表示中の操作ボタンを押す。
func _press(panel: Node, label: String) -> bool:
	if panel != null:
		for button: Button in panel.find_children("*", "Button", true, false):
			if button.is_visible_in_tree() and not button.disabled and button.text == label:
				button.pressed.emit()
				return true
	return false


# 章画面に表示中の結末の文章を確認する。
func _displays(story: Control, value: String) -> bool:
	for label: Label in story.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text == value:
			return true
	return false


# 画面操作ごとに確認名を出し、成否を集計する。
func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + label)
	return ok
