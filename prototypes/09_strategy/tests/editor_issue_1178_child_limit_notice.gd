# #1178：子の場面で帯や参照を足して、使っている親が上限を超えるとき、編集画面で黙って受理しない。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	root.size = Vector2i(1920, 1080)
	await _track_case()
	await _depth_case()
	await _retry_case()
	print("子の変更で親が上限を超える案内　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


# 255本の子を2回使う親（512本）が2つ。子で［トラックを足す］と両方の親が514本になる。
func _track_case() -> void:
	var bands: Array = []
	for i: int in 255:
		bands.append({"id": "b%d" % i, "kind": "background", "source": "res://data/strategy/art/watergate-night.png",
			"start": 0.0, "end": 2.0})
	var big := {"duration": 2.0, "tracks": bands}
	var project := {"events": [
		{"id": "parts", "name": "部品", "nodes": [_node("big", big, "灯り")]},
		{"id": "gate", "name": "水門", "nodes": [
			_node("night", {"duration": 2.0, "tracks": [_ref("x", "parts", "big"), _ref("y", "parts", "big")]}, "夜空"),
			_node("dawn", {"duration": 2.0, "tracks": [_ref("x", "parts", "big"), _ref("y", "parts", "big")]}, "夜明け"),
			_node("single", {"duration": 2.0, "tracks": [_ref("x", "parts", "big")]}, "一本だけ")]},
	]}
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot(big, project, "parts", "big")
	await process_frame
	var status: Label = board._composition_status
	check(not status.visible, "親が上限内なら子の画面に案内を出さない")
	board.add_track("background")
	await process_frame
	check(big.tracks.size() == 256, "子の帯を足す操作そのものは受理する（子の編集を取り消さない）")
	check(status.visible and status.text.contains("夜空") and status.text.contains("夜明け")
		and status.text.contains("514トラック") and not status.text.contains("一本だけ"),
		"子に帯を足した時点で、上限を超えた親をすべて本数とともに案内する")
	check(board.undo_edit() and big.tracks.size() == 255 and not status.visible,
		"子の変更を元に戻すと案内が消える")
	check(board.redo_edit() and status.visible and status.text.contains("夜明け"),
		"やり直すと再び案内する")
	board.queue_free()
	await process_frame


# 北口・南口は同じ部品を通して4回参照する。末端で参照を選ぶと、両方の親を挙げて拒否する。
func _depth_case() -> void:
	var leaf := _shot([])
	var project := {"events": [
		{"id": "parts", "name": "部品", "nodes": [_node("leaf", leaf, "末端"), _node("extra", _shot([]), "追加"),
			_node("three", _shot([_ref("r", "parts", "leaf")]), "三"),
			_node("two", _shot([_ref("r", "parts", "three")]), "二"),
			_node("one", _shot([_ref("r", "parts", "two")]), "一")]},
		{"id": "gate", "name": "門", "nodes": [_node("north", _shot([_ref("r", "parts", "one")]), "北口"),
			_node("south", _shot([_ref("r", "parts", "one")]), "南口"),
			_node("short", _shot([_ref("r", "parts", "two")]), "短い対照")]},
	]}
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot(leaf, project, "parts", "leaf")
	await process_frame
	board.add_track("composition")
	await process_frame
	var picker: OptionButton = board.find_child("StoryCompositionChoice", true, false)
	var notice: Label = board.find_child("StoryCompositionChoiceProblem", true, false)
	var index := -1
	if picker != null:
		for i: int in picker.item_count:
			if picker.get_item_metadata(i) == {"event": "parts", "node": "extra"}:
				index = i
	if check(picker != null and notice != null and index >= 0, "参照先を選ぶ窓に追加の候補が出る"):
		picker.select(index)
		var dialog := picker.get_parent().get_parent() as ConfirmationDialog
		dialog.get_ok_button().pressed.emit()
		await process_frame
		check(leaf.tracks.size() == 1, "親が上限を超える参照は受理しない")
		check(notice.text.contains("北口") and notice.text.contains("南口") and not notice.text.contains("短い対照")
			and notice.text.contains("5階層") and notice.text.contains("上限は4階層"),
			"拒否の理由に、超える親をすべてと実際の階層の数を出す")
		check(is_instance_valid(dialog) and dialog.visible, "窓を閉じず、ほかの候補を選び直せる")
		dialog.queue_free()
	board.queue_free()
	await process_frame


# 参照先の差し替えで親が5階層になる。拒否された窓から4階層の候補へ選び直す。
func _retry_case() -> void:
	var child := _shot([_ref("r", "scene", "old")])
	var project := {"events": [{"id": "scene", "name": "会話", "nodes": [
		_node("parent", _shot([_ref("r", "scene", "child")]), "親"),
		_node("child", child, "子"),
		_node("deep", _shot([_ref("r", "scene", "ok")]), "長い"),
		_node("ok", _shot([_ref("r", "scene", "mid")]), "適正"),
		_node("mid", _shot([_ref("r", "scene", "old")]), "中間"),
		_node("old", _shot([]), "元の参照先")]}]}
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot(child, project, "scene", "child")
	await process_frame
	board._choose_composition(child.tracks[1])
	await process_frame
	var picker: OptionButton = board.find_child("StoryCompositionChoice", true, false)
	var notice: Label = board.find_child("StoryCompositionChoiceProblem", true, false)
	var dialog := picker.get_parent().get_parent() as ConfirmationDialog
	for target: String in ["deep", "ok"]:
		for i: int in picker.item_count:
			if picker.get_item_metadata(i).node == target:
				picker.select(i)
				picker.item_selected.emit(i)
				break
		dialog.get_ok_button().pressed.emit()
		await process_frame
		if target == "deep":
			if not check(is_instance_valid(dialog) and dialog.visible and notice.text.contains("親")
					and notice.text.contains("5階層") and child.tracks[1].shot_ref.node == "old",
					"差し替えで5階層になる親を示し、元の参照を維持して窓を開いたままにする"):
				board.queue_free()
				await process_frame
				return
	check(child.tracks[1].shot_ref.node == "ok" and not board._composition_status.visible,
		"同じ窓で4階層になる候補を選び直し、確定できる")
	check(board.undo_edit() and child.tracks[1].shot_ref.node == "old" and board.redo_edit()
		and child.tracks[1].shot_ref.node == "ok", "拒否した変更は履歴に残らず、一操作で取り消し・やり直しができる")
	board.queue_free()
	await process_frame


func _shot(refs: Array) -> Dictionary:
	var tracks: Array = [{"id": "t", "kind": "background", "source": "res://data/strategy/art/watergate-night.png",
		"start": 0.0, "end": 2.0}]
	tracks.append_array(refs)
	return {"duration": 2.0, "tracks": tracks}


func _ref(id: String, event: String, node: String) -> Dictionary:
	return {"id": id, "kind": "composition", "start": 0.0, "end": 2.0, "shot_ref": {"event": event, "node": node}}


func _node(id: String, shot: Dictionary, title: String) -> Dictionary:
	return {"id": id, "title": title, "kind": "shot", "shot": shot}


func check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok
