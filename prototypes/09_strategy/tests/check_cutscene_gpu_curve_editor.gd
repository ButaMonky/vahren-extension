extends SceneTree
## GPU 粒子の曲線欄から、保存形式の値を編集する操作を確かめる。

const Gpu := preload("res://scripts/strategy/cutscene_gpu_particles.gd")
const EDITOR := "res://scripts/strategy/cutscene_gpu_curve_editor.gd"

var _pass := 0
var _fail := 0
var _edits := 0


func _initialize() -> void:
	_run.call_deferred()


# グラフと入力欄が同じ点を編集し、保存できる形式を保つ。
func _run() -> void:
	if not _check(ResourceLoader.exists(EDITOR), "GPU 粒子の曲線欄がある"):
		_finish()
		return
	var settings := {"duration": 5.0, "color": "#ff8e24", "rate": 120,
		"size_over_life": [[0.0, 1.0], [1.0, 0.0]]}
	var editor: Control = load(EDITOR).new()
	editor.size = Vector2(420, 450)
	root.add_child(editor)
	editor.build(settings, 5.0, _record)
	await process_frame
	var lane := editor.find_child("GpuCurveChannel", true, false) as OptionButton
	var points := editor.find_child("GpuCurvePoints", true, false) as OptionButton
	var graph := editor.find_child("GpuCurveGraph", true, false) as Control
	var insert := editor.find_child("GpuCurveAdd", true, false) as Button
	var remove := editor.find_child("GpuCurveRemove", true, false) as Button
	var point_time := editor.find_child("GpuCurveTime", true, false) as SpinBox
	var value := editor.find_child("GpuCurveValue", true, false) as SpinBox
	var color := editor.find_child("GpuCurveColor", true, false) as ColorPickerButton
	var mode := editor.find_child("GpuCurveColorMode", true, false) as OptionButton
	if not _check(lane != null and points != null and graph != null and insert != null and remove != null
			and point_time != null and value != null and color != null and mode != null, "曲線の操作欄が揃う"):
		editor.queue_free()
		_finish()
		return
	_check(_edits == 0, "開くだけでは設定を書き換えない")
	insert.pressed.emit()
	_check(settings.size_over_life == [[0.0, 1.0], [0.5, 0.5], [1.0, 0.0]], "追加点は補間した値を使う")
	point_time.value = 40.0
	value.value = 1.5
	_check(settings.size_over_life[1] == [0.4, 1.5], "数値入力で寿命の位置と大きさが変わる")
	point_time.value = 0.0
	_check(settings.size_over_life[1] == [0.4, 1.5] and point_time.value == 40.0, "重複する時刻を作らない")
	var middle: Vector2 = graph.point_position(settings.size_over_life[1])
	var plot: Rect2 = graph.plot_rect()
	var before := _edits
	var start := InputEventMouseButton.new()
	start.button_index = MOUSE_BUTTON_LEFT
	start.pressed = true
	start.position = middle
	graph._gui_input(start)
	var motion := InputEventMouseMotion.new()
	motion.position = plot.position + plot.size * Vector2(0.65, 0.5)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	graph._gui_input(motion)
	_check(_edits == before and is_equal_approx(settings.size_over_life[1][0], 0.65), "ドラッグ中はグラフを変え、再生成を保留")
	var stop := InputEventMouseButton.new()
	stop.button_index = MOUSE_BUTTON_LEFT
	stop.position = motion.position
	graph._gui_input(stop)
	_check(_edits == before + 1, "一回のドラッグは一回だけ反映")
	remove.pressed.emit()
	_check(settings.size_over_life == [[0.0, 1.0], [1.0, 0.0]], "選択中の点を削除できる")
	_select(lane, "rate_keys")
	insert.pressed.emit()
	point_time.value = 3.125
	value.value = 480
	_check(settings.rate_keys == [[3.125, 480.0]] and point_time.suffix == " 秒", "発生数は秒単位で編集")
	settings.duration = 0.0
	editor.refresh_duration()
	_check(point_time.value == 3.125 and not insert.disabled, "発生時間を縮めても保存済みの点を保つ")
	_select(lane, "gradient")
	insert.pressed.emit()
	_select(mode, "over_life")
	color.color_changed.emit(Color(0.2, 0.4, 0.6, 0.6))
	_check(settings.gradient == [[0.5, "#33669999"]] and settings.color_mode == "over_life",
		"途中の色と透明度を保存し、色の使い方を選べる")
	_select(lane, "random_gradient")
	insert.pressed.emit()
	_check(settings.random_gradient == settings.gradient, "ランダムな色の点は今の寿命色から編集できる")
	_check(Gpu.validate(JSON.parse_string(JSON.stringify(settings))).is_empty(), "編集後の曲線を保存して開ける")
	editor.queue_free()
	_finish()


# 選択欄の内部 ID を使い、操作と同じ通知を出す。
func _select(picker: OptionButton, key: String) -> void:
	for index in picker.item_count:
		if picker.get_item_metadata(index) == key:
			picker.select(index)
			picker.item_selected.emit(index)
			return


# 設定の反映が何回起きたかを数える。
func _record() -> void:
	_edits += 1


# 個々の確認の成否を集計する。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_pass += 1
	else:
		_fail += 1
		print("NG: ", label)
	return ok


# この試験の終了状態を返す。
func _finish() -> void:
	print("GPU粒子の曲線　成功 %d、失敗 %d" % [_pass, _fail])
	quit(int(_fail > 0))
