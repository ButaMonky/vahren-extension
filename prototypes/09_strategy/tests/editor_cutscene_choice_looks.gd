# 演出エディターの選択画面（choice）段階C：「見た目」タブ（ふつう・カーソル・選んだ）で
# 位置・大きさ・角度・透明度・色・補間・時間（秒とフレーム）を編集し、保存の検査が通り、元に戻せることを確かめる。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func _spin(board: Control, name: String) -> SpinBox:
	return board._fields.find_child(name, true, false) as SpinBox


func put(board: Control, name: String, value: float) -> bool:
	var spin := _spin(board, name)
	if spin == null:
		return false
	spin.value = value
	return true


func run() -> void:
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 6.0, "tracks": [], "markers": []})
	await process_frame
	board.add_track("choice")
	await process_frame
	var band: Dictionary = board.shot.tracks.back()
	for name: String in ["ChoiceLookTab_normal", "ChoiceLookTab_hover", "ChoiceLookTab_selected"]:
		check(board._fields.find_child(name, true, false) != null, "タブ「%s」がある" % name)
	var normal_x := _spin(board, "ChoiceLookX")
	check(normal_x != null and is_equal_approx(normal_x.value, 960.0), "初めは「ふつう」の見た目が出る")
	var normal_before: Dictionary = band.items[0].looks.normal.duplicate()
	# カーソルのタブへ
	(board._fields.find_child("ChoiceLookTab_hover", true, false) as Button).pressed.emit()
	await process_frame
	check(is_equal_approx(_spin(board, "ChoiceLookScale").value, 1.05), "カーソルのタブは hover の値を出す")
	check(put(board, "ChoiceLookX", 1000.0) and put(board, "ChoiceLookScale", 1.5) and put(board, "ChoiceLookRotation", 10.0)
		and put(board, "ChoiceLookOpacity", 0.7), "位置・大きさ・角度・透明度を編集できる")
	band = board.shot.tracks.back()
	var hover: Dictionary = band.items[0].looks.hover
	check(hover.x == 1000.0 and is_equal_approx(hover.scale, 1.5) and hover.rotation == 10.0 and is_equal_approx(hover.opacity, 0.7), "hover に保存される")
	check(band.items[0].looks.normal == normal_before, "ふつうは変わらない")
	# 補間と時間
	var easing := board._fields.find_child("ChoiceLookEasing", true, false) as OptionButton
	check(easing != null and easing.item_count == 5, "補間は5種")
	if easing != null:
		easing.select(3)
		easing.item_selected.emit(3)
	check(hover.easing == "inout", "補間を選べる：%s" % hover.easing)
	check(put(board, "ChoiceLookDuration", 0.5) and is_equal_approx(hover.duration, 0.5), "時間を秒で入れられる")
	check(put(board, "ChoiceLookDurationFrames", 15.0) and is_equal_approx(hover.duration, 0.25), "時間をフレームで入れられる（15フレーム＝0.25秒）")
	check(is_equal_approx(_spin(board, "ChoiceLookDuration").value, 0.25), "秒の欄が追従する")
	check(Cuts.validate(board.shot).is_empty(), "検査が通る：%s" % Cuts.validate(board.shot))
	# 選んだのタブ
	(board._fields.find_child("ChoiceLookTab_selected", true, false) as Button).pressed.emit()
	await process_frame
	check(is_equal_approx(_spin(board, "ChoiceLookScale").value, 1.12) and is_equal_approx(_spin(board, "ChoiceLookDuration").value, 0.25), "選んだのタブは selected の値")
	check(put(board, "ChoiceLookDuration", 0.6) and is_equal_approx(band.items[0].looks.selected.duration, 0.6), "選んだの時間を編集できる")
	# 元に戻す
	board.undo_edit()
	await process_frame
	check(is_equal_approx(band.items[0].looks.selected.duration, 0.25) or is_equal_approx(board.shot.tracks.back().items[0].looks.selected.duration, 0.25), "元に戻せる")
	# 止まって見せている最中に見た目を直したら、動きの元の値も作り直される
	var canvas = board._canvas
	var state := {"track": String(band.id), "cursor": 0, "selected": -1}
	canvas.set_choice_state(state)
	var hash_before: int = canvas._choice_track_hash
	band = board.shot.tracks.back()
	band.items[0].looks.hover.x = 1234.0
	canvas.set_choice_state(state)
	check(canvas._choice_track_hash != hash_before, "見た目を直すと、同じ状態でも動きを作り直す")
	print("演出の選択画面の3つの見た目の編集　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func check(ok: bool, description: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + description)
