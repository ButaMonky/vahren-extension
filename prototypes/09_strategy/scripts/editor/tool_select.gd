# 地面の四角い範囲を選び、マスと物をまとめて編集する。
extends "editor_tool.gd"

var rect := Rect2i()
var selection_visible := true
const TERRAIN_CHOICES := ["四角（ドラッグ）","つながる同じ地形","地図全体の同じ地形"]
const Groups := preload("res://scripts/object_groups.gd")
var terrain_choice := 0
var _previous_rect := Rect2i()
var anchor := Vector2i.ZERO
var dragging := false
var moving := false
var pasting := false
# 既存の選択道具からもエディターで共有している写しを参照する。
var clip_size: Vector2i:
	get: return editor.clipboard.size
var tiles: Dictionary:
	get: return editor.clipboard.tiles
var objects: Array:
	get: return editor.clipboard.objects
const LAYER_NAMES := ["地形", "高さ", "岸の形", "物"]
const MIX_KEYS := ["replace", "add", "max", "min"]
var mix := "replace"
var offset_label: Label
var flat_height := -1  # 範囲選択や数値入力がまだ無ければ、高さ道具の値を使う。
var layers := [true,true,true,true]
var shift_height := false
var offset := 0
var flat: SpinBox
var summary: Label

# 選択道具の操作案内。
func _init() -> void:
	title = "範囲を選ぶ"
	key = KEY_C
	hint = "左ドラッグ 選択　Ctrl+C コピー　Ctrl+X 切り取り　Ctrl+V 貼付　R 回転・H 左右・V 上下　Delete 物を消す"

# 地図を替えたときに選択を解除する。
func reset_selection() -> void:
	rect = Rect2i()
	dragging = false
	moving = false
	pasting = false

# 道具を離れたら貼付を終了する。
func deactivate() -> void:
	dragging = false
	moving = false
	pasting = false

# 範囲を直接指定する。
func uses_brush() -> bool:
	return false

# 通常のブラシを呼ばない。
func uses_shape() -> bool:
	return true

# 貼り付けか範囲選択を開始する。
func begin_stroke(c: Vector2i) -> void:
	if moving:
		_move_to(c)
	elif editor.mode == "terrain" and terrain_choice != 0:
		editor.selection_ui.apply_range(editor,c,terrain_choice==1)
	else:
		_previous_rect = rect
		anchor = c
		drag_to(c)
		dragging = true

# 選択の終点を追う。
func process(_delta: float) -> void:
	if dragging and editor.mode != "terrain" and editor.map.in_bounds(editor._hover):
		drag_to(editor._hover)


# 始点と終点は余白を含む座標のまま、コピーや平均高度に使う矩形を地図内に切り取る。
func drag_to(cell: Vector2i) -> void:
	var shape := Rect2i(anchor.min(cell),(cell-anchor).abs()+Vector2i.ONE)
	rect = shape.intersection(Rect2i(0,0,editor.map.width,editor.map.height))

# 選択が決まったら平均の高さを示す。
func end_stroke() -> void:
	if dragging:
		process(0)
		dragging = false
		var total := 0
		var heights: PackedInt32Array = editor.map.heights
		var width: int = editor.map.width
		for y in range(rect.position.y, rect.end.y):
			for i in range(y*width+rect.position.x,y*width+rect.end.x):
				total += heights[i]
		if rect.has_area():
			flat_height = roundi(float(total) / rect.get_area())
			if is_instance_valid(flat): flat.set_value_no_signal(flat_height)
		if editor.mode == "terrain":
			var next = preload("selection_shape.gd").raster(Vector2i(editor.map.width,editor.map.height),rect,false,0,false)
			rect = _previous_rect
			editor.apply_selection(next,"四角で選ぶ")


# 選択範囲の端と寸法を示す。
func status_text() -> String:
	if pasting: return "貼り付け　高さのずらし %+d　クリックで確定・Escで取消" % _active_offset()
	if moving: return "移動先の範囲の左上マスをクリック　Escで取消"
	if not rect.has_area(): return ""
	return "選択 %s〜%s　%d×%d マス" % [rect.position,rect.end-Vector2i.ONE,rect.size.x,rect.size.y]

# コピーした寸法と物の数を表示。
func _summary() -> String:
	return "クリップボード：%d×%d マス・物 %d 個" % [clip_size.x,clip_size.y,objects.size()]

