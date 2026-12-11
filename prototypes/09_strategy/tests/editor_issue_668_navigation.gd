# 通常の作品検査を開いたまま、同名の参照と欠落素材を正しい帯で直す。
extends "res://tests/editor_project_check_dock.gd"

const EventEditor := preload("res://scripts/strategy/scenario_event_editor.gd")
const CaseData := preload("res://tests/check_issue_668_paths.gd")
const Package := preload("res://scripts/strategy/portable_game.gd")
var _fixture_root := ""
var _registered_id := ""


# 既存の検査画面から修正し、保存・移設できる実際の作品を作る。
func _run() -> void:
	root.size = Vector2i(1366, 768)
	_fixture_root = ProjectSettings.globalize_path("user://navigation-668-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(_fixture_root)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json(WORKSHOP)
	var factory := CaseData.new()
	var missing := _fixture_root.path_join("missing.png")
	var good := _fixture_root.path_join("replacement.png")
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.CORNFLOWER_BLUE)
	if not _check(image.save_png(good) == OK, "差し替え用PNGを作る"):
		_finish()
		return
	var route := factory._shot("main", [factory._reference("use_relay", "relay", 1)])
	var relay := factory._shot("relay", [factory._reference("use_source", "source", 1)])
	var sound_path := _fixture_root.path_join("replacement.wav")
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_8_BITS
	sound.mix_rate = 8000
	var samples := PackedByteArray()
	samples.resize(8000)
	samples.fill(128)
	sound.data = samples
	if not _check(sound.save_to_wav(sound_path) == OK, "差し替え用の音声を作る"):
		factory.free()
		_finish()
		return
	var child := factory._embedded("embedded", [factory._reference("nested_ref", "missing_nested", 1),
		factory._background("nested_image", missing, 2)], 4)
	var voice := {"id": "missing_voice", "kind": "audio", "start": 0.0, "end": 1.0,
		"layer": 5, "source": _fixture_root.path_join("missing.wav")}
	var mixed := factory._embedded("mixed", [factory._background("mixed_back", good, 1),
		{"id": "mixed_camera", "kind": "camera", "start": 0.0, "end": 1.0},
		factory._background("mixed_front", good, 2)], 6)
	mixed.shot.layer_order = "free"
	var source := factory._shot("source", [factory._reference("broken_a", "missing_a", 1),
		factory._reference("broken_b", "missing_b", 2), factory._background("missing_image", missing, 3), child, voice, mixed])
	var valid := factory._shot("valid", [factory._background("known_image", good, 1)])
	editor.initial_data.events = factory._project([route, relay, source, valid]).events
	editor.initial_data.intro_events = {"blue": "event"}
	factory.free()
	root.add_child(editor)
	await _settle()

	var tools := editor.find_child("StrategyToolsMenu", true, false) as MenuButton
	if not _check(tools != null and await _open_inspector(tools), "通常メニューから作品の検査を開く"):
		_finish()
		return
	var dock := editor.find_child("StrategyProjectInspectDock", true, false)
	var items := dock.find_child("StrategyProjectIssues", true, false) as ItemList
	var jump := _button(dock, "問題の場所へ")
	if not _check(items != null and jump != null, "通常の検査欄に問題の場所へがある"):
		_finish()
		return
	if not await _repair_scene_references(editor, source, dock, items, jump):
		_finish()
		return
	if not await _repair_embedded_reference(editor, dock, items, jump):
		_finish()
		return
	if not await _repair_image(editor, dock, items, jump, good):
		_finish()
		return
	if not await _repair_extra_asset(editor, dock, items, jump, ["embedded", "nested_image"], good):
		_finish()
		return
	if not await _repair_extra_asset(editor, dock, items, jump, ["missing_voice"], sound_path):
		_finish()
		return
	await _check_author_preview(editor)
	await _check_export(editor)
	_finish()


