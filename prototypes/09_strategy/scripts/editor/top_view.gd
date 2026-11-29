# エディターで真上から見た地形を描く。高さは隣のマスとの高低差による陰影で示す。
# 足場は明るくし、物はそれぞれが占める範囲の外周で示す。
extends Node2D

const SUN_DIRECTION := Vector3(-0.45, -0.55, 0.70)
const DISPLAY_MODES := ["terrain", "gray", "bands", "shade", "slope", "terrain_flat"]

const NO_COVER := Color("#34363b")
var editor
var _auto_layer := preload("auto_objects_layer.gd").new()


# 自動の物は地形の上、手置きの物の印と同じ座標で描く。
func _ready() -> void:
	add_child(_auto_layer)


# 真上の地形色と陰影は単画面・縮小・二画面で共通にし、斜めの光はそのまま使う。
static func display_for(ed, top: bool) -> String:
	if top and ed.mode == "height": return ed.height_display_mode
	if top and ed.mode == "terrain" and not ed._height_ui.settings.terrain_height_shading:
		return "terrain_flat"
	return "terrain"


# 左右・上下の高さの差で斜面を陰付けする。地図の端では自身の高さを使う。
static func shade(map, c: Vector2i) -> float:
	var left := Vector2i(maxi(c.x - 1, 0), c.y)
	var right := Vector2i(mini(c.x + 1, map.width - 1), c.y)
	var up := Vector2i(c.x, maxi(c.y - 1, 0))
	var down := Vector2i(c.x, mini(c.y + 1, map.height - 1))
	var dx: int = map.h_at(right) - map.h_at(left)
	var dy: int = map.h_at(down) - map.h_at(up)
	return clampf(1.0 + 0.025 * (dx + dy), 0.6, 1.4)


# 地形の色に斜面の明るさを掛け、不透明な色にする。
static func cell_color(map, terrains: Dictionary, c: Vector2i, shaded := true, surface := "effective") -> Color:
	var index: int = map.idx(c)
	var id: String = map.terrain[index] if surface == "ground" else map.cover.get(index, "" if surface == "cover" else map.terrain[index])
	if id.is_empty(): return NO_COVER
	var terrain: Dictionary = terrains.get(id, {})
	var color := Color(String(terrain.get("color", "#808080")))
	var light := shade(map, c) if shaded else 1.0
	return Color(clampf(color.r * light, 0, 1), clampf(color.g * light, 0, 1), clampf(color.b * light, 0, 1), 1)


# 絶対高度を色帯に振り分ける。色帯の間隔はすべての地図で共通にする。
const HEIGHT_BANDS := [
	Color("#233b55"), Color("#36596b"), Color("#4d756f"), Color("#75916c"),
	Color("#a8a56e"), Color("#c5ab80"), Color("#ccbaa8"), Color("#e5ded2"),
]


# 作業用の配色。地形や戦闘用の高さは書き換えない。
func _height_color(map, c: Vector2i, display: String) -> Color:
	if display == "terrain_flat":
		return cell_color(map, map.terrain_defs, c, false, editor._height_ui.settings.top_surface)
	var h: int = map.h_at(c)
	match display:
		"gray":
			var level := clampf(h / 255.0, 0.0, 1.0)
			return Color(level, level, level)
		"bands":
			return HEIGHT_BANDS[clampi(h >> 5, 0, HEIGHT_BANDS.size() - 1)]
		"shade":
			# 高さ6を1マス幅とみなして面の向きを求め、北西の光で尾根を照らす。
			var left_height: int = map.h_at(Vector2i(maxi(c.x - 1, 0), c.y))
			var right_height: int = map.h_at(Vector2i(mini(c.x + 1, map.width - 1), c.y))
			var north_height: int = map.h_at(Vector2i(c.x, maxi(c.y - 1, 0)))
			var south_height: int = map.h_at(Vector2i(c.x, mini(c.y + 1, map.height - 1)))
			var normal := Vector3(left_height - right_height, north_height - south_height, 12.0).normalized()
			var light := 0.18 + 0.79 * maxf(0, normal.dot(SUN_DIRECTION))
			return Color(light, light, light)
		"slope":
			var level := 0.32 + h / 600.0
			return Color(level * 0.78, level, level * 0.92)
	return cell_color(map, map.terrain_defs, c, true, editor._height_ui.settings.top_surface)