# 貼り付ける要素と高さの指定。
func build_options(box: VBoxContainer) -> void:
	if editor.mode == "terrain":
		box.add_child(editor.make_label("選び方"))
		var method := OptionButton.new()
		method.name = "TerrainSelectionMethod"
		for label in TERRAIN_CHOICES: method.add_item(label)
		method.select(terrain_choice)
		box.add_child(method)
		var filters:=VBoxContainer.new()
		box.add_child(filters)
		filters.visible=terrain_choice!=0
		if terrain_choice!=0:
			editor.selection_ui.build_range_options(editor,editor._height_ui,filters,"fuzzy" if terrain_choice==1 else "by_color")
		method.item_selected.connect(func(i:int):
			terrain_choice=i
			for child in filters.get_children():filters.remove_child(child);child.queue_free()
			filters.visible=i!=0
			if i!=0:
				editor.selection_ui.criterion="terrain"
				editor.selection_ui.build_range_options(editor,editor._height_ui,filters,"fuzzy" if i==1 else "by_color")
				editor.selection_ui.refresh_range())
		box.add_child(editor._button("選択を解除",func(): editor.apply_selection(EditorSelectionMask.new(Vector2i(editor.map.width,editor.map.height)),"選択を解除")))
	box.add_child(editor._button("選んだ範囲をまとめて移動",_start_move))
	summary = editor.make_label(_summary())
	box.add_child(summary)
	if not pasting:
		_add_layer_checks(box)
		var choice := OptionButton.new()
		choice.add_item("そのまま（コピーした高さ）")
		choice.add_item("ずらす（そのまま＋数値）")
		choice.select(int(shift_height))
		choice.item_selected.connect(func(i: int): shift_height = i == 1)
		box.add_child(choice)
		var spin: SpinBox = editor._spin(-255,255,offset)
		spin.value_changed.connect(func(v: float): offset = int(v))
		box.add_child(spin)
	flat = editor._spin(0, 255, maxi(0, flat_height))
	flat.value_changed.connect(func(v: float): flat_height = int(v))
	box.add_child(flat)
	box.add_child(editor._button("選んだ範囲を平らに（高さ N）",_flatten))

# 平坦化を一件の履歴にまとめる。
func _flatten() -> void:
	editor.begin_edit()
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			editor.set_cell(Vector2i(x,y),"",int(flat.value),-1)
	editor.end_edit()

# 右の設定と貼り付け中の上の帯で同じ対象を切り替える。
func _add_layer_checks(box: Container) -> void:
	for i in layers.size():
		var check := CheckBox.new()
		check.text = LAYER_NAMES[i]
		check.button_pressed = layers[i]
		check.focus_mode = Control.FOCUS_NONE
		check.toggled.connect(func(on: bool): layers[i] = on)
		box.add_child(check)


# 貼り付け中に使う対象・高さの混ぜ方と、ホイールによる補正を示す。
func build_paste_quick(bar: Container) -> void:
	_add_layer_checks(bar)
	var choice := OptionButton.new()
	for caption in ["置き換え", "足す", "高い方", "低い方"]:
		choice.add_item(caption)
	choice.select(MIX_KEYS.find(mix))
	choice.item_selected.connect(func(i: int): mix = MIX_KEYS[i])
	bar.add_child(choice)
	offset_label = editor.make_label("ずらし %+d" % _active_offset())
	bar.add_child(offset_label)


# 選んだ補正方法で実際に加える高さを返す。
func _active_offset() -> int:
	return offset if shift_height else 0


# ホイールを回した瞬間に補正を有効にして表示にも反映する。
func set_offset(value: int) -> void:
	offset = clampi(value, -255, 255)
	shift_height = true
	if is_instance_valid(offset_label):
		offset_label.text = "ずらし %+d" % offset


# 地図タブや道具にかかわらず共通の貼り付け操作へ出入りする。
func set_pasting(on: bool) -> void:
	if pasting == on: return
	pasting = on
	moving = false
	if on and not shift_height: offset = 0
	editor._build_tool_options()


# 対象の占有マスすべてが範囲内で、かつ書き換えられることを確認する。
func _editable(cells: Array[Vector2i], area: Rect2i) -> bool:
	for cell in cells:
		if not area.has_point(cell) or editor.selection_weight(cell) < 0.5 or (editor.mask_enabled and editor.is_masked(cell)):
			return false
	return not cells.is_empty()