# 古い行を選んだまま帯の段を変更し、正しい帯で選び直す。
func _repair_scene_references(editor: Control, source: Dictionary, dock: Node, items: ItemList, jump: Button) -> bool:
	var row := _path_row(items, ["broken_b"])
	if not _check(row >= 0 and _path_row(items, ["broken_a"]) >= 0, "同名の参照切れが2行に分かれる"):
		return false
	_select_issue(items, row)
	var owner: Dictionary = editor.doc.data.events[0].nodes[2]
	var target: Dictionary = owner.shot.tracks.pop_at(1)
	owner.shot.tracks.push_front(target)
	for index: int in owner.shot.tracks.size():
		owner.shot.tracks[index].layer = index + 1
	if not _check(owner.id == source.id and target.id == "broken_b" and owner.shot.tracks[0].id == target.id,
		"検査後に選んだ帯を二番目から先頭へ動かす"):
		return false
	target.locked = true
	await _press(jump)
	var locked_editor := _visible_event(editor)
	if not _check(locked_editor != null and locked_editor._node().id == "source"
		and locked_editor._shot.selected == -1 and locked_editor._shot._track_status.visible
		and locked_editor._shot.find_child("StoryCompositionChange", true, false) == null
		and target.locked and target.shot_ref.node == "missing_b",
		"ロック済みの帯の場所を案内し、別の帯や参照を書き換えない"):
		return false
	locked_editor.close_requested.emit()
	await _settle()
	target.locked = false
	_select_issue(items, row)
	await _press(jump)
	var event_editor := _visible_event(editor)
	if not _check(event_editor != null and event_editor._node().id == "source"
		and event_editor._shot._current().get("id", "") == "broken_b", "一覧の帯IDから該当場面と帯を開く"):
		return false
	if not await _choose_scene(event_editor, "valid"):
		return false
	_check(_reference_points_to(owner, "broken_b", "valid") and _reference_points_to(owner, "broken_a", "missing_a"),
		"選んだ参照だけを直す")
	event_editor.close_requested.emit()
	await _settle()
	await _press(dock.find_child("StrategyProjectRefresh", true, false) as Button)
	row = _path_row(items, ["broken_a"])
	if not _check(row >= 0 and _path_row(items, ["broken_b"]) < 0, "再検査に未修復の参照だけが残る"):
		return false
	_select_issue(items, row)
	await _press(jump)
	event_editor = _visible_event(editor)
	if not _check(event_editor != null and event_editor._shot._current().get("id", "") == "broken_a", "残った帯も直接開く"):
		return false
	if not await _choose_scene(event_editor, "valid"):
		return false
	event_editor.close_requested.emit()
	await _settle()
	return true


# 既存の「参照先を選び直す」から同名の場面をIDで指定する。
func _choose_scene(event_editor: EventEditor, target: String) -> bool:
	var change := event_editor.find_child("StoryCompositionChange", true, false) as Button
	if not _check(change != null, "帯の設定から参照先を選び直せる"):
		return false
	await _press(change)
	var picker := event_editor.find_child("StoryCompositionChoice", true, false) as OptionButton
	if not _check(picker != null, "参照する場面の選択欄を開く"):
		return false
	for i in picker.item_count:
		var reference: Dictionary = picker.get_item_metadata(i)
		if reference.get("node") == target:
			picker.select(i)
			(picker.get_window() as ConfirmationDialog).confirmed.emit()
			await _settle()
			return true
	return _check(false, "指定した場面IDを選べる")


# 通常検査の画像行から既存の差し替え窓を開き、個別に修復する。
func _repair_image(editor: Control, dock: Node, items: ItemList, jump: Button, good: String) -> bool:
	await _press(dock.find_child("StrategyProjectRefresh", true, false) as Button)
	var row := _path_row(items, ["missing_image"])
	if not _check(row >= 0, "通常検査に不足画像の使用箇所が残る"):
		return false
	var source: Dictionary = editor.doc.data.events[0].nodes[2]
	var track := _track_by_id(source.shot, "missing_image")
	track.locked = true
	_select_issue(items, row)
	await _press(jump)
	var locked_editor := _visible_event(editor)
	if not _check(locked_editor != null and locked_editor._shot.selected == -1
		and locked_editor._shot._track_status.visible and track.locked
		and editor.find_child("RepairAssetReplace", true, false) == null,
		"ロックされた素材の帯は案内だけ出し、差し替え窓は開かない"):
		return false
	locked_editor.close_requested.emit()
	await _settle()
	track.locked = false
	_select_issue(items, row)
	await _press(jump)
	var event_editor := _visible_event(editor)
	if not _check(event_editor != null and event_editor._node().id == "source"
		and event_editor._shot._current().get("id", "") == "missing_image", "素材の欠落でも該当帯を開く"):
		return false
	var replace := editor.find_child("RepairAssetReplace", true, false) as Button
	if not _check(replace != null, "既存の素材修復窓で選び直せる"):
		return false
	var window := replace.get_window()
	await _press(replace)
	var dialogs := window.find_children("*", "FileDialog", true, false)
	if not _check(dialogs.size() == 1, "差し替え用のファイル選択を開く"):
		return false
	(dialogs[0] as FileDialog).file_selected.emit(good)
	await _settle()
	_check(event_editor._shot._current().get("id", "") == "missing_image", "差し替え後も修復対象の帯を選んでいる")
	event_editor.close_requested.emit()
	await _settle()
	await _press(dock.find_child("StrategyProjectRefresh", true, false) as Button)
	return _check(_path_row(items, ["missing_image"]) < 0 and _path_row(items, ["broken_a"]) < 0,
		"再検査で修復した行が消える")