# 傾き表示では既存の段差基準を超える境界を赤く描く。
func _draw_steep_edges(map, bounds: Rect2i) -> void:
	var segments := PackedVector2Array()

	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var c := Vector2i(x, y)
			var h: int = map.h_at(c)
			var corner: Vector2 = editor.to_screen(x + 1, y + 1, 0)
			if x + 1 < map.width and map.looks_steep(c,c+Vector2i.RIGHT):
				segments.append(editor.to_screen(x + 1, y, 0))
				segments.append(corner)
			if y + 1 < map.height and map.looks_steep(c,c+Vector2i.DOWN):
				segments.append(editor.to_screen(x, y + 1, 0))
				segments.append(corner)
	if not segments.is_empty():
		draw_multiline(segments, Color("#fd816f"), 2)


# 画面の四隅を地図に戻し、少しでも見えているマスだけを拾う。
static func visible_cells(ed) -> Rect2i:
	var screen: Rect2 = ed.get_viewport_rect()
	var inverse: Transform2D = ed.get_canvas_transform().affine_inverse()
	var box := Rect2(ed.to_map(inverse * screen.position), Vector2.ZERO)
	for corner in [Vector2(screen.end.x, screen.position.y), screen.end, Vector2(screen.position.x, screen.end.y)]:
		box = box.expand(ed.to_map(inverse * corner))
	var first := Vector2i(box.position.floor())
	var end := Vector2i(box.end.ceil())
	return Rect2i(first, end - first).intersection(Rect2i(0, 0, ed.map.width, ed.map.height))


# 地形・足場・格子・物の順に重ね、格子が物の外周を隠さないようにする。
func _draw() -> void:
	if editor == null or editor.map == null:
		return
	var map = editor.map
	_auto_layer.sync(editor.view, true, editor.TOP_CELL, editor.revision, Vector2.ZERO, 1.0)
	var bounds := visible_cells(editor)
	if not bounds.has_area():
		return
	# 地形まで下の層が描く時だけ省く。クイックマスク単独ならその下の地形が要る。
	if editor.overview.visible and not editor.overview.only_mask:
		if editor.view.show_grid:_draw_grid(bounds)
		_draw_objects(bounds)
		return
	var display := display_for(editor, true)
	if display in ["gray", "bands"]:
		_draw_height_rows(map, bounds, display == "bands")
	else:
		_draw_individual_cells(map, bounds, display)
	if editor.view.show_grid:
		_draw_grid(bounds)
	if display == "slope":
		_draw_steep_edges(map, bounds)
	_draw_objects(bounds)


# 白黒と色帯は高さだけで決まる。横に同じ色が続く所を一枚で描く。
const ROW_END := -4
const VOID_HIDDEN := -3
const VOID_DARK := -2
const VOID_LIGHT := -1

func _draw_height_rows(map, bounds: Rect2i, bands: bool) -> void:
	var heights: PackedInt32Array = map.heights
	var holes: PackedByteArray = map.void_cells
	var show_void: bool = editor.show_void
	var stride: int = map.width
	var cell_size: int = editor.TOP_CELL
	for y in range(bounds.position.y, bounds.end.y):
		var start := bounds.position.x
		var previous := ROW_END
		for x in range(start, bounds.end.x + 1):
			var current := ROW_END
			if x < bounds.end.x:
				var index := y * stride + x
				if not holes.is_empty() and holes[index] != 0:
					current = VOID_HIDDEN
					if show_void:
						current = VOID_LIGHT if (x + y) % 2 else VOID_DARK
				else:
					current = clampi(heights[index], 0, 255)
					if bands:
						current = current >> 5
			if current == previous:
				continue
			if previous != ROW_END and previous != VOID_HIDDEN:
				var color: Color
				if previous < 0:
					color = Color(0.6, 0.6, 0.6, 0.16 if previous == VOID_LIGHT else 0.08)
				elif bands:
					color = HEIGHT_BANDS[previous]
				else:
					var level := previous / 255.0
					color = Color(level, level, level)
				draw_rect(Rect2(start * cell_size, y * cell_size, (x - start) * cell_size, cell_size), color)
			start = x
			previous = current


