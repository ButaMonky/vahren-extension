# 作者の入口からLuaの例を探し、実際の利用文脈で実行する。
extends "res://tests/check_strategy_project_inspector.gd"

const Flow := preload("res://scripts/strategy/scenario_event.gd")
const SkillEditor := preload("res://scripts/strategy/combat_skill_editor.gd")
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
	_check(rows.item_count == 63 and "apply_status" in rows.get_item_text(0)
		and "remove_status" in rows.get_item_text(1), "技の命中だけに絞る")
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
	_check_query_examples(dialog, context, rows)
	await process_frame
	var popup_area := Rect2(Vector2(dialog.position), Vector2(dialog.size))
	_check(Rect2(Vector2.ZERO, Vector2(root.size)).encloses(popup_area)
		and Rect2(Vector2.ZERO, Vector2(dialog.size)).encloses(copy.get_global_rect()),
		"一覧とコピーの操作が画面内に収まる")
	var capture := OS.get_environment("VAHREN_LUA_REFERENCE_CAPTURE")
	var take_shot := not capture.is_empty() and DisplayServer.get_name() != "headless"
	dialog.queue_free()
	await process_frame
	var events := editor._open_events()
	_check(_press(events, "Lua関数一覧…") and events.find_child("LuaAuthorReference", true, false) != null,
		"イベント編集中も同じ関数一覧を開ける")
	editor.queue_free()
	await process_frame
	await _check_insertion(capture, take_shot)
	_check(_passed + _failed == 26 + int(take_shot), "すべての確認を通った")
	_finish()


func _check_insertion(capture: String, take_shot: bool) -> void:
	var skills := SkillEditor.new()
	skills.scenario = Loader.load_json(WORKSHOP)
	root.add_child(skills)
	var original := '-- 描いた処理\napply_status("slow")'
	var skill := {"name": "試作の突き", "on_hit_lua": original}
	skills._open_hit_lua(skill)
	var hit_dialog := skills.find_child("SkillHitLuaDialog", true, false) as AcceptDialog
	var source := hit_dialog.find_child("SkillHitLuaSource", true, false) as TextEdit
	source.select(1, 0, 1, source.get_line(1).length())
	var button := hit_dialog.find_child("LuaSourceReference", true, false) as Button
	button.pressed.emit()
	await process_frame
	var dialog := source.get_node("LuaAuthorReference") as AcceptDialog
	var context := dialog.find_child("LuaReferenceContext", true, false) as OptionButton
	var rows := dialog.find_child("LuaReferenceEntries", true, false) as ItemList
	var insert := dialog.find_child("LuaReferenceInsert", true, false) as Button
	_check(context.get_selected_metadata() == "hit" and rows.item_count == 63 and not insert.disabled,
		"命中Luaの入力欄では、最初から命中の用例が出る")
	_pick_text(context, "技の発動")
	_check(insert.disabled and source.text == original, "別の場面の用例は読めるが挿入できない")
	var search := dialog.find_child("LuaReferenceSearch", true, false) as LineEdit
	search.text = "見つからない関数"
	search.text_changed.emit(search.text)
	_check(insert.disabled and rows.item_count == 0, "検索結果なしでは挿入できない")
	search.clear()
	search.text_changed.emit("")
	_pick_text(context, "技の命中")
	var snippet := _example(dialog, rows, "remove_status")
	var hit := Hit.new()
	_check(hit.compile("remove", snippet).is_empty(), "解除例を命中時Luaとして読める")
	await process_frame
	_check(Rect2(Vector2.ZERO, Vector2(dialog.size)).encloses(insert.get_global_rect()), "挿入ボタンが窓の内側に収まる")
	if take_shot:
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "入力欄から開いた一覧の実画面を保存する")
	insert.pressed.emit()
	await process_frame
	_check(not is_instance_valid(dialog) and source.text == "-- 描いた処理\n" + snippet and skill.on_hit_lua == original,
		"選択範囲だけを差し替え、技データは保存を押すまでそのまま")
	source.undo()
	_check(source.text == original, "一度の元に戻すで挿入前の本文に戻る")
	skills.queue_free()
	await process_frame


# 段階Q6（LUA-QUERY-FUNCTIONS §8）：一覧の決まりの場所と、探す関数・配列の小関数の例。
func _check_query_examples(dialog: Node, context: OptionButton, rows: ItemList) -> void:
	_pick_text(context, "一覧の決まり")
	_check(rows.item_count == 13 and _named(dialog, rows, "list_candidates()　レベルの高い順に登用の一覧を並べる") != "",
		"一覧の決まりだけに絞り、登用の並べ替えの例を出す")
	_pick_text(context, "ギミックの開始")
	var trigger := Trigger.new()
	trigger.prepare(_named(dialog, rows, "find_persons{...}　敵の残りが3人以下なら"), "query")
	_check(trigger.problem.is_empty() and trigger.evaluate(Vector2i.ZERO, Vector2i.ZERO, false, 3, 30),
		"敵の残りの開始条件を実行できる（戦闘の外では0人）")
	trigger.prepare(_named(dialog, rows, "pick_random(list, n)・random_int(a, b)"), "pick")
	_check(trigger.problem.is_empty(), "ギミックの開始でも配列の小関数の例を読める")
	_pick_text(context, "技の命中")
	var hit := Hit.new()
	_check(hit.compile("summon2", _named(dialog, rows, "find_persons{...}　使い手の勢力から2人を呼ぶ")).is_empty(),
		"使い手の勢力から2人を呼ぶ例を命中時Luaとして読める")
	_pick_text(context, "すべての場所")
	var vm = ClassDB.instantiate("LuaAPI")
	vm.bind_libraries(["base"])
	var broken: Array = []
	for entry: Array in dialog.EXAMPLES:
		var result = vm.do_string("local f, e = load(..., \"=example\", \"t\")\nreturn e or \"\"", [entry[3]])
		if not result is String or not String(result).is_empty():
			broken.append(entry[1])
	_check(broken.is_empty(), "すべての例が Lua の文法の検査を通る：%s" % [broken])


func _named(dialog: Node, rows: ItemList, title: String) -> String:
	for index in rows.item_count:
		if rows.get_item_text(index) == title:
			rows.select(index)
			rows.item_selected.emit(index)
			return (dialog.find_child("LuaReferenceExample", true, false) as TextEdit).text
	return ""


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
