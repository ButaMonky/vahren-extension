# 移設した配布ゲームを通常タイトルから遊び、参照した台詞のクリックと F5 再開を確かめる。
# 試験専用の空の APPDATA で実行する。
extends "res://tests/editor_game_launcher.gd"

const Loader := preload("res://scripts/data_loader.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Package := preload("res://scripts/strategy/portable_game.gd")
const SOURCE := "res://data/strategy/city_workshop.json"
const LINE := "合図を待つ"
var _game_id := ""
var _folder := ""


# 同じ本文を直接置いた作品と、一つの台詞を二度参照した作品を比較する。
func _run() -> void:
	root.size = Vector2i(1280, 720)
	_folder = ProjectSettings.globalize_path("user://issue-1141-%d" % Time.get_ticks_usec())
	if not _check(DirAccess.make_dir_recursive_absolute(_folder) == OK, "試験専用のフォルダーを作る"):
		_finish()
		return
	var bridge := root.get_node("Bridge")
	bridge.settings["text_speed"] = 100
	bridge.settings["skip_unread"] = false
	for nested: bool in [false, true]:
		var path := _write_moved_game(nested)
		if not path.is_empty():
			await _play_and_resume(path, nested)
		bridge.core = null
	_finish()


# 同梱の見本を雛形にメッセージだけを作り、通常の配布処理で別のパスへ移す。
func _write_moved_game(nested: bool) -> String:
	var suffix := "nested" if nested else "direct"
	var doc := Document.new()
	if not _check(doc.open(SOURCE) == OK, "自作の雛形を開く " + suffix):
		return ""
	var nodes: Array = [{"id": "briefing", "kind": "shot", "title": "出発", "next": "done",
		"shot": {"duration": 5.0, "tracks": [_line("first", 0.7), _line("second", 2.7)]}},
		{"id": "done", "kind": "end"}]
	if nested:
		nodes[0].shot.tracks = [_reference("first", 0.5), _reference("second", 2.5)]
		nodes.append({"id": "source", "kind": "shot", "title": "呼び出す台詞", "next": "done",
			"shot": {"duration": 1.25, "tracks": [_line("line", 0.2)]}})
	doc.data.events = [{"id": "dispatch", "name": "出発", "start": "briefing", "nodes": nodes}]
	doc.data.intro_events = {"blue": "dispatch"}
	var source := _folder.path_join(suffix + ".json")
	if not _check(doc.save(source) == OK, "試験用作品を保存する %s %s" % [suffix, doc.problem]):
		return ""
	var draft := {"name": "参照演出の試験 " + suffix,
		"factions": [{"id": "ferrymen", "name": "渡し守", "kind": "faction"}],
		"scenarios": [{"id": "trial", "name": "出発", "source": source,
			"factions": {"ferrymen": "blue"}, "persons": {}}]}
	var result := Package.export_game(_folder, draft)
	if not _check(result.problem.is_empty(), "配布物を作る %s %s" % [suffix, result.problem]):
		return ""
	var original: String = String(result.path).get_base_dir()
	var moved := _folder.path_join(suffix)
	if not _check(DirAccess.rename_absolute(original, moved) == OK and not DirAccess.dir_exists_absolute(original),
			"書き出した配布物を別のパスへ移す " + suffix):
		return ""
	return moved.path_join("game.json")


# 行末の <p> で一度だけ止まる一行を置く。
func _line(id: String, start: float) -> Dictionary:
	return {"id": id, "kind": "text", "layer": 1, "start": start, "end": start + 0.8,
		"speaker": "渡し守", "properties": {"text": LINE + "<p>", "reveal_speed": 10}}


# 同じ元の場面を時間だけ変えて置く。
func _reference(id: String, start: float) -> Dictionary:
	return {"id": id, "kind": "composition", "layer": 1, "start": start, "end": start + 1.25,
		"shot_ref": {"event": "dispatch", "node": "source"}}


# 受け取り側のゲーム選択とタイトルを通り、表示した台詞を実際の入力経路で送る。
func _play_and_resume(manifest: String, nested: bool) -> void:
	var bridge := root.get_node("Bridge")
	change_scene_to_file(SELECTOR)
	await scene_changed
	await process_frame
	var launcher := current_scene
	if not _check(_press(launcher, "RegisterExistingGame"), "通常のゲーム選択から登録"):
		return
	await process_frame
	var dialogs := launcher.find_children("*", "FileDialog", true, false)
	if not _check(dialogs.size() == 1, "登録するファイルの選択窓が開く"):
		return
	(dialogs[0] as FileDialog).file_selected.emit(manifest)
	_game_id = launcher._selected
	var game := await _launch(launcher)
	if game == null or not _check(_press(game, "GameMenuNew") and _press(game, "GameFaction_ferrymen"),
			"通常タイトルから渡し守で開始"):
		return
	await process_frame
	var view: Control = game._story_view
	if not _check(view != null and view.flow.current_id == "briefing", "試験する演出が開く"):
		return
	view.set_process(false)
	view._process(1.35)
	var first_wait: bool = view._stop_state.waiting
	var first_at: float = view._clock
	var first_unread: bool = not view._line.is_empty() and not view._line.get("seen", true)
	_check(first_wait and first_unread, "一度目の未読の台詞で待つ")
	if first_wait:
		_click(view)
		if view._stop_state.waiting:
			_click(view)
	view._process(3.0)
	var second_wait: bool = view._stop_state.waiting
	var before: float = view._clock
	var history: Array[String] = []
	for entry: Dictionary in view._lines_read:
		history.append(entry.get("text", entry.get("body", "")))
	_check(second_wait and before > first_at, "二度目の台詞で別の時刻に待つ")
	_check(history == [LINE, LINE], "二度の出現が履歴に一件ずつ並ぶ")
	_check(view._line.get("seen", false) == nested, "同じ元台詞の参照でだけ既読が共有される")
	_key(KEY_F5)
	var saved: Variant = Loader.load_json(bridge.save_path(0))
	if not _check(saved is Dictionary and saved.get("story") is Dictionary, "実 F5 で物語のセーブができる"):
		return
	var saved_clock: bool = saved.story.has("shot_clock")
	bridge.core = null
	change_scene_to_file(SELECTOR)
	await scene_changed
	await process_frame
	game = await _launch(current_scene)
	if game == null or not _check(_press(game, "GameMenuContinue") and _press_text(game.dialog, "すばやく 0", true),
			"通常タイトルの続きからで F5 枠を選ぶ"):
		return
	view = game._story_view
	if not _check(view != null, "再開後に同じ演出を開く"):
		return
	view.set_process(false)
	var resumed: bool = saved_clock and second_wait and view._stop_state.waiting and is_equal_approx(view._clock, before)
	_check(resumed, "二度目のクリック待ちと同じ時刻に再開する")
	if resumed:
		_click(view)
		if view._stop_state.waiting:
			_click(view)
		_check(not view._stop_state.waiting, "再開後もクリックして待ちを解除できる")


# ゲーム選択から同じ配布ゲームを開く。
func _launch(launcher: Node) -> Node:
	if not _check(_press(launcher, "GameSelect_" + _game_id) and _press(launcher, "LaunchSelectedGame"),
			"配布ゲームを開く"):
		return null
	await scene_changed
	await process_frame
	current_scene.set_process(false)
	return current_scene


# 下見の中央を左クリックして通常の GUI 入力を通す。
func _click(view: Control) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = view.get_global_rect().get_center()
		root.push_input(event, true)


# F5 を通常プレイ中の入力処理へ渡す。
func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event)
