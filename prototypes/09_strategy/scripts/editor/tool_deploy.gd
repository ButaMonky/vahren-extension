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
var _preview_revision := -1
var _preview_by_surface := {}
var _role_picker: PanelContainer
var _quick_role: OptionButton
var _quick_dir: OptionButton
var _quick_zone: Dictionary
var _quick_anchor := Vector2.ZERO
var _quick_view := ""
const ROLES := ["attack", "defend", "arrive"]
const DIRECTIONS := ["north", "east", "south", "west", "any"]
const BLOCKED_COLOR := Color(1.0, 0.35, 0.3, 0.95)


func _init() -> void:
	title = "配置区域"
	hint = "[左ドラッグ] 配置区域を作り、そばの欄で役割・方角を選ぶ　[右クリック] その場所の区域を選ぶ"
	key = KEY_B


func build_options(box: VBoxContainer) -> void:
	build_common(box, "戦闘が始まるとき、部隊はここに自動で並びます。置いていない地図では、攻め側は来た方角の端、守り側は真ん中に並びます")


func build_item_options(box: VBoxContainer) -> void:
	_preview_by_surface.clear()
	_opt_box = VBoxContainer.new()
	box.add_child(_opt_box)
	_build_opts()


func _build_opts() -> void:
	for ch in _opt_box.get_children():
		_opt_box.remove_child(ch)
		ch.queue_free()
	_opt_box.add_child(editor.make_label("役割（選んでいる物にも反映）"))
	_choices(ROLES, ["攻め側", "守り側", "到着"], role, func(v: String) -> void:
		role = v
		if selected >= 0:
			_apply_to_selected()
		else:
			_build_opts())
	if role == "attack":
		_opt_box.add_child(editor.make_label("攻めて来る方角"))
		_choices(DIRECTIONS, ["北", "東", "南", "西", "どこでも"], dir, func(v: String) -> void:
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
	choose_role(selected, role, dir)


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
	_sync_role_picker()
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


# 履歴の確定・取り消し・やり直し後に、設定欄と次の描画に反映する。
func refresh_after_history() -> void:
	_sync_role_picker()
	_preview_by_surface.clear()
	_update_blocked_note()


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
	rect = rect.intersection(_visible_bounds(surface))
	if not rect.has_area():
		return
	if _preview_revision != editor.revision:
		_preview_revision = editor.revision
		_preview_by_surface.clear()
	var pane: int = surface.get_instance_id()
	var origin: Vector2 = surface.to_screen(0, 0, 0)
	var basis := Transform2D(surface.to_screen(1, 0, 0) - origin,
		surface.to_screen(0, 1, 0) - origin, origin)
	var preview: Dictionary = _preview_by_surface.get(pane, {})
	if preview.is_empty() or preview.rect != rect or preview.basis != basis:
		preview = _preview_lines(rect, surface)
		preview.rect = rect
		preview.basis = basis
		_preview_by_surface[pane] = preview
	if not preview.crosses.is_empty():
		node.draw_multiline(preview.crosses, BLOCKED_COLOR, 1.5)
		node.draw_multiline(preview.edges, Color(BLOCKED_COLOR, 0.6), 1.0)


# 動いていない画面では前に求めた線を使い、斜線と外枠をそれぞれまとめて描く。
func _preview_lines(rect: Rect2i, surface) -> Dictionary:
	var crosses := PackedVector2Array()
	var edges := PackedVector2Array()
	for cell in blocked_cells(rect):
		var quad := _cell_quad(cell, surface)
		crosses.append_array(PackedVector2Array([quad[0], quad[2], quad[1], quad[3]]))
		edges.append_array(PackedVector2Array([quad[0], quad[1], quad[1], quad[2],
			quad[2], quad[3], quad[3], quad[0]]))
	return {"crosses": crosses, "edges": edges}


# 斜めでは、画面の四隅を高さ0と255の両方で地図に戻し、高い地面も含める。
func _visible_bounds(surface) -> Rect2i:
	if surface != editor:
		return surface.visible_map_bounds()
	var origin: Vector2 = editor.to_screen(0, 0, 0)
	var to_map := Transform2D(editor.to_screen(1, 0, 0) - origin,
		editor.to_screen(0, 1, 0) - origin, origin).affine_inverse()
	to_map = to_map * editor.get_canvas_transform().affine_inverse()
	var screen: Rect2 = editor._map_space.get_global_rect()
	var relief: Vector2 = origin - editor.to_screen(0, 0, 255)
	var bounds := Rect2(to_map * screen.position, Vector2.ZERO)
	for point: Vector2 in [screen.position, Vector2(screen.end.x, screen.position.y),
			screen.end, Vector2(screen.position.x, screen.end.y)]:
		bounds = bounds.expand(to_map * point)
		bounds = bounds.expand(to_map * (point + relief * editor.camera.zoom))
	var first := Vector2i(bounds.position.floor()) - Vector2i.ONE
	var end := Vector2i(bounds.end.ceil()) + Vector2i.ONE
	return Rect2i(first, end - first).intersection(Rect2i(0, 0, editor.map.width, editor.map.height))


# 地面を描く座標と同じ四隅を使うので、斜線が坂や高所の上に載る。
func _cell_quad(c: Vector2i, surface) -> PackedVector2Array:
	var h: PackedFloat32Array = surface.corners(c)
	return PackedVector2Array([surface.to_screen(c.x, c.y, h[0]), surface.to_screen(c.x + 1, c.y, h[1]),
		surface.to_screen(c.x + 1, c.y + 1, h[2]), surface.to_screen(c.x, c.y + 1, h[3])])


func item_label(it) -> String:
	return editor.deploy_caption(it)


func make_item(rect: Rect2i, _c: Vector2, _r: float):
	var new_role := role
	# 同じ方角の攻め側がもうあって守り側がまだ無いなら、次は守り側を作るつもりと見なす（#836）。
	if role == "attack" and not _has_role("defend") and _has_attack(dir):
		new_role = "defend"
	var item := {"name": "", "role": new_role, "dir": dir, "team": team, "rect": rect}
	if role != "arrive":
		if line_formation:
			item["formation"] = "line"
		if hold_position:
			item["hold"] = true
	return item


const DIR_WORDS := {"north": "北", "east": "東", "south": "南", "west": "西"}


func default_name() -> String:
	var new_role := role
	if role == "attack" and not _has_role("defend") and _has_attack(dir):
		new_role = "defend"
	return name_for(new_role, dir)


# 役割と方角から、重なりにくい名前の初期値（「西の攻め側」「守り側」「到着」）。
static func name_for(zone_role: String, zone_dir: String) -> String:
	if zone_role == "attack":
		return DIR_WORDS[zone_dir] + "の攻め側" if DIR_WORDS.has(zone_dir) else "攻め側"
	return {"defend": "守り側", "arrive": "到着"}.get(zone_role, "配置区域")


func _has_role(zone_role: String) -> bool:
	for zone: Dictionary in items():
		if String(zone.get("role", "")) == zone_role:
			return true
	return false


func _has_attack(zone_dir: String) -> bool:
	for zone: Dictionary in items():
		if String(zone.get("role", "")) == "attack" and String(zone.get("dir", "")) == zone_dir:
			return true
	return false


# 新しい区域を引くときは、前の区域の欄を閉じる。
func begin_stroke(start: Vector2i) -> void:
	stop()
	super.begin_stroke(start)


# 引いた場所のそばに、閉じなくても次の区域を作れる設定欄を出す。
func end_stroke() -> void:
	var previous_count := items().size()
	var end := _end
	super.end_stroke()
	if items().size() == previous_count:
		return
	_sync()
	var zone: Dictionary = items()[selected]
	editor._message("配置区域「%s」を作りました（%s）。区域のそばか右の「役割」で変えられます。" % [zone.name, editor.deploy_label(zone)])
	_show_role_picker(zone, editor.screen_at_ground(Vector2(end) + Vector2.ONE * 0.5))


# タブや道具を切り替えるときは、前の区域へ書き込める欄を残さない。
func stop() -> void:
	if is_instance_valid(_role_picker):
		_role_picker.hide()
		_role_picker.get_parent().remove_child(_role_picker)
		_role_picker.queue_free()
	_role_picker = null
	_quick_zone = {}


func deactivate() -> void:
	stop()


func pick(c: Vector2i) -> void:
	stop()
	super.pick(c)


func _show_role_picker(zone: Dictionary, point: Vector2) -> void:
	stop()
	_quick_zone = zone
	_quick_anchor = point + Vector2(14, 18)
	_quick_view = editor.split_view.active
	_role_picker = PanelContainer.new()
	_role_picker.custom_minimum_size.y = 38
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_role_picker.add_child(row)
	row.add_child(editor.make_label("配置"))
	_quick_role = OptionButton.new()
	_quick_role.name = "DeployQuickRole"
	_quick_role.tooltip_text = "配置区域の役割"
	for label in ["攻め側", "守り側", "到着"]:
		_quick_role.add_item(label)
	_quick_role.item_selected.connect(_pick_quick_role)
	row.add_child(_quick_role)
	_quick_dir = OptionButton.new()
	_quick_dir.name = "DeployQuickDirection"
	_quick_dir.tooltip_text = "攻めて来る方角"
	for label in ["北から", "東から", "南から", "西から", "どこからでも"]:
		_quick_dir.add_item(label)
	_quick_dir.item_selected.connect(_pick_quick_direction)
	row.add_child(_quick_dir)
	var close := Button.new()
	close.text = "×"
	close.tooltip_text = "配置区域の簡易設定を閉じる"
	close.custom_minimum_size = Vector2(30, 0)
	close.pressed.connect(stop)
	row.add_child(close)
	editor._map_space.add_child(_role_picker)
	_sync_role_picker()


func _quick_zone_selected() -> bool:
	return is_instance_valid(_role_picker) and selected >= 0 and selected < items().size() 		and is_same(items()[selected], _quick_zone)


# 取り消しや一覧の操作で表示対象が変わったら、その区域への簡易設定を閉じる。
func _sync_role_picker() -> void:
	if not is_instance_valid(_role_picker):
		return
	if not _quick_zone_selected():
		stop()
		return
	_quick_role.select(ROLES.find(_quick_zone.role))
	_quick_dir.select(DIRECTIONS.find(_quick_zone.dir))
	_quick_dir.visible = _quick_zone.role == "attack"
	_role_picker.reset_size()
	var bounds: Rect2 = editor.split_view.area(_quick_view)
	var last: Vector2 = (bounds.end - _role_picker.size).max(bounds.position)
	_role_picker.global_position = _quick_anchor.clamp(bounds.position, last)


func _pick_quick_role(index: int) -> void:
	if _quick_zone_selected():
		choose_role(selected, ROLES[index], String(_quick_zone.dir))


func _pick_quick_direction(index: int) -> void:
	if _quick_zone_selected():
		choose_role(selected, String(_quick_zone.role), DIRECTIONS[index])


# 自動名は既定名と、重複を避けるために付けた連番を指す。
static func has_default_title(title_text: String, base: String) -> bool:
	if title_text == base:
		return true
	if not title_text.begins_with(base):
		return false
	var suffix := title_text.substr(base.length())
	return suffix.is_valid_int() and int(suffix) >= 2 and str(int(suffix)) == suffix


# 区域の役割と方角を決め直す。自動名は役割か攻めて来る方角を変えた時だけ付け替える。
func choose_role(index: int, zone_role: String, zone_dir: String) -> void:
	var arr := items()
	if index < 0 or index >= arr.size():
		return
	var previous: Dictionary = arr[index].duplicate()
	var next := previous.duplicate()
	next["role"] = zone_role
	next["dir"] = zone_dir
	next["team"] = team
	if zone_role == "arrive":
		next.erase("formation")
		next.erase("hold")
	if next == previous:
		return
	var role_changed: bool = previous.role != zone_role
	var direction_changed: bool = zone_role == "attack" and previous.dir != zone_dir
	if (role_changed or direction_changed) and _has_default_name(previous):
		var names: Array = []
		for i in arr.size():
			if i != index:
				names.append(String(arr[i].get("name", "")))
		next["name"] = editor.unique_name(name_for(zone_role, zone_dir), names)
	selected = index
	_restore_role(index, next)
	editor.push_custom("配置区域の役割・方角・陣営", _restore_role.bind(index, previous), _restore_role.bind(index, next))


# 名前が変わっても同じ区域を選んだまま、設定欄に履歴を反映する。
func _restore_role(index: int, state: Dictionary) -> void:
	var arr := items()
	if index < 0 or index >= arr.size():
		return
	arr[index].assign(state)
	if editor.tools[editor.tool_i] == self:
		if selected == index:
			_sync()
		refresh()


func _has_default_name(zone: Dictionary) -> bool:
	var title_text: String = zone.name
	return has_default_title(title_text, name_for(zone.role, zone.dir)) 		or (zone.role == "attack" and has_default_title(title_text, "攻め側"))
