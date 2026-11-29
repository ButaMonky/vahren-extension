# レイヤーの設定と描画順を表示する。画面の上の行ほど後から重ねる。
# 見本は真上から見る。ノイズは有効な範囲を拡大し、市松模様で影響度を表す。
extends VBoxContainer

const Catalog := preload("height_workbench_catalog.gd")
var thumb_size: int:
	get: return ed._height_ui.settings.thumb_size
var ed
var stack
var mode_picker := OptionButton.new()
var opacity := preload("number_slider.gd").new()
var contents := CheckButton.new()
var position_lock := CheckButton.new()
var color_picker := OptionButton.new()
var tree := Tree.new()
var up: Button
var down: Button
var remove: Button
var _eye: ImageTexture
var _hidden_eye: ImageTexture
var _rows: Array[TreeItem] = []
var _syncing := false
var _dirty := true


# タブの上に設定、中央に一覧、下に操作ボタンを置く。
func setup(editor) -> void:
	ed = editor
	add_theme_constant_override("separation", 2)
	mode_picker.name = "LayerMode"
	for title: String in Catalog.PAINT_MODES: mode_picker.add_item(title)
	_row( "モード", mode_picker)
	mode_picker.item_selected.connect(func(i: int) -> void: _set_property("mode", Catalog.MODE_IDS[i]))
	opacity.name = "LayerOpacity"
	opacity.step = 0.1
	opacity.max_value = 100
	opacity.suffix = "%"
	_row( "不透明度", opacity)
	opacity.value_changed.connect(func(v: float) -> void: _set_property("opacity", v / 100.0))
	var locks := HBoxContainer.new()
	_row( "鍵", locks)
	for toggle in [contents, position_lock]: locks.add_child(toggle)
	contents.name = "LayerContentLock"
	contents.text = "中身"
	contents.toggled.connect(func(on: bool) -> void: _set_property("lock_content", on))
	position_lock.name = "LayerPositionLock"
	position_lock.text = "位置"
	position_lock.toggled.connect(func(on: bool) -> void: _set_property("lock_position", on))
	color_picker.name = "LayerThumbnailView"
	for title in ["高さ", "地形"]: color_picker.add_item(title)
	_row( "見本", color_picker)
	color_picker.item_selected.connect(func(_i: int) -> void: _refresh())
	_eye = _eye_icon(false)
	_hidden_eye = _eye_icon(true)
	tree.name = "LayerList"
	tree.hide_root = true
	tree.hide_folding = true
	tree.select_mode = Tree.SELECT_ROW
	tree.allow_search = false
	tree.custom_minimum_size.y = 160
	tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tree.columns = 3
	tree.set_column_expand(2,false)
	tree.set_column_custom_minimum_width(2,40)
	tree.set_column_expand(0, false)
	tree.set_column_custom_minimum_width(0, 32)
	tree.set_column_expand(1, true)
	add_child(tree)
	tree.item_selected.connect(_select)
	tree.item_activated.connect(_start_name_edit)
	tree.gui_input.connect(_name_input)
	var context := PopupMenu.new()
	tree.add_child(context)
	for title in ed.layer_ops.MENU: context.add_item(title)
	context.about_to_popup.connect(ed.layer_ops.SizeTools.refresh_menu.bind(ed,context))
	var submenu:=PopupMenu.new()
	for px in ed._height_ui.settings.THUMB_SIZES: submenu.add_item("%d px"%px,px)
	context.add_submenu_node_item("レイヤーの絵の大きさ",submenu)
	submenu.id_pressed.connect(ed._height_ui.settings.set_thumb_size)
	ed._height_ui.settings.thumb_changed.connect(_refresh)
	context.index_pressed.connect(func(i: int): if i<ed.layer_ops.MENU.size(): ed.layer_ops.command(ed,ed.layer_ops.MENU[i]))
	tree.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			var row := tree.get_item_at_position(event.position)
			if row: stack.select(ed,row.get_metadata(1))
			context.position = DisplayServer.mouse_get_position()
			context.popup())
	tree.button_clicked.connect(_eye_clicked)
	tree.set_drag_forwarding(_drag, _can_drop, _drop)
	var buttons := HBoxContainer.new()
	add_child(buttons)
	_button(buttons, "LayerNew", "＋", "新しいレイヤー").pressed.connect(func() -> void: ed.layer_ops.creation_dialog(ed))
	up = _button(buttons, "LayerUp", "↑", "上へ")
	up.pressed.connect(func() -> void: stack.reorder(ed, stack.selected, stack.selected + 1))
	down = _button(buttons, "LayerDown", "↓", "下へ")
	down.pressed.connect(func() -> void: stack.reorder(ed, stack.selected, stack.selected - 1))
	_button(buttons, "LayerDuplicate", "⧉", "レイヤーを複製").pressed.connect(func(): ed.layer_ops.command(ed,"レイヤーの複製"))
	remove = _button(buttons, "LayerRemove", "×", "レイヤーを削除")
	remove.pressed.connect(func() -> void: stack.remove(ed, stack.selected))
	_button(buttons,"LayerMask","◐","レイヤーマスク").pressed.connect(func(): ed.layer_ops.command(ed,"レイヤーマスク"))
	visibility_changed.connect(_on_shown)
	bind_stack()


