# 地形ごとの自動配置を編集する。重みは選ばれた種類どうしの比率、密度はマスごとの確率。
# 変更は設定辞書として下書きに渡し、地形メーカーの保存・破棄と一緒に扱う。
extends VBoxContainer

signal edited(rule: Dictionary)
var _rule := {}
var _available := {}
var _types := VBoxContainer.new()
var _options := VBoxContainer.new()
var _numbers := {}
var _syncing := false

# 種類が多くてもふだんの編集欄が縦に長くなりすぎないよう、まとめて開閉できる。
func setup() -> void:
	name = "TerrainMakerAutoObjects"
	var toggle := Button.new()
	toggle.text = "自動で置く物"
	toggle.toggle_mode = true
	add_child(toggle)
	add_child(_options)
	_options.hide()
	toggle.toggled.connect(_options.set_visible)
	_options.add_child(_types)
	var add_type := Button.new()
	add_type.name = "AutoAddType"
	add_type.text = "物の種類を追加"
	add_type.pressed.connect(_add_type)
	_options.add_child(add_type)
	_add_number("密度", "density", 0, 100, 1, "%")
	_add_number("大きさの下限", "scale_min", 1, 400, 1, "%")
	_add_number("大きさの上限", "scale_max", 1, 400, 1, "%")
	_add_number("向きの下限", "angle_min", -180, 180, 1, "°")
	_add_number("向きの上限", "angle_max", -180, 180, 1, "°")
	_add_number("種", "seed", -2147483648, 2147483647, 1, "")
	_add_number("端からの距離", "edge_distance", 0, 32, 1, "マス")
	(_numbers.edge_distance as SpinBox).tooltip_text = "地形の境目に近いほど、物を置く確率が下がります。"

# スピンボックスで単位を明示し、正確な範囲を指定できるようにする。
func _add_number(caption: String, key: String, low: float, high: float, step_size: float, suffix: String) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = caption
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var number := SpinBox.new()
	number.name = key
	number.min_value = low
	number.max_value = high
	number.step = step_size
	number.suffix = suffix
	number.value_changed.connect(_number_changed.bind(key))
	row.add_child(number)
	_options.add_child(row)
	_numbers[key] = number

# 編集していない項目や以前の地図で使う確率の開始位置も辞書に残す。
func show_rule(rule: Dictionary, available: Dictionary) -> void:
	_syncing = true
	_rule = rule.duplicate(true)
	_available = available
	for key: String in _numbers:
		var value := float(_rule.get(key, 1.0 if key in ["density", "scale_min", "scale_max"] else 0.0))
		if key in ["density", "scale_min", "scale_max"]: value *= 100.0
		(_numbers[key] as SpinBox).set_value_no_signal(value)
	_rebuild_types()
	_syncing = false

# 片方の端を越えたときは、もう片方も合わせて空の区間を作らない。
func _number_changed(value: float, key: String) -> void:
	if _syncing: return
	var factor := 100.0 if key in ["density", "scale_min", "scale_max"] else 1.0
	_rule[key] = value / factor
	if key in ["seed", "edge_distance"]: _rule[key] = roundi(value)
	if key == "density": _rule.erase("roll_offset")
	for pair in [["scale_min", "scale_max"], ["angle_min", "angle_max"]]:
		if key not in pair: continue
		if _numbers[pair[0]].value > _numbers[pair[1]].value:
			var other: String = pair[1] if key == pair[0] else pair[0]
			_numbers[other].set_value_no_signal(value)
			_rule[other] = value / factor
	edited.emit(_rule.duplicate(true))

# 素材名と割合を表示し、見つからない素材も設定上のIDを保つ。
func _rebuild_types() -> void:
	for child in _types.get_children():
		_types.remove_child(child)
		child.queue_free()
	var types: Array = _rule.get("types", [])
	for index in types.size():
		var entry: Dictionary = types[index]
		var row := HBoxContainer.new()
		var choice := OptionButton.new()
		choice.fit_to_longest_item = false
		choice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ids := _available.keys()
		if entry.id not in ids: ids.append(entry.id)
		for id in ids:
			choice.add_item(_available.get(id, {}).get("name", id))
			choice.set_item_metadata(choice.item_count - 1, id)
			if id == entry.id: choice.select(choice.item_count - 1)
		choice.item_selected.connect(_type_changed.bind(index, choice))
		row.add_child(choice)
		var weight := SpinBox.new()
		weight.min_value = 0.01
		weight.max_value = 10000
		weight.step = 0.01
		weight.value = float(entry.get("weight", 1.0))
		weight.tooltip_text = "この種類の割合（重み）"
		weight.value_changed.connect(_weight_changed.bind(index))
		row.add_child(weight)
		var remove := Button.new()
		remove.text = "外す"
		remove.pressed.connect(_remove_type.bind(index))
		row.add_child(remove)
		_types.add_child(row)

# まだ使っていない種類を先に選ぶ。
func _add_type() -> void:
	if _available.is_empty(): return
	var types: Array = _rule.get("types", [])
	var used := {}
	for entry in types: used[entry.id] = true
	var ids := _available.keys()
	var id: String = ids[0]
	for candidate in ids:
		if not used.has(candidate):
			id = candidate
			break
	types.append({"id":id, "weight":1})
	_rule["types"] = types
	if not _rule.has("density"): _rule["density"] = 1.0
	_rebuild_types()
	edited.emit(_rule.duplicate(true))

# 選んだ行だけを外す。
func _remove_type(index: int) -> void:
	_rule.types.remove_at(index)
	_rebuild_types()
	edited.emit(_rule.duplicate(true))

# 選択肢の表示名と別に素材IDを保持する。
func _type_changed(item: int, index: int, choice: OptionButton) -> void:
	_rule.types[index].id = choice.get_item_metadata(item)
	edited.emit(_rule.duplicate(true))

# 割合を他の行の値と独立に変更する。
func _weight_changed(value: float, index: int) -> void:
	_rule.types[index].weight = value
	edited.emit(_rule.duplicate(true))
