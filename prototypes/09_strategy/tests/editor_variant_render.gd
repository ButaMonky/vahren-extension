# 素材が明確に違う草・砂・水・マグマを使い、実画面に描かれた上面と崖面の色を確かめる。
# 通常倍率、縮小、二画面を切り替え、保存される地図の種と固定が投影に左右されないかを見る。
extends "res://tests/editor_split_view.gd"

const CELL := Vector2i(12,10)


# 画面の点が指す画素を直接読む。窓の表示倍率も考慮する。
func pixel(image: Image, point: Vector2) -> Color:
	var p := Vector2i(point*Vector2(image.get_size())/root.get_visible_rect().size)
	return image.get_pixelv(p.clamp(Vector2i.ZERO,image.get_size()-Vector2i.ONE))


# 高台の上面中央と、手前の崖の中央を各投影のカメラで画面に移す。
func marker(side: String, cliff: bool) -> Vector2:
	var pos := Vector2(CELL) + (Vector2(0.5,1.0) if cliff else Vector2(0.5,0.5))
	var h := 14.0 if cliff else 24.0
	if split.enabled:
		var pane = split.pane(side)
		return pane.global_position + pane.project(pos,h)
	return ed.get_canvas_transform()*ed.to_screen(pos.x,pos.y,h)


# テスト中の固定は実際の編集と同じ地図・再描画の入口へ渡す。
func pin(top: String, cliff: String) -> void:
	ed.map.pin_tile_variant(CELL,"top",top)
	ed.map.pin_tile_variant(CELL,"cliff",cliff)
	ed.refresh_tile_variants(Rect2i(CELL,Vector2i.ONE))


# 上面に黄色・崖に赤を固定した実画面から、切り替え後の青い絵が出ることを調べる。
func check_projection(side: String, label: String) -> void:
	pin("sand","magma")
	await settle()
	var warm: Image = await rendered()
	pin("water","water")
	await settle()
	var cool: Image = await rendered()
	var a := pixel(warm,marker(side,false))
	var b := pixel(cool,marker(side,false))
	check(label+"・上面の砂が水の絵に変わる",a.r > a.b and b.b > b.r)
	if side == "iso":
		var red := pixel(warm,marker(side,true))
		var blue := pixel(cool,marker(side,true))
		check(label+"・崖の中央に赤と青の素材が出る",red.r > red.b and blue.b > blue.r)


# 固定していないマスは種で変わり、固定したマスと元の描画は再現する。
func check_seed() -> void:
	pin("sand","magma")
	ed.map.visual_seed = 1
	ed.refresh_tile_variants()
	await settle()
	var first: Image = await rendered()
	ed.map.visual_seed = 327
	ed.refresh_tile_variants()
	await settle()
	var next: Image = await rendered()
	var region := local_patch("top",CELL,94)
	check("種を変えると実画像が変わり固定したマスは同色",changed_pixels(first,next,region,2) > 64 and pixel(first,marker("top",false)) == pixel(next,marker("top",false)))
	ed.map.visual_seed = 1
	ed.refresh_tile_variants()
	await settle()
	var again: Image = await rendered()
	check("元の種で上面の絵がすべて戻る",changed_pixels(first,again,region,2) == 0)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("variant_capture="): again.save_png(arg.trim_prefix("variant_capture="))


# 8段の差がある水際は、戦闘の描画では通常の上面とは別に岸の形を切り抜いて描く。
func check_shore() -> void:
	var raw := ed.BattleMap.blank_dict(28,20)
	raw.terrain_palette = {"g":"dirt","w":"water"}
	for y in 20:
		raw.terrain[y] = ("g" if y <= CELL.y else "w").repeat(28)
		raw.height[y] = ("0c" if y <= CELL.y else "04").repeat(28)
	ed.replace_map(raw,false)
	ed.set_view_mode("iso")
	ed.camera.zoom = Vector2.ONE*2
	ed.look_at_cell(Vector2(CELL)+Vector2.ONE*.5)
	ed.map.pin_tile_variant(CELL,"top","sand")
	ed.refresh_tile_variants(Rect2i(CELL,Vector2i.ONE))
	await settle()
	var warm: Image = await rendered()
	var at: Vector2 = ed.get_canvas_transform() * ed.view.world(CELL.x+.5,CELL.y+.45,12)
	ed.map.pin_tile_variant(CELL,"top","water")
	ed.refresh_tile_variants(Rect2i(CELL,Vector2i.ONE))
	await settle()
	var cool: Image = await rendered()
	check("段差のある水際の陸側にも固定した上面の絵が出る",changed_pixels(warm,cool,Rect2(at-Vector2(18,8),Vector2(36,16)))>30)


