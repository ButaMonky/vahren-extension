# 空の戦略作品から実際の戦闘と勝敗の結末まで、両勢力の入口を通す。
# 一時フォルダーの地図と、空いているセーブ枠だけを使う。
# resume=send と resume=receive は同じ試験用プロフィールの別起動で通す。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const SCENARIO_FILE := "シナリオ.json"
const TITLE := "草地で会う二つの旅団"
const FACTIONS := ["西の燈火隊", "東の渡り隊"]
const BASE_NAMES := ["西の草原", "東の草原"]
const BASE_POINTS := [Vector2(480, 480), Vector2(850, 480)]
const PEOPLE := ["灯りの先導役", "川辺の見張り役"]
const PORTRAIT_HP := 66.0
const UNIT_NAME := "草原の歩兵"
const SKILL_NAME := "街道の槍突き"
const ENDINGS := [
	["燈火隊は東の草原までたどり着いた。", "燈火隊は西の草原に引き返した。"],
	["渡り隊は西までの道を開いた。", "渡り隊は東の草原に戻った。"],
]

var _bridge: Node
var _folder := ""
var _slot := -1
var _owns_save := false
var _passed := 0
var _failed := 0
var _played := 0
var _factions: Array[String] = []
var _bases: Array[String] = []
var _people: Array[String] = []
var _custom := ""
var _skill := ""
var _chapters: Array[String] = []
var _resume_mode := ""
var _owns_quick_save := false
var _sent := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("resume="):
			_resume_mode = arg.trim_prefix("resume=")
	if not _resume_mode.is_empty():
		await _run_resume()
		return
	_folder = ProjectSettings.globalize_path("user://blank-campaign-check-%d" % Time.get_ticks_usec())
	for part: String in ["source", "out"]:
		DirAccess.make_dir_recursive_absolute(_folder.path_join(part))
	for slot in range(1, 6):
		if not FileAccess.file_exists(_bridge.save_path(slot)):
			_slot = slot
			break
	var previous_auto: Variant = _bridge.settings.get("auto_battle_default", false)
	_bridge.settings["auto_battle_default"] = false
	if _check(_slot > 0, "既存のセーブを上書きせず、空き枠を使う"):
		var source := _folder.path_join("source/grassland.json")
		if await _new_map(source):
			var moved := await _author_and_move(source)
			if not moved.is_empty():
				for side in FACTIONS.size():
					await _play(moved, side)
	_check(_played == FACTIONS.size(), "二つの勢力で最後まで通した")
	_bridge.settings["auto_battle_default"] = previous_auto
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	if _owns_save:
		DirAccess.remove_absolute(_bridge.save_path(_slot))
	_remove_tree(_folder)
	print("空の作品から通常の合戦と結末まで　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 保存枠に入った作品と戦闘は同じプロフィールの次の起動に渡す。
func _run_resume() -> void:
	_folder = ProjectSettings.globalize_path("user://blank-campaign-resume-check")
	_bridge.settings["auto_battle_default"] = false
	var quick: String = _bridge.save_path(0)
	if _resume_mode == "send":
		if _check(not FileAccess.file_exists(quick) and not DirAccess.dir_exists_absolute(_folder),
				"空の試験用プロフィールを使う"):
			var source := _folder.path_join("source/grassland.json")
			if _check(DirAccess.make_dir_recursive_absolute(source.get_base_dir()) == OK
					and DirAccess.make_dir_recursive_absolute(_folder.path_join("out")) == OK, "制作先を用意する") \
					and await _new_map(source):
				var moved := await _author_and_move(source)
				if not moved.is_empty():
					await _play(moved, 0)
		_check(_sent, "実戦の途中保存を次の起動に渡した")
	elif _resume_mode == "receive":
		for slot in range(1, 6):
			if not FileAccess.file_exists(_bridge.save_path(slot)):
				_slot = slot
				break
		if _check(_slot > 0, "結末の通常セーブにも空き枠を使う"):
			await _receive_battle()
		_check(_played == 1, "再開した作品を決着と再読込まで通した")
	else:
		_check(false, "resume=send または resume=receive を指定する")
	if _owns_save:
		DirAccess.remove_absolute(_bridge.save_path(_slot))
	if _played == 1 and _owns_quick_save:
		DirAccess.remove_absolute(quick)
		_remove_tree(_folder)
	print("空の作品の途中再開 %s　成功 %d、失敗 %d" % [_resume_mode, _passed, _failed])
	quit(int(_failed != 0))


# 実際の「新規」とゲーム用の書き出しを通し、手でデータを作らない。
func _new_map(path: String) -> bool:
	change_scene_to_file("res://scenes/editor.tscn")
	await scene_changed
	var editor := current_scene
	await process_frame
	var recovery := _window(editor, "復元できる作業があります") as AcceptDialog
	if recovery != null:
		_close_window(recovery)
		await process_frame
	if not _menu_item(editor, "ファイル", "新規作成"):
		return _check(false, "地図のファイルメニューに新規作成がある")
	await process_frame
	var create := _window(editor, "新しい地図") as ConfirmationDialog
	if not _check(create != null, "地図エディターの新規作成を開く"):
		return false
	var fields := create.find_children("*", "SpinBox", true, false)
	fields[0].value = 32
	fields[1].value = 24
	create.get_ok_button().pressed.emit()
	await process_frame
	if not _check(editor.map.width == 32 and editor.map.height == 24 and editor.map.heights.count(4) == 768,
			"32×24の一様な高さの地図を新しいタブで作る"):
		return false
	if not await _author_battlefield(editor):
		return false
	if not _press(editor, "ゲーム用に書き出す") and not _menu_item(editor, "ファイル", "ゲーム用の地図を書き出す"):
		return _check(false, "今のモードからゲーム用の書き出しを選べる")
	await process_frame
	var chooser := _window(editor, "ゲーム用の地図を書き出す") as FileDialog

	if not _check(chooser != null, "ゲーム用の地図を書き出す窓を開く"):
		return false
	chooser.file_selected.emit(path)
	await process_frame
	var exported: Variant = Loader.load_json(path)
	return _check(exported is Dictionary and exported.get("format") == "vahren-map"
		and not exported.has("editor_layers"), "通常のゲーム用形式で新しい地図を書き出す")


# 派生試験は、新規の戦場を開いた状態で作者操作を足せる。
func _author_battlefield(_editor: Node) -> bool:
	return true


# 作品のすべての設定は、作者と同じ入口から操作する。
func _author_and_move(map_path: String) -> String:
	var game := await _title()
	if not _check(_press(game.dialog, "戦略地図を作る"), "タイトルから戦略地図の制作を開く"):
		return ""
	var editor := game.get_child(game.get_child_count() - 1)
	if not _check(_start_strategy_test_work(editor) and editor.doc.data.bases.is_empty()
			and editor.doc.data.factions.is_empty() and editor.doc.data.persons.is_empty()
			and editor.doc.data.events.is_empty(), "見本の内容を持ち込まず、新規の戦略作品を開く"):
		return ""
	if not _menu_item(editor, "ファイル", "作品の設定…"):
		_check(false, "ファイルから作品の設定を開く")
		return ""
	var settings := _last_dialog(editor)
	var title_field := settings.find_child("StrategyProjectName", true, false) as LineEdit
	_set_text(title_field, TITLE)
	settings.get_ok_button().pressed.emit()
	await process_frame
	if not _check(editor.doc.data.name == TITLE and _press(editor, "勢力…"), "作品に名前を付け、勢力を作る"):
		return ""
	var faction_editor := _last_dialog(editor)
	for label: String in FACTIONS:
		_press(faction_editor, "勢力を足す")
		_set_text(faction_editor.find_child("StrategyFactionName", true, false), label)
	_factions.assign(editor.doc.data.factions.map(func(faction: Dictionary) -> String: return faction.id))
	_close_window(faction_editor)
	await process_frame
	if not _check(_factions.size() == 2 and _factions[0] != _factions[1], "二つの勢力を画面から作る"):
		return ""
	for i in BASE_NAMES.size():
		_press(editor, "拠点を足す")
		_click(editor.map_canvas, editor.map_canvas.map_to_local(BASE_POINTS[i]))
		_bases.append(editor.selected)
		_edit_line(editor._inspector, "名前", BASE_NAMES[i])
		_pick_text(editor.find_child("StrategyBaseOwner", true, false), FACTIONS[i])
		if not _check(_press(editor, "ゲーム用の地図を選ぶ…"), "拠点から戦う地図を選ぶ"):
			return ""
		await process_frame
		var choose := _last_file(editor)
		if not _check(choose != null, "ゲーム用の地図のファイル窓を開く"):
			return ""
		choose.file_selected.emit(map_path)
		await process_frame
	_press(editor, "選ぶ・動かす")
	_click(editor.map_canvas, editor.map_canvas.map_to_local(Vector2(280, 300)))
	_press(editor, "道を引く")
	for point: Vector2 in BASE_POINTS:
		_click(editor.map_canvas, editor.map_canvas.map_to_local(point))
	if not _check(editor.doc.data.roads.size() == 1, "地図をクリックして二拠点を道路で結ぶ"):
		return ""
	_press(editor, "勢力…")
	faction_editor = _last_dialog(editor)
	for i in FACTIONS.size():
		_pick_listed(faction_editor.find_child("StrategyFactionList", true, false), FACTIONS[i])
		_pick_id(faction_editor.find_child("StrategyFactionCapital", true, false), _bases[i])
	_close_window(faction_editor)
	await process_frame
	if not _check(editor.doc.data.factions[0].capital == _bases[0]
			and editor.doc.data.factions[1].capital == _bases[1], "二つの勢力の本拠地を指定する"):
		return ""

	if not await _add_people_and_skill(editor) or not await _author_events(editor):
		return ""
	var work := _folder.path_join("source/author.json")
	if not _check(_press(editor, "名前を付けて保存…"), "新規作品の作業文書を保存する窓を開く"):
		return ""
	var chooser := _last_file(editor)
	chooser.file_selected.emit(work)
	await process_frame
	if not _check(FileAccess.file_exists(work) and _press(editor, "作品を書き出す…"),
			"保存した作品を書き出す"):
		return ""
	chooser = _last_file(editor)
	chooser.dir_selected.emit(_folder.path_join("out"))
	await process_frame
	var names := DirAccess.get_directories_at(_folder.path_join("out"))
	var received := _folder.path_join("受け取った作品")
	if not _check(names.size() == 1 and DirAccess.rename_absolute(
			_folder.path_join("out").path_join(names[0]), received) == OK
		and DirAccess.rename_absolute(_folder.path_join("source"), _folder.path_join("offline")) == OK
		and not FileAccess.file_exists(work) and not FileAccess.file_exists(map_path),
		"書き出した作品を移し、元の地図と作業文書を元の場所から読めなくする"):
		return ""
	var moved_file := received.path_join(SCENARIO_FILE)
	var moved: Dictionary = Loader.load_json(moved_file)
	var relative: String = moved.bases[0].maps.default
	return moved_file if _check(relative.begins_with("./assets/") and FileAccess.get_sha256(
		received.path_join(relative.trim_prefix("./"))) == FileAccess.get_sha256(_folder.path_join("offline/grassland.json")),
		"移した作品に、新しい地図が元の書き出しと同じ内容で同梱される") else ""


# 人材、兵種と配属、戦闘の技は同じシナリオの制作画面で編集する。
func _add_people_and_skill(editor: Control) -> bool:
	_press(editor, "人材…")
	var people := _last_dialog(editor)
	for i in PEOPLE.size():
		_press(people, "人材を追加")
		_set_text(people.find_child("StrategyPersonName", true, false), PEOPLE[i])
		_pick_id(people.find_child("StrategyPersonFaction", true, false), _factions[i])
		_pick_id(people.find_child("StrategyPersonBase", true, false), _bases[i])
		people.find_child("StrategyPersonTroops", true, false).value = 8
		people.find_child("StrategyPersonApply", true, false).pressed.emit()
	_people.assign(editor.doc.data.persons.map(func(p: Dictionary) -> String: return p.id))
	_close_window(people)
	await process_frame
	if not _check(_people.size() == 2 and _people[0] != _people[1], "新規人材を両勢力の本拠地に配置する"):
		return false
	_press(editor, "兵種と配属…")
	var roster := _last_dialog(editor)
	var kinds := roster.find_child("UnitRosterKind", true, false) as ItemList
	if not _check(_pick_id(kinds, "soldier"), "内蔵の歩兵を複製するため選ぶ"):
		return false
	roster.find_child("UnitRosterDuplicate", true, false).pressed.emit()
	_custom = String(kinds.get_item_metadata(kinds.get_selected_items()[0]))
	_set_text(roster.find_child("UnitName", true, false), UNIT_NAME)
	roster.find_child("UnitHp", true, false).value = PORTRAIT_HP
	for id: String in _people:
		_pick_id(roster.find_child("RosterPerson", true, false), id)
		_pick_id(roster.find_child("RosterLeader", true, false), _custom)
	_close_window(roster)
	await process_frame
	var is_ready := func(p: Dictionary) -> bool: return p.leader == _custom and p.troops == 8
	if not _check(editor.doc.data.persons.all(is_ready), "作品専用の兵種を両隊長に配属する"):
		return false
	_press(editor, "技を作る…")
	var skills := _last_dialog(editor)
	_press(skills, "技を追加 ▾")
	_press(skills, "槍突きを追加")
	_set_text(skills.find_child("SkillName", true, false), SKILL_NAME)
	skills.find_child("SkillReach", true, false).value = 2.75
	_skill = skills._active
	for name: String in PEOPLE:
		_pick_text(skills._people, name)
		_press(skills, "選んだ人材に割り当てる")
	_close_window(skills)
	await process_frame
	return _check(editor.doc.data.persons.all(func(p: Dictionary) -> bool: return p.battle_skill == _skill),
		"制作した槍突きを両隊長に割り当てる")


# 両勢力の開始イベントを、戦闘と二つの結末につなぐ。
func _author_events(editor: Control) -> bool:
	if not _press(editor, "イベントを作る"):
		return _check(false, "戦略イベントの画面を開く")
	var events := editor.get_child(editor.get_child_count() - 1)
	for side in FACTIONS.size():
		_press(events, "イベントを足す")
		var fields: Container = events._fields
		_edit_line(fields, "イベント名", "%sの道" % FACTIONS[side])
		_edit_area(fields, "会話", "道をたどって相手の草原へ向かう。")
		for toggle: CheckBox in fields.find_children("*", "CheckBox", false, false):
			if toggle.text.begins_with(FACTIONS[side]):
				toggle.button_pressed = true
		_selected_row(events._nodes, "結末", "ending")
		_edit_line(fields, "場面名", "勝利の結末")
		_edit_area(fields, "結末", ENDINGS[side][0])
		_pick_id(events._new_kind, "end")
		_press(events, "場面を足す")
		_edit_line(fields, "場面名", "敗北の結末")
		_edit_area(fields, "結末", ENDINGS[side][1])
		_pick_id(events._new_kind, "battle")
		_press(events, "場面を足す")
		_edit_line(fields, "場面名", "草原への出撃")
		_edit_area(fields, "出撃前に表示", "相手の草原へ進む。")
		var target: String = BASE_NAMES[1 - side]
		var wired := _pick_text(_field(fields, "出撃先"), target) 			and _pick_text(_field(fields, "勝った後"), "結末　勝利の結末") 			and _pick_text(_field(fields, "負けた後"), "結末　敗北の結末")
		_selected_row(events._nodes, "会話", "opening")
		wired = wired and _pick_text(_field(fields, "クリック後"), "戦闘　草原への出撃")
		if not _check(wired, FACTIONS[side] + "：実際の接続欄から会話・出撃・勝敗をつなぐ"):
			return false
		_chapters.append(String(editor.doc.data.intro_events[_factions[side]]))
	_press(events, "地図に戻る")
	await process_frame
	return true


# 移動先の作品から選び、出撃・決着・保存・ロードの通常の画面を通す。
func _play(path: String, side: int) -> void:
	var title: String = FACTIONS[side]
	var game := await _title()
	_press(game.dialog, "戦略地図を作る")
	var editor := game.get_child(game.get_child_count() - 1)
	_press(editor, "開く…")
	_last_file(editor).file_selected.emit(path)
	await process_frame
	if not _check(editor.doc.data.name == TITLE and String(editor.doc.data.bases[side].maps.default).begins_with(
			path.get_base_dir() + "/assets/") and _press(editor, "試遊"), title + "：移した作品をタイトルから開いて試遊"):
		return
	if not _check(_press(game.dialog, title + "　（", true) and game._story_view != null
			and game.core.story.event == _chapters[side], title + "：勢力に付けた開始イベントを読む"):
		return
	var source := _bases[side]
	var target := _bases[1 - side]
	if not _check(_press(game._story_view._footer, "次へ") and _press(game._story_view._footer, "戦略地図へ")
		and game.core.story.base == target, title + "：作者がつないだ通常出撃を開く"):
		return
	var wait_until := Time.get_ticks_msec() + 6000
	while not game.core.is_player_turn() and game.dialog == null and Time.get_ticks_msec() < wait_until:
		await process_frame
	if not _check(game.core.is_player_turn() and game.dialog == null, title + "：自分の戦略の番になる"):
		return
	_click(game.overlay, game.base_pos(source))
	await process_frame
	var party: ItemList = game.person_list
	if not _check(_click_item(party, _people[side]) and _press(game, "出撃"), title + "：人材を選んで出撃ボタンを押す"):
		return
	_click(game.overlay, game.base_pos(target))
	await process_frame
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), title + "：地図で相手拠点を選んで戦う"):
		return
	await scene_changed
	var battle := current_scene
	var sim = battle.sim
	if not _check(sim.map.width == 32 and sim.map.height == 24 and sim.map.heights.count(4) == 768
			and sim.alive_count(0) == 9 and sim.alive_count(1) == 9,
			title + "：同梱した32×24の地図に両方の部隊を配置"):
		return
	var types: Dictionary = _bridge.battle_request.stage
	var leader: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var battle_type: Dictionary = sim.types[sim.utype[leader]]
	_check(types.squads[0].leader == _custom and battle_type.hp == PORTRAIT_HP and battle_type.range == 2.75
		and battle_type.has("fixed_strike"), title + "：作った兵種と技が通常の戦闘に届く")
	if not sim.auto_teams[0]:
		_key(KEY_C)
	_key(KEY_3)
	if not _check(sim.auto_teams[0] and battle.speed_i == 2, title + "：通常のキーで自動と戦闘速度を選ぶ"):
		return
	if _resume_mode == "send":
		await _send_battle(battle, leader)
		return
	await _finish_play(battle, side)


