# #1272：場面の削除は Ctrl+Z で戻せないので、確認窓の案内と実際の動きを一致させる。
extends "res://tests/check_battle_cutscene.gd"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.events = [{"id": "gate", "name": "門", "start": "ask", "nodes": [
		{"id": "ask", "kind": "dialogue", "title": "問い", "next": "done", "lines": []},
		{"id": "a", "kind": "dialogue", "title": "あ", "next": "done", "lines": [{"text": "内容"}]},
		{"id": "done", "kind": "end"}]}]
	data.intro_events = {}
	var original: Array = data.events.duplicate(true)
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
	var ask := _last(events)
	_check(ask != null and not ask.dialog_text.contains("元に戻せます"), "戻せると誤って案内しない")
	_check(ask != null and ask.dialog_text.contains("元に戻せません") and ask.dialog_text.contains("読み込み直"), "戻せないことと、保存前の戻し方を書く")
	ask.confirmed.emit()
	await process_frame
	_check(_ids(events) == ["ask", "done"], "削除できる")
	var key := InputEventKey.new()
	key.keycode = KEY_Z
	key.ctrl_pressed = true
	key.pressed = true
	events._unhandled_key_input(key)
	await process_frame
	_check(_ids(events) == ["ask", "done"], "Ctrl+Z では戻らない（案内どおり）")
	_check(original[0].nodes.size() == 3 and original[0].nodes[1].id == "a", "保存前の元データは3場面のまま（読み込み直しで戻る）")
	map.queue_free()
	await process_frame
	print("場面削除の案内　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


func _ids(events: Control) -> Array:
	return events._event().nodes.map(func(n: Dictionary) -> String: return n.id)


func _last(events: Control) -> ConfirmationDialog:
	var found: ConfirmationDialog = null
	for child in events.get_children():
		if child is ConfirmationDialog and not child.is_queued_for_deletion(): found = child
	return found
