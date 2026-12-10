# 作品検査から壊れた戦闘分岐を一件ずつ開き、作者が直せることを確かめる。
extends "res://tests/check_strategy_project_inspector.gd"

const Flow := preload("res://scripts/strategy/scenario_event.gd")
const FIELDS := {
	"base": ["出撃先", "BattleBase", TARGET_BASE],
	"win": ["勝った後", "BattleWinLink", "won"],
	"lose": ["負けた後", "BattleLoseLink", "lost"],
	"retreat": ["撤退した後", "BattleRetreatLink", "withdrew"],
	"timeout": ["時間切れの後", "BattleTimeoutLink", "timed_out"],
}


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json(WORKSHOP)
	editor.initial_data.events = [_broken_event()]
	editor.initial_data.intro_events = {"blue": "route_repair"}
	root.add_child(editor)
	await process_frame
	var before := JSON.stringify(editor.doc.data)
	if not _check(_press(editor, "作品の検査…"), "作品検査を開く"):
		_finish()
		return
	var dialog := _inspection(editor)
	var list := _list(dialog)
	var chapter_issues := []
	for i in list.item_count:
		var issue: Dictionary = list.get_item_metadata(i)
		if issue.get("id") == "route_repair":
			chapter_issues.append(issue)
	_check(chapter_issues.size() == 5, "出撃先と壊れた4つの分岐を重複なしで表示する")
	_check(JSON.stringify(editor.doc.data) == before, "検査だけでは作品を変更しない")
	for key: String in FIELDS:
		var info: Array = FIELDS[key]
		var issues := chapter_issues.filter(func(row: Dictionary) -> bool: return row.get("field") == key)
		var expected := "未指定" if key in ["base", "win"] else "見つかりません"
		_check(issues.size() == 1 and info[0] in issues[0].message and expected in issues[0].message,
			"%sの欄名と%sを知らせる" % [info[0], expected])
	if _failed > 0:
		_close(dialog)
		editor.queue_free()
		await process_frame
		_finish()
		return
	_close(dialog)
	await process_frame
	var path := OS.get_environment("VAHREN_BATTLE_INSPECTOR_CAPTURE")
	var capture := not path.is_empty() and DisplayServer.get_name() != "headless"
	for key: String in FIELDS:
		var info: Array = FIELDS[key]
		if not _check(_press(editor, "作品の検査…"), "検査を開き直す"):
			break
		dialog = _inspection(editor)
		list = _list(dialog)
		var index := -1
		for i in list.item_count:
			var issue: Dictionary = list.get_item_metadata(i)
			if issue.get("id") == "route_repair" and issue.get("field") == key:
				index = i
				break
		if not _jump(dialog, index):
			break
		for frame: int in range(3):
			await process_frame
		var event_editor := editor.get_child(editor.get_child_count() - 1)
		var picker := event_editor.find_child(info[1], true, false) as OptionButton
		if not _check(event_editor._event().id == "route_repair" and event_editor._node().id == "battle"
				and picker != null and picker.has_focus(), "%sの問題を開くと対応する選択欄にフォーカスする" % info[0]):
			break
		if capture and key == "timeout":
			await RenderingServer.frame_post_draw
			var screenshot := root.get_texture().get_image()
			_check(screenshot.get_size() == Vector2i(1920, 1080) and screenshot.save_png(path) == OK, "修正先の画面を保存する")
		var choice: String = _from(editor.doc.data.bases, TARGET_BASE).name if key == "base" else "結末　" + String(info[2])
		_pick_text(picker, choice)
		_check(event_editor._node().get(key) == info[2], "%sを編集して修正する" % info[0])
		_press(event_editor, "地図に戻る")
		await process_frame
	_press(editor, "作品の検査…")
	dialog = _inspection(editor)
	_check(_issue(_list(dialog), "event", "route_repair", "battle") == -1, "再検査で修正済みの行が消える")
	_close(dialog)
	var story: Dictionary = editor.doc.data.events[0]
	for key: String in ["win", "lose", "retreat", "timeout"]:
		var flow := Flow.new()
		_check(flow.start(story) and flow.resolve_battle(key == "win", key == "retreat", key == "timeout")
			and flow.current_id == FIELDS[key][2], "%sで修正した結末に進む" % FIELDS[key][0])
	await _repair_empty_timeout(editor, story)
	editor.queue_free()
	await process_frame
	_check(_passed + _failed == 42 + int(capture), "すべての確認を通った")
	_finish()


# 旧データに空文字が入っていても、既定の勝敗分岐を一度で選び直せる。
func _repair_empty_timeout(editor: Editor, story: Dictionary) -> void:
	story.nodes[0].timeout = ""
	_press(editor, "作品の検査…")
	var dialog := _inspection(editor)
	if not _jump(dialog, _issue(_list(dialog), "event", "route_repair", "battle")):
		return
	for frame: int in range(3):
		await process_frame
	var event_editor := editor.get_child(editor.get_child_count() - 1)
	var picker := event_editor.find_child("BattleTimeoutLink", true, false) as OptionButton
	_check(picker != null and picker.selected == -1, "空文字の時間切れ先は既定の選択済みと区別する")
	if picker == null:
		return
	_pick_text(picker, "通常の勝敗に従う")
	var flow := Flow.new()
	_check(not story.nodes[0].has("timeout") and flow.start(story)
		and flow.resolve_battle(false, false, true) and flow.current_id == "lost",
		"既定を選ぶと壊れた指定を消し、通常の敗北の結末を使う")


# 未指定と参照切れを同じ場面に入れ、別々に修正できるようにする。
func _broken_event() -> Dictionary:
	return {"id": "route_repair", "name": "分岐の点検", "start": "battle", "nodes": [
		{"id": "battle", "kind": "battle", "base": "", "lose": "lost_ending", "retreat": "lost_retreat", "timeout": "lost_timeout"},
		{"id": "won", "kind": "end", "text": "勝利"},
		{"id": "lost", "kind": "end", "text": "敗北"},
		{"id": "withdrew", "kind": "end", "text": "撤退"},
		{"id": "timed_out", "kind": "end", "text": "時間切れ"},
	]}


func _finish() -> void:
	print("戦闘分岐の検査　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))