# 作った技が実戦で出た後、決着前の刻みをF5で保存する。
func _send_battle(battle: Node, original_leader: int) -> void:
	var sim = battle.sim
	var deadline := Time.get_ticks_msec() + 45000
	var saw_skill := false
	while sim.winner == -1 and Time.get_ticks_msec() < deadline:
		await process_frame
		var has_strike: bool = not sim.native.get_fixed_strikes().is_empty()
		if saw_skill and not has_strike:
			break
		saw_skill = saw_skill or has_strike
	if not _check(saw_skill and sim.winner == -1 and sim.tick > 0, "作った槍突きが発動し、戦闘は決着前"):
		return
	_key(KEY_SPACE)
	_key(KEY_F5)
	var quick: String = _bridge.save_path(0)
	var saved: Dictionary = Loader.load_json(quick) if FileAccess.file_exists(quick) else {}
	var active: Dictionary = saved.get("active_battle", {})
	var bytes: PackedByteArray = sim.capture_checkpoint()
	if not _check(battle.paused and int(active.get("tick", -1)) == sim.tick and not bytes.is_empty()
			and bytes == Marshalls.base64_to_raw(active.get("checkpoint", "")),
			"F5で現在の刻みと戦闘の記録が保存される"):
		print(_bridge.save_problem)
		return
	var tick: int = sim.tick
	if not _check(_press(battle, "保存してタイトルへ"), "通常の保存操作でタイトルへ戻る"):
		return
	await scene_changed
	if not _check(_bridge.core == null and _bridge.battle_request.is_empty()
			and _bridge.battle_result.is_empty(), "タイトルに進行中の戦闘が残らない"):
		return
	saved = Loader.load_json(quick)
	active = saved.get("active_battle", {})
	if not _check(int(active.get("tick", -1)) == tick and not String(active.get("id", "")).is_empty()
			and bytes == Marshalls.base64_to_raw(active.get("checkpoint", "")),
			"タイトルに戻ってもF5と同じ戦闘の記録を保持する"):
		return
	var receipt := FileAccess.open(_folder.path_join("resume.json"), FileAccess.WRITE)
	if not _check(receipt != null, "次の起動で作品と保存枠を照合できる"):
		return
	receipt.store_string(JSON.stringify({"pid": OS.get_process_id(), "id": active.id, "tick": tick,
		"factions": _factions, "bases": _bases, "people": _people, "unit": _custom, "leader": original_leader}))
	receipt.close()
	print("制作した作品の保存　%d刻み" % tick)
	_sent = true


