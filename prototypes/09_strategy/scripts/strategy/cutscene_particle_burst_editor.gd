# 粒子の一斉発生を帯のコマ番号で入力し、編集したときだけ作品に反映する。
extends VBoxContainer

const Bursts := preload("cutscene_particle_bursts.gd")
signal edited

var _emitter: Dictionary
var _frame: SpinBox
var _count: SpinBox
var _period: SpinBox
var _rows := OptionButton.new()
var _status := Label.new()


# 現在の再生位置を追加候補にする。既存の発生器は開くだけでは書き換えない。
func build(emitter: Dictionary, at: int) -> void:
	_emitter = emitter
	var heading := Label.new()
	heading.text = "一斉発生（元の帯の先頭が0コマ・毎秒%dコマ）" % Bursts.FPS
	add_child(heading)
	var continuous := CheckBox.new()
	continuous.text = "毎秒の連続発生も使う"
	continuous.name = "BurstContinuous"
	continuous.button_pressed = emitter.get("continuous", true)
	continuous.toggled.connect(_toggle_continuous)
	add_child(continuous)
	_period = _number("繰り返す間隔（0は1回）", "BurstPeriod", 0, Bursts.MAX_FRAME, emitter.get("burst_period", 0))
	_period.value_changed.connect(_set_period)
	_rows.name = "BurstRows"
	_rows.item_selected.connect(_select_row)
	add_child(_rows)
	var period := int(_period.value)
	_frame = _number("発生コマ", "BurstFrame", 0, Bursts.MAX_FRAME, at % period if period > 0 else at)
	_count = _number("粒の個数", "BurstCount", 1, Bursts.LIMIT, 8)
	var actions := HBoxContainer.new()
	add_child(actions)
	for label: String in ["追加・更新", "このコマを削除"]:
		var button := Button.new()
		button.text = label
		button.pressed.connect(_apply.bind(label == "このコマを削除"))
		actions.add_child(button)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	_refresh()


# 表示と入力の双方でコマと個数を整数にする。
func _number(label: String, id: String, minimum: int, maximum: int, value: int) -> SpinBox:
	var row := HBoxContainer.new()
	add_child(row)
	var caption := Label.new()
	caption.text = label
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(caption)
	var spin := SpinBox.new()
	spin.name = id
	spin.min_value = minimum
	spin.max_value = maximum
	spin.step = 1
	spin.value = value
	row.add_child(spin)
	return spin


# 既存の行を選ぶと入力欄に読み込む。
func _select_row(index: int) -> void:
	var row: Array = _emitter.bursts[index]
	_frame.value = row[0]
	_count.value = row[1]


func _toggle_continuous(on: bool) -> void:
	if on:
		_emitter.erase("continuous")
	else:
		_emitter.continuous = false
	edited.emit()


# 周期末尾の発生と次の周期の先頭が同じコマにならないよう案内する。
func _set_period(value: float) -> void:
	var candidate := _emitter.merged({"burst_period": int(value)}, true)
	if not Bursts.valid(candidate):
		_period.set_value_no_signal(_emitter.get("burst_period", 0))
		_status.text = "繰り返す間隔は最後の発生コマより大きくしてください。"
		return
	if value == 0:
		_emitter.erase("burst_period")
	else:
		_emitter.burst_period = int(value)
	_refresh()
	edited.emit()


# 同じコマは個数を更新する。上限を超えた入力は作品に反映しない。
func _apply(remove: bool) -> void:
	var frame := int(_frame.value)
	var rows: Array = _emitter.get("bursts", []).duplicate()
	for i in rows.size():
		if rows[i][0] == frame:
			rows.remove_at(i)
			break
	if not remove:
		rows.append([frame, int(_count.value)])
		rows.sort_custom(func(a: Array, b: Array): return a[0] < b[0])
	if not Bursts.valid(_emitter.merged({"bursts": rows}, true)):
		_status.text = "1周期の合計は%d個まで。発生コマは周期の内側に指定してください。" % Bursts.LIMIT
		return
	if rows == _emitter.get("bursts", []):
		return
	if rows.is_empty():
		_emitter.erase("bursts")
	else:
		_emitter.bursts = rows
	_refresh()
	edited.emit()


func _refresh() -> void:
	_rows.clear()
	var total := 0
	var selected := -1
	for row: Array in _emitter.get("bursts", []):
		_rows.add_item("%dコマ　%d個" % row)
		if row[0] == int(_frame.value):
			selected = _rows.item_count - 1
		total += int(row[1])
	_rows.select(selected)
	_rows.disabled = _rows.item_count == 0
	if selected == -1:
		_rows.text = "登録したコマを選ぶ" if not _rows.disabled else "登録したコマはありません"
	_status.text = "1周期の合計 %d / %d個。重なるときは新しい一斉発生から最大%d個を表示。" % [total, Bursts.LIMIT, Bursts.LIMIT]