# 埋め込みの子にも同じ参照選択を使い、親帯の設定を変えない。
func _repair_embedded_reference(editor: Control, dock: Node, items: ItemList, jump: Button) -> bool:
	await _press(dock.find_child("StrategyProjectRefresh", true, false) as Button)
	var path := ["embedded", "nested_ref"]
	var row := _path_row(items, path)
	if not _check(row >= 0, "埋め込んだ子の参照も通常検査に出る"):
		return false
	_select_issue(items, row)
	await _press(jump)
	var events := _visible_event(editor)
	if not _check(events != null and events._node().id == "source"
		and events._shot._current().get("id", "") == "embedded" and events._shot._repair_track_path == path,
		"親帯を開いて修復対象の子帯を示す"):
		return false
	if not await _choose_scene(events, "valid"):
		return false
	var parent := _track_by_id(events._node().shot, "embedded")
	var child := _track_by_id(parent.shot, "nested_ref")
	_check(child.get("shot_ref", {}).get("node") == "valid" and not parent.has("shot_ref"),
		"埋め込みを保ったまま子の参照だけを直す")
	var mixed_tracks: Array = _track_by_id(events._node().shot, "mixed").shot.tracks
	_check(mixed_tracks.map(func(band: Dictionary) -> String: return band.id) == ["mixed_back", "mixed_camera", "mixed_front"]
		and not mixed_tracks[1].has("layer"), "すでに段順を決めた埋め込みでは段のない帯も元の位置に残る")
	events.close_requested.emit()
	await _settle()
	return true


# 画像の埋め込み先または音声帯を開き、既存の選択窓から個別に直す。
func _repair_extra_asset(editor: Control, dock: Node, items: ItemList, jump: Button, path: Array, replacement: String) -> bool:
	await _press(dock.find_child("StrategyProjectRefresh", true, false) as Button)
	var row := _path_row(items, path)
	if not _check(row >= 0, "通常検査に素材の使用箇所が出る " + str(path)):
		return false
	_select_issue(items, row)
	await _press(jump)
	var events := _visible_event(editor)
	var replace := editor.find_child("RepairAssetReplace", true, false) as Button
	if not _check(events != null and events._node().id == "source"
		and events._shot._current().get("id", "") == path[0] and replace != null,
		"修復する素材のある帯を開く " + str(path)):
		return false
	var window := replace.get_window()
	_check(window.issue.get("track_path", []) == path, "差し替え窓は対象の使用箇所を保つ")
	await _press(replace)
	var dialogs := window.find_children("*", "FileDialog", true, false)
	if not _check(dialogs.size() == 1, "素材の選択窓を開く"):
		return false
	(dialogs[0] as FileDialog).file_selected.emit(replacement)
	await _settle()
	events.close_requested.emit()
	await _settle()
	await _press(dock.find_child("StrategyProjectRefresh", true, false) as Button)
	return _check(_path_row(items, path) < 0, "直した素材は再検査に出ない")



# 修復直後に別名保存し、書き出し先を移して通常の配布登録を確認する。
func _check_export(editor: Control) -> void:
	var path := _fixture_root.path_join("work.json")
	var reloaded := Editor.Document.new()
	var save: Error = editor.doc.save(path)
	if not _check(save == OK, "通常保存できる %s" % editor.doc.problem):
		var source: Dictionary = editor.doc.data.events[0].nodes[2]
		print("修復後の帯 ", JSON.stringify(source.shot.tracks))
		return
	var opened := reloaded.open(path)
	if not _check(opened == OK and reloaded.asset_issues().is_empty(),
		"通常保存から厳格に再読込できる %s" % reloaded.problem):
		return
	var draft := {"name": "参照修復の試験", "factions": [{"id": "blue", "name": "評議会", "kind": "faction"}],
		"scenarios": [{"id": "trial", "name": "開幕", "source": path, "factions": {"blue": "blue"}, "persons": {}}]}
	var exported := Package.export_game(_fixture_root, draft)
	if not _check(exported.problem.is_empty(), "修復した作品を通常の方式で書き出す " + exported.problem):
		return
	var moved := _fixture_root.path_join("received")
	var original: String = String(exported.path).get_base_dir()
	if not _check(DirAccess.rename_absolute(original, moved) == OK, "配布フォルダーを移す"):
		return
	var registered := Package.register(moved.path_join("game.json"))
	if _check(registered.problem.is_empty() and not registered.game.is_empty(), "移設した作品を通常の配布物として登録する"):
		editor.queue_free()
		await _settle()
		_registered_id = String(registered.game.id)
		await _check_registered_play(_registered_id)


# 移した作品を通常タイトルから開き、子の場面でも差し替えた画像を解決する。
func _check_registered_play(game_id: String) -> void:
	change_scene_to_file("res://scenes/game_launcher.tscn")
	await scene_changed
	await _settle()
	var launcher := current_scene
	var pick := launcher.find_child("GameSelect_" + game_id, true, false) as Button
	var start := launcher.find_child("LaunchSelectedGame", true, false) as Button
	if not _check(pick != null and start != null, "ゲーム選択に移設した作品が出る"):
		return
	await _press(pick)
	start.pressed.emit()
	await scene_changed
	await _settle()
	var strategy := current_scene
	var begin := strategy.find_child("GameMenuNew", true, false) as Button
	if not _check(begin != null, "配布した作品の通常タイトルを開く"):
		return
	await _press(begin)
	var side := strategy.find_child("GameFaction_blue", true, false) as Button
	if not _check(side != null, "通常タイトルから評議会を選べる"):
		return
	await _press(side)
	var view: Control = strategy._story_view
	if not _check(view != null and view.flow.current_id == "main", "開始時の演出を通常プレイで開く"):
		return
	_check(_all_media_available(view._canvas.shot), "三段参照の先で修復済み画像と音声を読み込める")
	root.get_node("Bridge").core = null


# 並び順が変わっても参照帯と素材帯をIDで調べる。
func _track_by_id(shot: Dictionary, id: String) -> Dictionary:
	for track: Dictionary in shot.get("tracks", []):
		if track.get("id") == id:
			return track
	return {}



# 作者の既存の下見からも、修復した参照先の素材を解決する。
func _check_author_preview(editor: Control) -> void:
	var events: EventEditor = editor._open_events("event", "main")
	await _settle()
	var preview := _button(events, "冒頭から下見")
	if not _check(preview != null and not preview.disabled, "修復後に作者の下見を開始できる"):
		events.close_requested.emit()
		await _settle()
		return
	await _press(preview)
	if _check(is_instance_valid(events._preview) and events._preview.flow.current_id == "main",
		"作者の下見でも冒頭の演出を開く"):
		_check(_all_media_available(events._preview._canvas.shot), "作者の下見で画像と音声の修復が反映される")
		events._close_preview()
	events.close_requested.emit()
	await _settle()


# 加工した場面の共有参照を辿り、直した素材ファイルが揃うことを確かめる。
func _all_media_available(shot: Dictionary) -> bool:
	var middle: Dictionary = _track_by_id(shot, "use_relay").get("shot", {})
	var source: Dictionary = _track_by_id(middle, "use_source").get("shot", {})
	var nested: Dictionary = _track_by_id(source, "embedded").get("shot", {})
	var image := _track_by_id(source, "missing_image")
	var audio := _track_by_id(source, "missing_voice")
	var nested_image := _track_by_id(nested, "nested_image")
	return FileAccess.file_exists(String(image.get("source", ""))) \
		and FileAccess.file_exists(String(audio.get("source", ""))) \
		and FileAccess.file_exists(String(nested_image.get("source", "")))



# 選択中の行位置は表示名でなく診断の帯IDから得る。
func _path_row(items: ItemList, path: Array) -> int:
	for index in items.item_count:
		var issue: Variant = items.get_item_metadata(index)
		if issue is Dictionary and issue.get("track_path", []) == path:
			return index
	return -1


# 目の前に開いた編集ウィンドウを取得する。
func _visible_event(editor: Control) -> EventEditor:
	for node: Node in editor.get_children():
		if node is EventEditor and node.visible:
			return node
	return null


# 指定した帯だけが期待した場面を参照しているかを調べる。
func _reference_points_to(owner: Dictionary, id: String, target: String) -> bool:
	for track: Dictionary in owner.shot.tracks:
		if track.id == id:
			return track.get("shot_ref", {}).get("node") == target
	return false


# 実行結果は既存の試験実行器が読める形式で出す。
func _finish() -> void:
	if Package.valid_game_id(_registered_id):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Package.REGISTRY_DIR.path_join(_registered_id + ".json")))
	print("通常検査で参照と素材を修復　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))
