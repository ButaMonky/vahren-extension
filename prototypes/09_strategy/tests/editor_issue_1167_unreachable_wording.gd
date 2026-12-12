# #1167：最初の場面から届かない場面の説明が、前の場面からのつながりや演出の部品としての使い道と食い違わないか確かめる。
extends "res://tests/check_battle_cutscene.gd"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://issue-1167-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	await _verify(folder)
	_remove(folder)
	print("届かない場面の説明　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


# 開始 港→結末 のほかに、孤立した鎖 B→C、循環 D⇄E、港の演出が部品として使う「灯火」を置く。
func _scenario() -> Dictionary:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var harbor := {"duration": 1.0, "tracks": [
		{"id": "lamp", "kind": "composition", "start": 0.0, "end": 1.0, "shot_ref": {"event": "story", "node": "lamp"}}]}
	var lamp := {"duration": 1.0, "tracks": [
		{"id": "title", "kind": "text", "start": 0.0, "end": 1.0, "properties": {"text": "灯火"}}]}
	data.events = [{"id": "story", "name": "港の話", "start": "harbor", "nodes": [
		{"id": "harbor", "title": "港", "kind": "shot", "next": "ending", "shot": harbor},
		{"id": "b", "title": "鎖の先頭", "kind": "dialogue", "speaker": "", "text": "B", "next": "c"},
		{"id": "c", "title": "鎖の後ろ", "kind": "dialogue", "speaker": "", "text": "C", "next": "ending"},
		{"id": "d", "title": "循環の一", "kind": "dialogue", "speaker": "", "text": "D", "next": "e"},
		{"id": "e", "title": "循環の二", "kind": "dialogue", "speaker": "", "text": "E", "next": "d"},
		{"id": "lamp", "title": "灯火", "kind": "shot", "next": "ending", "shot": lamp},
		{"id": "ending", "title": "結末", "kind": "end", "text": ""}]}]
	data.intro_events = {"blue": "story"}
	return data


func _verify(folder: String) -> void:
	var map := Editor.new()
	map.initial_data = _scenario()
	root.add_child(map)
	await process_frame
	map._open_events()
	var events: Control = map.get_child(map.get_child_count() - 1)
	var project: Dictionary = map.doc.data
	events.select_event(0, 0)
	var list: ItemList = events._nodes
	var chain_tail := list.get_item_tooltip(2)
	_check(list.get_item_text(2).begins_with("⚠") and chain_tail.contains("最初の場面からここまでたどれない")
		and chain_tail.contains("「鎖の先頭」からはつながって") and not chain_tail.contains("どの場面からもつながっていない")
		and not chain_tail.contains("行き先にもなっていません"), "鎖の後ろは前の場面からつながっていると説明し、最初の場面からたどれないと言う")
	_check(list.get_item_tooltip(1).contains("どの場面の行き先にもなっていません"), "鎖の先頭は本当に行き先になっていないと言う")
	var loop := list.get_item_tooltip(3)
	_check(list.get_item_text(3).begins_with("⚠") and loop.contains("「循環の二」からはつながって")
		and not loop.contains("行き先にもなっていません"), "循環の場面も最初の場面からたどれないと説明する")
	var lamp := list.get_item_tooltip(5)
	_check(list.get_item_text(5).begins_with("◇") and lamp.contains("部品") and lamp.contains("港"),
		"演出の部品として使われている場面は ⚠ にせず、使っている演出を示す")
	_check(not list.get_item_text(0).begins_with("⚠") and list.get_item_tooltip(0).is_empty(), "最初の場面には印を付けない")
	# 港の［次の場面］を鎖の先頭にすると、B→C を変えずに B・C の印が消える。
	var picker := _picker_after(events._fields, "次の場面")
	if _check(picker != null, "港の［次の場面］の欄がある"):
		for i in picker.item_count:
			if picker.get_item_text(i).contains("鎖の先頭"):
				picker.select(i)
				picker.item_selected.emit(i)
	_check(project.events[0].nodes[0].next == "b" and project.events[0].nodes[1].next == "c"
		and not list.get_item_text(1).begins_with("⚠") and not list.get_item_text(2).begins_with("⚠")
		and list.get_item_text(3).begins_with("⚠"), "開始側から鎖の先頭へつなぐと、鎖の印だけが消える")
	var path := folder.path_join("作業中.json")
	var reopened := Editor.Document.new()
	_check(map.doc.save(path) == OK and reopened.open(path) == OK and reopened.data.events[0].nodes == project.events[0].nodes,
		"保存して開き直すと場面の内容とつながりはそのまま")
	map.queue_free()
	await process_frame


# 見出しの直後にある選択欄。
func _picker_after(fields: Container, title: String) -> OptionButton:
	var children := fields.get_children()
	for i in children.size() - 1:
		if children[i] is Label and children[i].text == title and children[i + 1] is OptionButton:
			return children[i + 1]
	return null
