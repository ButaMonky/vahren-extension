# 地面の四角い範囲を選び、マスと物をまとめて編集する。
extends "editor_tool.gd"

var rect := Rect2i()
var anchor := Vector2i.ZERO
var dragging := false
var moving := false
var pasting := false
var clip_size := Vector2i.ZERO
var tiles := {}
var objects: Array = []
var layers := [true,true,true,true]
var shift_height := false
var offset := 0
var flat: SpinBox
var summary: Label

# 選択道具の操作案内。
func _init() -> void:
	title = "範囲を選ぶ"
	key = KEY_C
	hint = "左ドラッグ 選択　Ctrl+C コピー　Ctrl+X 切り取り　Ctrl+V 貼付　R 回転・F 左右・V 上下　Delete 物を消す"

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
	elif pasting:
		_paste(c)
	else:
		anchor = c
		rect = Rect2i(c,Vector2i.ONE)
		dragging = true

# 選択の終点を追う。
func process(_delta: float) -> void:
	if dragging and editor.map.in_bounds(editor._hover):
		rect = Rect2i(anchor.min(editor._hover), anchor.max(editor._hover)-anchor.min(editor._hover)+Vector2i.ONE)

# 選択が決まったら平均の高さを示す。
func end_stroke() -> void:
	if dragging:
		process(0)
		dragging = false
		var total := 0
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				total += editor.map.h_at(Vector2i(x,y))
		if is_instance_valid(flat):
			flat.value = roundi(float(total)/rect.get_area())

# 選択範囲の端と寸法を示す。
func status_text() -> String:
	if moving: return "移動先の範囲の左上マスをクリック　Escで取消"
	if not rect.has_area(): return ""
	return "選択 %s〜%s　%d×%d マス" % [rect.position,rect.end-Vector2i.ONE,rect.size.x,rect.size.y]

# コピーした寸法と物の数を表示。
func _summary() -> String:
	return "クリップボード：%d×%d マス・物 %d 個" % [clip_size.x,clip_size.y,objects.size()]

# 貼り付ける要素と高さの指定。
func build_options(box: VBoxContainer) -> void:
	box.add_child(editor._button("選んだ範囲をまとめて移動",_start_move))
	summary = editor.make_label(_summary())
	box.add_child(summary)
	for i in layers.size():
		var check := CheckBox.new()
		check.text = ["地形","高さ","岸","物"][i]
		check.button_pressed = layers[i]
		check.toggled.connect(func(on: bool): layers[i] = on)
		box.add_child(check)
	var choice := OptionButton.new()
	choice.add_item("そのまま（コピーした高さ）")
	choice.add_item("ずらす（そのまま＋数値）")
	choice.select(int(shift_height))
	choice.item_selected.connect(func(i: int): shift_height = i == 1)
	box.add_child(choice)
	var spin: SpinBox = editor._spin(-255,255,offset)
	spin.value_changed.connect(func(v: float): offset = int(v))
	box.add_child(spin)
	flat = editor._spin(0,255,0)
	box.add_child(flat)
	box.add_child(editor._button("選んだ範囲を平らに（高さ N）",_flatten))

# 平坦化を一件の履歴にまとめる。
func _flatten() -> void:
	editor.begin_edit()
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			editor.set_cell(Vector2i(x,y),"",int(flat.value),-1)
	editor.end_edit()

# 基準マスが範囲内の物だけを取り除く。
func _erase(r: Rect2i) -> void:
	var changed: Array[Vector2i] = []
	for i in range(editor.map.objects.size()-1,-1,-1):
		var ob: Dictionary = editor.map.objects[i]
		if r.has_point(Vector2i(ob.x,ob.y)):
			changed.append_array(editor.map.object_cells(ob))
			editor.map.objects.remove_at(i)
	if not changed.is_empty():
		editor._after_objects(changed)

# 選択をエディター内のクリップボードに写す。
func _copy() -> void:
	clip_size = rect.size
	tiles.clear()
	objects.clear()
	for y in rect.size.y:
		for x in rect.size.x:
			var p := Vector2i(x,y)
			var i: int = editor.map.idx(rect.position+p)
			tiles[p] = [editor.map.terrain[i],editor.map.heights[i],editor.map.edge[i]]
	for ob in editor.map.objects:
		var pos := Vector2i(ob.x, ob.y)
		if rect.has_point(pos):
			var item: Dictionary = ob.duplicate()
			item.erase("def")
			item.erase("base")
			item.pos = pos-rect.position
			objects.append(item)
	summary.text = _summary()

