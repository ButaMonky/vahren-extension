# 左右の上面に単色の試験絵を割り当て、境界を挟む二点の色を直接調べる。
extends "res://tests/editor_gimp_keys.gd"

const Blend := preload("res://scripts/terrain_blend.gd")
const Assets := preload("res://scripts/tileset.gd")
const LEFT_CELL := Vector2i(3, 4)
const RIGHT_CELL := Vector2i(4, 4)
const AT_LEFT_EDGE := Vector2i(9, 4)
const AT_RIGHT_EDGE := Vector2i(23, 11)


func test_art() -> Assets:
	var tiles := Assets.new()
	tiles.layer_ids.assign(["grass", "dirt", "edge"])
	tiles.terrain_layer = {"grass": 0, "dirt": 1}
	for color: Color in [Color.BLUE, Color.RED, Color.MAGENTA]:
		var masks: Array[Image] = []
		for bits in 16:
			var img := Image.create_empty(32,16,false,Image.FORMAT_RGBA8)
			for y in 16:
				for x in 32:
					var u := (x + .5) / 32 + (y + .5) / 16 - .5
					var v := (y + .5) / 16 - (x + .5) / 32 + .5
					if bits and minf(u,v) >= 0 and maxf(u,v) <= 1:
						img.set_pixel(x,y,color)
			masks.append(img)
		tiles.layer_tiles.append(masks)
	return tiles


func materials(grass_order: int, dirt_order: int, authored := false) -> void:
	var raw: Dictionary = ed.BattleMap.blank_dict(8,8)
	raw.terrain_palette = {"g":"grass", "d":"dirt"}
	raw.terrain.fill("ggggdddd")
	raw.terrain_overrides = {
		"grass":{"blend_priority":grass_order, "blend_width":4, "blend_shape":"smooth", "blend_tile":"edge" if authored else ""},
		"dirt":{"blend_priority":dirt_order, "blend_width":4, "blend_shape":"smooth", "blend_tile":""}}
	ed.replace_map(raw,false)


func pixel_at(tiles: Assets, cell: Vector2i, pixel: Vector2i, enabled := true) -> Color:
	var blend := Blend.new()
	blend.setup(ed.map,tiles)
	return blend.tile_for(cell,enabled).get_pixelv(pixel)


func seam_capture() -> Image:
	await settle()
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func changed_near(seam: Vector2, a: Image, b: Image) -> bool:
	var area := Rect2i(Vector2i(seam)-Vector2i(8,8), Vector2i(17,17)).intersection(Rect2i(Vector2i.ZERO,a.get_size()))
	var changed := 0
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			if a.get_pixel(x,y) != b.get_pixel(x,y): changed += 1
	return changed >= 3


func display_modes() -> void:
	materials(80,10)
	ed.set_mode("terrain")
	for mode_name in ["top","iso","split"]:
		ed.set_view_mode("top" if mode_name == "split" else mode_name)
		var seam := Vector2(4,4.5)
		var points: Array[Vector2] = []
		if mode_name == "split":
			ed.split_view.set_enabled(true)
			ed.split_view.look_at(seam)
			await settle()
			for kind in ["top","iso"]:
				var pane = ed.split_view.pane(kind)
				points.append(pane.get_global_transform_with_canvas() * pane.project_ground(seam))
		else:
			ed.set_zoom_scale(2.0)
			ed.look_at_cell(seam)
			ed.camera.force_update_scroll()
			await settle()
			points.append(ed.get_canvas_transform() * ed.to_screen(seam.x,seam.y,ed.map.h_at(RIGHT_CELL)))
		ed.set_terrain_blend_enabled(true)
		var on := await seam_capture()
		if mode_name == "split": on.save_png("user://task-111-blend.png")
		ed.set_terrain_blend_enabled(false)
		var off := await seam_capture()
		for i in points.size():
			check("実画面 %s-%d の地形境界に表示切替が反映" % [mode_name,i+1], changed_near(points[i],on,off))


func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	temp_dir = OS.get_temp_dir().path_join("vahren-blend-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	var tiles := test_art()
	materials(80,10)
	check("草の絵が土の西縁を覆う", pixel_at(tiles,RIGHT_CELL,AT_LEFT_EDGE) == Color.BLUE)
	check("受け側の中央の土を保つ", pixel_at(tiles,RIGHT_CELL,Vector2i(16,8)) == Color.RED)
	check("なじませを切ると縁も土", pixel_at(tiles,RIGHT_CELL,AT_LEFT_EDGE,false) == Color.RED)
	materials(10,80)
	check("順番を入れ替えると土が草の東縁を覆う", pixel_at(tiles,LEFT_CELL,AT_RIGHT_EDGE) == Color.RED)
	check("順番を下げた草は土に出ない", pixel_at(tiles,RIGHT_CELL,AT_LEFT_EDGE) == Color.RED)
	materials(80,10,true)
	check("専用の境目の絵の色を採る", pixel_at(tiles,RIGHT_CELL,AT_LEFT_EDGE) == Color.MAGENTA)
	for y in 8:
		for x in 4:
			ed.map.heights[ed.map.idx(Vector2i(x,y))] += 12
	check("崖の下へ境目を延ばさない", pixel_at(tiles,RIGHT_CELL,AT_LEFT_EDGE) == Color.RED)
	materials(80,10)
	for y in 8:
		for x in 4:
			ed.map.cover[ed.map.idx(Vector2i(x,y))] = "dirt"
	check("草に土の覆いを置くと境目も土", pixel_at(tiles,RIGHT_CELL,AT_LEFT_EDGE) == Color.RED)
	await display_modes()
	ed.queue_free()
	await settle()
	print("地形の境目：成功 %d、失敗 %d" % [ok,ng])
	quit(int(ng > 0))
