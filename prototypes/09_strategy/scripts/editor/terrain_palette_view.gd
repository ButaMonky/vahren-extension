# 左の道具箱と「地形を作る」で、世界ごとの地形を絵で選ぶ。
# 組・順序・選択は世界のパレットに任せ、ドラッグと地形の検索をここで扱う。
extends VBoxContainer

const TILE_SIZE := Vector2(38, 30)
var wb
var model
var maker
var groups := OptionButton.new()
var group_menu := MenuButton.new()
var scroll := ScrollContainer.new()
var grid := GridContainer.new()
var catalog := VBoxContainer.new()
var category := OptionButton.new()
var search := LineEdit.new()
var terrain_list := ItemList.new()
var add_selected := Button.new()
var tile_menu := PopupMenu.new()
var group_dialog := ConfirmationDialog.new()
var group_name := LineEdit.new()
var delete_dialog := ConfirmationDialog.new()
var _add := Button.new()
var _tiles := {}
var _textures := {}
var _texture_world := ""
var _shown_id := ""
var _menu_id := ""
var _group_action := 0
var _resize_y := 0.0
var _resize_height := 0.0
var _resizing := false


# 二つの画面に同じパレット操作を用意する。
func setup(workbench, maker_page = null) -> void:
	wb = workbench
	maker = maker_page
	name = "TerrainPalette"
	add_theme_constant_override("separation", 2)
	var bar := HBoxContainer.new()
	add_child(bar)
	groups.name = "PaletteGroups"
	groups.fit_to_longest_item = false
	groups.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	groups.tooltip_text = "地形の組を切り替える"
	groups.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(groups)
	groups.item_selected.connect(func(i): model.choose_group(groups.get_item_text(i)))
	group_menu.name = "PaletteGroupMenu"
	group_menu.text = "⋯"
	group_menu.tooltip_text = "地形の組を管理"
	bar.add_child(group_menu)
	for label in ["新しい組…", "組を複製…", "組の名前を変更…", "組を削除…"]:
		group_menu.get_popup().add_item(label)
	group_menu.get_popup().id_pressed.connect(_group_command)
	scroll.name = "PaletteScroll"
	scroll.custom_minimum_size.y = rows_height(_remembered_rows()) if maker == null else 98
	# 設定がまだ読み込まれていなければ、読み込んだ後に覚えた高さへ合わせる。
	if maker == null and wb != null and wb.get("settings") != null and not wb.settings.is_node_ready():
		wb.settings.ready.connect(func(): scroll.custom_minimum_size.y = rows_height(_remembered_rows()), CONNECT_ONE_SHOT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	grid.name = "PaletteGrid"
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 3)
	scroll.add_child(grid)
	scroll.resized.connect(_columns)
	scroll.get_v_scroll_bar().visibility_changed.connect(_columns)
	_add.name = "PaletteAdd"
	_add.text = "＋"
	_add.custom_minimum_size = TILE_SIZE
	_add.tooltip_text = "一覧から地形を足す"
	_add.pressed.connect(_toggle_catalog)
	grid.add_child(_add)
	for target in [_add, grid, scroll]:
		target.set_drag_forwarding(Callable(), _can_drop, _drop.bind(""))
	var handle := HSeparator.new()
	handle.name = "PaletteResize"
	handle.custom_minimum_size.y = 11
	handle.mouse_filter = Control.MOUSE_FILTER_STOP
	handle.mouse_default_cursor_shape = Control.CURSOR_VSIZE
	handle.tooltip_text = "ドラッグでパレットの高さを変更（1段ずつ。次に開いても同じ高さ）"
	handle.gui_input.connect(_resize_input.bind(handle))
	add_child(handle)
	_build_catalog()
	tile_menu.name = "PaletteTileMenu"
	for label in ["パレットから外す", "左へ移動", "右へ移動", "「地形を作る」で開く"]:
		tile_menu.add_item(label)
	tile_menu.id_pressed.connect(_tile_command)
	add_child(tile_menu)
	group_dialog.name = "PaletteGroupDialog"
	group_dialog.add_child(group_name)
	group_name.name = "PaletteGroupName"
	group_name.placeholder_text = "組の名前"
	group_name.text_changed.connect(_check_name)
	group_dialog.register_text_enter(group_name)
	group_dialog.confirmed.connect(_save_group)
	add_child(group_dialog)
	delete_dialog.name = "PaletteDeleteGroup"
	delete_dialog.title = "組を削除"
	delete_dialog.ok_button_text = "削除"
	delete_dialog.confirmed.connect(func(): model.delete_group())
	add_child(delete_dialog)
	set_model(workbench.palette)


# 作成画面だけ別の世界を表示できる。以前の世界からの更新通知を外す。
func set_model(next_model) -> void:
	if model != next_model:
		if model != null: model.changed.disconnect(refresh)
		model = next_model
		model.changed.connect(refresh)
		_textures.clear()
	refresh()


# 地図では上書き済みの地形、作成画面では編集中の世界の定義を使う。
func _definitions() -> Dictionary:
	if maker != null: return maker._definitions
	return wb.editor.map.terrain_defs if wb.editor.map != null else wb.editor.data.terrains


# 対応するタイルが無い地形には、地図で使う色のひし形を描く。
func tile_texture(id: String) -> Texture2D:
	var record: Dictionary = _definitions().get(id, {})
	var color := Color.from_string(str(record.get("color", "#929292")), Color.GRAY)
	var tile_id := str(record.get("tile", ""))
	var tile: Image
	if maker != null:
		var layers: Dictionary = maker._tileset.get("terrain_layer", {})
		if tile_id.is_empty(): tile_id = str(layers.get(id, id))
		tile = maker._images.get(tile_id)
	else:
		var ts = wb.editor.tileset
		if ts != null:
			var index: int = ts.layer_ids.find(tile_id) if not tile_id.is_empty() else ts.terrain_layer.get(id, ts.layer_ids.find(id))
			if index >= 0 and index < ts.layer_tiles.size():
				tile = ts.layer_tiles[index][15]
	var key := str(tile.get_instance_id()) if tile != null else "#" + color.to_html()
	if _textures.has(id) and _textures[id].source == key:
		return _textures[id].texture
	var icon_image := tile
	if icon_image == null:
		icon_image = Image.create_empty(32, 16, false, Image.FORMAT_RGBA8)
		for y in 16:
			var margin := absi(2*y - 15)
			for x in range(margin, 32-margin):
				icon_image.set_pixel(x, y, color)
	var texture := ImageTexture.create_from_image(icon_image)
	_textures[id] = {"source": key, "texture": texture}
	return texture


# 絵だけのボタンは、黄色い枠を選択中・マウスを重ねた状態の両方に保つ。
func _tile_button(id: String, radio: ButtonGroup) -> Button:
	var button := Button.new()
	button.name = "PaletteTile_" + id
	button.set_meta("terrain_id", id)
	button.custom_minimum_size = TILE_SIZE
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	button.toggle_mode = true
	button.button_group = radio
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.set_border_width_all(1)
	focus.border_color = Color("#b6c6d4")
	focus.set_expand_margin_all(-3)
	button.add_theme_stylebox_override("focus", focus)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#48545d") if state.begins_with("hover") else Color("#2a3139")
		style.set_corner_radius_all(3)
		style.set_border_width_all(2)
		style.border_color = Color.YELLOW if state.ends_with("pressed") else Color("#54606a")
		button.add_theme_stylebox_override(state, style)
	_update_tile(button, id)
	return button


# 地形の定義が書き換わった場合も同じボタンの絵と名前を更新する。
func _update_tile(button: Button, id: String) -> void:
	button.icon = tile_texture(id)
	button.tooltip_text = str(_definitions().get(id, {}).get("name", id))