# 別プロセスの通常タイトルで保存を開き、元の戦闘の刻みと編成を照合する。
func _receive_battle() -> void:
	var receipt_path := _folder.path_join("resume.json")
	var quick: String = _bridge.save_path(0)
	if not _check(FileAccess.file_exists(receipt_path) and FileAccess.file_exists(quick),
			"前のプロセスが渡した記録を読む"):
		return
	var receipt: Dictionary = Loader.load_json(receipt_path)
	var saved: Dictionary = Loader.load_json(quick)
	var active: Dictionary = saved.get("active_battle", {})
	if not _check(int(receipt.get("pid", OS.get_process_id())) != OS.get_process_id() and not active.is_empty()
			and active.id == receipt.get("id") and active.tick == receipt.get("tick"), "別プロセスで同じ戦闘中の枠を使う"):
		return
	_owns_quick_save = true
	_factions.assign(receipt.factions)
	_bases.assign(receipt.bases)
	_people.assign(receipt.people)
	_custom = receipt.unit
	var game := await _title()
	if not _check(_bridge.core == null and _press(game.dialog, "続きから（ロード）")
			and _press(game.dialog, "すばやく 0", true), "空の通常タイトルから戦闘中の枠を選ぶ"):
		return
	await process_frame
	var battle := current_scene
	if not _check(battle != game and _bridge.load_problem.is_empty(), "通常のロードで戦闘画面に戻る"):
		print(_bridge.load_problem)
		return
	var sim = battle.sim
	# 戦闘中に隊長が替わっても、出撃時の隊長と技を照合する。
	var leader := int(receipt.get("leader", -1))
	var restored: PackedByteArray = sim.capture_checkpoint()
	var expected := Marshalls.base64_to_raw(active.checkpoint)
	if not _check(battle.paused and sim.tick == int(receipt.tick)
			and restored == expected
			and sim.map.width == 32 and sim.map.height == 24 and sim.map.heights.count(4) == 768
			and _bridge.battle_request.stage.squads[0].leader == _custom
			and leader >= 0 and leader < sim.utype.size() and sim.types[sim.utype[leader]].has("fixed_strike"),
			"同じ刻み、戦闘の記録、作った戦場・人材・技が戻る"):
		print("刻み %d/%d、記録一致 %s、出撃時の隊長番号 %d" % [
			sim.tick, int(receipt.tick), restored == expected, leader])
		return
	_key(KEY_SPACE)
	if _check(not battle.paused, "通常操作で戦闘の続きを始める"):
		await _finish_play(battle, 0)


