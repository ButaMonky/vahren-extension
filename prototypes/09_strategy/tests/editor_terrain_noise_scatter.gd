# 草地の上に林を散らし、真上・斜めそれぞれの表示色と全マスの地形を確定前後で比較する。
extends "res://tests/editor_terrain_palette.gd"

const LABEL := "ノイズで地形を散らす"


func open_scatter():
	await choose("フィルター", LABEL)
	var dialog = ed.get_node_or_null("TerrainNoiseScatter")
	check("フィルターから下見を開く", dialog != null and dialog.visible)
	return dialog


# 表示領域内の各マスの中心色を画面から読む。双方の投影で同じマスを追跡する。
func screen_samples(side: String, frame: Image) -> PackedColorArray:
	var colors := PackedColorArray()
	var pane = ed.split_view.pane(side)
	var bounds: Rect2 = ed.split_view.area(side).grow(-8)
	for y in range(5,19):
		for x in range(8,24):
			var cell := Vector2i(x,y)
			var pos: Vector2 = pane.global_position + pane.project(Vector2(cell)+Vector2.ONE*0.5, ed.map.h_at(cell))
			if bounds.has_point(pos): colors.append(frame.get_pixelv(Vector2i(pos)))
	return colors


func frame_image() -> Image:
	await settle()
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920,1080)
	var pointer := root.get_mouse_position()
	temp_dir = OS.get_temp_dir().path_join("terrain-noise-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()
	ed.terrain_library_root = temp_dir.path_join("library")
	ed.refresh_world_terrains()
	ed.set_mode("terrain")
	ed.begin_edit()
	for y in ed.map.height:
		for x in ed.map.width:
			ed.set_cell(Vector2i(x,y), "grass", 60 + y / 6, -1)
	ed.end_edit()
	ed.layer_stack.add(ed)
	var mask = ed.selection_mask
	mask.active = true
	for y in range(2,22):
		for x in range(2,30): mask.set_value(Vector2i(x,y), 1.0)
	ed.mask_enabled = true
	ed.mask[ed.map.idx(Vector2i(15,12))] = 1
	ed.split_view.set_enabled(true)
	ed.look_at_cell(Vector2(16,12))
	await settle()
	await click_button(ed._height_ui.palette_view, "PaletteTile_forest")
	var types: Array = ed.map.terrain.duplicate()
	var heights: PackedInt32Array = ed.map.heights.duplicate()
	var layer: Dictionary = ed.layer_stack.layers[1].duplicate(true)
	var dialog = await open_scatter()
	if dialog:
		dialog.threshold_input.value = 100
		var empty := await frame_image()
		check("100%では元の草地を全て保持", ed.map.terrain == types)
		dialog.seed_input.value = 21
		dialog.scale_input.value = 9
		dialog.threshold_input.value = 50
		var preview := await frame_image()
		var seen: Array = ed.map.terrain.duplicate()
		var dims := Vector2i(ed.map.width, ed.map.height)
		var field: PackedFloat32Array = ed.layer_stack.compositor().noise_field(Rect2i(Vector2i.ZERO,dims),{"seed":21,"scale":9})
		var expected := types.duplicate()
		var count := 0
		var square := false
		for i in field.size():
			var cell := Vector2i(i % dims.x,i / dims.x)
			if field[i] > 0.5 and mask.value(cell) >= 0.5 and ed.mask[i] == 0:
				expected[i] = "forest"
				count += 1
				if cell.x>0 and cell.y>0 and expected[i-1]=="forest" and expected[i-dims.x]=="forest" and expected[i-dims.x-1]=="forest": square = true
		check("しきい値を超え選択と守りを通ったマスだけが林", count>0 and count<field.size() and seen==expected)
		check("林が2×2以上のまとまりで生える", square)
		check("下見中の自動保存を保留", ed.autosave.busy())
		check("下見でも高さとレイヤーの影響度を維持", ed.map.heights==heights and ed.layer_stack.layers[1].influence==layer.influence)
		check("2画面の下見を撮影", preview.save_png("user://terrain-noise-scatter.png")==OK)
		await click_in_popup(dialog.get_ok_button())
		var applied := await frame_image()
		for side in ["top","iso"]:
			var before := screen_samples(side,empty)
			var after := screen_samples(side,preview)
			check(side+"の草地に林の下見が表示される", after.size()>0 and before!=after)
			check(side+"の下見と適用後の各マスの中心色が一致", after==screen_samples(side,applied))
		check("適用で窓が閉じ、地形・高さが下見と全マス一致", not ed.has_node("TerrainNoiseScatter") and ed.map.terrain==expected and ed.map.heights==heights)
		print("照合した地図 %dマス、林 %dマス" % [field.size(),count])
		ed.undo()
		check("1回で元の草地と空のレイヤーに戻る", ed.map.terrain==types and ed.layer_stack.layers[1].terrain==layer.terrain)
		ed.redo()
		check("やり直しで林と元の高さを復元", ed.map.terrain==expected and ed.map.heights==heights)
		ed.layer_stack.select(ed,0)
		dialog = await open_scatter()
		if dialog:
			dialog.threshold_input.value = 0
			await settle()
			await click_in_popup(dialog.get_cancel_button())
			check("背景でキャンセルすると元の地形に戻る", ed.map.terrain==expected and ed.layer_stack.layers[0].terrain==types and ed.map.heights==heights)
		ed.layer_stack.groups.add_group(ed)
		await choose("フィルター", LABEL)
		check("グループ自体には書き込まない", not ed.has_node("TerrainNoiseScatter") and ed.map.terrain==expected)
	ed.queue_free()
	await settle()
	root.warp_mouse(pointer)
	print("ノイズで地形を散らす：成功 %d、失敗 %d" % [ok,ng])
	quit(int(ng!=0))
