# #1208：場面の削除の確認窓に、消す場面の種類・名前・IDを出す。同じ名前の場面でも取り違えず、確認中に選択が変わっても別の場面を消さない。
extends "res://tests/check_battle_cutscene.gd"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.events = [{"id": "gate", "name": "どの門？", "start": "ask", "nodes": [
		{"id": "ask", "kind": "dialogue", "title": "問い", "next": "done", "lines": []},
		{"id": "east_old", "kind": "dialogue", "title": "旧案", "next": "done", "lines": []},
		{"id": "west_old", "kind": "dialogue", "title": "旧案", "next": "done", "lines": []},
		{"id": "done", "kind": "end"}]}]
	data.intro_events = {}
	var map := Editor.new()
	map.initial_data = data
	root.add_child(map)
	await process_frame
	map._open_events()
	var events: Control = map.get_child(map.get_child_count() - 1)
	events.select_event(0)
	events.select_node(1)
	await process_frame
	events._confirm_delete()
	var ask := events.find_child("EventDeleteNodeConfirm", true, false) as ConfirmationDialog
	_check(ask != null and ask.dialog_text.contains("「旧案」") and ask.dialog_text.contains("east_old") and ask.dialog_text.contains("会話"),
		"確認窓に種類・名前・IDを出す")
	_check(ask != null and ask.ok_button_text == "削除する" and ask.cancel_button_text == "やめる", "削除とやめるを明示する")
	ask.canceled.emit()
	await process_frame
	_check(_ids(events) == ["ask", "east_old", "west_old", "done"], "やめると何も変えない")
	events.select_node(2)
	events._confirm_delete()
	ask = _last(events)
	_check(ask.dialog_text.contains("west_old"), "同じ名前でもIDで見分けられる")
	# 確認中に別の場面を選んでも、確認に出した場面だけを消す。
	events.select_node(1)
	ask.confirmed.emit()
	await process_frame
	_check(_ids(events) == ["ask", "east_old", "done"], "確認に出した場面（west_old）だけを消す")
	events.select_node(0)
	events._confirm_delete()
	_check(events._status.text.contains("最初の場面"), "最初の場面は今までどおり守る")
	map.queue_free()
	await process_frame
	print("場面の削除の確認　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


func _ids(events: Control) -> Array:
	return events._event().nodes.map(func(n: Dictionary) -> String: return n.id)


func _last(events: Control) -> ConfirmationDialog:
	var found: ConfirmationDialog = null
	for child in events.get_children():
		if child is ConfirmationDialog and not child.is_queued_for_deletion(): found = child
	return found
