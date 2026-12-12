# #1182：同じ表示名の参照先候補を、選ぶ前（候補の行）と選んだ後（参照する演出の表示）で見分けられる。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Loader := preload("res://scripts/data_loader.gd")
const ART := "res://data/strategy/art/watergate-night.png"

var passed := 0
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	root.size = Vector2i(1920, 1080)
	var parent := {"duration": 6.0, "tracks": [{"id": "use", "kind": "composition", "start": 1.0, "end": 5.0,
		"source_in": 0.0, "shot_ref": {"event": "north", "node": "shot"}}]}
	var project := {"events": [
		{"id": "main", "name": "本編", "nodes": [_node("parent", "親", parent)]},
		{"id": "north", "name": "同じ門", "nodes": [_node("shot", "見張り", _child(3.0))]},
		{"id": "south", "name": "同じ門", "nodes": [_node("shot", "見張り", _child(4.0))]},
		{"id": "plaza", "name": "広場", "nodes": [_node("shot", "噴水", _child(4.0))]},
	]}
	for event: Dictionary in project.events:
		event.start = event.nodes[0].id
		event.nodes[0].next = "done"
		event.nodes.append({"id": "done", "kind": "end", "text": "終わり"})
	# 親自身とだけ同名の「広場 ／ 噴水」は選択肢では一意。
	project.events[0].name = "広場"
	project.events[0].nodes[0].title = "噴水"
	var board := await _open(parent, project)
	var label := board._composition_label(parent.tracks[0])
	check(label.contains("同じ門 ／ 見張り") and label.contains("north") and not label.contains("south"),
		"確定済みの参照する演出に、どちらのイベントの場面かをIDで出す")
	board._choose_composition(parent.tracks[0])
	await process_frame
	var picker: OptionButton = board.find_child("StoryCompositionChoice", true, false)
	var rows := {}
	if check(picker != null and picker.item_count == 3, "参照先の候補に自分以外の3場面が出る"):
		for i: int in picker.item_count:
			var meta: Dictionary = picker.get_item_metadata(i)
			rows[meta.event] = {"index": i, "text": picker.get_item_text(i), "tip": picker.get_item_tooltip(i)}
		check(rows.north.text != rows.south.text and rows.north.text.contains("north") and rows.south.text.contains("south"),
			"同じ表示名の候補は、選ぶ前に行の文字だけでイベントIDで見分けられる")
		check(rows.north.text == "同じ門 ／ 見張り（north ／ shot）"
			and rows.south.text == "同じ門 ／ 見張り（south ／ shot）", "同名の候補には両IDだけを添える")
		check(rows.north.tip.contains("3.00秒") and rows.south.tip.contains("4.00秒")
			and rows.plaza.tip.contains("4.00秒"), "長さは候補にマウスを置いたときの説明に出す")
		check(rows.plaza.text == "広場 ／ 噴水", "選べない親自身とだけ同名の候補にはIDを増やさない")
		check(rows.north.tip.contains("north") and rows.north.tip.contains("shot") and rows.south.tip.contains("south"),
			"候補の説明にもイベントIDと場面IDを出す")
		check(picker.selected == rows.north.index, "開いたときは今の参照先（北）が選ばれている")
		picker.select(rows.south.index)
		var dialog := picker.get_parent().get_parent() as ConfirmationDialog
		dialog.get_ok_button().pressed.emit()
		await process_frame
	check(parent.tracks[0].shot_ref == {"event": "south", "node": "shot"}, "南を選ぶと参照IDが南になる")
	label = board._composition_label(parent.tracks[0])
	check(label.contains("south") and not label.contains("north"), "切り替えた後の表示も同じ識別子で南を示す")
	board.queue_free()
	await process_frame
	# 保存して読み直しても、表示と実際の参照IDが南のまま。
	var doc := Document.new()
	doc.data = Loader.load_json("res://data/strategy/city_workshop.json")
	doc.data.intro_events = {}
	doc.data.events = project.events
	var path := OS.get_temp_dir().path_join("same-name-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])
	var reader := Document.new()
	var saved := doc.save(path) == OK
	var opened := saved and reader.open(path) == OK
	if saved:
		DirAccess.remove_absolute(path)
	if check(opened, "作品の通常保存と再読込 " + doc.problem + reader.problem):
		var reopened := reader.data
		var saved_parent: Dictionary = reopened.events[0].nodes[0].shot
		reopened.events[1].nodes[0].shot.duration = 4.0
		board = await _open(saved_parent, reopened)
		check(saved_parent.tracks[0].shot_ref == {"event": "south", "node": "shot"}
			and board._composition_label(saved_parent.tracks[0]).contains("south"),
			"保存・再読込の後も参照IDと表示が南のまま")
		board._choose_composition(saved_parent.tracks[0])
		await process_frame
		picker = board.find_child("StoryCompositionChoice", true, false)
		check(picker != null and picker.get_selected_metadata() == {"event": "south", "node": "shot"}
			and picker.text.contains("south"), "読み直した後に開き直しても南が選ばれ、行でも南と分かる")
		check(picker.get_item_text(0) != picker.get_item_text(1)
			and picker.get_item_tooltip(0).contains("4.00秒") and picker.get_item_tooltip(1).contains("4.00秒"),
			"同じ長さになってもIDで見分けられる")
		board.queue_free()
		await process_frame
	print("同じ名前の参照先の見分け　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _open(shot: Dictionary, project: Dictionary) -> Board:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot(shot, project, "main", "parent")
	await process_frame
	return board


func _child(duration: float) -> Dictionary:
	return {"duration": duration, "tracks": [{"id": "bg", "kind": "background", "source": ART,
		"start": 0.0, "end": duration}]}


func _node(id: String, title: String, shot: Dictionary) -> Dictionary:
	return {"id": id, "title": title, "kind": "shot", "shot": shot}


func check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok
