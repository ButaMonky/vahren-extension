# #1298：削除した場面を「最近削除した場面」の一覧から［戻す］で元の場所・内容へ戻せることを確かめる。
# ID が重なったときの新しいID、元のイベントが無いとき、11件目で古いものを捨てる、空の一覧、戻した後の検査も見る。
extends "res://tests/check_battle_cutscene.gd"

const Flow := preload("res://scripts/strategy/scenario_event.gd")
const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://recent-deleted-scenes-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var many: Array = [{"id": "start", "kind": "dialogue", "title": "始め", "next": "end", "lines": [{"speaker": "", "text": "…"}]}]
	for i in 11:
		many.append({"id": "x%d" % (i + 1), "kind": "dialogue", "title": "捨て%d" % (i + 1), "next": "end", "lines": [{"speaker": "", "text": "…"}]})
	many.append({"id": "end", "kind": "end"})
	data.events = [
		{"id": "gate", "name": "門", "start": "ask", "nodes": [
			{"id": "ask", "kind": "dialogue", "title": "問い", "next": "done", "lines": [{"speaker": "", "text": "…"}]},
			{"id": "a", "kind": "dialogue", "title": "あ", "speaker": "門番", "next": "done", "lines": [{"speaker": "", "text": "内容"}]},
			{"id": "b", "kind": "dialogue", "title": "び", "next": "c", "lines": [{"speaker": "", "text": "…"}]},
			{"id": "c", "kind": "dialogue", "title": "し", "next": "done", "lines": [{"speaker": "", "text": "…"}]},
			{"id": "s", "kind": "shot", "title": "灯り", "next": "done", "shot": {"duration": 2.0, "tracks": []}},
			{"id": "done", "kind": "end"}]},
		{"id": "side", "name": "脇道", "start": "start", "nodes": [
			{"id": "start", "kind": "dialogue", "title": "脇の始め", "next": "end", "lines": [{"speaker": "", "text": "…"}]},
			{"id": "lost", "kind": "dialogue", "title": "脇の場面", "next": "end", "lines": [{"speaker": "", "text": "…"}]},
			{"id": "end", "kind": "end"}]},
		{"id": "many", "name": "たくさん", "start": "start", "nodes": many},
	]
	data.intro_events = {}
	var map := Editor.new()
	map.initial_data = data
	root.add_child(map)
	await process_frame
	map._open_events()
	var events: Control = map.get_child(map.get_child_count() - 1)
	var gate: Dictionary = map.doc.data.events[0]

	# 空の一覧
	_check(events.find_child("StoryRecentDeletedScenes", true, false) is Button, "［最近削除した場面…］ボタンがある")
	var dialog: AcceptDialog = events.open_deleted_scenes()
	var empty := dialog.find_child("RecentDeletedEmpty", true, false) as Label
	_check(empty != null and empty.text == "削除した場面はありません", "空なら「削除した場面はありません」と出す")
	_check(_restore_buttons(dialog).is_empty(), "空の一覧には［戻す］が無い")
	dialog.queue_free()
	await process_frame

	# 削除→一覧に出る→戻す→同じ場所・内容
	events.select_event(0)
	events.select_node(1)
	var before: Dictionary = gate.nodes[1].duplicate(true)
	await _delete_selected(events)
	_check(_ids(gate) == ["ask", "b", "c", "s", "done"], "削除できる")
	var list: Array = events.deleted_scenes()
	_check(list.size() == 1 and list[0].node.id == "a" and list[0].index == 1, "削除した場面が一覧に入る")
	dialog = events.open_deleted_scenes()
	var row_text := _row_text(dialog)
	_check(row_text.contains("会話") and row_text.contains("「あ」") and row_text.contains("門"), "一覧に種類・場面名・元のイベント名を出す")
	events.select_event(1)
	events.edit_state.other_dirty = false
	_restore_buttons(dialog)[0].pressed.emit()
	await process_frame
	_check(_ids(gate) == ["ask", "a", "b", "c", "s", "done"] and gate.nodes[1] == before, "元のイベント・元の並び順・同じ内容に戻る")
	_check(events.event_index == 0 and events.node_index == 1, "戻した場面を選ぶ")
	_check(events.deleted_scenes().is_empty(), "戻した場面は一覧から消える")
	_check(events.edit_state.other_dirty, "戻すと変更ありになる")
	_check(Flow.validate(gate).is_empty() and Authoring.validate(map.doc.data).is_empty(), "戻した後の作品が検査を通る")

	# 並び順が範囲を超えたら丸める
	events.select_node(4)
	await _delete_selected(events)
	gate.nodes.remove_at(3)
	gate.nodes.remove_at(2)
	_check(events.restore_deleted_scene(events.deleted_scenes()[0]) and _ids(gate) == ["ask", "a", "done", "s"], "並び順は範囲内に丸めて戻す")
	gate.nodes.pop_back()
	gate.nodes.insert(2, {"id": "b", "kind": "dialogue", "title": "び", "next": "c", "lines": [{"speaker": "", "text": "…"}]})
	gate.nodes.insert(3, {"id": "c", "kind": "dialogue", "title": "し", "next": "done", "lines": [{"speaker": "", "text": "…"}]})
	gate.nodes.insert(4, {"id": "s", "kind": "shot", "title": "灯り", "next": "done", "shot": {"duration": 2.0, "tracks": []}})
	events.select_event(0, 1)

	# ID の衝突：新しいIDで戻し、同じIDを指す行き先は付け替えない
	await _delete_selected(events)
	gate.nodes.insert(1, {"id": "a", "kind": "dialogue", "title": "新しいあ", "next": "done", "lines": [{"speaker": "", "text": "…"}]})
	gate.nodes[0].next = "a"
	events.select_event(0, 0)
	_check(events.restore_deleted_scene(events.deleted_scenes()[0]), "IDが重なっても戻せる")
	var restored: Dictionary = gate.nodes[1]
	_check(restored.id != "a" and restored.title == "あ" and _ids(gate).count("a") == 1, "重なったIDは新しいIDにする")
	_check(gate.nodes[0].next == "a" and gate.nodes[2].title == "新しいあ", "今ある場面を指す行き先は元に戻さない")
	_check(events._status.text.contains(restored.id) and events._status.text.contains("ほかの場面が使っている"), "新しいIDになったことを知らせる")
	_check(Flow.validate(gate).is_empty() and Authoring.validate(map.doc.data).is_empty(), "新しいIDで戻した後も検査を通る")
	gate.nodes.remove_at(2)
	gate.nodes.remove_at(1)
	gate.nodes[0].next = "done"
	gate.nodes.insert(1, before.duplicate(true))

	# 行き先が今は無い場面：そのまま戻して知らせる（検査が拾う）
	events.select_event(0, 2)
	await _delete_selected(events)
	events.select_event(0, 2)
	await _delete_selected(events)
	_check(_ids(gate) == ["ask", "a", "s", "done"], "b と c を消せる")
	var b_entry: Dictionary = events.deleted_scenes().filter(func(e: Dictionary) -> bool: return e.node.id == "b")[0]
	_check(events.restore_deleted_scene(b_entry) and gate.nodes[2].id == "b" and gate.nodes[2].next == "c", "行き先が無くてもそのまま戻す")
	_check(events._status.text.contains("「c」") and events._status.text.contains("今はありません"), "無い行き先を画面で知らせる")
	_check(not Flow.validate(gate).is_empty(), "無い行き先は作品の検査が拾う")
	# c は b を消した後の並び（2番目）で消したので、その位置へ戻る。
	_check(events.restore_deleted_scene(events.deleted_scenes()[0]) and _ids(gate) == ["ask", "a", "c", "b", "s", "done"], "続けて c も消したときの並び順へ戻せる")
	_check(Flow.validate(gate).is_empty(), "両方戻せば検査を通る")

	# 演出の場面：同じIDの保存の基準を引き継がない
	events.select_event(0, 4)
	await _delete_selected(events)
	events.edit_state.saved_shots[["gate", "s"]] = {"stale": true}
	_check(events.restore_deleted_scene(events.deleted_scenes()[0]) and gate.nodes[4].id == "s", "演出の場面も戻せる")
	# 戻した場面を開くと、演出の画面が今の内容を新しい基準として入れ直す。
	_check(events.edit_state.saved_shots.get(["gate", "s"]) != {"stale": true}, "古い保存の基準を引き継がない")

	# 元のイベントが無い
	events.select_event(1, 1)
	await _delete_selected(events)
	var side_entry: Dictionary = events.deleted_scenes()[0]
	events._delete_event("side")
	_check(map.doc.data.events.size() == 2, "元のイベントを削除できる")
	dialog = events.open_deleted_scenes()
	_check(_row_text(dialog).contains("イベントは削除済み"), "元のイベントが無いことを一覧に出す")
	dialog.queue_free()
	await process_frame
	_check(not events.restore_deleted_scene(side_entry) and events._status.text.contains("削除されている"), "元のイベントが無ければ戻せないと知らせる")
	_check(events.deleted_scenes().size() == 1, "戻せなかった場面は一覧に残す")

	# 11件目で古いものから捨てる
	events.select_event(1)
	for i in 11:
		events.select_node(1)
		await _delete_selected(events)
	list = events.deleted_scenes()
	var titles: Array = list.map(func(e: Dictionary) -> String: return e.node.title)
	_check(list.size() == 10 and titles[0] == "捨て11" and not titles.has("捨て1") and not titles.has("脇の場面"), "最大10件で、古いものから捨てる（新しい順に並ぶ）")
	dialog = events.open_deleted_scenes()
	_check(_restore_buttons(dialog).size() == 10, "一覧に10行の［戻す］を出す")
	dialog.queue_free()
	await process_frame

	# 保存して開き直しても戻した場面が一致する
	var reopened := Editor.Document.new()
	var path := folder.path_join("戻した作品.json")
	_check(map.doc.save(path) == OK and reopened.open(path) == OK
		and reopened.data.events[0].nodes == gate.nodes, "戻した場面を含めて保存し、開き直しても一致する")
	_check(not FileAccess.get_file_as_string(path).contains("deleted"), "最近削除した場面は作品ファイルに保存しない")

	# #1319：イベント編集の画面を閉じて開き直しても、同じ作品を編集しているあいだは一覧が残る。
	var before_close: int = events.deleted_scenes().size()
	events.close_requested.emit()
	await process_frame
	var again: Control = map._open_events()
	await process_frame
	_check(not is_instance_valid(events) and again.deleted_scenes().size() == before_close and before_close == 10,
		"地図へ戻って開き直しても、削除した場面の一覧が残る")
	# 保存しても候補は消えず、戻せる。
	map._save(path, true)
	await process_frame
	_check(again.deleted_scenes().size() == before_close, "保存しても復元候補を消さない")
	again.close_requested.emit()
	await process_frame
	# 別の作品を開くと、前の作品の候補は混ざらない。
	map._load(path)
	await process_frame
	var other: Control = map._open_events()
	await process_frame
	_check(other.deleted_scenes().is_empty(), "別の作品を開くと、前の作品の復元候補を混ぜない")
	map.queue_free()
	await process_frame
	_remove(folder)
	print("最近削除した場面　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


func _delete_selected(events: Control) -> void:
	events._confirm_delete()
	var ask: ConfirmationDialog = null
	for child in events.get_children():
		if child is ConfirmationDialog and not child.is_queued_for_deletion():
			ask = child
	if ask != null:
		ask.confirmed.emit()
	await process_frame


func _ids(event: Dictionary) -> Array:
	return event.nodes.map(func(n: Dictionary) -> String: return n.id)


func _restore_buttons(dialog: AcceptDialog) -> Array:
	return dialog.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == "戻す")


func _row_text(dialog: AcceptDialog) -> String:
	var text := ""
	for label: Label in dialog.find_children("*", "Label", true, false):
		text += label.text + "\n"
	return text