# Delete は基準マスで選ぶ。切り取りは占有マスがすべて範囲に入り、守られていない物を選ぶ。
func _erase(r: Rect2i, cutting := false) -> void:
	var area := r.intersection(Rect2i(0, 0, editor.map.width, editor.map.height))
	var changed: Array[Vector2i] = []
	for i in range(editor.map.objects.size() - 1, -1, -1):
		var ob: Dictionary = editor.map.objects[i]
		var cells: Array[Vector2i] = editor.map.object_cells(ob)
		if not area.has_point(Vector2i(ob.x, ob.y)): continue
		if cells.any(func(c: Vector2i) -> bool: return editor.selection_weight(c) < 0.5): continue
		if not cutting or _editable(cells, area):
			changed.append_array(cells)
			editor.map.objects.remove_at(i)
	if not changed.is_empty():
		editor._after_objects(changed)


# 範囲の写しと右側の寸法表示を更新する。
func _copy() -> void:
	editor.clipboard.copy(editor.map, rect, editor.edit_selection() if editor.selection_mask.active else null)
	_refresh_summary()


# ほかの道具を使っているときは、右側に寸法表示がなくても写せる。
func _refresh_summary() -> void:
	if is_instance_valid(summary):
		summary.text = _summary()


# 写してから地面を埋め、物を取り除くまでを一件にまとめる。
func _cut() -> void:
	var height: int = editor.clipboard.min_height
	var terrain := ""
	if flat_height >= 0:
		height = flat_height
	elif editor._tool_numbers.has("tool_height"):
		height = editor.tools[editor._tool_numbers.tool_height]._flat_h
	if editor._tool_numbers.has("tool_terrain"):
		terrain = editor.tools[editor._tool_numbers.tool_terrain].current
	editor.begin_edit()
	for p in tiles:
		editor.set_cell(rect.position + p, terrain, height, -1)
	_erase(rect, true)
	editor.end_edit("切り取り")


# 地面を混ぜた後に補正を加え、地図が持てる高さに収める。
func _mixed_height(target: int, source: int, method: String, adjustment: int) -> int:
	var h := source
	match method:
		"add": h = target + source - int(editor.clipboard.min_height)
		"max": h = maxi(target, source)
		"min": h = mini(target, source)
	return clampi(h + adjustment, 0, 255)


# どのマスの積み重なりが本当に変わったか、順序も含めて比較する。
func _remember_object(stacks: Dictionary, cells: Array[Vector2i], ob: Dictionary) -> void:
	var value := ob.duplicate()
	value.erase("base")
	value.erase("def")
	for cell in cells:
		if not stacks.has(cell): stacks[cell] = []
		stacks[cell].append(value)


# 元の並び順で写した物を置き、範囲の外へまたがる物や守られた物は残す。
func _paste_objects(at: Vector2i, area: Rect2i, changed: Dictionary) -> void:
	var keep: Array = []
	var occupied := {}
	var before := {}
	var after := {}
	for ob in editor.map.objects:
		var cells: Array[Vector2i] = editor.map.object_cells(ob)
		if area.has_point(Vector2i(ob.x, ob.y)) and _editable(cells, area) and cells.all(func(c: Vector2i) -> bool: return tiles.has(c - at)):
			_remember_object(before, cells, ob)
		else:
			keep.append(ob)
			for c in cells: occupied[c] = true
	var skipped := 0
	var repeated := {}
	var pasted: Array = []
	var map_bounds := Rect2i(0, 0, editor.map.width, editor.map.height)
	for item in objects:
		if not editor.map.object_defs.has(item.id):
			skipped += 1
			continue
		var origin: Vector2i = at + item.pos
		var ob: Dictionary = item.duplicate()
		ob.erase("pos")
		ob.erase("directional")
		ob.erase("footprint")
		ob.erase("footprint_offset")
		ob.x = origin.x
		ob.y = origin.y
		ob.def = editor.map.object_defs[ob.id]
		ob.base = 0
		var cells: Array[Vector2i] = editor.map.object_cells(ob)
		var key_at_height := [origin, ob.id, editor.map.object_height(ob)]
		var overlaps := cells.any(func(c: Vector2i) -> bool: return occupied.has(c))
		# 長方形の素材は回しても元の形なので、足跡は貼る範囲で切らず地図の端で判定する。
		if not map_bounds.has_point(origin) or not _editable(cells, map_bounds) or overlaps or repeated.has(key_at_height):
			skipped += 1
			continue
		keep.append(ob)
		pasted.append(ob)
		repeated[key_at_height] = true
		if not editor.map.obj_props(ob).get("walkable", false):
			for c in cells: occupied[c] = true
		_remember_object(after, cells, ob)
	if skipped > 0: editor._message("置けずに飛ばした物：%d 個" % skipped)
	var affected: Array[Vector2i] = []
	var sites := before.duplicate()
	sites.merge(after)
	for c in sites:
		if before.get(c, []) != after.get(c, []):
			affected.append(c)
			changed[editor.map.idx(c)] = true
	if not affected.is_empty():
		editor.map.objects.assign(keep)
		Groups.renew(editor.map.objects, pasted)   # 写した一組は新しい一組にする
		editor._after_objects(affected)