# ストロークの記録に含めて、選択した層を書き込む。
func _paste(at: Vector2i) -> void:
	for p in tiles:
		var cell: Array = tiles[p]
		editor.set_cell(at+p,cell[0] if layers[0] else "",clampi(cell[1]+(offset if shift_height else 0),0,255) if layers[1] else -1,cell[2] if layers[2] else -1)
	if layers[3]:
		_erase(Rect2i(at,clip_size))
		var skipped := 0
		for ob in objects:
			if not editor.map.object_defs.has(ob.id) or not editor.place_object(ob.id,at+ob.pos,ob.h,ob.dir):
				skipped += 1
				continue
			var placed: Dictionary = editor.map.objects.back()
			for field in ["dx","dy","team"]:
				if ob.has(field): placed[field] = ob[field]
		editor._message("置けずに飛ばした物：%d 個" % skipped)

# 一つの相対座標を回転・反転する。
func _position(p: Vector2i, k: int) -> Vector2i:
	match k:
		KEY_R: return Vector2i(clip_size.y-1-p.y,p.x)
		KEY_F: return Vector2i(clip_size.x-1-p.x,p.y)
	return Vector2i(p.x,clip_size.y-1-p.y)

# マス、物の基準位置と向きを同時に変換する。
func _transform(k: int) -> void:
	var moved := {}
	for p in tiles:
		moved[_position(p,k)] = tiles[p]
	tiles = moved
	for ob in objects:
		ob.pos = _position(ob.pos,k)
		if k == KEY_R: ob.dir = (ob.dir+1)%4
		elif k == KEY_F: ob.dir = posmod(2-ob.dir,4)
		else: ob.dir = posmod(-ob.dir,4)
	if k == KEY_R: clip_size = Vector2i(clip_size.y,clip_size.x)
	summary.text = _summary()

# 選択・貼り付けのキーボード操作。
func handle_key(event: InputEventKey) -> bool:
	var k := event.keycode
	if editor._painting: return false
	if moving:
		if k == KEY_ESCAPE: moving = false
		return k == KEY_ESCAPE or event.ctrl_pressed
	if event.ctrl_pressed and k == KEY_V:
		pasting = not tiles.is_empty()
		if not pasting: editor._message("コピーしたものがありません")
	elif event.ctrl_pressed and k in [KEY_C,KEY_X]:
		if rect.has_area():
			_copy()
			if k == KEY_X:
				editor.begin_edit()
				_erase(rect)
				editor.end_edit()
	elif event.ctrl_pressed: return false
	elif k == KEY_ESCAPE:
		if pasting: pasting = false
		else: reset_selection()
	elif k == KEY_DELETE:
		editor.begin_edit()
		_erase(rect)
		editor.end_edit()
	elif pasting and k in [KEY_R,KEY_F,KEY_V]: _transform(k)
	else: return false
	return true

# 右クリックで貼り付けを終了。
func pick(_c: Vector2i) -> void:
	moving = false
	pasting = false

# 選択枠と貼り付け先の印を描く。
func draw_preview(node: Node2D) -> void:
	if rect.has_area():
		editor.draw_ground_rect(node,rect,Color(0.4,0.8,1),Color(0.4,0.8,1,0.12))
	if moving and editor.map.in_bounds(editor._hover):
		var destination := Rect2i(editor._hover, rect.size)
		var bounds := Rect2i(0,0,editor.map.width,editor.map.height)
		var color := Color.GOLD if bounds.encloses(destination) else Color.SALMON
		editor.draw_ground_rect(node,destination.intersection(bounds),color,Color(color,0.17))
	if pasting and editor.map.in_bounds(editor._hover):
		var bounds := Rect2i(0,0,editor.map.width,editor.map.height)
		editor.draw_ground_rect(node,Rect2i(editor._hover,clip_size).intersection(bounds),Color.YELLOW,Color(Color.YELLOW,0.12))
		if layers[3]:
			for ob in objects:
				var c: Vector2i = editor._hover + ob.pos
				if bounds.has_point(c):
					node.draw_rect(Rect2(editor._g(c.x+0.5,c.y+0.5)-Vector2(2,2),Vector2(4,4)),Color.YELLOW)

# 移動は地形・高さ・岸・物を一組として扱う。コピーとは独立させる。
func _start_move() -> void:
	if not rect.has_area():
		editor._message("移動したい範囲を先にドラッグしてください。")
		return
	pasting = false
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