# 通常出撃と途中再開が、同じ画面で決着と結末に進む。
func _finish_play(battle: Node, side: int) -> void:
	var sim = battle.sim
	var title: String = FACTIONS[side]
	var target := _bases[1 - side]
	var before_exp: Array[int] = []
	if _owns_quick_save:
		for id: String in _people:
			before_exp.append(int(_bridge.core.persons[id].exp))
	var deadline := Time.get_ticks_msec() + 45000
	var saw_skill := false
	while sim.winner == -1 and Time.get_ticks_msec() < deadline:
		await process_frame
		if not saw_skill:
			saw_skill = not sim.native.get_fixed_strikes().is_empty()
	_check(saw_skill, title + "：制作した槍突きが通常の戦闘で発動する")
	if not _check(sim.winner in [0, 1, 2], title + "：実際の戦闘で決着する"):
		return
	await process_frame
	var won: bool = sim.winner == int(_bridge.battle_request.stage._attack_team)
	var verdict := "勝利" if won else "敗北"
	_check(battle.end_label.visible and battle.end_label.text.begins_with(verdict), title + "：戦闘画面に実際の勝敗を表示")
	print("%sの通常戦闘　%s、%d刻み" % [title, verdict, sim.tick])
	var capture := OS.get_environment("VAHREN_BLANK_CAMPAIGN_CAPTURE")
	if not capture.is_empty() and side == 0:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture)
	_key(KEY_ENTER)
	await scene_changed
	var game := current_scene
	var owner: String = game.core.bases[target].owner
	if not _check(game.core.story.get("battle_won") == won and owner == (_factions[side] if won else _factions[1 - side]),
			title + "：通常の戦闘終了が勝敗と領地に反映する"):
		return
	var settled := {}
	if _owns_quick_save:
		settled = _state(game, target)
		var winning_side := side if won else 1 - side
		if not _check(int(game.core.persons[_people[winning_side]].exp) == before_exp[winning_side] + 1
				and int(game.core.persons[_people[1 - winning_side]].exp) == before_exp[1 - winning_side],
				"勝った側だけに経験値が一度付く"):
			return
		var saved: Dictionary = Loader.load_json(_bridge.save_path(0))
		if not _check(not saved.is_empty() and not saved.has("active_battle"),
				"決着した戦闘中の枠が結果に進む"):
			return
	if not _check(_press(game.dialog, "閉じる [Esc]"), title + "：通常の戦闘結果を閉じる"):
		return
	await process_frame
	await process_frame
	var story: Control = game._story_view
	var selected_ending: String = ENDINGS[side][0 if won else 1]
	if not _check(story != null and story.flow.current().kind == "end" and story.flow.current().text == selected_ending
			and story.flow.context.battle == ("win" if won else "lose"),
			title + "：得られた勝敗に対応する自作の結末を表示"):
		return
	_press(story._footer, "閉じる")
	await process_frame
	await process_frame
	if game.dialog != null:
		_press(game.dialog, "閉じる [Esc]")
	var state := _state(game, target)
	if not _check(_press(game, "システム（セーブ・設定・ヘルプ）") and _press(game.dialog, "セーブ")
			and _press(game.dialog, "スロット %d：" % _slot, true),
			title + "：結末の後に通常のセーブメニューで保存"):
		return
	_owns_save = FileAccess.file_exists(_bridge.save_path(_slot))
	if not _check(_owns_save, title + "：空き枠に実際のセーブができる"):
		return
	game = await _title()
	var load_button := _press(game.dialog, "続きから（ロード）")
	var load_slot := _press(game.dialog, "スロット %d：" % _slot, true)
	var loaded: bool = game.core != null
	var loaded_faction: String = game.core.player_faction() if loaded else ""
	var actual := _state(game, target) if loaded else {}
	if not _check(load_button and load_slot and loaded and loaded_faction == _factions[side]
			and actual == state and game.core.bases[target].owner == owner,
			title + "：タイトルで読み直すと領地・人材・経験値が勝敗後の状態に戻る"):
		print("保存枠 %d のロード後の勢力 %s。保存前 %s ／ 読み込み後 %s" % [
			_slot, loaded_faction, str(state), str(actual)])
		if not loaded:
			print(game.hint.text)
		return
	DirAccess.remove_absolute(_bridge.save_path(_slot))
	_owns_save = false
	if _owns_quick_save:
		game = await _title()
		if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true)
				and game.core != null, "決着の枠を通常タイトルで開き直す"):
			return
		await process_frame
		story = game._story_view
		actual = _state(game, target)
		actual.erase("story")
		settled.erase("story")
		if not _check(actual == settled and story != null and story.flow.current().kind == "end"
				and story.flow.current().text == selected_ending and story.flow.context.battle == ("win" if won else "lose"),
				"再読込で領地と経験値が二重に変わらず、同じ自作の結末を開く"):
			return
	_played += 1


