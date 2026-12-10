extends SceneTree

const Data := preload("res://scripts/strategy/strategy_data.gd")
const Doc := preload("res://scripts/strategy/scenario_authoring.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Map := preload("res://scripts/battle_map.gd")
const SOURCES := ["march", "orchard", "canal", "spire", "guard"]
const BASES := ["home", "west", "south", "north", "field"]
const COUNTS := [30, 30, 30, 30, 120]
const TITLE := ["風渡の隊", "果樹園連盟", "水門の旅団", "石塔守備隊", "東原の諸隊"]

var bridge: Node
var passed := 0
var failed := 0
var work := ""
var _selected: Array = []
var delayed_orders := false
var profile_startup := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	profile_startup = "--coalition-profile" in OS.get_cmdline_user_args()
	bridge = root.get_node("Bridge")
	work = "user://coalition-sortie-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(work)
	var scenario := _scenario()
	var configured_limits := "--coalition-limits" in OS.get_cmdline_user_args()
	if configured_limits:
		scenario.main_sortie_limit = 30
		scenario.reinforcement_origin_limit = 30
	var error := Doc.validate(scenario)
	if not _check(error.is_empty(), "独自の240部隊シナリオを検証できる: " + error):
		_finish()
		return
	if not _check(not FileAccess.file_exists(bridge.save_path(0)), "空の試験用プロフィールを使う"):
		_finish()
		return
	bridge.core = Data.make_core(scenario)
	var core: RefCounted = bridge.core
	core.new_game(632)
	core.turn_index = core.turn_order.find(SOURCES[0])
	var relations := []
	for ally in SOURCES.slice(1, 4):
		relations.append([SOURCES[0], ally, "allied"])
	_check(core.apply_world_changes({"relations": relations}).is_empty(), "同盟三勢力と世界の状態を用意")
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var view := current_scene
	var ids: Array = core.persons_in(BASES[0], SOURCES[0]).map(func(person): return person.id)
	view.selected_base = BASES[0]
	view.picked = ids
	view.mode = "attack"
	view.on_map_click(view.base_pos(BASES[-1]), MOUSE_BUTTON_LEFT)
	var pick := view.dialog.find_child("SortieChooseReinforcements", true, false) as Button
	if not _check(pick != null, "通常の出撃先を選ぶと援軍一覧を開ける"):
		_finish()
		return
	pick.pressed.emit()
	var begin := Time.get_ticks_usec()
	for i in range(1, 4):
		var all := view.dialog.find_child("ReinforcementSelectBase_" + BASES[i], true, false) as Button
		if not _check(all != null, "拠点の部隊を一括で選べる " + TITLE[i]):
			_finish()
			return
		all.pressed.emit()
		for slot in 30:
			var id := _id(i, slot)
			var check := view.dialog.find_child("Reinforcement_" + id, true, false) as CheckBox
			if check != null and check.button_pressed:
				_selected.append(id)
	var confirmation := view.dialog.find_child("SortieApplyReinforcements", true, false) as Button
	var summary := view.dialog.find_child("SortieReinforcementSummary", true, false) as Label
	if not _check(_selected.size() == 90 and not confirmation.disabled and "3 / 3" in summary.text,
			"三勢力から各30部隊を画面上で選べる"):
		_finish()
		return
	if configured_limits:
		var label := view.dialog.find_child("ReinforcementOriginLimit_" + BASES[1], true, false) as Label
		_check(label != null and "30 / 30" in label.text, "派遣元ごとの上限と選択数を見ながら90部隊を選べる")
	print("援軍の拠点一括選択3回と状態確認　%.2f ms" % _ms(begin))
	var clear := view.dialog.find_child("ReinforcementClearBase_" + BASES[3], true, false) as Button
	if not _check(clear != null, "拠点単位の解除がある"):
		_finish()
		return
	clear.pressed.emit()
	_check("60 部隊・2 / 3 拠点" in summary.text, "解除でその拠点の30部隊だけを外す")
	var again := view.dialog.find_child("ReinforcementSelectBase_" + BASES[3], true, false) as Button
	again.pressed.emit()
	confirmation.pressed.emit()
	var columns: Node = view.dialog.find_child("SortieSquadColumns", true, false)
	_check(columns.find_children("FormationStrip*", "", true, false).size() == 240,
		"出撃確認に攻守240本の編成が表示される")
	var headline := columns.find_children("SortieSideTotal*", "Label", true, false)
	_check(headline.size() == 2 and headline.all(func(label): return "120 部隊・960 人" in label.text),
		"攻守の合計がスクロール前に見える")
	await _capture("sortie")
	var fight := _button(view.dialog, "戦う（戦闘画面へ）")
	if not _check(fight != null, "出撃確認から通常戦闘へ進める"):
		_finish()
		return
	if profile_startup:
		await create_timer(1.2).timeout
	begin = Time.get_ticks_usec()
	fight.pressed.emit()
	await scene_changed
	var game := current_scene
	game.set_process(false)
	var sim: RefCounted = game.sim
	game.paused = false
	if profile_startup:
		await _profile_frame("初回", sim.tick, begin, Time.get_ticks_usec())
	else:
		await process_frame
		await RenderingServer.frame_post_draw
	print("通常戦闘の最初の描画　%.2f ms" % _ms(begin))
	var reserve := _id(2, 0) if delayed_orders else ""
	var blue := 952 if delayed_orders else 960
	if not _check(sim.squad_n == blue / 8 + 120 and sim.n == blue + 960 and sim.alive_count(0) == blue and sim.alive_count(1) == 960,
			"編成のうち予備隊を除いた全員が開幕に登場"):
		_finish()
		return
	_check(_membership(sim, bridge.battle_request.stage, reserve), "開幕の人材・兵・所属に欠落や重複がない")
	game._select_all()
	_check(game.view.selected.size() == blue / 8, "通常の部隊選択で出場済みの青の部隊を選べる")
	var first: int = sim.stage_squad_ids[0]
	game.view.selected = {first: true}
	var position: Vector2 = sim.pos[sim.squad_leader[first]]
	game._command(game.view.world(position.x + 7.0, position.y, game.view.renderer.ground_at(position.x + 7.0, position.y)))
	_check(not sim.order_log.is_empty() and sim.order_log[-1][1] == first, "戦場の位置を指して出撃部隊に移動命令")
	var frames := PackedFloat64Array()
	var processes := PackedFloat64Array()
	for i in 45:
		var start := Time.get_ticks_usec()
		game._process(sim.dt)
		var updated := Time.get_ticks_usec()
		processes.append((updated - start) / 1000.0)
		if profile_startup:
			await _profile_frame("出撃後", sim.tick, start, updated)
		else:
			await process_frame
			await RenderingServer.frame_post_draw
		frames.append(_ms(start))
	_stats("通常戦闘の描画込み45フレーム", frames)
	_stats("通常戦闘の更新処理45フレーム", processes)
	await _capture("battle")
	var before: String = sim.checksum()
	begin = Time.get_ticks_usec()
	game._save_battle(false)
	_check(FileAccess.file_exists(bridge.save_path(0)), "戦闘画面の保存で通常スロット0へ書く")
	print("戦闘途中の保存　%.2f ms" % _ms(begin))
	begin = Time.get_ticks_usec()
	if not _check(bridge.load_game(0), "標準ローダーで240部隊の戦闘を再開: " + bridge.load_problem):
		_finish()
		return
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	game = current_scene
	game.set_process(false)
	sim = game.sim
	game.paused = false
	print("通常スロットからの再開　%.2f ms" % _ms(begin))
	_check(sim.checksum() == before and bridge.battle_request.attack.reinforcements.size() == 90,
		"途中再開で位置・隊列・残り時間と援軍の出発地を維持")
	if delayed_orders:
		_check(sim.pending_reserve(reserve) and sim.battle_person_state(reserve) == "absent",
			"到着前の保存から再開しても予備隊はまだ戦場にいない")
	var staged_cast := false
	var arrived_squad := -1
	var target_slot: int = bridge.battle_request.stage._owners.find(_id(4, 10)) if delayed_orders else -1
	var target_unit: int = sim.squad_leader[sim.stage_squad_ids[target_slot]] if target_slot >= 0 else -1
	var resumed_frames := PackedFloat64Array()
	while sim.winner == -1 and sim.tick < 100:
		var frame_started := Time.get_ticks_usec()
		game._process(sim.dt)
		var updated := Time.get_ticks_usec()
		if delayed_orders:
			if sim.tick == 50:
				_check(sim.pending_reserve(reserve) and sim.battle_person_state(reserve) == "absent",
					"台本の到着時刻の1刻み前まで援軍は未出場")
			if sim.tick == 51:
				arrived_squad = int(sim.stage_squad_ids[bridge.battle_request.stage._owners.find(reserve)])
				_check(arrived_squad >= 0 and sim.battle_person_state(reserve) == "alive"
					and sim.squad_members[arrived_squad].size() == 8, "台本の時刻に援軍1部隊8人が到着")
			if sim.tick == 60 and arrived_squad >= 0:
				var volleys: PackedInt32Array = sim.native.get_projectile_volleys()
				var source: int = sim.squad_leader[arrived_squad]
				for index in range(0, volleys.size(), 6):
					if volleys[index] == source and volleys[index + 1] == target_unit:
						staged_cast = true
						break
		if profile_startup:
			await _profile_frame("再開後", sim.tick, frame_started, updated)
		else:
			await process_frame
			if delayed_orders:
				await RenderingServer.frame_post_draw
		if delayed_orders:
			resumed_frames.append(_ms(frame_started))
	if delayed_orders:
		_stats("再開から時間切れまでの描画込み45フレーム", resumed_frames)
		_check(staged_cast, "台本から指定の相手に向けた技の溜めが始まる")
		_check(target_unit >= 0 and _marked_units(sim) == [target_unit], "技の印が指定した敵の隊長だけに残る")
		_check(sim.n == 1920 and arrived_squad == sim.stage_squad_ids[bridge.battle_request.stage._owners.find(reserve)]
			and _membership(sim, bridge.battle_request.stage), "到着は1回で、全240部隊が所属と人数を保つ")
	_check(sim.winner == 2 and sim.tick == 90, "3秒で時間切れし、防衛側が勝つ")
	var result := Battle.collect(sim, bridge.battle_request.stage)
	_check(result.survivors.size() == 240, "時間切れで出撃した240部隊の帰還を集計")
	game._back_to_strategy()
	await scene_changed
	var map_view := current_scene
	var result_items := map_view.dialog.find_child("BattleResultUnits", true, false) as ScrollContainer
	_check(result_items != null, "大軍の結果一覧はスクロールできる")
	await process_frame
	var close := _button(map_view.dialog, "閉じる [Esc]")
	_check(close != null and root.get_visible_rect().encloses(close.get_global_rect()),
		"240部隊の結果があっても「閉じる」が画面内にある")
	await _capture("result")
	var returned: RefCounted = bridge.core
	for ally in range(1, 4):
		var good := true
		for slot in 30:
			var id := _id(ally, slot)
			var person: Dictionary = returned.persons[id]
			good = good and person.base == BASES[ally] and person.faction == SOURCES[ally] and person.acted \
				and person.troops == result.survivors[id].troops
		_check(good, "援軍30部隊が元の所属・拠点に帰る " + TITLE[ally])
	_check(returned.bases[BASES[-1]].owner == SOURCES[-1], "制限時間終了後も守備側が領地を維持")
	_finish()


func _marked_units(sim) -> Array[int]:
	var marked: Array[int] = []
	var mark: int = sim.effect_ids.find("ferry_mark")
	if mark < 0:
		return marked
	for unit in sim.n:
		var effects: PackedInt32Array = sim.native.get_unit_effects(unit)
		for index in range(0, effects.size(), 3):
			if effects[index] == mark:
				marked.append(unit)
				break
	return marked


func _membership(sim, stage: Dictionary, reserve := "") -> bool:
	var seen := {}
	for slot in 240:
		var squad: int = sim.stage_squad_ids[slot]
		if stage._owners[slot] == reserve:
			if squad >= 0 or not sim.pending_reserve(reserve):
				return false
			continue
		if squad < 0 or seen.has(squad) or sim.squad_team[squad] != int(slot >= 120) \
				or sim.squad_members[squad].size() != 8 or sim.battle_person_state(stage._owners[slot]) != "alive":
			return false
		seen[squad] = true
	return true


func _scenario() -> Dictionary:
	var raw: Dictionary = Loader.load_json("res://data/strategy/scenario.json")
	var template_base: Dictionary = raw.bases[0].duplicate(true)
	var template_person: Dictionary = raw.persons[0].duplicate(true)
	var template_faction: Dictionary = raw.factions[0].duplicate(true)
	var path := work.path_join("field.json")
	var field := Map.blank_dict(128, 108)
	field.deploy = [
		{"role": "attack", "dir": "west", "team": 0, "rect": [[4, 4], [53, 103]]},
		{"role": "defend", "team": 1, "rect": [[74, 4], [123, 103]]}]
	if delayed_orders:
		_add_delayed_orders(raw, field)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(Map.dict_to_text(field))
	file.close()
	raw.name = "五つの旗と風渡原"
	raw.player = SOURCES[0]
	raw.bases = []
	raw.factions = []
	raw.persons = []
	raw.roads = []
	var sites := [Vector2(375, 450), Vector2(470, 260), Vector2(640, 680), Vector2(665, 220), Vector2(880, 450)]
	var colors := ["#5d9cd9", "#969e52", "#55a99a", "#a38cd0", "#c26852"]
	for i in SOURCES.size():
		var faction := template_faction.duplicate(true)
		faction.merge({"id": SOURCES[i], "name": TITLE[i], "capital": BASES[i],
			"color": colors[i], "money": 10, "neutral": false}, true)
		raw.factions.append(faction)
		var base := template_base.duplicate(true)
		base.merge({"id": BASES[i], "name": ["風渡宿", "花梨郷", "水門の港", "石塔の丘", "東原"][i],
			"owner": SOURCES[i], "x": sites[i].x, "y": sites[i].y, "tags": [],
			"maps": {"default": path}, "battle_time_limit_sec": 3}, true)
		raw.bases.append(base)
		if i != 4:
			raw.roads.append([BASES[i], BASES[-1]])
		for slot in COUNTS[i]:
			var person := template_person.duplicate(true)
			person.merge({"id": _id(i, slot), "name": "%s %02d番隊" % [TITLE[i], slot + 1],
				"base": BASES[i], "faction": SOURCES[i], "leader": "soldier",
				"troop": "soldier", "troops": 7, "level": 1}, true)
			raw.persons.append(person)
		raw.factions[-1].leader = _id(i, 0)
	if raw.start.has("base"):
		raw.start.base = BASES[0]
	return raw


# 同じ編成の1部隊を予備隊にする。既存の灯火の矢を今回の戦場の広さに合わせる。
func _add_delayed_orders(scenario: Dictionary, field: Dictionary) -> void:
	var sample: Dictionary = Loader.load_json("res://data/strategy/north_ferry_hold/scenario.json")
	scenario["effect_defs"] = sample.effect_defs
	scenario["battle_skills"] = {"ferry_signal": sample.battle_skills.ferry_signal.merged(
		{"reach": 20.0, "speed": 100.0, "distance": 22.0}, true)}
	field.areas = {"東の到着口": [[66, 51], [67, 52]]}
	field.gimmicks = ["east_signal"]
	field.gimmick_scripts = {"east_signal": {"name": "水門の合図", "tracks": [
		{"type": "person_arrival", "at": 1.7, "person": _id(2, 0), "area": "東の到着口"},
		{"type": "person_skill", "at": 2.0, "person": _id(2, 0), "target": _id(4, 10), "skill": "ferry_signal"},
	]}}


func _id(faction: int, slot: int) -> String:
	return "%s_%03d" % [SOURCES[faction], slot + 1]


func _button(host: Node, title: String) -> Button:
	for button: Button in host.find_children("*", "Button", true, false):
		if button.text == title:
			return button
	return null


func _capture(label: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var folder := OS.get_environment("VAHREN_COALITION_CAPTURE")
	if not folder.is_empty():
		root.get_texture().get_image().save_png(folder.path_join(label + ".png"))


func _ms(start: int) -> float:
	return (Time.get_ticks_usec() - start) / 1000.0


# 描画通知の間は画面側の実時間。GPUの実行時間そのものではない。
func _profile_frame(label: String, tick: int, start: int, updated: int) -> void:
	await RenderingServer.frame_pre_draw
	var draw_started := Time.get_ticks_usec()
	await RenderingServer.frame_post_draw
	var draw_finished := Time.get_ticks_usec()
	var total := (draw_finished - start) / 1000.0
	if total >= 50.0:
		print("フレーム内訳 %s %d刻み　更新 %.2f ms／描画開始まで %.2f ms／描画通知間 %.2f ms／合計 %.2f ms" % [
			label, tick, (updated - start) / 1000.0, (draw_started - updated) / 1000.0,
			(draw_finished - draw_started) / 1000.0, total])


func _stats(label: String, samples: PackedFloat64Array) -> void:
	if samples.is_empty():
		return
	samples.sort()
	print("%s　中央値 %.2f ms / p95 %.2f ms / 最大 %.2f ms" % [label,
		samples[samples.size() / 2], samples[ceili(samples.size() * 0.95) - 1], samples[-1]])


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL ", label)
	return ok


func _finish() -> void:
	var detail := "・途中到着と発技" if delayed_orders else ""
	print("同盟援軍120対120%s　成功 %d、失敗 %d" % [detail, passed, failed])
	quit(1 if failed else 0)