# 指定を省いた層は画面の設定を使い、地面と物の変更を一件だけ記録する。
func paste_at(at: Vector2i, options: Dictionary) -> int:
	var area := Rect2i(at, clip_size).intersection(Rect2i(0, 0, editor.map.width, editor.map.height))
	if not area.has_area(): return 0
	var use_terrain: bool = options.get("terrain", layers[0])
	var use_height: bool = options.get("height", layers[1])
	var use_edge: bool = options.get("edge", layers[2])
	var method: String = options.get("mix", mix)
	var adjustment: int = options.get("offset", _active_offset())
	editor.begin_edit()
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var c := Vector2i(x, y)
			if not tiles.has(c - at): continue
			var tile: Array = tiles[c - at]
			var height := _mixed_height(editor.map.h_at(c), tile[1], method, adjustment) if use_height else -1
			# 共通の写しはそのまま持ち、貼る世界で改名されたIDだけを読み替える。
			var terrain_id: String = editor.map.terrain_aliases.get(tile[0],tile[0]) if use_terrain else ""
			editor.set_cell(c, terrain_id, height, tile[2] if use_edge else -1)
	var changed: Dictionary = editor._stroke.duplicate()
	if options.get("objects", layers[3]):
		_paste_objects(at, area, changed)
	editor.end_edit("貼り付け")
	return changed.size()


# メニューとキーに共通の、選んだ範囲の切り取り・コピー・貼り付け。
func clipboard_action(action: String) -> void:
	if editor._painting: return
	if action == "paste":
		if not tiles.is_empty(): set_pasting(true)
	elif rect.has_area():
		set_pasting(false)
		_copy()
		if action == "cut": _cut()


# 全道具で共通のコピー・切り取り・貼り付けと下見の操作。
func handle_clip_key(event: InputEventKey) -> bool:
	if editor._painting: return false
	var k := event.keycode
	if event.ctrl_pressed:
		match k:
			KEY_C: clipboard_action("copy")
			KEY_X: clipboard_action("cut")
			KEY_V: clipboard_action("paste")
			_: return false
		return true
	if not pasting: return false
	match k:
		KEY_ESCAPE: set_pasting(false)
		KEY_R: editor.clipboard = editor.clipboard.rotated(1)
		KEY_H, KEY_F: editor.clipboard = editor.clipboard.flipped(true, false)
		KEY_V: editor.clipboard = editor.clipboard.flipped(false, true)
		_: return false
	_refresh_summary()
	return true


# 移動をやめるキーと、範囲の物を消すキー。
func handle_key(event: InputEventKey) -> bool:
	if editor._painting: return false
	if moving:
		if event.keycode == KEY_ESCAPE: moving = false
		return event.keycode == KEY_ESCAPE or event.ctrl_pressed
	if event.ctrl_pressed: return false
	match event.keycode:
		KEY_ESCAPE: reset_selection()
		KEY_DELETE:
			editor.begin_edit()
			_erase(rect)
			editor.end_edit()
		_: return false
	return true


# 右クリックで移動・貼り付けを終了する。
func pick(_c: Vector2i) -> void:
	moving = false
	set_pasting(false)


