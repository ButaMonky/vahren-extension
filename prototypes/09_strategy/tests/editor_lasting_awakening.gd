# 地図作者が選んだ永続覚醒を、通常戦闘の会話・戦果・保存・次の出撃から検査する。
extends "res://tests/editor_chapter_battlefield.gd"

const SKILL := "harbor_oath_arrow"
const SHOT := {"duration": 1.0, "tracks": [{"id": "oath", "kind": "caption", "start": 0.0, "end": 1.0,
	"properties": {"text": "この港は私が守る。弓を取ろう。"}}],
	"markers": [{"kind":"stop","time":0.25,"name":"港守の誓い"}]}

func _run() -> void:
	root.size = Vector2i(1920,1080)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	_bridge.settings["skip_effects"] = true
	_folder = ProjectSettings.globalize_path("user://awakening-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(_folder)
	if _check(not FileAccess.file_exists(_bridge.save_path(0)), "空のクイックセーブを使用"):
		var field := await _author_field()
		if not field.is_empty(): await _campaign(field)
		if FileAccess.file_exists(_bridge.save_path(0)): DirAccess.remove_absolute(_bridge.save_path(0))
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	_remove_tree(_folder)
	print("覚醒の戦略引き継ぎ・作者画面と実戦　成功 %d、失敗 %d" % [_passed,_failed])
	quit(int(_failed > 0))

func _author_field() -> String:
	var editor = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	for i in 3: await process_frame
	var field := Map.blank_dict(64,32)
	field.deploy = [{"name":"港の見張り台","role":"attack","dir":"west","rect":[[4,10],[7,14]]},
		{"name":"岬の陣","role":"defend","rect":[[54,10],[57,14]]}]
	editor._open_dict(field)
	editor.set_mode("gimmick")
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	tool.add_event()
	var menu: PopupMenu = tool._add_track.get_popup()
	for i in menu.item_count:
		if menu.get_item_text(i).begins_with("戦略演出"):
			menu.id_pressed.emit(menu.get_item_id(i))
			break
	var pause := editor.find_child("BattleCutscenePause",true,false) as CheckBox
	pause.button_pressed = true

	var ids := {"awakening_person":"mio","awakening_unit":"archer","awakening_skill":SKILL}
	for id: String in ids:
		var field_box := tool._props.find_child(id,true,false) as LineEdit
		if not _check(field_box != null,"覚醒の作者欄 "+id): return ""
		var node: Node = field_box
		while node != null:
			if node is FoldableContainer: node.folded = false
			node = node.get_parent()
		field_box.text = ids[id]
		field_box.text_submitted.emit(field_box.text)
	var persist := tool._props.find_child("BattleAwakeningPersistent",true,false) as CheckBox
	if not _check(persist != null and not persist.button_pressed,"「戦闘後も兵種・技を引き継ぐ」は初期オフ"): return ""
	persist.button_pressed = true
	tool.tracks()[0].at = 0.4
	tool.tracks()[0].shot = SHOT.duplicate(true)
	var saved: Dictionary = editor.map_for_save()
	var path := _folder.path_join("誓いの見張り台.json")
	_write(path,saved)
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var track: Dictionary = source.gimmick_scripts.values()[0].tracks[0]
	var ok := _check(track.get("awakening_persistent") == true and track.awakening_person == "mio" and track.awakening_skill == SKILL,
		"作者画面の永続指定・人物・技が保存された地図に残る")
	editor.queue_free()
	for i in 3: await process_frame
	return path if ok else ""

func _campaign(path: String) -> void:
	var doc: Dictionary = Loader.load_json(WORK).duplicate(true)
	doc.name = "港守の誓い"
	doc.id = "harbor_watch_oath"
	# 敵は港へ攻めない。この試験では戦略の通常手番を進めて翌月の同じ隊長を再出撃させる。
	doc.events = [{"id":"watch","name":"海峡の取り決め","start":"truce","nodes":[
		{"id":"truce","kind":"lua_effect","lua":"set_timed_truce('coast','ferrymen',6,true)","next":"ready"},
		{"id":"ready","kind":"end","text":"港の見張り台へ。"}]}]
	doc.intro_events = {"ferrymen":"watch"}
	doc.battle_skills = {SKILL: {"name":"誓いの矢","kind":"homing_shot","reach":5.0,"speed":7.0,"distance":7.0}}
	for base: Dictionary in doc.bases:
		if base.id == "pass":
			base.maps = {"default":path}
			base.erase("battle_gimmicks")
	var game := await _title()
	game._workshop_scenario = doc
	game._open_title()
	if not _check(_press(game.dialog,"渡し守　（",true) and _press(game._story_view,"閉じる"),"港の作品を通常タイトルから開始"): return
	await process_frame
	var battle := await _sortie(game,"mio")
	if battle == null: return
	battle.set_process(false)
	battle.paused = false
	var sim = battle.sim
	var leader: int = sim.squad_leader[sim.stage_squad_ids[_bridge.battle_request.stage._owners.find("mio")]]
	for n in 60:
		if battle.gimmick_view.dialogue_active(): break
		battle._process(sim.dt)
	if not _check(battle.gimmick_view.dialogue_active() and sim.type_ids[sim.utype[leader]] == "soldier","戦闘が会話で一時停止し、隊長はまだ元の歩兵"): return
	var stopped: int = sim.tick
	for n in 20: battle._process(sim.dt)
	var next := battle.find_child("BattleDialogueContinue",true,false) as Button
	if not _check(sim.tick == stopped and next != null and next.is_visible_in_tree(),"会話の入力待ちで戦闘時刻が進まない"): return
	_key(KEY_ENTER)
	for n in 35:
		if not battle.gimmick_view.dialogue_active(): break
		battle._process(sim.dt)
	if not _check(not battle.gimmick_view.dialogue_active() and sim.type_ids[sim.utype[leader]] == "archer","会話を進めると同じミオが弓兵に覚醒"): return
	await _finish_sortie(battle)
	game = current_scene
	var message := "ミオの変身を引き継ぐ"
	var shown := false
	for label: Label in game.dialog.find_children("*","Label",true,false):
		if label.is_visible_in_tree() and message in label.text and game.core.troop_name("archer") in label.text:
			shown = true
	if not _check(shown and game.core.persons.mio.battle_skill == SKILL,"戦果に本人と新兵種が表示され、新しい技も帰還した本人に残る"): return
	await RenderingServer.frame_post_draw
	var capture := ProjectSettings.globalize_path("user://lasting-awakening-result.png")
	_check(root.get_texture().get_image().save_png(capture) == OK,"戦果の画面写真 "+capture)
	if not _check(_press(game.dialog,"閉じる [Esc]"),"戦果画面を閉じる"): return
	await process_frame
	_key(KEY_F5)
	if not _check(FileAccess.file_exists(_bridge.save_path(0)),"戦略画面でF5を押して保存"): return
	game = await _title()
	if not _check(_press(game.dialog,"続きから（ロード）") and _press(game.dialog,"すばやく 0",true),"タイトルの通常枠から戦略を読み直す"): return
	if not _check(game.core.persons.mio.leader == "archer" and game.core.persons.mio.battle_skill == SKILL,"再開した戦略に本人の新兵種・技が残る"): return
	game.set_process(false)
	if not _check(_press(game,"ターン終了 [Enter]"),"通常のターン終了で翌月へ進む"): return
	for i in 100:
		if game.core.is_player_turn(): break
		game._process(1.0)
	if not _check(game.core.is_player_turn() and not game.core.persons.mio.acted,"翌月に本人が改めて出撃可能"): return
	battle = await _sortie(game,"mio")
	if battle == null: return
	sim = battle.sim
	leader = sim.squad_leader[sim.stage_squad_ids[_bridge.battle_request.stage._owners.find("mio")]]
	var type: Dictionary = sim.types[sim.utype[leader]]
	_check(type.get("chip") == battle.data.units.archer.chip and _bridge.battle_request.stage.squads[_bridge.battle_request.stage._owners.find("mio")].get("leader_skill") == doc.battle_skills[SKILL],
		"次の戦闘の開幕時点で弓兵の姿と覚醒の技を使用")
