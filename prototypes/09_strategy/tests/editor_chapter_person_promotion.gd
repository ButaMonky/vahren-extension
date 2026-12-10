# 実際の章の作者画面から昇格を記述し、人材一覧と次の戦闘で兵種・技を確認する。
extends "res://tests/editor_chapter_battlefield.gd"

const Chapters := preload("res://scripts/strategy/scenario_event_editor.gd")
const ARROW := "channel_beacon_arrow"
const PROMOTE := """set_person_combat_form('mio', 'archer', 'channel_beacon_arrow')
set_person_combat_form('toki', 'soldier')
set_person_combat_form('ren', 'archer', '')"""
const CHECK_FORM := """return person_unit('mio') == 'archer' and person_battle_skill('mio') == 'channel_beacon_arrow'
and person_unit('toki') == 'soldier' and person_battle_skill('toki') == 'channel_beacon_arrow'
and person_unit('ren') == 'archer' and person_battle_skill('ren') == ''"""


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	if _check(not FileAccess.file_exists(_bridge.save_path(0)), "空のクイックセーブ枠を使用"):
		var work := _create_chapter()
		if await _author_promotion(work):
			await _campaign_trial(work)
		if FileAccess.file_exists(_bridge.save_path(0)):
			DirAccess.remove_absolute(_bridge.save_path(0))
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	print("章での人材の昇格・作者画面と実戦　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _create_chapter() -> Dictionary:
	var doc: Dictionary = Loader.load_json(WORK).duplicate(true)
	doc.name = "海峡の弓の免状"
	doc.battle_skills = {ARROW: {"name": "灯台の導き矢", "kind": "homing_shot", "reach": 6.0, "speed": 8.0, "distance": 7.0}}
	for p: Dictionary in doc.persons:
		if p.id in ["toki", "ren"]:
			p.battle_skill = ARROW
	doc.intro_events = {"ferrymen": "training"}
	doc.events = [{"id": "training", "name": "見張りの免状", "start": "first", "nodes": [
		{"id": "first", "kind": "branch", "lua": "return person_unit('mio') == 'soldier' and person_battle_skill('mio') == '' and person_battle_skill('unknown') == nil", "yes": "promote", "no": "wrong"},
		{"id": "promote", "kind": "lua_effect", "lua": "", "next": "day"},
		{"id": "day", "kind": "dialogue", "speaker": "ミオ", "text": "導き矢の免状を受け取った。明日から岬の警備に就く。", "next": "verify"},
		{"id": "verify", "kind": "branch", "lua": CHECK_FORM, "yes": "guard", "no": "wrong"},
		{"id": "guard", "kind": "end", "text": "海峡の見張りに向かおう。"},
		{"id": "wrong", "kind": "end", "text": "免状と配属の記録が一致しない。"}]}]
	return doc


func _author_promotion(work: Dictionary) -> bool:
	var editor := Chapters.new()
	editor.scenario = work
	root.add_child(editor)
	editor.select_node(1)
	await process_frame
	var source := editor.find_child("ScenarioEffectLua", true, false) as CodeEdit
	var ok := _check(source != null and source.is_visible_in_tree(), "作者画面の章の効果にLuaを入力できる")
	if ok:
		source.grab_focus()
		source.insert_text_at_caret(PROMOTE)
		await process_frame
		ok = _check(work.events[0].nodes[1].lua == PROMOTE, "作者画面から新技指定・省略・解除の三人分を記述")
	if ok:
		ok = _check(_press(editor, "冒頭から下見") and editor._preview.flow.current_id == "day",
				"変更前の兵種・既知の技なしと不明な人物を区別する条件を通過")
	if ok:
		var view = editor._preview
		_check(_shown(view, "昇格の下見　ミオ → 弓兵／灯台の導き矢"), "下見に人材名と昇格先の兵種・技名を表示")
		if DisplayServer.get_name() != "headless":
			await process_frame
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png("user://chapter-person-promotion.png") == OK, "昇格の下見画面を記録")
		_check(_press(view, "次へ") and view.flow.current_id == "guard", "下見で三人の昇格後の条件が成立")
		_check(work.persons[0].leader == "soldier" and not work.persons[0].has("battle_skill"),
				"下見を終えてもミオの作品上の初期兵種・技を保持")
	editor.queue_free()
	await process_frame
	return ok


