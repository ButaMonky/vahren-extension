# 作者が入力した戦闘の目標を、戦略画面と再開の経路で確認する。
extends "res://tests/check_returning_tide_campaign.gd"

const EventEditor := preload("res://scripts/strategy/scenario_event_editor.gd")
const OBJECTIVE := "番衆の守備隊を退け、葦原の水路を確保する。"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var work := Document.new()
	if not _check(work.open(CAMPAIGN) == OK, "作品を開く"):
		_finish()
		return
	var west := _event(work.data, "w_field")
	var field: Dictionary = west.nodes[1]
	var author := EventEditor.new()
	author.scenario = work.data
	root.add_child(author)
	author.select_event(work.data.events.find(west), 1)
	var input := author.find_child("BattleObjective", true, false) as LineEdit
	if not _check(input != null, "戦闘場面に目標の入力欄がある"):
		author.queue_free()
		await process_frame
		_finish()
		return
	input.text = OBJECTIVE
	input.text_changed.emit(input.text)
	_check(field.get("objective") == OBJECTIVE and author.edit_state.is_dirty(), "入力が戦闘の台本と変更表示に反映される")
	var path := "user://chapter-objective-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var reopened := Document.new()
	var saved := not FileAccess.file_exists(path) and work.save(path) == OK
	var opened := saved and reopened.open(path) == OK
	if saved:
		DirAccess.remove_absolute(path)
	if not _check(opened and _event(reopened.data, "w_field").nodes[1].get("objective") == OBJECTIVE,
			"作品を保存してJSONを読み直すと入力が残っている"):
		author.queue_free()
		await process_frame
		_finish()
		return
	var decoded := reopened.data
	var invalid := west.duplicate(true)
	invalid.nodes[1].objective = ["目標"]
	_check(not Flow.validate(invalid).is_empty(), "文字列でない目標は検査で知らせる")
	invalid.nodes[1].objective = "マ".repeat(65)
	_check(not Flow.validate(invalid).is_empty(), "表示上限を越える目標は検査で知らせる")
	author.queue_free()
	await process_frame
	var bridge := root.get_node("Bridge")
	bridge.core = null
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._open_builtin_story(decoded)
	game._start_new("boat_union")
	_check(not _visible(game), "出撃を待つ前に目標を出さない")
	if not _check(_press(game._story_view, "次へ") and _press(game._story_view, "戦略地図へ"), "序章から戦略地図に出る"):
		_finish()
		return
	_check(_visible(game) and _objective(game).text == "目標　" + OBJECTIVE, "戦闘を待つ間に作者の目標が出る")
	var shot := OS.get_environment("VAHREN_CHAPTER_OBJECTIVE_CAPTURE")
	var capture := not shot.is_empty() and DisplayServer.get_name() != "headless"
	if capture:
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		_check(_visible(game) and image.get_size() == Vector2i(1920, 1080) and image.save_png(shot) == OK,
			"目標が見える1920×1080の画面を保存する")
	var save: Dictionary = JSON.parse_string(JSON.stringify(game.core.to_dict()))
	var restored = Strategy.make_core(decoded)
	if not _check(restored.from_dict(save).is_empty(), "戦略のセーブデータを読み直す"):
		_finish()
		return
	bridge.core = restored
	game._after_load()
	_check(_visible(game) and _objective(game).text == "目標　" + OBJECTIVE, "読み直しても同じ章の目標が出る")
	game._record_story_battle("east_flat", true)
	_check(_visible(game), "別の拠点での戦闘では消えない")
	game._record_story_battle("west_reed", false, true)
	_check(not _visible(game), "対象の戦闘が決着したら直ちに消える")
	game._process(0.0)
	_check(game._story_view != null and game._story_view.flow.current_id == "w_field_retreat",
		"目標の表示を終えて従来の撤退先へ進む")
	bridge.core = null
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	game = current_scene
	game.set_process(false)
	_event(decoded, "e_field").nodes[1].erase("objective")
	game._open_builtin_story(decoded)
	game._start_new("beacon_watch")
	_check(_press(game._story_view, "次へ") and _press(game._story_view, "戦略地図へ")
		and game.core.story.get("base") == "east_flat" and not _visible(game), "目標未設定の旧作品も通常に進む")
	bridge.core = null
	await process_frame
	_check(_passed + _failed == 15 + int(capture), "すべての確認を通った")
	_finish()


func _objective(game: Node) -> Label:
	return game.find_child("ChapterObjective", true, false) as Label


func _visible(game: Node) -> bool:
	var label := _objective(game)
	return label != null and label.is_visible_in_tree()


func _finish() -> void:
	print("章の目標　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))