func _draw_individual_cells(map, bounds: Rect2i, display: String) -> void:
	var size_px := Vector2.ONE * float(editor.TOP_CELL)
	var blend: bool = map.show_terrain_blend and display in ["terrain","terrain_flat"] and editor._height_ui.settings.top_surface == "effective"
	var variants: bool = map.has_tile_variants and display in ["terrain","terrain_flat"] and editor._height_ui.settings.top_surface == "effective"
	if blend or variants: editor.overview.blends.setup(map, editor.tileset)
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var c := Vector2i(x, y)
			if map.is_void(c):
				if editor.show_void: draw_rect(Rect2(editor.to_screen(x,y,0),size_px),Color(0.6,0.6,0.6,0.16 if (x+y)%2 else 0.08))
				continue
			var color := _height_color(map, c, display)
			if display in ["terrain", "terrain_flat"] and map.obj_walk[map.idx(c)] == 1:
				color = color.lightened(0.15)
			var rect := Rect2(editor.to_screen(x, y, 0), size_px)
			draw_rect(rect, color)
			if variants:
				var sampler = editor.overview.blends.sampler
				var layer: int = sampler.variant_layer(c)
				if layer >= 0:
					var shade_factor := 1.0 if display == "terrain_flat" else shade(map,c)
					draw_texture_rect(sampler.top_variant_texture(layer),rect,false,Color(shade_factor,shade_factor,shade_factor))
			if blend:
				var tex: Texture2D = editor.overview.blends.texture_at(c)
				if tex != null: draw_texture_rect(tex,rect,false)

# 見えている行・列ごとに線を一本ずつ引き、格子の共有辺が二重にならないようにする。
func _draw_grid(bounds: Rect2i) -> void:
	var color := Color(0, 0, 0, 0.25)
	for x in range(bounds.position.x, bounds.end.x + 1):
		draw_line(editor.to_screen(x, bounds.position.y, 0), editor.to_screen(x, bounds.end.y, 0), color, 1)
	for y in range(bounds.position.y, bounds.end.y + 1):
		draw_line(editor.to_screen(bounds.position.x, y, 0), editor.to_screen(bounds.end.x, y, 0), color, 1)


# 物の内側で接する辺を外し、画面内のマスの外周だけを描く。
func _draw_objects(bounds: Rect2i) -> void:
	var edges := PackedVector2Array()
	var right := Vector2.RIGHT * float(editor.TOP_CELL)
	var down := Vector2.DOWN * float(editor.TOP_CELL)
	for ob in editor.map.objects:
		if ob["def"].get("scenery", false): continue
		var cells: Array[Vector2i] = editor.map.object_cells(ob)
		for c in cells:
			if not bounds.has_point(c):
				continue
			var p: Vector2 = editor.to_screen(c.x, c.y, 0)
			if not cells.has(c + Vector2i.UP):
				edges.append_array([p, p + right])
			if not cells.has(c + Vector2i.RIGHT):
				edges.append_array([p + right, p + right + down])
			if not cells.has(c + Vector2i.DOWN):
				edges.append_array([p + down, p + right + down])
			if not cells.has(c + Vector2i.LEFT):
				edges.append_array([p, p + down])
	if not edges.is_empty():
		draw_multiline(edges, Color(0.85, 0.85, 0.85), 1)