func _state(game: Node, target: String) -> Dictionary:
	var state := {"owner": game.core.bases[target].owner, "story": game.core.story.duplicate(true)}
	for id: String in _people:
		var p: Dictionary = game.core.persons[id]
		state[id] = [p.faction, p.base, int(p.level), int(p.exp), int(p.troops)]
	return state


func _title() -> Node:
	_bridge.core = null
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	await process_frame
	return current_scene


# 地図と戦略の実際の入力処理を、同じ表示座標へ左クリックして通す。
func _click(control: Control, local: Vector2) -> void:
	var point := control.get_global_transform_with_canvas() * local
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = point
		click.global_position = point
		root.push_input(click, true)


func _click_item(list: ItemList, id: String) -> bool:
	for i in list.item_count:
		if list.get_item_metadata(i) == id:
			_click(list, list.get_item_rect(i).get_center())
			return list.is_selected(i)
	return false


func _key(code: Key, ctrl := false) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		key.ctrl_pressed = ctrl
		root.push_input(key, true)


func _selected_row(list: ItemList, kind: String, name: String) -> void:
	for i in list.item_count:
		if list.get_item_text(i) == kind + "　" + name:
			list.select(i)
			list.item_selected.emit(i)
			return


func _pick_id(menu: Control, id: String) -> bool:
	for i in menu.item_count:
		if menu.get_item_metadata(i) == id:
			if menu is ItemList:
				menu.select(i)
				menu.item_selected.emit(i)
				return true
			return _pick(menu, i)
	return false


