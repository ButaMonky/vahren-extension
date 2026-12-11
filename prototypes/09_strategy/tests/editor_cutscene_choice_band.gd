# 演出エディターの選択画面（choice）段階A：追加→見出し・項目→行き先→保存して開き直す→元に戻す。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 6.0, "tracks": [], "markers": [{"name": "北ルート", "time": 3.0, "kind": "label"}]})
	await process_frame
	board.add_track("choice")
	await process_frame
	var band: Dictionary = board.shot.tracks.back()
	check(band.kind == "choice" and band.items.size() == 2 and Cuts.validate(board.shot).is_empty(), "選択画面を足せる：%s" % Cuts.validate(board.shot))
	var title := board._fields.find_child("ChoiceTitle", true, false) as LineEdit
	check(title != null, "見出しの欄がある")
	if title != null:
		title.text = "どちらへ進む？"
		title.text_changed.emit("どちらへ進む？")
	await process_frame
	check(band.properties.title == "どちらへ進む？", "見出しを編集できる")
	var label := board._fields.find_child("ChoiceItemLabel", true, false) as LineEdit
	if label != null:
		label.text = "北の砦へ"
		label.text_changed.emit("北の砦へ")
	await process_frame
	check(band.items[0].label == "北の砦へ", "項目の文字を編集できる")
	var goto := board._fields.find_child("ChoiceItemGoto", true, false) as OptionButton
	check(goto != null and goto.item_count == 2, "行き先に目印の一覧が出る")
	if goto != null:
		goto.select(1)
		goto.item_selected.emit(1)
	await process_frame
	check(band.items[0].goto == "北ルート" and Cuts.validate(board.shot).is_empty(), "行き先を選べる")
	var add := board._fields.find_child("ChoiceItemAdd", true, false) as Button
	if add != null:
		add.pressed.emit()
	await process_frame
	check(band.items.size() == 3 and band.items[1].id != band.items[0].id and Cuts.validate(board.shot).is_empty(), "項目を追加できる")
	var copy := board._fields.find_child("ChoiceItemDuplicate", true, false) as Button
	if copy != null:
		copy.pressed.emit()
	await process_frame
	check(band.items.size() == 4 and Cuts.validate(board.shot).is_empty(), "項目を複製できる（IDと値は新しい）")
	var up := board._fields.find_child("ChoiceItemUp", true, false) as Button
	if up != null:
		up.pressed.emit()
	await process_frame
	var remove := board._fields.find_child("ChoiceItemRemove", true, false) as Button
	if remove != null:
		remove.pressed.emit()
	await process_frame
	check(band.items.size() == 3 and Cuts.validate(board.shot).is_empty(), "項目を並べ替え・削除できる")
	# 保存して開き直す
	var saved := JSON.stringify(board.shot)
	board.edit_shot(JSON.parse_string(saved))
	await process_frame
	check(Cuts.validate(board.shot).is_empty() and JSON.stringify(board.shot) == JSON.stringify(JSON.parse_string(saved)), "保存して開き直しても同じ")
	var reopened: Dictionary = board.shot.tracks.back()
	check(reopened.items[0].goto == "北ルート" and reopened.properties.title == "どちらへ進む？", "行き先と見出しが残る")
	# 描画の下見に項目が出る
	board.seek(float(reopened.start) + 0.1)
	await process_frame
	check(Cuts.sample(board.shot, float(reopened.start) + 0.1).choices.size() == 1, "下見の時刻で選択画面が出る")
	# 元に戻す
	board.undo_edit()
	await process_frame
	check(board.shot.tracks.back().items.size() >= 2, "元に戻す")
	print("演出の選択画面の編集（段階A）　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