# 同じマスを原点の異なる二つの表示区画から読み、描画に渡る実際の画像と崖素材を照合する。
func check_clipped(raw: Dictionary) -> void:
	var source := ed.BattleMap.new()
	source.setup(raw,ed.map.common_terrain_defs,ed.data.rules,ed.map.object_defs)
	source.pin_tile_variant(Vector2i(36,36),"top","rock")
	source.pin_tile_variant(Vector2i(37,36),"cliff","snow")
	var full := preload("res://scripts/terrain_blend.gd").new()
	full.setup(source,ed.tileset)
	var view := preload("res://scripts/editor/large_slope_renderer.gd").new()
	view.setup(source,ed.tileset,6)
	var same := true
	for center: Vector2i in [Vector2i(30,30),Vector2i(40,37)]:
		view.build(Rect2i(center,Vector2i.ONE))
		for x in range(32,39):
			var cell := Vector2i(x,36)
			var local := cell - view.bounds.position
			var tile := Vector2i(ed.tileset.tile_w,ed.tileset.tile_h)
			var span: Vector2i = view.patch.native.chunk_size()/tile
			var columns := ceili(float(view.bounds.size.x)/span.x)
			var k := (local.y/span.y)*columns+local.x/span.x
			var image: Image = view.patch._blend_images[k].get_region(Rect2i((local%span)*tile,tile))
			same = same and image.get_data() == full.tile_for(cell).get_data()
			same = same and view.patch._map.variant_tile_at(local,"cliff") == source.variant_tile_at(cell,"cliff")
	check("異なる二つの表示区画で上面の描画画像・崖素材・固定が世界座標と一致",same)


# 候補なしと従来と同じ素材一枚は真上の配色も同じ。別の一枚を選んだ地形にはその絵を描く。
func check_single() -> void:
	var raw := ed.BattleMap.blank_dict(28,20)
	raw.terrain_palette = {"g":"dirt"}
	var pictures: Array[Image] = []
	var areas: Array[Rect2] = []
	for tile: String in ["","dirt","water"]:
		if not tile.is_empty(): raw.terrain_overrides = {"dirt":{"top_variants":[{"tile":tile,"weight":1}]}}
		ed.replace_map(raw,false)
		ed.set_view_mode("top")
		ed.camera.zoom = Vector2.ONE
		ed.look_at_cell(Vector2(CELL)+Vector2.ONE*.5)
		await settle()
		var at: Vector2 = ed.get_canvas_transform()*ed.to_screen(CELL.x+.5,CELL.y+.5,4)
		areas.append(Rect2(at-Vector2(32,32),Vector2(64,64)))
		pictures.append(await rendered())
	check("元の素材一枚を明示しても真上の64×64画素が一致",areas[0] == areas[1] and changed_pixels(pictures[0],pictures[1],areas[0])==0)
	check("別の素材一枚なら真上にもその絵を表示",areas[0] == areas[2] and changed_pixels(pictures[0],pictures[2],areas[0])>1000)


# 通常・二画面・縮小で同じ台地を開く。小さい地図の斜め画面は戦闘と描画を共有する。
func _initialize() -> void:
	await settle()
	root.size = Vector2i(1920,1080)
	temp_dir = OS.get_temp_dir().path_join("terrain-variants-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	var raw := ed.BattleMap.blank_dict(28,20)
	raw.terrain_palette = {"g":"dirt"}
	raw.terrain_overrides = {"dirt":{"top_variants":[{"tile":"sand","weight":2},{"tile":"grass","weight":1},{"tile":"water","weight":1}],
		"cliff_variants":[{"tile":"magma","weight":1},{"tile":"water","weight":1}]}}
	for y in range(6,11): raw.height[y] = "04".repeat(8)+"18".repeat(10)+"04".repeat(10)
	ed.replace_map(raw,false)
	ed.set_mode("terrain")
	split = ed.split_view
	root.warp_mouse(Vector2(100,40))
	for side: String in ["top","iso"]:
		ed.set_view_mode(side)
		ed.camera.zoom = Vector2.ONE*2
		ed.look_at_cell(Vector2(CELL)+Vector2.ONE*.5)
		await settle()
		await check_projection(side,"通常倍率"+side)
	ed.set_view_mode("top")
	split.set_enabled(true)
	split.look_at(Vector2(CELL)+Vector2.ONE*.5)
	await settle()
	for side: String in SIDES: await check_projection(side,"二画面"+side)
	await check_seed()
	split.set_enabled(false)
	for side: String in ["top","iso"]:
		ed.set_view_mode(side)
		ed.camera.zoom = Vector2.ONE*.45
		ed.look_at_cell(Vector2(CELL)+Vector2.ONE*.5)
		await settle()
		check("縮小表示"+side+"を使用",ed.overview.visible)
		await check_projection(side,"縮小"+side)
	await check_shore()
	var large := ed.BattleMap.blank_dict(72,72)
	large.terrain_palette = raw.terrain_palette
	large.terrain_overrides = raw.terrain_overrides
	large.visual_seed = 991
	check_clipped(large)
	await check_single()
	ed.queue_free()
	await settle()
	print("絵のばらつきの実描画　成功 %d、失敗 %d" % [ok,ng])
	quit(int(ng>0))
