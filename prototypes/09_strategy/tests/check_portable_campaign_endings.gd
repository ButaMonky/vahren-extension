# 移した作品を受け取り、青と赤の勢力で戦闘と勝敗の結末まで通す。
# --keep は送り側だけ、--receive <フォルダー> は別の環境の受け取り側だけを確認する。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const SCENARIO := "シナリオ.json"
const MAP_NAME := "移した水路の街"
const TITLE := "水路をめぐる二つの章"
const ROUTES := {
	"blue": {"label": "渡し場の評議会", "capital": "workshop_west", "units": ["pilot", "escort"],
		"win": "評議会は水路を取り戻した。", "lose": "評議会は西の渡し場に退いた。"},
	"red": {"label": "街道の守備隊", "capital": "workshop_east", "units": ["marshal", "scout"],
		"win": "守備隊は街道を開いた。", "lose": "守備隊は東の街道に退いた。"},
}

var _folder := ""
var _bridge: Node
var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var receive_only := args.size() == 2 and args[0] == "--receive"
	_bridge = root.get_node("Bridge")
	_folder = ProjectSettings.globalize_path("user://portable-endings-%d" % Time.get_ticks_usec()) if not receive_only else ""
	var path: String = _bridge.save_path(0)
	var backup := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
	var received := args[1].replace("\\", "/").simplify_path() if receive_only else await _export_and_move()
	if not received.is_empty():
		if "--keep" in args:
			print("作品の移動先：" + received)
		else:
			for faction: String in ROUTES:
				await _play(received, faction, true)
				await _play(received, faction, false)
	_bridge.core = null
	if not receive_only and "--keep" not in args:
		_remove_tree(_folder)
	if FileAccess.file_exists(path):
		if backup.is_empty():
			DirAccess.remove_absolute(path)
		else:
			var saved := FileAccess.open(path, FileAccess.WRITE)
			if _check(saved != null, "試験前のクイックセーブを復元できる"):
				saved.store_buffer(backup)
	print("移した作品の勝敗と結末　成功 %d、失敗 %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


# 制作画面から作者の地図と章を書き出し、元の場所からはどちらも参照できなくする。
func _export_and_move() -> String:
	var external := _folder.path_join("source")
	var export_parent := _folder.path_join("export")
	var received := _folder.path_join("受け取った作品")
	for dir in [external, export_parent]:
		if not _check(DirAccess.make_dir_recursive_absolute(dir) == OK, "試験の素材の置き場所を作る"):
			return ""
	var map_path := external.path_join("canal.json")
	var map: Dictionary = Loader.load_json("res://data/maps/town_workshop.json")
	map.name = MAP_NAME
	var file := FileAccess.open(map_path, FileAccess.WRITE)
	if not _check(file != null, "作者の地図を別のフォルダーに保存する"):
		return ""
	file.store_string(JSON.stringify(map))
	file.close()

	var scenario: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	scenario.name = TITLE
	var original: Dictionary = scenario.events[0]
	scenario.events = []
	for faction: String in ROUTES:
		var event: Dictionary = original.duplicate(true)
		event.id = _chapter(faction)
		event.name = ROUTES[faction].label + "の章"
		for node: Dictionary in event.nodes:
			if node.id == "won":
				node.text = ROUTES[faction].win
			elif node.id == "lost":
				node.text = ROUTES[faction].lose
		scenario.intro_events[faction] = event.id
		scenario.events.append(event)

	var editor := Editor.new()
	editor.initial_data = scenario
	root.add_child(editor)
	editor.doc.get_base("workshop_city").maps.default = map_path
	var chooser := _open_chooser(editor, "作品を書き出す…")
	if chooser == null:
		editor.queue_free()
		return ""
	chooser.dir_selected.emit(export_parent)
	var folders := DirAccess.get_directories_at(export_parent)
	var exported := export_parent.path_join(folders[0]) if folders.size() == 1 else ""
	var moved := not exported.is_empty() and DirAccess.rename_absolute(exported, received) == OK
	_check(moved and FileAccess.file_exists(received.path_join(SCENARIO)), "章を含む作品を書き出して移動する")
	var detached := DirAccess.rename_absolute(external, _folder.path_join("offline")) == OK
	_check(detached and not FileAccess.file_exists(map_path), "書き出し前の地図を元の場所から読めない")
	editor.queue_free()
	await process_frame
	return received if moved and detached else ""


# 移した作品をタイトルから開き、指定勢力を選んで出撃、勝敗、結末を確認する。
func _play(received: String, faction: String, won: bool) -> void:
	var route: Dictionary = ROUTES[faction]
	var marker := "%s・%s" % [route.label, "勝利" if won else "敗北"]
	var game := await _open_title()
	if not _check(_press(game.dialog, "戦略地図を作る"), marker + "：タイトルから作品を開く"):
		return
	var editor: Control = game.get_child(game.get_child_count() - 1)
	var chooser := _open_chooser(editor, "開く…")
	if chooser == null:
		return
	chooser.file_selected.emit(received.path_join(SCENARIO))
	if not _check(editor.doc.data.name == TITLE and _press(editor, "試遊"), marker + "：移動先の作品を試遊する"):
		return
	if not _check(_press(game.dialog, route.label + "　（", true), marker + "：タイトルで勢力を選べる"):
		return
	var story: Control = game._story_view
	if not _check(story != null and game.core.story.event == _chapter(faction)
			and story.flow.context.faction == faction, marker + "：勢力の章が開く"):
		return
	if not _check(_press(story._footer, "次へ") and _press(story._footer, "次へ")
			and _press(story._footer, "街へ進む") and _press(story._footer, "戦略地図へ"),
			marker + "：作者の会話・選択肢・条件から出撃へ進む"):
		return

	if not _check(_quick_save(game), marker + "：出撃前のF5保存を書き込む"):
		return
	game = await _load_quick_save()
	if not _check(game.core != null and game.core.player_faction() == faction
			and game.core.story.get("waiting", false) and game.core.story.context.choice == "go"
			and game.core.story.get("base") == "workshop_city" and game._story_view == null,
			marker + "：出撃前の保存から同じ勢力と選択に戻る"):
		return
	var core = game.core
	var units: Array = route.units if won else [route.units[0]]
	if not _check(core.can_attack(units, "workshop_city").is_empty(), marker + "：道路でつながる拠点へ出撃できる"):
		return
	var attack: Dictionary = core.make_attack(units, "workshop_city")
	if not _check(attack.from == route.capital and attack.attacker == faction
			and attack.defenders == ["keeper"], marker + "：勢力・進軍元と守備隊が合う"):
		return
	attack.seed = 41902
	core.weather["center"] = "clear"
	var participants: Array = attack.attackers + attack.defenders
	var original := _company_states(core, participants)
	game._open_battle_dialog(attack, "attack")
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), marker + "：通常の戦闘を開く"):
		return
	await scene_changed
	var battle := current_scene
	battle.paused = true
	var sim = battle.sim
	_check(sim.map.name == MAP_NAME, marker + "：同梱した地図で戦う")
	while sim.winner == -1 and sim.tick < 9200:
		sim.step()
	if not _check(sim.winner == (0 if won else 1), marker + "：戦闘で予定の勝敗が決まる（結果 %s）" % sim.winner):
		return
	battle._back_to_strategy()
	# 画面の「戦略へ戻る」が渡す戦果を、戦略画面が使う前に確認する。
	var result: Dictionary = _bridge.battle_result.duplicate(true)
	var expected_survivors := {
		units[0]: {"leader": false, "troops": 3 if won else 0},
		"keeper": {"leader": false, "troops": 0 if won else 10},
	}
	if won:
		expected_survivors[units[1]] = {"leader": true, "troops": 10}
	_check(result.get("winner") == ("attack" if won else "defend")
		and result.get("survivors") == expected_survivors,
		marker + "：戦果は元の隊長と配下を区別する（%s）" % result.get("survivors", {}))
	await scene_changed
	game = current_scene
	game.set_process(false)
	var owner: String = game.core.bases.workshop_city.owner
	_check(game.dialog != null and owner == (faction if won else "wild"),
		marker + "：勝敗に応じて領有を更新する")
	var after := _company_states(game.core, participants)
	var expected_base := {units[0]: route.capital, "keeper": "" if won else "workshop_city"}
	if won:
		expected_base[units[1]] = "workshop_city"
	for id: String in participants:
		_check(after[id].base == expected_base[id] and after[id].troops == expected_survivors[id].troops,
			marker + "：%s の配下の帰還先と人数を反映する（%s）" % [id, after[id]])
		var experience := 1 if won and id == units[1] else 0
		_check(after[id].progress == original[id].progress + Vector2i(0, experience),
			marker + "：%s が経験値 %d を受け取る（%s）" % [id, experience, after[id].progress])
	print("%s　刻み %d、領有 %s、戦果 %s、帰還 %s" % [marker, result.get("ticks", -1),
		owner, result.get("survivors", {}), after])
	if not _check(_quick_save(game), marker + "：戦果反映後のF5保存を書き込む"):
		return
	game = await _load_quick_save()
	if not _check(game.core != null and game.core.bases.workshop_city.owner == owner
			and _company_states(game.core, participants) == after,
			marker + "：読み直しても領有・各隊の帰還先・兵数・経験値が変わらない"):
		return
	story = game._story_view
	if not _check(story != null and game.core.story.event == _chapter(faction)
			and story.flow.current_id == ("return_home" if won else "rain_loss")
			and story.flow.context.battle == ("win" if won else "lose"), marker + "：勝敗に応じた演出から再開する"):
		return
	if not _check(_press(story._footer, "次へ") and story.flow.current().kind == "end"
			and story.flow.current().text == (route.win if won else route.lose),
			marker + "：作者が決めた結末が出る"):
		return
	_check(_press(story._footer, "閉じる") and game._story_view == null and game.core.story.is_empty(),
		marker + "：結末を閉じて戦略画面へ戻る")


