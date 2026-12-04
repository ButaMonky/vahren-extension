# 作者の入口からLuaの例を探し、実際の利用文脈で実行する。
extends "res://tests/check_strategy_project_inspector.gd"

const Flow := preload("res://scripts/strategy/scenario_event.gd")
const Hit := preload("res://scripts/skill_hit_lua.gd")
const Cast := preload("res://scripts/skill_cast_lua.gd")
const Trigger := preload("res://scripts/gimmick_trigger.gd")
const Terrain := preload("res://scripts/terrain_lua.gd")


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json(WORKSHOP)
	root.add_child(editor)
	await process_frame
	if not _check(_press(editor, "Lua関数一覧…"), "制作画面のツールから関数一覧を開く"):
		editor.queue_free()
		await process_frame
		_finish()
		return
	var dialog := editor.find_child("LuaAuthorReference", true, false) as AcceptDialog
	var search := dialog.find_child("LuaReferenceSearch", true, false) as LineEdit
	var context := dialog.find_child("LuaReferenceContext", true, false) as OptionButton
	var rows := dialog.find_child("LuaReferenceEntries", true, false) as ItemList
	var copy := dialog.find_child("LuaReferenceCopy", true, false) as Button
	_check(rows.item_count >= 10 and not copy.disabled, "検索前から実行例を選べる")
	search.text = "時間切れ"
	search.text_changed.emit(search.text)
	_check(rows.item_count == 1 and "battle_timed_out" in rows.get_item_text(0), "説明にある日本語から関数を探せる")
	search.text = "帰還テストに使わない語"
	search.text_changed.emit(search.text)
	_check(rows.item_count == 0 and copy.disabled, "見つからないときに古い例をコピーしない")
	search.text = ""
	search.text_changed.emit("")
	_pick_text(context, "技の命中")
	_check(rows.item_count == 1 and "apply_status" in rows.get_item_text(0), "技の命中だけに絞る")
	_pick_text(context, "すべての場所")
	var win := _example(dialog, rows, "battle_result")
	_check(Flow.evaluate_condition(win, {"battle": "win"}) == true, "章の勝利条件を実際に実行できる")
	var road := _example(dialog, rows, "open_road")
	var change: Variant = Flow._evaluate_lua(road, {}, true)
	_check(change is Dictionary and change.roads.size() == 1, "開通の例から変更内容が得られる")
	var cast := Cast.new()
	_check(cast.compile("cast", _example(dialog, rows, "caster_hp")).is_empty()
		and cast.evaluate("cast", 3, 30, 80, 60, 90).allowed, "技の発動条件を実際に実行できる")
	var hit := Hit.new()
	_check(hit.compile("hit", _example(dialog, rows, "apply_status")).is_empty()
		and hit.evaluate("hit", 12, 3, ["slow"]).effect == "slow", "技の命中時に状態を要求できる")
	var terrain := Terrain._evaluate(_example(dialog, rows, "battle_weather"), "bog", true, null, {"slow": 3}, "rain")
	_check(terrain.problem.is_empty() and not terrain.get("effects", {}).is_empty(), "雨の地形初期化の例を実行できる")
	var trigger := Trigger.new()
	trigger.prepare(_example(dialog, rows, "units_in_area"), "area")
	_check(trigger.problem.is_empty() and trigger.evaluate(Vector2i(4, 0), Vector2i.ZERO, true, 3, 30),
		"区域の開始条件を実行できる")
	trigger.prepare(_example(dialog, rows, "units_on_object"), "object")
	_check(trigger.problem.is_empty() and trigger.evaluate(Vector2i.ZERO, Vector2i(10, 10), false, 3, 30),
		"物の開始条件を実行できる")
	await process_frame
	var popup_area := Rect2(Vector2(dialog.position), Vector2(dialog.size))
	_check(Rect2(Vector2.ZERO, Vector2(root.size)).encloses(popup_area)
		and Rect2(Vector2.ZERO, Vector2(dialog.size)).encloses(copy.get_global_rect()),
		"一覧とコピーの操作が画面内に収まる")
	var capture := OS.get_environment("VAHREN_LUA_REFERENCE_CAPTURE")
	var take_shot := not capture.is_empty() and DisplayServer.get_name() != "headless"
	if take_shot:
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "一覧の実画面を保存する")
	dialog.queue_free()
	await process_frame
	var events := editor._open_events()
	_check(_press(events, "Lua関数一覧…") and events.find_child("LuaAuthorReference", true, false) != null,
		"イベント編集中も同じ関数一覧を開ける")
	editor.queue_free()
	await process_frame
	_check(_passed + _failed == 14 + int(take_shot), "すべての確認を通った")
	_finish()


func _example(dialog: Node, rows: ItemList, key: String) -> String:
	for index in rows.item_count:
		if rows.get_item_text(index).begins_with(key + "("):
			rows.select(index)
			rows.item_selected.emit(index)
			var source := dialog.find_child("LuaReferenceExample", true, false) as TextEdit
			return source.text
	return ""


func _finish() -> void:
	print("Lua関数一覧　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))