# 地図の切り替え時には前の地図の通知を外す。
func bind_stack() -> void:
	if stack != ed.layer_stack:
		if stack != null:
			stack.changed.disconnect(_refresh)
			stack.preview.disconnect(_refresh)
			stack.layer_preview.disconnect(_refresh_layer)
		stack = ed.layer_stack
		if stack != null:
			stack.changed.connect(_refresh)
			stack.preview.connect(_refresh)
			stack.layer_preview.connect(_refresh_layer)
	var sample := ed._height_ui.options.find_child("SampleMerged", true, false) as CheckBox
	if sample != null and stack != null: sample.set_pressed_no_signal(stack.sample_merged)
	_refresh()


# 折りたたんでいた間に変わった見本を戻す。
func _on_shown() -> void:
	if _dirty and is_visible_in_tree(): _refresh()


# 瞳と斜線の有無で、フォントに依存せず表示状態を伝える。
func _row(caption:String,field:Control) -> void:
	var line:=HBoxContainer.new()
	add_child(line)
	var label:=Label.new()
	label.text=caption
	label.custom_minimum_size.x=54
	line.add_child(label)
	field.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if field is OptionButton:field.fit_to_longest_item=false;field.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_child(field)

func _eye_icon(off: bool) -> ImageTexture:
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="20" height="18" viewBox="0 0 20 18"><g fill="none" stroke="#c2c9cd" stroke-width="1.5"><path d="M1 9 Q10 -3 19 9 Q10 21 1 9Z"/><circle cx="10" cy="9" r="2.5"/>'
	if off: svg += '<path d="M2 2L18 16" stroke="#687179" stroke-width="3"/>'
	var pic := Image.new()
	pic.load_svg_from_string(svg + "</g></svg>")
	return ImageTexture.create_from_image(pic)


# 操作名は幅が狭くてもヒントで読めるようにする。
func _button(parent: HBoxContainer, id: String, title: String, hint: String) -> Button:
	var button := Button.new()
	button.name = id
	button.text = title
	button.tooltip_text = hint
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(button)
	return button


# 設定欄を同期している間は処理や履歴を増やさない。
func _set_property(key: String, value: Variant) -> void:
	if not _syncing and stack != null: stack.set_property(ed, stack.selected, key, value)


# 同じ数の行は再利用し、選択直後のダブルクリックも受け取る。
func _refresh_layer(layer: Dictionary) -> void:
	var rect: Rect2i = stack.preview_rect
	if not is_visible_in_tree():
		_dirty = true
		return
	for i in _rows.size():
		if is_same(stack.layers[i],layer):
			if i == 0: stack.sync_background()
			_rows[i].set_icon(1,thumbnail(layer,_rows[i],rect))
			if layer.has("mask") and not rect.has_area(): _rows[i].set_icon(2,mask_thumbnail(layer))
			return

