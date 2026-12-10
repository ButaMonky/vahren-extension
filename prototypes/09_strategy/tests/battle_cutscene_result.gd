# 戦略画面の通常出撃で、決着を隠す全面演出と音だけが止まるか確かめる。
extends "res://tests/editor_game_launcher.gd"
const Loader := preload("res://scripts/data_loader.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const TARGET := "workshop_city"
var bridge: Node
var game_id: String
func _run() -> void:
	bridge = root.get_node("Bridge")
	root.size = Vector2i(1920,1080)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://registered_games"))
	await _trial()
	print("DOT1161 TOTAL ",passed," FAIL ",failed)
	quit(int(failed > 0 or passed < 28))
func _open_picker() -> Node:
	change_scene_to_file(SELECTOR)
	await scene_changed
	await process_frame
	return current_scene
func _title(picker: Node) -> Node:
	if not _check(_press(picker,"LaunchSelectedGame"),"登録作品を通常タイトルから開く"): return null
	await scene_changed
	await process_frame
	return current_scene
func _key(code: Key) -> void:
	for down: bool in [true,false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = down
		root.push_input(key)
func _trial() -> void:
	var trial := ProjectSettings.globalize_path("user://battle-result-"+str(Time.get_ticks_usec()))
	var source := _fixture(trial)
	if not _check(not source.is_empty(), "試験用作品を生成"): return
	var picker := await _open_picker()
	if not _check(_press(picker,"CreateRegisteredGame"),"作品登録を開く"): return
	await process_frame
	var dialog := picker.get_node_or_null("GameRegistration")
	if not _check(dialog != null,"作品登録の画面がある"): return
	(dialog.find_child("GameRegistrationName",true,false) as LineEdit).text = "決着と演出の試験"
	(dialog.find_child("GameRegistrationBackground",true,false) as LineEdit).text = ProjectSettings.globalize_path("res://assets/illustrations/river_gate_twilight.png")
	var error: String = dialog.add_scenario(source)
	if not _check(error.is_empty(),"試験戦場を読み込む " + error): return
	var role := dialog.find_child("GameRegistrationRole_faction_blue",true,false) as LineEdit
	if not _check(role!=null,"青勢力の欄がある"): return
	role.text = "blue"
	if not _check(dialog.submit(trial),"試験作品を登録 "+str(dialog._problem.text)): return
	await process_frame
	game_id = picker._selected
	if not _check(not game_id.is_empty() and game_id != "examples","試験作品が選ばれた "+game_id): return
	var game := await _title(picker)
	if game == null: return
	game.set_process(false)
	if not _check(_press(game,"GameMenuNew") and _press(game,"GameFaction_blue"),"通常タイトルで青勢力を選ぶ"): return
	await process_frame
	if not _check(game.core != null,"通常の戦略画面へ移る"): return
	var story: Control=game._story_view
	if is_instance_valid(story):
		print("INTRO FIRST ",story.flow.current_id)
		for i:int in range(2): story._advance()
		for i:int in range(2):
			if not is_instance_valid(game._story_view): break
			var footer=game._story_view._footer
			if footer.get_child_count()>1 and footer.get_child(1) is Button:
				print("INTRO PUSH ",footer.get_child(1).text)
				footer.get_child(1).pressed.emit()
		await process_frame
	if not _check(game._story_view==null and game.core.is_player_turn(),"自分のターンが始まる"): return
	_click(game.overlay,game.base_pos("workshop_west"))
	await process_frame
	var person:ItemList=game.person_list
	var pilot:=-1
	for i:int in person.item_count:
		if person.get_item_metadata(i)=="pilot": pilot=i
	if not _check(pilot>=0,"出撃する人材が一覧にいる"): return
	_click(person,person.get_item_rect(pilot).get_center())
	await process_frame
	if not _check(person.is_selected(pilot) and _press_text(game,"出撃"),"出撃する人材を選んだ"): return
	_click(game.overlay,game.base_pos(TARGET))
	await process_frame
	if not _check(_press_text(game.dialog,"戦う（戦闘画面へ）"),"目的地を選んで戦闘へ入る"): return
	await scene_changed
	var battle:=current_scene
	battle.set_process(false)
	battle.paused=false
	var sim:Variant=battle.sim
	_check(sim!=null and sim.alive_count(0)>0 and sim.alive_count(1)>0,"双方がいる通常の戦闘が始まる")
	var v=battle.gimmick_view
	var layered := _partial_mode()
	print("DOT1161 PARTIAL=", layered)
	_check(not is_instance_valid(v._cutscene) or not v._cutscene.visible, "イベント前に演出はない")
	battle.set_process(true)
	var deadline := Time.get_ticks_msec()+33000
	var c: Control = null
	while Time.get_ticks_msec()<deadline:
		if layered and not v._cutscene_overlays.is_empty():
			c = v._cutscene_overlays.values()[0]
		elif not layered:
			c = v._cutscene
		if is_instance_valid(c) and c.visible and c.seconds>=3.4: break
		await process_frame
	if not _check(is_instance_valid(c) and c.visible, "戦闘中に演出が始まる"): return
	var sound: AudioStreamPlayer = null
	for one: AudioStreamPlayer in c._playing.values():
		if one.playing:
			sound = one
			break
	if not _check(c.draws_opaque_backdrop() != layered and is_instance_valid(sound), "決着前は指定した演出を表示し、音を再生"): return
	var sound_ref: WeakRef = weakref(sound)
	while sim.winner == -1 and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _check(sim.winner == 0, "通常戦闘で自然に勝利"): return
	await process_frame
	var settled_tick: int = sim.tick
	var title: Label = battle.end_label
	_check(title.is_visible_in_tree() and title.text.contains("勝利") and title.text.contains("[Enter]"),
		"決着の次フレームまでに勝敗と戻る案内が読める")
	_check(c.visible == layered and not v.covers_battle_view(), "全面演出だけが消え、部分演出は残る")
	_check(_sound_matches(sound_ref, layered), "覆っていた演出音だけEnterより先に停止")
	for i in range(10):
		await process_frame
	_check(c.visible == layered and not v.covers_battle_view() and sim.tick == settled_tick
		and (_sound_matches(sound_ref, layered)),
		"決着後の更新でも演出と音の状態を維持し、戦闘時計は停止")
	var core_before: RefCounted = bridge.core
	var experience_before: int = core_before.persons.pilot.exp
	var expected_result: Dictionary = Battle.collect(sim, bridge.battle_request.stage)
	var expected_troops: int = expected_result.survivors.pilot.troops
	var expected_owner: String = bridge.battle_request.attack.attacker
	var name_of_base: String = core_before.bases[TARGET].name
	var log_before: int = _takeovers(core_before, name_of_base)
	_check(core_before.bases[TARGET].owner != expected_owner and expected_result.winner == "attack"
		and expected_result.survivors.pilot.leader,"まだ戦略画面に戦果が反映されていない")
	_key(KEY_ENTER)
	await process_frame
	await process_frame
	_check(current_scene!=battle and current_scene.core!=null,"Enterで戦略画面に戻る")
	print("RETURN_OK ",current_scene!=battle and current_scene.core!=null)
	var strategy := current_scene
	_check(strategy.core == core_before and bridge.battle_result.is_empty() and bridge.battle_request.is_empty(),
		"戦果の受け渡しが終わる")
	var applied: Dictionary = strategy.core.persons.pilot
	print("DOT ONCE EXP ",experience_before," -> ",applied.exp," troops ",applied.troops,
		" owner ",strategy.core.bases[TARGET].owner," log ",_takeovers(strategy.core,name_of_base) - log_before)
	_check(applied.exp == experience_before + 1 and applied.troops == expected_troops
		and strategy.core.bases[TARGET].owner == expected_owner
		and _takeovers(strategy.core, name_of_base) == log_before + 1, "占領・残存兵・経験値が一度だけ反映")
	_key(KEY_ENTER)
	for i in range(8):
		await process_frame
	_check(strategy.core.persons.pilot.exp == experience_before + 1
		and _takeovers(strategy.core, name_of_base) == log_before + 1 and bridge.battle_result.is_empty(),
		"戻った後のEnterで戦果が重複しない")


func _takeovers(core: RefCounted, base_name: String) -> int:
	return core.log_lines.filter(func(line: String) -> bool: return line.contains(base_name+" を攻め落とした")).size()
func _click(node:Control,p:Vector2)->void:
	var pos:Vector2=node.get_global_transform_with_canvas()*p
	for down:bool in [true,false]:
		var e:=InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.position=pos
		e.global_position=pos
		e.pressed=down
		root.push_input(e,true)


# 同梱作品と合成音から、他のPCでも生成できる短い戦闘を作る。
func _fixture(folder: String) -> String:
	var source := folder.path_join("source")
	if DirAccess.make_dir_recursive_absolute(source.path_join("assets")) != OK:
		return ""
	var tone := AudioStreamWAV.new()
	tone.mix_rate = 8000
	tone.format = AudioStreamWAV.FORMAT_16_BITS
	var samples := PackedByteArray()
	samples.resize(8000 * 20 * 2)
	for i in range(8000 * 20):
		samples.encode_s16(i * 2, roundi(sin(i * 0.12) * 4000))
	tone.data = samples
	var wav_path := source.path_join("assets/tone.wav")
	if tone.save_to_wav(wav_path) != OK:
		return ""
	var cue := {"format":"vahren-gimmick", "name":"決着中の演出", "start":{"t":0.0,"type":"time"},
		"tracks":[{"type":"cutscene","at":0.0,"shot":{"duration":20.0,"tracks":[
			{"kind":"audio","id":"tone","source":wav_path,"start":0.0,"end":20.0}]}}]}
	if _partial_mode():
		cue.tracks[0].cutscene_order = 0
		cue.tracks[0].cutscene_placement = "under_hud"
	var terrain := []
	var height := []
	for i in range(18):
		terrain.append("g".repeat(24))
		height.append("0".repeat(24))
	var map := {"format":"vahren-map","version":1,"name":"決着の試験地図","size":[24,18],
		"terrain_palette":{"g":"grass"},"terrain":terrain,"height":height,"objects":[],
		"points":{},"areas":{},"zones":[],"deploy":[],"gimmicks":["gimmicks/result.json"],
		"gimmick_scripts":{"gimmicks/result.json":cue}}
	var map_path := source.path_join("assets/0001.json")
	if not _write_fixture(map_path,map):
		return ""
	var scenario: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json").duplicate(true)
	scenario.intro_events = {}
	scenario.events = []
	scenario.portable_assets = 1
	for base: Dictionary in scenario.bases:
		if base.id == TARGET:
			base.maps.default = "./assets/0001.json"
			base.erase("battle_gimmicks")
	# 先手が乱数で入れ替わらないよう、青勢力と赤勢力の行動順を離す。
	for faction: Dictionary in scenario.factions:
		if faction.id == "blue":
			faction.initiative = 95
		elif faction.id == "red":
			faction.initiative = 5
	for person: Dictionary in scenario.persons:
		if person.id == "pilot":
			person.troops = 72
			person.level = 15
	var path := source.path_join("シナリオ.json")
	return path if _write_fixture(path,scenario) else ""

func _write_fixture(path: String, data: Dictionary) -> bool:
	var file := FileAccess.open(path,FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data))
	file.close()
	return true
# 同じ通常戦闘をHUD下の部分演出で実行するときだけ使う。
func _partial_mode() -> bool:
	return OS.get_cmdline_user_args().has("--partial")

func _sound_matches(sound_ref: WeakRef, layered: bool) -> bool:
	var sound := sound_ref.get_ref() as AudioStreamPlayer
	var playing := is_instance_valid(sound) and sound.playing
	return playing == layered