# 範囲を選ぶ・移動する間は、元と行き先を描き分ける。
func draw_preview(node: Node2D) -> void:
	if rect.has_area() and not editor.selection_mask.active and selection_visible:
		editor.draw_ground_rect(node,rect,Color(0.4,0.8,1),Color(0.4,0.8,1,0.12))
	if moving and editor.map.in_bounds(editor._hover):
		var destination := Rect2i(editor._hover, rect.size)
		var bounds := Rect2i(0,0,editor.map.width,editor.map.height)
		var color := Color.GOLD if bounds.encloses(destination) else Color.SALMON
		editor.draw_ground_rect(node,destination.intersection(bounds),color,Color(color,0.17))


# 下見の間は地図内の半透明の枠と、範囲内の物・高さの補正を描く。
func draw_paste_preview(node: Node2D,surface=null) -> void:
	if surface==null:surface=editor
	if not editor.map.in_bounds(editor._hover): return
	var bounds := Rect2i(0, 0, editor.map.width, editor.map.height)
	var area := Rect2i(editor._hover, clip_size).intersection(bounds)
	if not area.has_area(): return
	editor.draw_ground_rect(node, area, Color.YELLOW, Color(Color.YELLOW, 0.17),surface)
	if layers[3]:
		for ob in objects:
			var c: Vector2i = editor._hover + ob.pos
			if area.has_point(c):
				node.draw_rect(Rect2(surface._g(c.x + 0.5, c.y + 0.5) - Vector2(2, 2), Vector2(4, 4)), Color.YELLOW)
	var point:Vector2=surface._g(area.position.x,area.position.y)+Vector2(4,-6)
	var text:="高さ %+d" % _active_offset()
	if surface==editor:editor._label(node,point,text,Color.YELLOW)
	else:node.draw_string(ThemeDB.fallback_font,point,text,HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color.YELLOW)


# 移動は地形・高さ・岸・物を一組として扱う。コピーとは独立させる。
func _start_move() -> void:
	if not rect.has_area():
		editor._message("移動したい範囲を先にドラッグしてください。")
		return
	set_pasting(false)
	moving = true


# 移動先の地面は空いた元位置へ返す。重なる移動でも読み出しは全て先に済ませる。
func _move_to(at: Vector2i) -> void:
	var dest := Rect2i(at,rect.size)
	var delta := at-rect.position
	if delta == Vector2i.ZERO:
		moving = false
		return
	if not Rect2i(0,0,editor.map.width,editor.map.height).encloses(dest):
		editor._message("移動先が地図の外です。")
		return
	var moved_objects := {}
	var affected: Array[Vector2i] = []
	for k in editor.map.objects.size():
		var ob: Dictionary = editor.map.objects[k]
		var cells: Array[Vector2i] = editor.map.object_cells(ob)
		var selected := false
		var outside := false
		var occupied := false
		for c in cells:
			if rect.has_point(c): selected = true
			else: outside = true
			if dest.has_point(c): occupied = true
		if selected and outside:
			editor._message("範囲の縁にかかった物があります。物全体を囲んでください。")
			return
		if not selected and occupied:
			editor._message("移動先に別の物があります。")
			return
		if selected:
			var new_ob := ob.duplicate()
			new_ob.x += delta.x
			new_ob.y += delta.y
			moved_objects[k] = new_ob
			affected.append_array(cells)
			affected.append_array(editor.map.object_cells(new_ob))
	var writes := {}
	for y in range(rect.position.y,rect.end.y):
		for x in range(rect.position.x,rect.end.x):
			var c := Vector2i(x,y)
			writes[c+delta] = _ground(c)
			if not dest.has_point(c):
				var displaced := c+delta
				while rect.has_point(displaced): displaced += delta
				writes[c] = _ground(displaced)
	for c in writes:
		var ground: Array = writes[c]
		editor.set_cell(c,ground[0],ground[1],ground[2])
	for k in moved_objects: editor.map.objects[k] = moved_objects[k]
	if not affected.is_empty(): editor._after_objects(affected)
	rect = dest
	moving = false
	editor._message("地面と物を移動しました。移動先の地面は元の空き地に戻しました。")


func _ground(c: Vector2i) -> Array:
	var i: int = editor.map.idx(c)
	return [editor.map.terrain[i],editor.map.heights[i],editor.map.edge[i]]