func _campaign_trial(work: Dictionary) -> void:
	var game := await _title()
	game._workshop_scenario = work
	game._open_title()
	if not _check(_press(game.dialog, "渡し守　（", true), "タイトルから渡し守で開始"): return
	await process_frame
	var story = game._story_view
	if not _check(story != null and story.flow.current_id == "day" and _press(story, "次へ")
			and story.flow.current_id == "guard" and _shown(story, "海峡の見張りに向かおう。"),
			"本編の分岐が新技指定・既存技維持・既存技解除を確認"): return
	if not _check(_press(story, "閉じる"), "昇格の章を閉じて戦略画面へ"): return
	await process_frame
	if not await _roster_identity(game): return
	_key(KEY_F5)
	if not _check(FileAccess.file_exists(_bridge.save_path(0)), "昇格後の戦略をF5で保存"): return
	game = await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true),
			"タイトルから昇格後の戦略を再開"): return
	await process_frame
	if not await _roster_identity(game): return
	var person: Dictionary = game.core.persons.mio
	if not _check(person.id == "mio" and person.name == "ミオ" and person.faction == "ferrymen"
			and person.base == "port" and person.troop == "soldier" and person.troops == 5 and person.level == 1
			and person.leader == "archer" and person.battle_skill == ARROW,
			"同じ人材が昇格後の兵種と技を持ち、所属・拠点・配下・レベルを保持"): return
	var battle := await _sortie(game, "mio")
	if battle == null: return
	battle.set_process(false)
	var stage: Dictionary = _bridge.battle_request.stage
	var index: int = stage._owners.find("mio")
	if not _check(index >= 0 and stage.squads[index].leader == "archer"
			and stage.squads[index].get("leader_skill") == work.battle_skills[ARROW], "次の出撃のミオに導き矢の技定義全体を引き継ぐ"): return
	var sim = battle.sim
	var squad: int = sim.stage_squad_ids[index]
	if not _check(squad >= 0 and sim.squad_leader[squad] >= 0, "通常の戦場に本人の部隊と隊長が出現"): return
	var profile: Dictionary = sim.types[sim.utype[sim.squad_leader[squad]]]
	_check(profile.chip == battle.data.units.archer.chip and profile.range == 6.0
			and profile.get("homing_shot") == {"speed": 8.0, "distance": 7.0},
			"実戦の隊長が弓兵の絵と導き矢固有の射程・速度・到達距離で登場")


func _roster_identity(game: Node) -> bool:
	if not _check(_press(game, "人材一覧"), "戦略画面から人材一覧を開く"): return false
	await process_frame
	var tree := game.dialog.find_child("RosterTable", true, false) as Tree
	var item := tree.get_root().get_first_child()
	while item != null and item.get_metadata(0) != "mio":
		item = item.get_next()
	if not _check(item != null, "一覧に同じIDのミオがいる"): return false
	tree.scroll_to_item(item)
	_click(tree, tree.get_item_area_rect(item, 0).get_center())
	await process_frame
	var strip = game.dialog.find_child("FormationStrip", true, false)
	var ok := _check(tree.get_selected() == item and strip != null and strip.is_visible_in_tree()
			and strip._get_tooltip(Vector2(12, 12)) == "ミオ　隊長 Lv1（弓兵）"
			and strip._get_tooltip(Vector2(55, 12)) == "歩兵　兵 1人目" and strip.slot_count() == 6,
			"人材一覧でミオを選ぶと隊長は弓兵、配下は以前の歩兵5人")
	return _press(game.dialog, "閉じる [Esc]") and ok


func _shown(parent: Node, text: String) -> bool:
	for label: Label in parent.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and text in label.text:
			return true
	return false
