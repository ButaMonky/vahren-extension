# ギミックの作者が章の記録を読む条件を書き、保存した同じ地図の通常戦闘で結果を比べる。
extends SceneTree

const MapModel := preload("res://scripts/battle_map.gd")
const MAP_EDITOR := preload("res://scenes/editor.tscn")
const CONDITION := 'return chapter_value("橋の約束") == "守る"'
const EVENT_ID := "bridge_promise"
var save_path := "user://gimmick-chapter-values-%d-%d.work.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


# 作者画面で条件を書き、保存した地図を異なる章の記録で二度戦う。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	if await _author_condition():
		await _battle({"橋の約束": "渡る"}, false)
		await _battle({"橋の約束": "守る"}, true)
	if FileAccess.file_exists(save_path):
		_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path)) == OK, "試験用の作業地図を片付ける")
	print("章の記録を使うギミックの作者画面と実戦 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 開始条件の欄から関数例を挿入し、条件を適用して通常の保存と復帰を通す。
func _author_condition() -> bool:
	var map := MapModel.blank_dict(24, 18)
	map.gimmicks = [EVENT_ID]
	map.gimmick_scripts = {EVENT_ID: {"name": "約束の雨", "start": {"type": "time", "t": 0.0},
		"tracks": [{"type": "rain", "keys": [[0.0, 0.8], [5.0, 0.8]]}]}}
	var editor := MAP_EDITOR.instantiate()
	root.add_child(editor)
	await process_frame
	editor._open_dict(map)
	editor.set_mode("gimmick")
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	tool.select_event(0)
	await process_frame
	var source := editor.find_child("GimmickTriggerLua", true, false) as CodeEdit
	var ok := _check(source != null, "ギミックの発生条件にLua欄がある")
	if ok:
		var fold := source.get_parent().get_parent() as FoldableContainer
		fold.folded = false
		await process_frame
		ok = await _insert_reference(source)
	if ok:
		source.select_all()
		source.insert_text_at_caret(CONDITION)
		var apply_button := editor.find_child("GimmickTriggerApply", true, false) as Button
		apply_button.pressed.emit()
		ok = _check(tool.doc().get("trigger", {}).get("lua") == CONDITION, "章の記録を読む条件を作者画面で適用する")
	if ok:
		ok = _check(editor._save(save_path) and editor._read_tab(save_path, false) >= 0,
			"作業地図を保存して開き直す")
	if ok:
		tool.select_event(0)
		await process_frame
		var reopened := editor.find_child("GimmickTriggerLua", true, false) as CodeEdit
		ok = _check(reopened != null and reopened.text == CONDITION and tool.doc().trigger.lua == CONDITION,
			"開き直した地図のLua欄と台本に条件が残る")
	editor.queue_free()
	await process_frame
	return ok


# Lua欄から開いたギミック用の一覧で、章の記録の例を選んで挿入する。
func _insert_reference(source: CodeEdit) -> bool:
	var help := source.get_parent().find_child("LuaSourceReference", true, false) as Button
	if not _check(help != null and help.is_visible_in_tree(), "展開したLua欄の関数一覧を開ける"):
		return false
	help.pressed.emit()
	await process_frame
	var reference := source.get_node_or_null("LuaAuthorReference")
	if not _check(reference != null, "Lua欄から関数一覧を開く"):
		return false
	var context := reference.find_child("LuaReferenceContext", true, false) as OptionButton
	var rows := reference.find_child("LuaReferenceEntries", true, false) as ItemList
	var example := reference.find_child("LuaReferenceExample", true, false) as TextEdit
	var insert := reference.find_child("LuaReferenceInsert", true, false) as Button
	if not _check(context.get_selected_metadata() == "gimmick", "ギミックの開始条件に使う関数を表示する"):
		return false
	for i in rows.item_count:
		if rows.get_item_text(i).begins_with("chapter_value(id)"):
			rows.select(i)
			rows.item_selected.emit(i)
			var snippet := example.text
			if not _check("chapter_value(" in snippet and not insert.disabled, "章の記録を読む条件と挿入ボタンがある"):
				return false
			insert.pressed.emit()
			await process_frame
			return _check(source.text == snippet, "例をLua欄に挿入する")
	return _check(false, "ギミックの関数一覧から chapter_value(id) を選べる")


# 保存地図を通常戦闘に渡し、戦闘の台本と画面の雨が共に条件を反映するか見る。
func _battle(values: Dictionary, rain_expected: bool) -> void:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": {"map": save_path, "weather": "clear", "_attack_team": 0, "_seed": 711,
		"_chapter_values": values,
		"sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
		"squads": [{"team": 0, "leader": "soldier", "x": 2, "y": 4, "facing": [1, 0], "troops": []},
			{"team": 1, "leader": "soldier", "x": 20, "y": 14, "facing": [-1, 0], "troops": []}]}}
	if not _check(change_scene_to_file("res://scenes/main.tscn") == OK, "通常戦闘へ出撃する"):
		bridge.battle_request = {}
		return
	await scene_changed
	var battle := current_scene
	if not _check(battle.get("sim") != null, "戦闘画面が開く"):
		bridge.battle_request = {}
		return
	battle.set_process(false)
	battle.paused = false
	for _step in 15:
		battle._process(battle.sim.dt)
	battle._process(0.0)
	var effects: Dictionary = battle.gimmick_view._weather
	var amount: float = effects.rain.rain.amount_ratio if effects.has("rain") else 0.0
	var events: Array = battle.sim.gimmicks.gimmicks
	if rain_expected:
		_check(events.size() == 1 and is_equal_approx(amount, 0.8), "「守る」で台本が1回始まり戦闘画面に雨が出る")
		var capture := OS.get_environment("VAHREN_BATTLE_CHAPTER_VALUES_CAPTURE")
		if not capture.is_empty() and DisplayServer.get_name() != "headless":
			await process_frame
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(capture) == OK, "雨が出る通常戦闘の画面を記録する")
	else:
		_check(events.is_empty() and is_zero_approx(amount), "「渡る」では台本が始まらず戦闘画面に雨も出ない")
	bridge.battle_request = {}
	battle.queue_free()
	await process_frame


# 画面操作ごとに確認名を出し、成否を集計する。
func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + label)
	return ok