# 並び順が変わっても操作中のボタンとスクロール位置を維持する。
func refresh() -> void:
	if model == null: return
	if model.world != _texture_world:
		_texture_world = model.world
		_textures.clear()
		catalog.hide()
	var names: Array = model.group_names()
	groups.clear()
	for group in names: groups.add_item(group)
	groups.select(names.find(model.active_group))
	group_menu.get_popup().set_item_disabled(3, names.size() <= 1)
	var ids: Array = model.ids()
	for old_id in _tiles.keys():
		if old_id not in ids:
			var old: Button = _tiles[old_id]
			grid.remove_child(old)
			old.queue_free()
			_tiles.erase(old_id)
	var radio := ButtonGroup.new() if _tiles.is_empty() else (_tiles.values()[0] as Button).button_group
	for i in ids.size():
		var id: String = ids[i]
		var button: Button = _tiles.get(id)
		if button == null:
			button = _tile_button(id, radio)
			grid.add_child(button)
			button.pressed.connect(_select.bind(id))
			button.gui_input.connect(_tile_input.bind(button, id))
			button.set_drag_forwarding(_tile_drag.bind(button, id), _can_drop, _drop.bind(id))
			_tiles[id] = button
		else: _update_tile(button, id)
		if i < 10 and not is_instance_valid(maker):
			button.tooltip_text += "（%d）" % ((i + 1) % 10)
		button.set_pressed_no_signal(id == model.selected)
		grid.move_child(button, i)
	grid.move_child(_add, -1)
	_columns()
	if _shown_id != model.selected:
		_shown_id = model.selected
		if is_visible_in_tree() and _tiles.has(_shown_id):
			_reveal_selected.call_deferred()


# ボタンの並べ替え後、数字キーやスポイトで選んだ絵を見える位置にする。
func _reveal_selected() -> void:
	if _tiles.has(_shown_id): scroll.ensure_control_visible(_tiles[_shown_id])


# 絵の大きさを保ち、画面や細い作成画面に合わせて列数だけを変える。
func _columns() -> void:
	var bar := scroll.get_v_scroll_bar()
	var width := scroll.size.x - (bar.size.x if bar.visible else 0.0)
	grid.columns = maxi(1, floori((width + 3) / (TILE_SIZE.x + 3)))


# 主画面の地形選択を道具と共有し、別の世界ではその組だけに記録する。
func _select(id: String) -> void:
	if model == wb.palette: wb.set_paint_terrain(id)
	else: model.select(id)


# 選択中の地形を変えずに、右クリックした地形を操作する。
func _tile_input(event: InputEvent, button: Button, id: String) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		button.accept_event()
		_menu_id = id
		var index: int = model.ids().find(id)
		tile_menu.set_item_disabled(1, index <= 0)
		tile_menu.set_item_disabled(2, index == model.ids().size()-1)
		var point: Vector2 = button.get_screen_transform() * event.position
		tile_menu.popup(Rect2i(Vector2i(point), Vector2i.ZERO))


# コマンドを実行する時点の並び順を使う。
func _tile_command(action: int) -> void:
	var index: int = model.ids().find(_menu_id)
	if index < 0: return
	match action:
		0: model.remove(_menu_id)
		1: model.move(_menu_id, index-1)
		2: model.move(_menu_id, index+1)
		3:
			var source_world: String = model.world
			wb.editor.set_mode("terrain_maker")
			wb.editor.terrain_maker.open_record(source_world, _menu_id)


# 同じ組からの移動を、一覧からの地形追加と区別する。
func _tile_drag(_point: Vector2, button: Button, id: String) -> Variant:
	_drag_preview(button, id)
	return {"terrain_id": id, "world": model.world, "palette_source": model, "group": model.active_group}


# 運んでいる地形の絵をカーソルの横に表示する。
func _drag_preview(source: Control, id: String) -> void:
	var image := TextureRect.new()
	image.texture = tile_texture(id)
	image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	source.set_drag_preview(image)


# 別の編集世界から同名の地形を取り違えないようにする。
func _can_drop(_point: Vector2, payload: Variant) -> bool:
	return payload is Dictionary and payload.get("world", model.world) == model.world and _definitions().has(payload.get("terrain_id", ""))


