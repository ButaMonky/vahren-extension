# パレットの地形一マスを、上の面と共通の縦の面に分けて示す。
extends HBoxContainer

var workbench
var cube := Control.new()
var surface := OptionButton.new()
var _art_key := []
var _top_art: ImageTexture
var _side_art: ImageTexture
const TOP := [Vector2(32, 2), Vector2(62, 17), Vector2(32, 32), Vector2(2, 17)]
const LEFT := [Vector2(2, 17), Vector2(32, 32), Vector2(32, 56), Vector2(2, 41)]
const RIGHT := [Vector2(32, 32), Vector2(62, 17), Vector2(62, 41), Vector2(32, 56)]
const TOP_UV := [Vector2(.5, 0), Vector2(1, .5), Vector2(.5, 1), Vector2(0, .5)]
const FACE_UV := [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]


func setup(wb) -> void:
	workbench = wb
	name = "PaintTargetOptions"
	cube.name = "PaintTargetCube"
	cube.custom_minimum_size = Vector2(64, 58)
	cube.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	cube.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cube.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	cube.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	cube.tooltip_text = "天井または崖の面をクリック。Shift＋クリックで両方。F4で切り替え"
	cube.gui_input.connect(_press)
	cube.draw.connect(_draw_cube)
	add_child(cube)
	surface.name = "PaintTargetSurface"
	surface.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	surface.add_item("地面")
	surface.add_item("覆い")
	surface.tooltip_text = "天井に塗る地形"
	surface.item_selected.connect(func(index):
		workbench.terrain_target.cover = index == 1
		workbench.terrain_target_changed.emit())
	add_child(surface)
	wb.terrain_target_changed.connect(sync)
	wb.palette.changed.connect(sync)
	visibility_changed.connect(sync)
	sync()


func sync() -> void:
	if not is_visible_in_tree() or workbench == null: return
	var ed = workbench.editor
	if ed.map == null: return
	var target = workbench.terrain_target
	surface.visible = target.top
	surface.select(int(target.cover))
	surface.set_item_disabled(1, not workbench.cover_choice_allowed())
	var id: String = workbench.palette.selected
	var def: Dictionary = ed.map.terrain_defs.get(id, {})
	var key := [ed.tileset, id, def.get("cliff_tile", ""), ed.tileset.layer_of(id)]
	if key != _art_key:
		_art_key = key
		_top_art = ImageTexture.create_from_image(ed.tileset.layer_tiles[key[3]][15])
		var layer: int = ed.tileset.layer_ids.find(key[2])
		var image: Image = ed.tileset.cliff_pattern if layer < 0 else ed.tileset.face_pattern(ed.tileset.layer_tiles[layer][15], false)
		_side_art = ImageTexture.create_from_image(image)
	cube.queue_redraw()


# モーダルな地形道具の窓にも同じキーを届ける。メイン画面のキーはエディターが扱う。
func _shortcut_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or get_window() == workbench.editor.get_window(): return
	if event is InputEventKey and event.keycode == KEY_F4 and event.pressed and not event.echo and not (event.shift_pressed or event.ctrl_pressed or event.alt_pressed or event.meta_pressed):
		workbench.cycle_target()
		get_viewport().set_input_as_handled()


func _press(event: InputEvent) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT or not event.pressed: return
	var top := Geometry2D.is_point_in_polygon(event.position, PackedVector2Array(TOP))
	if not top and not Geometry2D.is_point_in_polygon(event.position, PackedVector2Array(LEFT)) and not Geometry2D.is_point_in_polygon(event.position, PackedVector2Array(RIGHT)): return
	workbench.terrain_target.top = top or event.shift_pressed
	workbench.terrain_target.side = not top or event.shift_pressed
	workbench.terrain_target_changed.emit()
	cube.accept_event()


func _draw_cube() -> void:
	var target = workbench.terrain_target
	_face(LEFT, FACE_UV, _side_art, target.side, .86)
	_face(RIGHT, FACE_UV, _side_art, target.side, .68)
	_face(TOP, TOP_UV, _top_art, target.top, 1.0)


func _face(points: Array, uv: Array, texture: Texture2D, chosen: bool, shade: float) -> void:
	var polygon := PackedVector2Array(points)
	var tint := Color(shade,shade,shade) if chosen else Color("#676c73") * Color(shade,shade,shade)
	cube.draw_colored_polygon(polygon, tint, PackedVector2Array(uv), texture if chosen else null)
	polygon.append(polygon[0])
	cube.draw_polyline(polygon, Color("#8fe7d2") if chosen else Color("#32383d"), 1.5)
