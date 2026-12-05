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
var _blocked_note: Label
const BLOCKED_COLOR := Color(1.0, 0.35, 0.3, 0.95)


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
	_blocked_note = editor.make_label("")
	_blocked_note.name = "DeploymentBlocked"
	_blocked_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_opt_box.add_child(_blocked_note)
	_update_blocked_note()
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


func refresh() -> void:
	super.refresh()
	_update_blocked_note()


# 区域の中で、部隊が立てないマス（通れない物・自動の物・通れない地形・水・空白）。
func blocked_cells(rect: Rect2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var map = editor.map
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var c := Vector2i(x, y)
			if map.in_bounds(c) and not map._open(c):
				out.append(c)
	return out


# 選んでいる区域の「通れないマス」の数を、設定の欄に出す。
func _update_blocked_note() -> void:
	if not is_instance_valid(_blocked_note):
		return
	var arr := items()
	if selected < 0 or selected >= arr.size():
		_blocked_note.text = ""
		_blocked_note.hide()
		return
	var rect := item_rect(arr[selected]).intersection(Rect2i(0, 0, editor.map.width, editor.map.height))
	var blocked := blocked_cells(rect).size()
	var total := rect.get_area()
	if blocked == 0:
		_blocked_note.text = "通れないマス：なし（%d マスすべてに並べます）" % total
	elif blocked >= total:
		_blocked_note.text = "通れないマス：%d（全部）。ここには部隊を並べられません" % blocked
	else:
		_blocked_note.text = "通れないマス：%d（全 %d マス）。部隊はそこを避けて並びます。地図の上の赤い斜線のマスです" % [blocked, total]
	_blocked_note.add_theme_color_override("font_color", Color("#ff9a8a") if blocked > 0 else Color("#a8c8a0"))
	_blocked_note.show()


# 区域の枠に重ねて、中の通れないマスに赤い斜線を引く（引いている途中の四角にも）。
func draw_projected_preview(node: Node2D, surface) -> void:
	super.draw_projected_preview(node, surface)
	var rect := Rect2i()
	if _start.x >= 0 and editor._painting and not circle:
		var first := _start.min(_end)
		rect = Rect2i(first, _start.max(_end) - first + Vector2i.ONE)
	else:
		var arr := items()
		if selected < 0 or selected >= arr.size():
			return
		rect = item_rect(arr[selected])
	rect = rect.intersection(Rect2i(0, 0, editor.map.width, editor.map.height))
	if not rect.has_area() or rect.get_area() > 4096:
		return
	for c in blocked_cells(rect):
		var quad := _cell_quad(c, surface)
		node.draw_line(quad[0], quad[2], BLOCKED_COLOR, 1.5)
		node.draw_line(quad[1], quad[3], BLOCKED_COLOR, 1.5)
		quad.append(quad[0])
		node.draw_polyline(quad, Color(BLOCKED_COLOR, 0.6), 1.0)


func _cell_quad(c: Vector2i, surface) -> PackedVector2Array:
	if surface == editor and editor.view_mode == "top":
		var s: Vector2 = editor.TOP_CELL
		var p := Vector2(c) * s
		return PackedVector2Array([p, p + Vector2(s.x, 0), p + s, p + Vector2(0, s.y)])
	var h: PackedFloat32Array = surface.corners(c)
	return PackedVector2Array([surface.to_screen(c.x, c.y, h[0]), surface.to_screen(c.x + 1, c.y, h[1]),
		surface.to_screen(c.x + 1, c.y + 1, h[2]), surface.to_screen(c.x, c.y + 1, h[3])])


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