func _refresh() -> void:
	if not is_visible_in_tree() or stack == null or stack.layers.is_empty():
		_dirty = true
		return
	var redraw_icons:bool=_dirty or not stack.keep_thumbnails or stack.layers.size()!=_rows.size()
	_dirty = false
	if redraw_icons:stack.sync_background()
	_syncing = true
	var count: int = stack.layers.size()
	if count != _rows.size():
		_rows.clear()
		tree.clear()
		var base := tree.create_item()
		_rows.resize(count)
		for i in range(count - 1, -1, -1):
			var row := tree.create_item(base)
			row.set_metadata(1, i)
			row.set_selectable(0, false)
			row.set_editable(1, false)
			row.add_button(0, _eye, 0, i == 0, "表示を切り替え")
			_rows[i] = row
	for i in count:
		var layer: Dictionary = stack.layers[i]
		var row := _rows[i]
		row.set_button(0, 0, _eye if layer.visible else _hidden_eye)
		var parent: String=layer.get("parent","")
		var prefix: String=""
		var shown:=true
		var visited: Dictionary={}
		while parent!="" and not visited.has(parent):
			visited[parent]=true
			var index_of_group:int=stack.layers.find_custom(func(l): return l.get("group_id","")==parent)
			if index_of_group<0: break
			var owner_layer: Dictionary=stack.layers[index_of_group]
			shown=shown and bool(owner_layer.get("open",true))
			prefix+="　"
			parent=owner_layer.get("parent","")
		row.visible=shown
		if stack.groups.group_id(layer)!="": prefix+=("▾ " if layer.get("open",true) else "▸ ")
		row.set_text(1,prefix+layer.name)
		row.set_tooltip_text(1,layer.name+"\nノイズの有効範囲を拡大した見本" if layer.has("noise_recipe") else layer.name)
		row.set_custom_bg_color(1,Color(stack.groups.COLORS[int(layer.get("tag",0))]))
		row.set_custom_bg_color(2,Color("#4e9779") if is_same(stack.groups.editing,layer) else Color.TRANSPARENT)
		if redraw_icons:
			row.set_icon(1,thumbnail(layer,row))
			row.set_icon(2,mask_thumbnail(layer) if layer.has("mask") else null)
	var index: int = stack.selected
	var current: Dictionary = stack.layers[index]
	_rows[index].select(1)
	mode_picker.disabled = index == 0
	opacity.editable = index > 0
	position_lock.disabled = index == 0
	mode_picker.select(Catalog.MODE_IDS.find(current.mode))
	opacity.set_value_no_signal(float(current.opacity) * 100.0)
	contents.set_pressed_no_signal(current.lock_content)
	position_lock.set_pressed_no_signal(current.lock_position)
	up.disabled = index == 0 or index == count - 1
	down.disabled = index <= 1
	remove.disabled = index == 0
	_syncing = false


# 選択生成したノイズが縮小時に消えないよう、実際に高さを持つ範囲を求める。
func _noise_area(dims:Vector2i,weights:PackedFloat32Array) -> Rect2i:
	var whole:=Rect2i(Vector2i.ZERO,dims)
	if weights.is_empty() or (weights[0]>0 and weights[-1]>0):return whole
	var selection:=EditorSelectionMask.new()
	selection.dimensions=dims
	selection.values=weights
	selection.active=true
	var used:=selection.bounds()
	return used if used.has_area() else whole

# ノイズの非常に細長い地形には最低限の表示幅を持たせ、弱い起伏も読み取れるようにする。
func thumbnail(layer: Dictionary, row: TreeItem = null, dirty := Rect2i()) -> ImageTexture:
	var dims: Vector2i = layer.size
	var heights: PackedFloat32Array = layer.heights
	var influence: PackedFloat32Array = layer.influence
	var show_terrain := color_picker.selected == 1
	var noise:bool=layer.has("noise_recipe") and not show_terrain
	var area:=_noise_area(dims,influence) if noise else Rect2i(Vector2i.ZERO,dims)
	var factor:=float(thumb_size)/maxi(area.size.x,area.size.y)
	var minimum:=maxi(1,thumb_size/3) if noise else 1
	var pixels:=Vector2i((Vector2(area.size)*factor).round()).max(Vector2i(minimum,minimum))
	# 普通の筆は変更矩形に入る見本の画素だけを再計算する。ノイズの濃淡は全体の範囲で決まる。
	var patch: bool = row != null and dirty.has_area() and not noise and row.has_meta("thumbnail_image")
	var pic: Image = row.get_meta("thumbnail_image") if patch else Image.create_empty(thumb_size,thumb_size,false,Image.FORMAT_RGBA8)
	var margin := (Vector2i(thumb_size, thumb_size) - pixels) / 2
	var terrain: Array = layer.terrain
	var sample_x:=PackedInt32Array()
	var sample_y:=PackedInt32Array()
	for x in pixels.x:sample_x.append(area.position.x+floori((x+.5)*area.size.x/pixels.x))
	for y in pixels.y:sample_y.append((area.position.y+floori((y+.5)*area.size.y/pixels.y))*dims.x)
	var low_height:=255.0
	var high_height:=0.0
	if noise:
		for offset in sample_y:
			for column in sample_x:
				var i:=offset+column
				if influence.is_empty() or influence[i]>0:
					low_height=minf(low_height,heights[i]);high_height=maxf(high_height,heights[i])
	var start := Vector2i.ZERO
	var stop := pixels
	if patch:
		start = Vector2i(sample_x.bsearch(dirty.position.x),sample_y.bsearch(dirty.position.y*dims.x))
		stop = Vector2i(sample_x.bsearch(dirty.end.x),sample_y.bsearch(dirty.end.y*dims.x))
		if start.x >= stop.x or start.y >= stop.y: return row.get_icon(1)
	for y in range(start.y,stop.y):
		for x in range(start.x,stop.x):
			var i:=sample_y[y]+sample_x[x]
			var gray := clampf(heights[i] / 255.0, 0, 1)
			if noise and high_height>low_height:
				gray=lerpf(.10,.90,clampf(inverse_lerp(low_height,high_height,heights[i]),0,1))
			var color := Color(gray, gray, gray)
			if show_terrain and ed.data.terrains.has(terrain[i]):
				color = Color(String(ed.data.terrains[terrain[i]].get("color", "#808080")))
			var back := Color("#929292") if ((x / 6 + y / 6) % 2) == 0 else Color("#636363")
			if show_terrain: color=back if terrain[i]=="" else color
			elif not influence.is_empty(): color=back.lerp(color,influence[i])
			pic.set_pixel(x + margin.x, y + margin.y, color)
	if patch:
		var icon := row.get_icon(1) as ImageTexture
		icon.update(pic)
		return icon
	if row != null: row.set_meta("thumbnail_image",pic)
	return ImageTexture.create_from_image(pic)


