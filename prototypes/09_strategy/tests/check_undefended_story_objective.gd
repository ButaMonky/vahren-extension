# 戦略地図で守備隊のいない拠点を占領し、出撃の物語とセーブを確かめる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")

var _passed := 0
var _failed := 0
var _bridge: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_bridge = root.get_node("Bridge")
	var path: String = _bridge.save_path(0)
	var existed := FileAccess.file_exists(path)
	var old := FileAccess.get_file_as_bytes(path) if existed else PackedByteArray()
	await _play()
	if existed:
		var file := FileAccess.open(path, FileAccess.WRITE)
		if _check(file != null, "試験前のセーブを戻す"):
			file.store_buffer(old)
	elif FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	_bridge.core = null
	print("守備隊のいない拠点と物語　成功 %d、失敗 %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


# 既存のシナリオを元に、守備隊のいない隣接拠点を二つ用意する。
func _fixture() -> Dictionary:
	var world: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	world.persons = world.persons.filter(func(person: Dictionary): return person.id != "keeper")
	var vacant: Dictionary = world.bases[1].duplicate(true)
	vacant.merge({"id": "field_post", "name": "空きの見張り台", "x": 610, "y": 690, "owner": ""}, true)
	world.bases.append(vacant)
	world.roads.append(["workshop_west", "field_post"])
	world.factions[0].initiative = 100
	world.factions[1].initiative = 10
	world.intro_events = {"blue": "occupy"}
	world.events = [{"id": "occupy", "name": "見張りの交代", "start": "sortie", "nodes": [
		{"id": "sortie", "kind": "battle", "base": "workshop_city", "win": "safe", "lose": "retreat"},
		{"id": "safe", "kind": "end", "text": "水路の街を無事に引き継いだ。"},
		{"id": "retreat", "kind": "end", "text": "渡し場へ引き返した。"},
	]}]
	return world


func _play() -> void:
	var game := await _title()
	game._workshop_scenario = _fixture()
	game._open_title()
	if not _check(_press(game.dialog, "渡し場の評議会　（", true), "通常のタイトルで勢力を選ぶ"):
		return
	var story: Control = game._story_view
	if not _check(story != null and _press(story._footer, "戦略地図へ"), "物語の出撃指示を受けて地図に戻る"):
		return
	var pilot_troops: int = game.core.persons.pilot.troops
	if not _check(_occupy(game, "pilot", "field_post"), "出撃ボタンと地図で同じ道につながる空き拠点を選ぶ"):
		return
	game._process(0.0)
	_check(game.core.bases.field_post.owner == "blue" and game.core.persons.pilot.base == "field_post"
		and game.core.persons.pilot.troops == pilot_troops and game.core.persons.pilot.exp == 1
		and game.dialog == null and _bridge.battle_request.is_empty(),
		"通常の空き拠点は戦闘を開かずに占領する")
	_check(game.core.story.get("waiting", false) and game.core.story.get("base") == "workshop_city"
		and game._story_view == null, "物語と無関係の拠点を占領しても出撃待ちのまま")

	_click_base(game, "workshop_west")
	var escort_troops: int = game.core.persons.escort.troops
	if not _check(_occupy(game, "escort", "workshop_city"), "出撃ボタンと地図で物語の出撃先を選ぶ"):
		return
	_check(game.dialog == null and _bridge.battle_request.is_empty()
		and game.core.bases.workshop_city.owner == "blue" and game.core.persons.escort.exp == 1,
		"守備隊のいない出撃先も地図で占領する")
	var key := InputEventKey.new()
	key.keycode = KEY_F5
	key.pressed = true
	game._unhandled_input(key)
	game._process(0.0)
	_check(_at_ending(game), "守備隊のいない出撃先を占領すると勝利の結末へ進む")

	game = await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true),
			"新たに開いたタイトルから占領直後のセーブを読む"):
		return
	_check(_at_ending(game), "占領直後のセーブを読み直しても勝利の結末に進む")
	_check(game.core.bases.workshop_city.owner == "blue" and game.core.persons.escort.base == "workshop_city"
		and game.core.persons.escort.troops == escort_troops and game.core.persons.escort.exp == 1,
		"読み直した後も領地・兵数・経験値を重ねて変更しない")


# 実際の人材一覧、出撃ボタン、戦略地図の手順を通す。
func _occupy(game: Node, person: String, target: String) -> bool:
	for i in game.person_list.item_count:
		if game.person_list.get_item_metadata(i) == person:
			game.person_list.select(i)
			game.person_list.multi_selected.emit(i, true)
			if game.buttons["attack"].disabled:
				return false
			game.buttons["attack"].pressed.emit()
			_click_base(game, target)
			return true
	return false


func _click_base(game: Node, target: String) -> void:
	var click := InputEventMouseButton.new()
	click.position = game.base_pos(target)
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	game.overlay._gui_input(click)


func _at_ending(game: Node) -> bool:
	var story: Control = game._story_view
	return story != null and story.flow.current_id == "safe" and story.flow.context.battle == "win"


func _title() -> Node:
	_bridge.core = null
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	current_scene.set_process(false)
	return current_scene


func _press(parent: Node, text: String, prefix := false) -> bool:
	for button: Button in parent.find_children("*", "Button", true, false):
		if not button.disabled and (button.text == text or (prefix and button.text.begins_with(text))):
			button.pressed.emit()
			return true
	return false


func _check(ok: bool, text: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + text)
	return ok