# 同じ組の地形はドロップ先へ並べ替え、一覧の地形は組の末尾に足す。
func _drop(point: Vector2, payload: Variant, target_id: String) -> void:
	if not _can_drop(point, payload): return
	var id: String = payload.terrain_id
	if payload.get("palette_source") == model and payload.get("group") == model.active_group:
		var ids: Array = model.ids()
		model.move(id, ids.find(target_id) if not target_id.is_empty() else ids.size()-1)
	else: model.add(id)


# パレットだけの高さを変え、道具の設定を操作する場所を残す。
# 高さは1段ずつ変わり、段の途中で絵が切れない（#746）。離した時の段の数を覚える。
func _resize_input(event: InputEvent, handle: Control) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_resizing = event.pressed
		_resize_y = event.global_position.y
		_resize_height = scroll.custom_minimum_size.y
		if not event.pressed and maker == null and wb != null and wb.get("settings") != null:
			wb.settings.set_palette_rows(palette_key(), rows_for_height(scroll.custom_minimum_size.y))
		handle.accept_event()
	elif event is InputEventMouseMotion and _resizing:
		var limit := maxf(rows_height(1), get_viewport_rect().size.y * 0.45)
		var wanted := clampf(_resize_height + event.global_position.y - _resize_y, rows_height(1), limit)
		scroll.custom_minimum_size.y = rows_height(rows_for_height(wanted))
		handle.accept_event()


const DEFAULT_ROWS := 2
const ROW_GAP := 3.0


# 覚える時の名前。物のパレットは "object" に替える。
func palette_key() -> String:
	return "terrain"


func tile_height() -> float:
	return TILE_SIZE.y


# n 段がまるごと見える高さ（段と段のすき間を含む）。
func rows_height(rows: int) -> float:
	var n := maxi(1, rows)
	return n * tile_height() + (n - 1) * ROW_GAP


func rows_for_height(height: float) -> int:
	return maxi(1, roundi((height + ROW_GAP) / (tile_height() + ROW_GAP)))


func _remembered_rows() -> int:
	if wb == null or wb.get("settings") == null: return DEFAULT_ROWS
	return int(wb.settings.palette_heights.get(palette_key(), DEFAULT_ROWS))


# 組を新しく作る・複製・改名は同じ名前入力を使う。
func _group_command(action: int) -> void:
	_group_action = action
	if action == 3:
		delete_dialog.dialog_text = "「%s」を削除しますか？" % model.active_group
		delete_dialog.popup_centered()
		return
	group_dialog.title = ["新しい組", "組を複製", "組の名前を変更"][action]
	group_name.text = ["", model.active_group + " の複製", model.active_group][action]
	_check_name(group_name.text)
	group_dialog.popup_centered(Vector2i(320, 110))
	group_name.grab_focus()
	group_name.select_all()


# 空の名前と重複する名前を確定できないようにする。
func _check_name(value: String) -> void:
	group_dialog.get_ok_button().disabled = value.strip_edges().is_empty() or value.strip_edges() in model.group_names()


# 名前入力が確定した時だけ保存する。
func _save_group() -> void:
	match _group_action:
		0: model.create_group(group_name.text.strip_edges())
		1: model.duplicate_group(group_name.text.strip_edges())
		2: model.rename_group(group_name.text.strip_edges())


