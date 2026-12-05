# 編集画面で予定を組み、実再生・直接シーク・保存後の描画を比べる。
extends SceneTree

const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var work := Workbench.new()
	root.add_child(work)
	work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var emitter := Cuts.EMITTER_DEFAULT.duplicate()
	emitter.merge({"speed": 540, "spread": 170, "angle": 30.0, "lifetime": 0.8}, true)
	var shot := {"duration": 3.0, "tracks": [{"kind": "particle", "id": "bridge", "title": "橋の崩落と鐘",
		"start": 0.0, "end": 3.0, "emitter": emitter, "properties": {"x": 900.0, "y": 650.0, "size": 44.0}}]}
	var before := Cuts.upgrade_layer_order(shot).duplicate(true)
	work.edit_shot(shot)
	if not work.find_child("BurstFrame", true, false):
		_press(work, "素材と時間")
	var frame := work.find_child("BurstFrame", true, false) as SpinBox
	if not _check(frame != null and before == shot, "発生欄を開くだけでは既存の帯に変更が付かない"):
		work.free()
		_finish()
		return
	var count := work.find_child("BurstCount", true, false) as SpinBox
	var period := work.find_child("BurstPeriod", true, false) as SpinBox
	var menu := work.find_child("BurstRows", true, false) as OptionButton
	var continuous := work.find_child("BurstContinuous", true, false) as CheckBox
	continuous.button_pressed = false
	period.value = 30
	for pair in [[11, 12], [0, 6], [10, 16]]:
		frame.value = pair[0]
		count.value = pair[1]
		_press(work, "追加・更新")
	_check(emitter.bursts == [[0, 6], [10, 16], [11, 12]], "橋の崩落と鐘を順不同で入力できる")
	menu.select(2)
	menu.item_selected.emit(2)
	_check(frame.value == 11 and count.value == 12, "予定の行から入力値を呼び戻す")
	count.value = 20
	_press(work, "追加・更新")
	_check(menu.item_count == 3 and emitter.bursts[2][1] == 20, "同じコマの個数を更新")
	_press(work, "このコマを削除")
	_check(menu.item_count == 2 and emitter.bursts.size() == 2, "選んだコマだけを削除")
	count.value = 256
	_press(work, "追加・更新")
	period.value = 10
	_check(emitter.bursts.size() == 2 and emitter.burst_period == 30 and period.value == 30, "合計上限と無効な周期を拒否")
	count.value = 20
	_press(work, "追加・更新")
	var saved_path := "user://bursts-%d.json" % OS.get_process_id()
	var file := FileAccess.open(saved_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(shot))
	file.close()
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(saved_path))
	DirAccess.remove_absolute(saved_path)
	var scroll := work._fields.get_parent() as ScrollContainer
	await process_frame
	scroll.ensure_control_visible(count)
	await process_frame
	work.seek(0.3)
	work._toggle()
	work._process(0.2)
	work.pause()
	var forward := await _image(work)
	work.seek(1.8)
	work.seek(0.5)
	var rewound := await _image(work)
	work.edit_shot(saved)
	work.seek(0.5)
	var restored := await _image(work)
	_check(forward.get_data() == rewound.get_data() and forward.get_data() == restored.get_data(),
		"正再生・逆シーク・保存後の直接シークで画素が一致")
	work.seek(0.99)
	var quiet := await _image(work)
	_check(quiet.get_data() != restored.get_data(), "一斉発生で実際の描画が変わる")
	work.seek(0.5)
	await process_frame
	count = work.find_child("BurstCount", true, false) as SpinBox
	if count != null:
		var saved_rows := work.find_child("BurstRows", true, false) as OptionButton
		saved_rows.select(2)
		saved_rows.item_selected.emit(2)
		scroll.ensure_control_visible(count)
	var capture := OS.get_environment("VAHREN_BURST_CAPTURE")
	if not capture.is_empty():
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "橋の崩落の下見と設定を画像に保存")
	_check_burst_history(work)
	work.free()
	_finish()


# 一斉発生の1行ずつの変更は、従来の演出の履歴で往復できる。
func _check_burst_history(work) -> void:
	var original: Dictionary = work.shot.duplicate(true)
	var position: int = work.get_edit_history().position
	_set_burst(work, 17, 8)
	var added: Dictionary = work.shot.duplicate(true)
	_check(work.get_edit_history().position == position + 1 and _burst_count(work, 17) == 8,
		"一斉発生を足す操作が履歴1件になる")
	_check(work.undo_edit() and work.shot == original and work.redo_edit() and work.shot == added,
		"追加を一度で戻し、一度でやり直せる")
	_set_burst(work, 17, 9)
	var revised: Dictionary = work.shot.duplicate(true)
	_check(work.get_edit_history().position == position + 2 and _burst_count(work, 17) == 9,
		"一斉発生の個数を変更する操作が履歴1件になる")
	_check(work.undo_edit() and work.shot == added and work.redo_edit() and work.shot == revised,
		"個数の変更を一度で戻し、一度でやり直せる")
	var rows := work.find_child("BurstRows", true, false) as OptionButton
	var index: int = work.shot.tracks[0].emitter.bursts.find([17, 9])
	if not _check(rows != null and index >= 0, "履歴を移動しても発生予定を選べる"):
		return
	rows.select(index)
	rows.item_selected.emit(index)
	_press(work, "このコマを削除")
	_check(work.get_edit_history().position == position + 3 and _burst_count(work, 17) == 0,
		"一斉発生を削除する操作が履歴1件になる")
	_check(work.undo_edit() and work.shot == revised and work.redo_edit() and _burst_count(work, 17) == 0,
		"削除を一度で戻し、一度でやり直せる")


func _set_burst(work, at: int, number: int) -> void:
	var frame := work.find_child("BurstFrame", true, false) as SpinBox
	var count := work.find_child("BurstCount", true, false) as SpinBox
	frame.value = at
	count.value = number
	_press(work, "追加・更新")


func _burst_count(work, at: int) -> int:
	for row: Array in work.shot.tracks[0].emitter.bursts:
		if row[0] == at:
			return int(row[1])
	return 0

# 比べる範囲をキャンバスの中心に取り、操作欄と時刻表示を含めない。
func _image(work: Control) -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	var canvas: Control = work._canvas
	var logical := canvas.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, canvas.size)
	var image := root.get_texture().get_image()
	var scale := Vector2(image.get_size()) / root.get_visible_rect().size
	return image.get_region(Rect2i(Rect2(logical.position * scale, logical.size * scale)).grow(-1))


func _press(parent: Control, label: String) -> void:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text.ends_with(label):
			button.pressed.emit()
			return


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


func _finish() -> void:
	print("一斉発生の画面　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