# 同じ保存先を、生成し直したタイトル画面のロード一覧から読む。
func _load_quick_save() -> Node:
	var game := await _open_title()
	if _press(game.dialog, "続きから（ロード）"):
		_press(game.dialog, "すばやく 0", true)
	return game


func _open_title() -> Node:
	_bridge.core = null
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	return game


func _quick_save(game: Node) -> bool:
	var key := InputEventKey.new()
	key.keycode = KEY_F5
	key.pressed = true
	game._unhandled_input(key)
	return _bridge.save_problem.is_empty() and FileAccess.file_exists(_bridge.save_path(0))


# 経験値だけでなく、配下の帰還先と人数も比べられる形で取り出す。
func _company_states(core: RefCounted, ids: Array) -> Dictionary:
	var result := {}
	for id: String in ids:
		var person: Dictionary = core.persons[id]
		result[id] = {"base": person.base, "troops": person.troops,
			"progress": Vector2i(person.level, person.exp), "faction": person.faction, "acted": person.acted}
	return result


func _chapter(faction: String) -> String:
	return "river_" + faction


# 作品の開く・書き出す操作で表示されるファイル窓を取り出す。
func _open_chooser(editor: Control, caption: String) -> FileDialog:
	if _press(editor, caption):
		for child in editor.get_children():
			if child is FileDialog and child.visible:
				return child
	_check(false, "ファイル窓が開く：" + caption)
	return null


func _press(parent: Node, title: String, prefix := false) -> bool:
	for button: Button in parent.find_children("*", "Button", true, false):
		if not button.disabled and (button.text == title or (prefix and button.text.begins_with(title))):
			button.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, title, prefix)


func _remove_tree(path: String) -> void:
	for name in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(name))
	for name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(name))
	DirAccess.remove_absolute(path)


func _check(ok: bool, caption: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + caption)
	return ok