func _pick_text(menu: OptionButton, title: String) -> bool:
	if menu != null:
		for i in menu.item_count:
			if menu.get_item_text(i) == title:
				return _pick(menu, i)
	return false


# 勢力の一覧（ItemList）から名前で選ぶ。
func _pick_listed(list: ItemList, title: String) -> bool:
	if list != null:
		for i in list.item_count:
			if list.get_item_text(i) == title:
				list.select(i)
				list.item_selected.emit(i)
				return true
	return false


func _pick(menu: OptionButton, index: int) -> bool:
	if menu.is_item_disabled(index):
		return false
	menu.select(index)
	menu.item_selected.emit(index)
	return true


func _field(panel: Container, title: String) -> Control:
	var fields := panel.get_children()
	for i in range(fields.size() - 1):
		if fields[i] is Label and fields[i].text == title:
			return fields[i + 1] as Control
	return null


func _edit_line(panel: Container, title: String, value: String) -> bool:
	return _set_text(_field(panel, title) as LineEdit, value)


func _set_text(field: LineEdit, value: String) -> bool:
	if field == null:
		return false
	field.text = value
	field.text_changed.emit(value)
	return true


func _edit_area(panel: Container, title: String, value: String) -> void:
	var field := _field(panel, title) as TextEdit
	field.text = value
	field.text_changed.emit()


