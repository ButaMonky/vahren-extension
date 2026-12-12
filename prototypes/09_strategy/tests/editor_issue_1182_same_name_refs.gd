# #1182：同じ表示名の参照先候補を、選ぶ前（候補の行）と選んだ後（参照する演出の表示）で見分けられる。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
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
		check(rows.north.text.contains("3.00秒") and rows.south.text.contains("4.00秒"), "同名の候補には補助として長さも出す")
		check(rows.plaza.text == "広場 ／ 噴水", "名前が重ならない候補にはIDを増やさない")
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
	var reopened: Variant = JSON.parse_string(JSON.stringify(project))
	if check(reopened is Dictionary, "作品を書き出して読み直せる"):
		var saved_parent: Dictionary = reopened.events[0].nodes[0].shot
		board = await _open(saved_parent, reopened)
		check(saved_parent.tracks[0].shot_ref == {"event": "south", "node": "shot"}
			and board._composition_label(saved_parent.tracks[0]).contains("south"),
			"保存・再読込の後も参照IDと表示が南のまま")
		board._choose_composition(saved_parent.tracks[0])
		await process_frame
		picker = board.find_child("StoryCompositionChoice", true, false)
		check(picker != null and picker.get_selected_metadata() == {"event": "south", "node": "shot"}
			and picker.text.contains("south"), "読み直した後に開き直しても南が選ばれ、行でも南と分かる")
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
