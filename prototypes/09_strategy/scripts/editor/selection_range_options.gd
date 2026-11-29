# 色域選択とファジー選択で共有する、重ね合わせ可能な比較条件の設定欄。
# 地図の高さは絶対値で保持し、画面では基準からの差と絶対値を併記する。
extends RefCounted

const NumberSlider := preload("number_slider.gd")


# 道具を開き直したときも、渡された設定で表示と比較条件を復元する。
static func build(ed, wb, box: VBoxContainer, config: Dictionary, changed: Callable, choose: Callable) -> void:
	box.add_child(ed.make_label("比べ方（複数選択可）"))
	_check(box, "近さ", "RangeNear", "near", config, changed, true)
	var heights := _section(box, "高さの範囲", "RangeHeight", "height", config, changed)
	_height_bound(wb, heights, "下限", "RangeHeightMin", "height_min", 0, config, changed)
	_height_bound(wb, heights, "上限", "RangeHeightMax", "height_max", 255, config, changed)
	var slopes := _section(box, "傾き", "RangeSlope", "slope", config, changed)
	_number(wb, slopes, "下限", "RangeSlopeMin", "slope_min", 0, 255, config, changed)
	_number(wb, slopes, "上限", "RangeSlopeMax", "slope_max", 255, 255, config, changed)
	_check(slopes, "斜めも比べる（8方向）", "RangeSlopeDiagonal", "slope_diagonal", config, changed)
	var terrains := _section(box, "地形", "RangeTerrain", "terrain", config, changed)
	_terrain_menu(ed, wb, terrains, "対象の地形", "RangeTerrainIds", "ids", config, changed)
	_categories(ed, wb, terrains, config, changed)
	var distance := _section(box, "近くの地形", "RangeDistance", "distance", config, changed)
	_terrain_menu(ed, wb, distance, "起点の地形", "RangeNearIds", "near_ids", config, changed)
	_number(wb, distance, "距離（マス）", "RangeRadius", "radius", 1, ed.map.width + ed.map.height, config, changed)
	var metric: OptionButton = wb._choice(["4方向", "8方向", "丸"])
	metric.name = "RangeMetric"
	metric.select(int(config.get("metric", 0)))
	metric.item_selected.connect(_store.bind("metric", config, changed))
	wb._row(distance, "数え方", metric)
	_check(distance, "指定距離より遠い所", "RangeFar", "far", config, changed)
	var button: Button = ed._button("選ぶ", choose)
	button.name = "RangeChoose"
	box.add_child(button)


# 選択中の条件にだけ詳細を表示し、元の設定値は保つ。
static func _section(box: VBoxContainer, title: String, node_name: String, key: String, config: Dictionary, changed: Callable) -> VBoxContainer:
	var check := _check(box, title, node_name, key, config, changed)
	var body := VBoxContainer.new()
	body.visible = check.button_pressed
	box.add_child(body)
	check.toggled.connect(body.set_visible)
	return body


# 条件とその切り替え設定を同じ方法でチェックできるようにする。
static func _check(box: VBoxContainer, title: String, node_name: String, key: String, config: Dictionary, changed: Callable, initial := false) -> CheckBox:
	var check := CheckBox.new()
	check.name = node_name
	check.text = title
	check.button_pressed = config.get(key, initial)
	check.toggled.connect(_store.bind(key, config, changed))
	box.add_child(check)
	return check


# 比較条件を設定してから下見に反映する。
static func _store(value, key: String, config: Dictionary, changed: Callable) -> void:
	config[key] = value
	changed.call()


# マス数と高さの差を整数のスライダーで変更する。
static func _number(wb, box: VBoxContainer, title: String, node_name: String, key: String, initial: int, limit: int, config: Dictionary, changed: Callable) -> void:
	var field: SpinBox = wb._number(config.get(key, initial), 0, limit)
	field.name = node_name
	field.value_changed.connect(func(value: float): _store(roundi(value), key, config, changed))
	wb._row(box, title, field)