func _menu_item(parent: Node, category: String, title: String) -> bool:
	for menu: MenuButton in parent.find_children("*", "MenuButton", true, false):
		if menu.text != category or not menu.is_visible_in_tree():
			continue
		var popup := menu.get_popup()
		for index in popup.item_count:
			if popup.get_item_text(index) == title and not popup.is_item_disabled(index):
				popup.id_pressed.emit(popup.get_item_id(index))
				return true
	return false


func _window(parent: Node, title: String) -> Window:
	for node: Window in parent.find_children("*", "Window", true, false):
		if node.visible and node.title == title:
			return node
	return null


func _last_file(parent: Node) -> FileDialog:
	for node: FileDialog in parent.find_children("*", "FileDialog", true, false):
		if node.visible and not node.is_queued_for_deletion():
			return node
	return null


func _last_dialog(parent: Node) -> AcceptDialog:
	return parent.get_child(parent.get_child_count() - 1) as AcceptDialog


func _close_window(window: AcceptDialog) -> void:
	window.get_ok_button().pressed.emit()


# OSの窓を重ねず、同じ選択・書き出しの通知を使う。
func _use_inner_file_dialog(node: Node) -> void:
	if node is FileDialog:
		node.use_native_dialog = false


# 新規作成の選択肢を開き、既存試験と同じ見本の背景を選ぶ。
func _start_strategy_test_work(editor: Control) -> bool:
	if not _press(editor, "新規"):
		return false
	var choice := editor.find_child("StrategyNewMapBackground", false, false)
	return _press(choice, "見本の島で始める")


func _press(parent: Node, title: String, prefix := false) -> bool:
	if parent == null:
		return false
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and not button.disabled 			and (button.text == title or (prefix and button.text.begins_with(title))):
			button.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, title, prefix)


# 素材の選択などは「その他 → 補助操作バーを表示」で出す（#1641）。作者と同じメニューの項目を押す。
func _open_aux_bars(work: Control) -> bool:
	var bar := work.find_child("StoryMainMenu", true, false)
	for menu: MenuButton in bar.find_children("*", "MenuButton", false, false):
		var popup := menu.get_popup()
		for index in popup.item_count:
			if popup.get_item_text(index) == "補助操作バーを表示" and not work._transport_bar.visible:
				popup.index_pressed.emit(index)
	return work._transport_bar.visible


func _remove_tree(path: String) -> void:
	if path != _folder and not path.begins_with(_folder + "/"):
		return
	for dir in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(dir))
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
	return ok