# 地形の一覧をパレットと同じ画面に開き、ドラッグできるようにする。
func _build_catalog() -> void:
	catalog.name = "PaletteCatalog"
	add_child(catalog)
	catalog.hide()
	var row := HBoxContainer.new()
	catalog.add_child(row)
	category.name = "TerrainChoiceCategory"
	category.fit_to_longest_item = false
	category.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(category)
	category.item_selected.connect(func(_i): _filter_catalog())
	var close := Button.new()
	close.name = "PaletteCloseCatalog"
	close.text = "×"
	close.tooltip_text = "一覧を閉じる"
	close.pressed.connect(catalog.hide)
	row.add_child(close)
	search.name = "TerrainChoiceSearch"
	search.placeholder_text = "名前・IDで検索"
	search.clear_button_enabled = true
	search.text_changed.connect(func(_value): _filter_catalog())
	catalog.add_child(search)
	terrain_list.name = "PaletteTerrainList"
	terrain_list.custom_minimum_size.y = 108
	terrain_list.fixed_icon_size = Vector2i(32, 16)
	terrain_list.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	terrain_list.set_drag_forwarding(_catalog_drag, Callable(), Callable())
	terrain_list.item_selected.connect(func(_i): add_selected.disabled = false)
	terrain_list.item_activated.connect(_add_from_list)
	catalog.add_child(terrain_list)
	add_selected.name = "PaletteAddSelected"
	add_selected.text = "選んだ地形を足す"
	add_selected.pressed.connect(_add_selection)
	catalog.add_child(add_selected)


# 一覧を開くたびに、現在の世界で使える分類を集める。
func _toggle_catalog() -> void:
	if catalog.visible:
		catalog.hide()
		return
	search.clear()
	category.clear()
	category.add_item("すべての分類")
	var labels := {}
	for record: Dictionary in _definitions().values():
		labels[str(record.get("category", "元の地形"))] = true
	for label in labels: category.add_item(label)
	_filter_catalog()
	catalog.show()
	search.grab_focus()


# 分類と名前・IDの両方に合う地形を、絵と名前で表示する。
func _filter_catalog() -> void:
	terrain_list.clear()
	var query:=search.text.strip_edges()
	for id: String in _definitions():
		var record: Dictionary = _definitions()[id]
		var title := str(record.get("name", id))
		if category.selected > 0 and category.text != str(record.get("category", "元の地形")): continue
		if not query.is_empty() and not (title+" "+id).containsn(query): continue
		var row := terrain_list.add_item(title, tile_texture(id))
		terrain_list.set_item_metadata(row, id)
	add_selected.disabled = terrain_list.item_count == 0
	if not add_selected.disabled: terrain_list.select(0)


# 一覧で選択を確定したら絵の格子へ戻る。
func _add_selection() -> void:
	var selection := terrain_list.get_selected_items()
	if not selection.is_empty(): _add_from_list(selection[0])


# ダブルクリックと追加ボタンで同じ追加処理を行う。
func _add_from_list(index: int) -> void:
	if index >= 0 and index < terrain_list.item_count:
		model.add(terrain_list.get_item_metadata(index))
		catalog.hide()


# クリックしている行の絵を運ぶ。
func _catalog_drag(point: Vector2) -> Variant:
	var index := terrain_list.get_item_at_position(point, true)
	if index < 0: return null
	var id: String = terrain_list.get_item_metadata(index)
	_drag_preview(terrain_list, id)
	return {"terrain_id": id, "world": model.world}


# グラデーションの終点を、現在の組にある絵から選ぶ。
func choose_endpoint(anchor: Control, active_id: String, on_selected: Callable) -> void:
	var ids: Array = model.ids()
	if ids.is_empty(): return
	var popup := PopupPanel.new()
	popup.name = "PaletteEndpointPopup"
	add_child(popup)
	var list_scroll := ScrollContainer.new()
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var cols := mini(6, ids.size())
	list_scroll.custom_minimum_size = Vector2(cols*42 + 16, mini(5, ceili(float(ids.size()) / cols))*34)
	popup.add_child(list_scroll)
	var choices := GridContainer.new()
	choices.columns = cols
	list_scroll.add_child(choices)
	var radio := ButtonGroup.new()
	for id: String in ids:
		var tile := _tile_button(id, radio)
		tile.set_pressed_no_signal(id == active_id)
		tile.pressed.connect(func(): popup.hide(); on_selected.call(id))
		choices.add_child(tile)
	popup.popup_hide.connect(popup.queue_free)
	var bounds := anchor.get_screen_transform() * Rect2(Vector2.ZERO, anchor.size)
	popup.popup(Rect2i(Vector2i(bounds.position.x, bounds.end.y), Vector2i.ZERO))
