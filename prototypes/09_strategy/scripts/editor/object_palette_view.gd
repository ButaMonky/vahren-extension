# 物のパレットの表示。地形のパレットと同じ見た目・操作（文字なし・選択中は黄色い枠・数字キー）で、
# 絵は物の小さな絵、選ぶと「物を置く」道具の置く物になる。
extends "terrain_palette_view.gd"

const OBJECT_TILE := Vector2(42, 38)


func setup(workbench, maker_page = null) -> void:
	super.setup(workbench, maker_page)
	name = "ObjectPalette"
	groups.tooltip_text = "物の組を切り替える"
	group_menu.tooltip_text = "物の組を管理"
	_add.tooltip_text = "一覧から物を足す"
	add_selected.text = "選んだ物を足す"
	terrain_list.fixed_icon_size = Vector2i(24, 24)
	tile_menu.set_item_text(3, "「物を作る」で開く")
	set_model(workbench.object_palette)


func palette_key() -> String:
	return "object"


func tile_height() -> float:
	return OBJECT_TILE.y


func _definitions() -> Dictionary:
	if maker != null: return maker._definitions
	return wb.editor.map.object_defs if wb.editor.map != null else {}


# 物の絵（アトラスから切り出した小さな絵）をそのまま使う。
func tile_texture(id: String) -> Texture2D:
	if _textures.has(id): return _textures[id].texture
	var texture: Texture2D = wb.editor.object_icon(id)
	_textures[id] = {"source": id, "texture": texture}
	return texture


func _tile_button(id: String, radio: ButtonGroup) -> Button:
	var button := super._tile_button(id, radio)
	button.name = "ObjectPaletteTile_" + id
	button.set_meta("object_id", id)
	button.custom_minimum_size = OBJECT_TILE
	button.expand_icon = true
	return button


func _columns() -> void:
	var bar := scroll.get_v_scroll_bar()
	var width := scroll.size.x - (bar.size.x if bar.visible else 0.0)
	grid.columns = maxi(1, floori((width + 3) / (OBJECT_TILE.x + 3)))


# 選んだ物を「物を置く」道具の置く物にする。
func _select(id: String) -> void:
	model.select(id)
	wb.object_palette_selected(id)


func _tile_command(action: int) -> void:
	if action == 3:
		var index: int = model.ids().find(_menu_id)
		if index < 0: return
		wb.editor.open_object_maker(_menu_id)
		return
	super._tile_command(action)


func _drag_preview(source: Control, id: String) -> void:
	var image := TextureRect.new()
	image.texture = tile_texture(id)
	image.custom_minimum_size = Vector2(32, 32)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	source.set_drag_preview(image)


func _toggle_catalog() -> void:
	if catalog.visible:
		catalog.hide()
		return
	search.clear()
	category.clear()
	category.add_item("すべての分類")
	var labels := {}
	for record: Dictionary in _definitions().values():
		labels[str(record.get("category", "その他"))] = true
	for one in labels: category.add_item(one)
	_filter_catalog()
	catalog.show()
	search.grab_focus()


func _filter_catalog() -> void:
	terrain_list.clear()
	var query := search.text.strip_edges()
	for id: String in _definitions():
		var record: Dictionary = _definitions()[id]
		var title := str(record.get("name", id))
		if category.selected > 0 and category.text != str(record.get("category", "その他")): continue
		if not query.is_empty() and not (title + " " + id).containsn(query): continue
		var row := terrain_list.add_item(title, tile_texture(id))
		terrain_list.set_item_metadata(row, id)
	add_selected.disabled = terrain_list.item_count == 0
	if not add_selected.disabled: terrain_list.select(0)
