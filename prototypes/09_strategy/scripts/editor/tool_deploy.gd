# 配置区域（戦闘が始まるときに部隊を並べる場所）を作る道具
#   攻め側：攻めて来た方角（北・南・東・西）ごとに置く。戦略マップで来た方角に合う区域へ自動で並ぶ
#   守り側：砦などを守る側が並ぶ場所
#   到着：戦闘中にこの地図へ切り替わったとき、「到着区域に並べ直す」方式で並ぶ場所（陣営ごと）
extends "res://scripts/editor/tool_region.gd"

var role := "attack"
var dir := "west"
var team := -1
var line_formation := false
var hold_position := false
var _opt_box: VBoxContainer


func _init() -> void:
	title = "配置区域"
	hint = "[左ドラッグ] 四角を引いて配置区域を作る　[右クリック] その場所の区域を選ぶ"
	key = KEY_B


func build_options(box: VBoxContainer) -> void:
	build_common(box, "戦闘が始まるとき、部隊はここに自動で並びます。置いていない地図では、攻め側は来た方角の端、守り側は真ん中に並びます")


func build_item_options(box: VBoxContainer) -> void:
	_opt_box = VBoxContainer.new()
	box.add_child(_opt_box)
	_build_opts()


func _build_opts() -> void:
	for ch in _opt_box.get_children():
		_opt_box.remove_child(ch)
		ch.queue_free()
	_opt_box.add_child(editor.make_label("役割（選んでいる物にも反映）"))
	_choices(["attack", "defend", "arrive"], ["攻め側", "守り側", "到着"], role, func(v: String) -> void:
		role = v
		_apply_to_selected()
		_build_opts())
	if role == "attack":
		_opt_box.add_child(editor.make_label("攻めて来る方角"))
		_choices(["north", "east", "south", "west", "any"], ["北", "東", "南", "西", "どこでも"], dir, func(v: String) -> void:
			dir = v
			_apply_to_selected())
	_opt_box.add_child(editor.make_label("陣営"))
	_choices(["-1", "0", "1"], ["どちらでも", "青", "赤"], str(team), func(v: String) -> void:
		team = int(v)
		_apply_to_selected())
	if role != "arrive":
		var line := CheckButton.new()
		line.name = "DeploymentLine"
		line.text = "横一列に並べる"
		line.tooltip_text = "戦闘の開始時に、向いている方向に対して横一列に並べます。"
		line.button_pressed = line_formation
		line.toggled.connect(_set_line_formation)
		_opt_box.add_child(line)
		var hold := CheckButton.new()
		hold.name = "DeploymentHold"
		hold.text = "持ち場を守る"
		hold.tooltip_text = "城壁などでその場を守ります。通常の配置区域もある場合は弓兵などを優先します。"
		hold.button_pressed = hold_position
		hold.toggled.connect(_set_hold_position)
		_opt_box.add_child(hold)


# 新しい区域にも同じ隊列を使い、選んだ区域には変更を記録する。
func _set_line_formation(on: bool) -> void:
	line_formation = on
	_set_behavior("formation", "line" if on else "")


# その場を守る設定を選択中の区域に反映する。
func _set_hold_position(on: bool) -> void:
	hold_position = on
	_set_behavior("hold", on)


# 一度の切り替えを元に戻せるようにする。
func _set_behavior(key: String, value: Variant) -> void:
	var arr := items()
	if selected < 0 or selected >= arr.size():
		return
	editor.begin_meta_edit()
	arr[selected][key] = value
	editor.end_meta_edit()
	refresh()


func _choices(values: Array, labels: Array, current: String, cb: Callable) -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	var g := ButtonGroup.new()
	for i in values.size():
		var b := Button.new()
		b.text = labels[i]
		b.toggle_mode = true
		b.button_group = g
		b.button_pressed = values[i] == current
		b.custom_minimum_size = Vector2(76, 30)
		b.pressed.connect(cb.bind(values[i]))
		grid.add_child(b)
	_opt_box.add_child(grid)


func _apply_to_selected() -> void:
	var arr := items()
	if selected < 0 or selected >= arr.size():
		return
	editor.begin_meta_edit()
	arr[selected]["role"] = role
	arr[selected]["dir"] = dir
	arr[selected]["team"] = team
	editor.end_meta_edit()
	refresh()


func _sync() -> void:
	var arr := items()
	if selected >= 0 and selected < arr.size():
		role = arr[selected]["role"]
		dir = arr[selected]["dir"]
		team = arr[selected]["team"]
		line_formation = arr[selected].get("formation", "") == "line"
		hold_position = bool(arr[selected].get("hold", false))
		if _opt_box != null:
			_build_opts()


func items() -> Array:
	return editor.map.deploy


func item_label(it) -> String:
	return "%s：%s" % [it["name"], editor.deploy_label(it)]


func make_item(rect: Rect2i, _c: Vector2, _r: float):
	var item := {"name": "", "role": role, "dir": dir, "team": team, "rect": rect}
	if role != "arrive":
		if line_formation:
			item["formation"] = "line"
		if hold_position:
			item["hold"] = true
	return item


func default_name() -> String:
	return {"attack": "攻め側", "defend": "守り側", "arrive": "到着"}[role]
