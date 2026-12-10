extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const SHOT := {"duration": 1.0, "tracks": [
	{"id": "words", "kind": "caption", "start": 0.0, "end": 1.0, "properties": {"text": "隊長が倒れた。ここは任せろ。"}}],
	"markers": [{"kind": "stop", "time": 0.25, "name": "台詞を読む"}]}

var results := {}
var map_data := {}
var passed := 0
var failed := 0


func _initialize() -> void:
	await _author()
	if not map_data.is_empty():
		await _battle()
	print("戦闘中の会話停止：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _author() -> void:
	var editor = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	for i in 4:
		await process_frame
	editor._open_dict(Map.blank_dict(36, 24))
	editor.set_mode("gimmick")
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	tool.add_event()
	tool.set_event_trigger("", "", "return battle_person_state('captain') == 'defeated'")
	var menu: PopupMenu = tool._add_track.get_popup()
	for index in menu.item_count:
		if menu.get_item_text(index).begins_with("戦略演出"):
			menu.id_pressed.emit(menu.get_item_id(index))
			break
	var control := editor.find_child("BattleCutscenePause", true, false) as CheckBox
	if check(control != null and not control.button_pressed, "作者画面に戦闘を止めるチェックがあり初期値はオフ"):
		control.button_pressed = true
		var overlay := editor.find_child("BattleCutsceneOverlap", true, false) as CheckBox
		overlay.button_pressed = true
		tool.tracks()[0].shot = SHOT.duplicate(true)
		var saved: Variant = JSON.parse_string(Map.dict_to_text(editor.map_for_save()))
		if check(saved is Dictionary and saved.gimmick_scripts.values()[0].tracks[0].get("pause_battle") == true,
			"地図に保存して読み直した台本にチェックと演出が残る"):
			map_data = saved
	editor.queue_free()
	for i in 4:
		await process_frame


func _fixture() -> Sim:
	var map := Map.new()
	map.setup(map_data, results.terrains, results.rules, results.objects)
	var stage := {"_owners": ["captain", "visitor"], "time_limit_sec": 20, "squads": [
		{"team": 0, "leader": "soldier", "x": 5.5, "y": 5.5, "facing": [1, 0], "hold": true,
			"troops": [{"type": "soldier", "count": 1}]},
		{"team": 1, "leader": "soldier", "x": 30.5, "y": 20.5, "facing": [-1, 0], "hold": true, "troops": []}]}
	var tracks := Loader.load_gimmicks(map_data.gimmicks, map_data.gimmick_scripts)
	var chained: Dictionary = tracks[0].duplicate(true)
	chained.name = "続けて始まる"
	chained.tracks[0].shot = {"duration": 0.50, "tracks": SHOT.tracks}
	chained.tracks[0].shot.tracks = [{"id": "later", "kind": "caption", "start": 0.0, "end": 0.5,
		"properties": {"text": "戦いに戻るぞ。"}}]
	tracks.append(chained)
	var sim := Sim.new()
	sim.setup(map, stage, results.units, results.rules, 42, tracks, results.effects, results.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _battle() -> void:
	results = Loader.load_all()
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.paused = true
	root.add_child(game)
	game.set_process(false)
	game.sim = _fixture()
	game._setup_battle_view()
	game.camera.position = game.view.map_center()
	game.paused = false
	var sim: Sim = game.sim
	if check(sim.prepare_checkpoint(), "戦闘の途中保存を準備"):
		await _exercise(game, sim)
	game.queue_free()
	for i in 3:
		await process_frame


func _exercise(game: Node, sim: Sim) -> void:
	game.speed_i = 2
	game._process(sim.dt)
	check(not game.gimmick_view.dialogue_active(), "人材が生きている間は会話を開始しない")
	var start: int = sim.tick
	var captain: int = sim.squad_leader[sim.stage_squad_ids[0]]
	sim.native.add_hazard({"shape": "circle", "center": sim.pos[captain], "radius": 0.1,
		"t0": start + 1, "t1": start + 2, "dps": 30000.0})
	game._process(sim.dt * 8)
	if not check(game.gimmick_view.dialogue_active() and sim.tick == start + 2
		and sim.battle_person_state("captain") == "defeated", "早送りでも戦闘不能の次の刻みで直ちに止まる"):
		return
	var held: int = sim.tick
	var remaining := sim.remaining_seconds()
	var view = game.gimmick_view
	for i in 4:
		game._process(0.50)
	check(sim.tick == held and remaining == 20 and sim.remaining_seconds() == remaining
		and view._dialogue_clock.t == 0.25 and view._dialogue_continue.visible and game.view.visible,
		"戦闘時間と制限時間を止めたまま、独立した演出がクリック待ちまで進む")
	var capture := OS.get_environment("VAHREN_BATTLE_DIALOGUE_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(1920, 1080)
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		check(image.get_size() == Vector2i(1920, 1080) and image.save_png(capture) == OK, "会話待ちの画面を1920×1080で記録")
	# この試験は通常の戦略セーブ枠を持たない。失敗時も会話の操作へ戻れることを確認する。
	game._build_battle_save_bar()
	var save := game.get_node("BattleSaveLayer/BattleSaveBar").get_child(0) as Button
	save.grab_focus()
	var was_focused := save.has_focus()
	save.pressed.emit()
	check(was_focused and not save.has_focus() and view.dialogue_active() and sim.tick == held,
		"会話中の保存を押した後も Enter が保存ボタンに奪われない")
	var checkpoint := sim.capture_checkpoint()
	var view_state: Variant = JSON.parse_string(JSON.stringify({"dialogue": view.dialogue_state()}))
	var next := _fixture()
	if not check(not checkpoint.is_empty() and next.prepare_checkpoint() and next.restore_checkpoint(checkpoint),
		"クリック待ちの戦闘を保存して別の戦闘に復元"):
		return
	game.sim = next
	game._setup_battle_view()
	game._restore_battle_view(view_state)
	check(next.tick == held and view.dialogue_active() and view._dialogue_continue.visible
		and view._dialogue_clock.e > view._dialogue_clock.t, "再開後も同じ台詞でクリック待ち")
	view._dialogue_continue.pressed.emit()
	game._process(0.80)
	check(not view.dialogue_active() and next.tick == held, "次へで会話を完了し、そのフレームの戦闘時間を消費しない")
	game._process(0.15)
	check(view.dialogue_active() and view._dialogue.id == "1/0" and next.tick == held, "同じ刻みの次の演出を順番に再生")
	game._process(0.50)
	game._process(next.dt)
	check(not view.dialogue_active() and next.tick > held and view.dialogue_state().completed.size() == 2,
		"最後の会話が終わってから、元の早送り速度で戦闘を再開")
	var completed: Dictionary = view.dialogue_state()
	game._setup_battle_view()
	game._restore_battle_view({"dialogue": completed})
	game._process(next.dt)
	check(not view.dialogue_active() and view.dialogue_state().completed.size() == 2, "再開済みの場面を繰り返さない")


func check(ok: bool, label: String) -> bool:
	print(("PASS " if ok else "NG ") + label)
	if ok:
		passed += 1
	else:
		failed += 1
	return ok