# 棒は相対値で動かし、〔絶対値〕を入力した場合も同じ位置へ合わせる。
static func _height_bound(wb, box: VBoxContainer, title: String, node_name: String, key: String, initial: int, config: Dictionary, changed: Callable) -> void:
	var sea: int = wb.sea_level()
	var absolute: int = config.get(key, initial)
	var field := NumberSlider.new()
	field.name = node_name
	field.min_value = -sea
	field.max_value = 255 - sea
	field.step = 1
	field.value = absolute - sea
	field.signed_value = true
	field.suffix = "〔%d〕" % absolute
	var input := field.formatted_input()
	input.name = "Input"
	input.text = "%+d" % int(field.value)
	input.tooltip_text = "基準からの差（例 +3）または絶対値（例 〔100〕）"
	field.tooltip_text = input.tooltip_text
	field.value_changed.connect(func(value: float):
		var stored := roundi(value) + sea
		field.suffix = "〔%d〕" % stored
		if not input.has_focus(): input.text = "%+d" % roundi(value)
		_store(stored, key, config, changed))
	input.text_changed.connect(func(entry: String):
		var raw := entry.strip_edges()
		if raw.begins_with("〔") and raw.ends_with("〕"):
			raw = raw.trim_prefix("〔").trim_suffix("〕").strip_edges()
			if raw.is_valid_int(): field.value = int(raw) - sea
		elif raw.is_valid_int():
			field.value = int(raw))
	input.text_submitted.connect(func(_entry: String): input.release_focus())
	input.focus_exited.connect(func(): input.text = "%+d" % roundi(field.value))
	wb._row(box, title, field)


# 地形名にチェックを付けるたび、その場で複数選択と下見を更新する。
static func _terrain_menu(ed, wb, box: VBoxContainer, title: String, node_name: String, key: String, config: Dictionary, changed: Callable) -> void:
	var button := MenuButton.new()
	button.name = node_name
	var menu := button.get_popup()
	menu.hide_on_checkable_item_selection = false
	var selected: Array = config.get(key, [])
	for id: String in ed.terrain_ids():
		var definition: Dictionary = ed.data.terrains[id]
		menu.add_check_item(String(definition.get("name", id)))
		var index := menu.item_count - 1
		menu.set_item_metadata(index, id)
		menu.set_item_checked(index, id in selected)
	_summarize(button)
	menu.index_pressed.connect(func(index: int):
		var id: String = menu.get_item_metadata(index)
		var ids: Array = config.get(key, []).duplicate()
		var enable := not ids.has(id)
		if enable: ids.append(id)
		else: ids.erase(id)
		menu.set_item_checked(index, enable)
		_summarize(button)
		_store(ids, key, config, changed))
	wb._row(box, title, button)


# 閉じている間も選んだ地形が分かるように代表名と残りの数を表示する。
static func _summarize(button: MenuButton) -> void:
	var names := PackedStringArray()
	var menu := button.get_popup()
	for index in menu.item_count:
		if menu.is_item_checked(index): names.append(menu.get_item_text(index))
	button.text = "地形を選択" if names.is_empty() else names[0]
	if names.size() > 1: button.text += " ほか%d件" % (names.size() - 1)
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.tooltip_text = "、".join(names)


# パレットと同じ分類を使い、分類なしならチェックした地形だけを使う。
static func _categories(ed, wb, box: VBoxContainer, config: Dictionary, changed: Callable) -> void:
	var categories: Array[String] = [""]
	for id: String in ed.terrain_ids():
		var category := String(ed.data.terrains[id].get("category", "従来の地形"))
		if not categories.has(category): categories.append(category)
	var choice := OptionButton.new()
	choice.name = "RangeCategory"
	for category in categories:
		choice.add_item("指定なし" if category.is_empty() else category)
	choice.select(maxi(0, categories.find(String(config.get("category", "")))))
	choice.item_selected.connect(func(index: int): _store(categories[index], "category", config, changed))
	wb._row(box, "含める分類", choice)
