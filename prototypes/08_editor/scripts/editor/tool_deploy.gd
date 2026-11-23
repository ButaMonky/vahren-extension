# 配置区域（戦闘が始まるときに部隊を並べる場所）を作る道具
#   攻め側：攻めて来た方角（北・南・東・西）ごとに置く。戦略マップで来た方角に合う区域へ自動で並ぶ
#   守り側：砦などを守る側が並ぶ場所
#   到着：戦闘中にこの地図へ切り替わったとき、「到着区域に並べ直す」方式で並ぶ場所（陣営ごと）
extends "res://scripts/editor/tool_region.gd"

var role := "attack"
var dir := "west"
var team := -1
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
		if _opt_box != null:
			_build_opts()


func items() -> Array:
	return editor.map.deploy


func item_label(it) -> String:
	return "%s：%s" % [it["name"], editor.deploy_label(it)]


func make_item(rect: Rect2i, _c: Vector2, _r: float):
	return {"name": "", "role": role, "dir": dir, "team": team, "rect": rect}


func default_name() -> String:
	return {"attack": "攻め側", "defend": "守り側", "arrive": "到着"}[role]
