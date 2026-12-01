# マウスで指した物の占有範囲・門の入口が、一画面と左右の表示面で実際に描かれることを確かめる。
extends "res://tests/editor_split_overlays.gd"

# 実入力で目的のマスに着いたフレームを固定し、二枚の画素を同じポインター位置で比べる。
func point_at_preview(pos: Vector2, cell: Vector2i) -> void:
	root.grab_focus()
	await motion(pos,root.get_mouse_position())
	for i in 6:
		if ed._hover == cell: break
		root.warp_mouse(pos)
		await settle()
	ed.set_process(false)


# 編集処理の停止中も、実際の一画面または二画面の描画を完了させて撮る。
func preview_pixels(rect: Rect2) -> PackedByteArray:
	if ed.split_view.enabled:
		for projection in ["top","iso"]: ed.split_view.pane(projection)._marks.queue_redraw()
	else: ed._overlay.queue_redraw()
	return await snap(rect)


func _initialize() -> void:
	await launch()
	ed.terrain_library_root = temp_dir.path_join("library")
	var c := Vector2i(16,12)
	var fixture: Dictionary = ed.BattleMap.blank_dict(32,24)
	fixture.objects = [{"id":"rock_big","x":15,"y":12},{"id":"wall_stone","x":20,"y":12,"h":9}]
	ed.replace_map(fixture,false)
	ed.set_mode("object")
	var tool = ed.tools[ed.tool_i]
	await settle()
	# 置く物は左の物のパレットで選ぶ（一覧から足して、絵を押す）。
	ed._height_ui.object_palette.add("gate_wood")
	await settle()
	var gate_tile: Button = ed.find_child("ObjectPaletteTile_gate_wood",true,false)
	if gate_tile != null:
		ed._height_ui.object_palette_view.scroll.ensure_control_visible(gate_tile)
		await settle()
		await tap(gate_tile.get_global_rect().get_center())
	check("パレットで木の門を選ぶ",tool.current=="gate_wood")
	var preview = tool.placement_preview
	var sites: Array[Vector2i] = [c]
	check("西の障害物からは門に入れず、空き地の三方向から入れる",preview.gate_entries(ed,c)==[true,true,false,true])
	var high := c + Vector2i.UP
	ed.map.heights[ed.map.idx(high)] += 80
	check("高低差のある北の入口は歩兵の判定に従う",preview.gate_entries(ed,c)[3]==(ed.map.can_step(high,c,"foot") and ed.map._open(high)))
	ed.map.heights[ed.map.idx(high)] -= 80
	for kind: String in ["single-top","single-iso","top","iso"]:
		if kind.begins_with("single"):
			ed.set_view_mode(kind.trim_prefix("single-"))
		else:
			ed.split_view.set_enabled(true)
			ed.split_view.activate_kind(kind)
		ed.set_zoom_scale(4.0)
		if ed.split_view.enabled: ed.split_view.sync()
		ed.look_at_cell(Vector2(c)+Vector2.ONE*0.5)
		await settle()
		var pos := pixel(c,"single" if kind.begins_with("single-") else kind)
		await point_at_preview(pos,c)
		var views: Array = ["top","iso"] if ed.split_view.enabled else [kind]
		for projection: String in views:
			var center := pixel(c,projection if ed.split_view.enabled else "single")
			var rect := Rect2(center-Vector2(40,30),Vector2(80,60))
			tool.mode = tool.Mode.REMOVE
			var before := await preview_pixels(rect)
			tool.mode = tool.Mode.PLACE
			var shown := await preview_pixels(rect)
			check(kind+"から指した門の下見が"+projection+"に描かれる",ed._hover==c and shown!=before)
		if kind=="top":
			var screenshot := OS.get_environment("VAHREN_OBJECT_PREVIEW_PNG")
			if not screenshot.is_empty(): root.get_texture().get_image().save_png(screenshot)
		ed.set_process(true)
	var index: Dictionary = ed._placement_index("gate_wood",-1)
	check("空き地の判定で実際に置ける",ed._placement_reason(index,c,sites)=="" and ed.place_object("gate_wood",c))
	index=ed._placement_index("gate_wood",-1)
	check("重なる物の理由が表示され、二度目は置けない",not ed._placement_reason(index,c,sites).is_empty() and not ed.place_object("gate_wood",c))
	var hole := c + Vector2i(2,0)
	ed.map.void_cells.resize(ed.map.width*ed.map.height)
	ed.map.void_cells[ed.map.idx(hole)]=1
	sites=[hole]
	check("空白には足場がなく置けない",ed._placement_reason(index,hole,sites)=="足場がない" and not ed.place_object("gate_wood",hole))
	var wall := Vector2i(20,12)
	index=ed._placement_index("flag_blue",-1)
	check("城壁の高さに合わせた旗を、下見と同じ高さに積める",index.support.get(wall,0)==9 and ed.place_object("flag_blue",wall) and ed.map.objects.back().base==9)
	var edge := Vector2i(31,23)
	var house: Dictionary = ed.make_object("house",edge,-1,0)
	check("大きな物の一部が地図から出ると置けない",ed._placement_reason(ed._placement_index("house",-1),edge,ed.map.object_cells(house))=="地図の外" and not ed.place_object("house",edge))
	var forest := Vector2i(23,17)
	ed.map.terrain_defs.forest.auto_objects = {"types":[{"id":"rock_big","weight":1}],"density":1.0,"seed":17,"edge_distance":0}
	ed.map.terrain[ed.map.idx(forest)] = "forest"
	ed.map.refresh_auto_objects()
	var displaced: bool = not ed.map._open(forest)
	var expected: Array[bool] = preview.gate_entries(ed,forest)
	check("門で消える自動の岩を除いた入口が確定後と一致",displaced and expected.count(true)==4 and ed.place_object("gate_wood",forest) and expected==preview.gate_entries(ed,forest))
	await finish("物の配置の下見")