# 選択・改名・目のボタンは、その行に結びついた実際のレイヤーへ反映する。
func mask_thumbnail(layer: Dictionary) -> ImageTexture:
	var size:=thumb_size
	var pic:=Image.create_empty(size,size,false,Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var v:float=layer.mask[int(y*layer.size.y/size)*layer.size.x+int(x*layer.size.x/size)]
			pic.set_pixel(x,y,Color(v,v,v))
	return ImageTexture.create_from_image(pic)

func _select() -> void:
	if not _syncing and tree.get_selected():
		stack.select(ed, tree.get_selected().get_metadata(1))


# ダブルクリックで名前欄にカーソルを移す。
func _name_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		var item:=tree.get_item_at_position(event.position)
		var col:=tree.get_column_at_position(event.position)
		if item:
			var k:int=item.get_metadata(1)
			var l:Dictionary=stack.layers[k]
			if col==2 and l.has("mask"):
				stack.select(ed,k)
				stack.groups.editing=l
				if event.shift_pressed: stack.groups.mask(ed,"無効化")
				ed._height_ui.refresh_paint_values()
				_refresh()
				tree.accept_event()
				return
			if col==1:
				stack.groups.editing={}
				stack.groups.showing=false
				if event.double_click and stack.groups.group_id(l)!="":
					stack.groups.change(ed,l,"open",not l.get("open",true),"グループの開閉")
					tree.accept_event()
					return
				ed._height_ui.refresh_paint_values()
				_refresh()
	if not event is InputEventMouseButton or not event.double_click or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT: return
	var row := tree.get_item_at_position(event.position)
	if row == null or tree.get_column_at_position(event.position) != 1: return
	_edit_name.call_deferred(row.get_metadata(1))
	tree.accept_event()

func _start_name_edit() -> void:
	var row := tree.get_selected()
	if row != null: _edit_name.call_deferred(row.get_metadata(1))

func _edit_name(index: int) -> void:
	if tree.get_node_or_null("LayerNameEdit") != null or index < 0 or index >= _rows.size(): return
	stack.select(ed,index)
	var row: TreeItem = _rows[index]
	var field := LineEdit.new()
	field.name = "LayerNameEdit"
	tree.add_child(field)
	var rect := tree.get_item_area_rect(row,1)
	field.position = rect.position
	field.size = rect.size
	field.text = row.get_text(1)
	field.select_all()
	field.grab_focus()
	field.text_submitted.connect(func(value: String):
		if not value.strip_edges().is_empty(): stack.set_property(ed,index,"name",value.strip_edges())
		field.queue_free())
	field.focus_exited.connect(field.queue_free)


func _eye_clicked(row: TreeItem, _col: int, _id: int, mouse_button: int) -> void:
	if mouse_button == MOUSE_BUTTON_LEFT:
		var i: int = row.get_metadata(1)
		stack.set_property(ed, i, "visible", not stack.layers[i].visible)


# ドラッグ元の地図も識別して別タブへの誤移動を防ぐ。
func _drag(point: Vector2) -> Variant:
	var row := tree.get_item_at_position(point)
	if row == null or int(row.get_metadata(1)) == 0: return null
	var label := Label.new()
	label.text = row.get_text(1)
	tree.set_drag_preview(label)
	return {"layer_stack": stack, "index": row.get_metadata(1)}


# 背景は常に一番下に置く。
func _can_drop(point: Vector2, payload: Variant) -> bool:
	var row := tree.get_item_at_position(point)
	return payload is Dictionary and payload.get("layer_stack") == stack and row != null and int(row.get_metadata(1)) > 0


# 落とした行の順番へ移す。
func _drop(point: Vector2, payload: Variant) -> void:
	if _can_drop(point, payload):
		var to:int=tree.get_item_at_position(point).get_metadata(1)
		if stack.groups.group_id(stack.layers[to])!="": stack.groups.enter(ed,payload.index,to)
		else: stack.reorder(ed,payload.index,to)
