# #1196：クリック待ちの目印の「オートのときは自動で進む」。設定欄と、進んでよいかの判定。
extends MarginContainer

const Clock := preload("cutscene_clock.gd")
const TEXT_AUTO := "オートのときは自動で進む"
const TEXT_AUTO_WAIT := "待つ秒数"

var _workbench: Control
var _row := HBoxContainer.new()
var _check := CheckBox.new()
var _seconds: SpinBox


# 本番で、オート中に止まっている目印を進めてよいか。
# line_delay は同じ停止にある台詞の待ち秒数（台詞がなければ負の値）。選択画面は通り過ぎない。
static func passes(marker: Dictionary, waited: float, line_delay: float) -> bool:
	if marker.has("choice"):
		return false
	var need := line_delay
	if marker.get("auto", false):
		need = maxf(need, float(marker.get("auto_wait", Clock.DEFAULT_AUTO_WAIT)))
	return need >= 0.0 and waited >= need - 1e-9


static func has_auto(shot: Dictionary) -> bool:
	return Clock.stop_markers(shot).any(func(marker: Dictionary) -> bool: return marker.get("auto", false))


static func list_suffix(marker: Dictionary) -> String:
	if marker.get("kind") != Clock.KIND_STOP or not marker.get("auto", false):
		return ""
	return "　自動 %s秒" % String.num(float(marker.get("auto_wait", Clock.DEFAULT_AUTO_WAIT))).trim_suffix(".0")


func setup(workbench: Control, parent: Control) -> void:
	_workbench = workbench
	name = &"TimelineMarkerAutoSlot"
	parent.add_child(self)
	add_child(_row)
	_row.name = &"TimelineMarkerAutoRow"
	_check.name = &"TimelineMarkerAuto"
	_check.text = TEXT_AUTO
	_check.toggled.connect(_change_auto)
	_row.add_child(_check)
	var label := Label.new()
	label.text = TEXT_AUTO_WAIT
	_row.add_child(label)
	_seconds = workbench._add_time_pair(_row, Clock.DEFAULT_AUTO_WAIT, 0.0, 60.0, _change_wait, 0.1,
		&"TimelineMarkerAutoWait")
	# 欄を出し入れしても、開いた後の窓の大きさは変えない。
	custom_minimum_size.y = _row.get_combined_minimum_size().y


func sync(marker: Dictionary) -> void:
	_row.visible = marker.get("kind") == Clock.KIND_STOP
	var on: bool = marker.get("auto", false)
	_check.set_pressed_no_signal(on)
	_workbench._set_time_pair_editable(_seconds, _row.visible and on)
	_seconds.set_value_no_signal(marker.get("auto_wait", Clock.DEFAULT_AUTO_WAIT))
	_workbench._sync_frames(_seconds)


func _selected() -> Dictionary:
	var index: int = _workbench._marker_index
	var markers: Array = _workbench._markers()
	if index < 0 or index >= markers.size() or markers[index].get("kind") != Clock.KIND_STOP:
		return {}
	return markers[index]


func _change_auto(on: bool) -> void:
	var marker := _selected()
	if marker.is_empty():
		return
	var before: Dictionary = _workbench._edit_view()
	if on:
		marker.auto = true
	else:
		marker.erase("auto")
		marker.erase("auto_wait")
	_workbench._markers_changed(TEXT_AUTO, before)


func _change_wait(value: float) -> void:
	var marker := _selected()
	if marker.is_empty() or not _seconds.editable:
		return
	var before: Dictionary = _workbench._edit_view()
	# 初期値は書き込まない。
	if is_equal_approx(value, Clock.DEFAULT_AUTO_WAIT):
		marker.erase("auto_wait")
	else:
		marker.auto_wait = value
	_workbench._markers_changed(TEXT_AUTO_WAIT, before)
