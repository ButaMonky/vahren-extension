# 512×512・10枚の地図を2画面で開き、直径13の筆で右端を続けて広げる。
# 各回の入力時間・描画完了時間と、履歴の保持・保存用地図を確かめる。
extends "res://tests/editor_split_view.gd"

func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920,1080)
	var pointer := root.get_mouse_position()
	temp_dir = OS.get_temp_dir().path_join("vahren-layered-growth-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	ed.new_tab(512,512)
	ed.set_mode("height")
	var stack = ed.layer_stack
	for i in 9:
		var layer: Dictionary = stack.sheet("高さ %d" % i,Vector2i(512,512))
		layer.heights.fill(10+i)
		layer.influence.fill(0.4)
		stack.layers.append(layer)
	stack.select(ed,9)
	split = ed.split_view
	split.set_enabled(true)
	split.activate_kind("top")
	ed.set_zoom_scale(0.5)
	stack.compose(ed,Rect2i(0,0,512,512))
	ed._height_ui.select_tool("footprint")
	ed.footprint.new_terrain = "sand"
	ed.footprint.new_height = 137
	ed.set_brush_diameter(13)
	var old_level: int = ed.map.h_at(Vector2i(511,256))
	var input := PackedFloat64Array()
	var drawn := PackedFloat64Array()
	for i in 7:
		var edge := Vector2i(ed.map.width-1,256)
		ed.look_at_cell(Vector2(edge)+Vector2.ONE*0.5)
		await settle()
		var p := screen_at("top",edge)
		await motion(p,root.get_mouse_position())
		await RenderingServer.frame_post_draw
		var start := Time.get_ticks_usec()
		mouse(p,true)
		mouse(p,false)
		input.append((Time.get_ticks_usec()-start)/1000.0)
		await RenderingServer.frame_post_draw
		drawn.append((Time.get_ticks_usec()-start)/1000.0)
		check("第%d筆で幅を6増やし、足した砂の高さが137" % (i+1), ed.map.width == 512+6*(i+1) and ed.map.h_at(edge+Vector2i(6,0))==137 and ed.map.terrain[ed.map.idx(edge+Vector2i(6,0))]=="sand")
	print("入力 ms ",input," ／ 描画完了 ms ",drawn)
	check_large_minimap()
	var saved: String = ed.BattleMap.dict_to_text(ed.map_for_save()).sha256_text()
	print("ゲーム用地図の SHA-256 ",saved)
	check("旧地面の合成高さと選択レイヤーを保持",old_level==ed.map.h_at(Vector2i(511,256)) and stack.selected==9)
	check("通常の履歴容量で7筆すべてを取り消せる",ed.history.undo_count()>=7)
	if ed.history.undo_count()>=7:
		for i in 7: ed.undo()
		check("7筆を取り消すと幅512",ed.map.width==512)
		for i in 7: ed.redo()
		check("7筆をやり直すと保存内容まで一致",ed.BattleMap.dict_to_text(ed.map_for_save()).sha256_text()==saved)
	await check_layer_edges()
	root.warp_mouse(pointer)
	ed.queue_free()
	await settle()
	for file in DirAccess.get_files_at(temp_dir): DirAccess.remove_absolute(temp_dir.path_join(file))
	DirAccess.remove_absolute(temp_dir)
	print("多層地図の外周追加：成功 %d、失敗 %d" % [ok,ng])
	quit(int(ng>0))

# 上層のはみ出し・分数のマスク・砂の縁を含む小地図で、保存結果と実際の縁の絵を照合する。
func check_layer_edges() -> void:
	var raw: Dictionary = ed.BattleMap.blank_dict(38,16)
	raw.terrain_overrides = {"grass":{"blend_priority":0.0},"sand":{"blend_priority":10.0,"blend_width":4.0}}
	raw.height.fill("40".repeat(38))
	ed.replace_map(raw,false)
	ed._height_ui.select_tool("footprint")
	var stack = ed.layer_stack
	var bg: Dictionary = stack.layers[0]
	var mask := PackedFloat32Array()
	mask.resize(38*16)
	mask.fill(1.0)
	mask[83] = 0.875
	bg.mask = mask
	bg.coverage = mask.duplicate()
	var upper: Dictionary = stack.sheet("はみ出した砂",Vector2i(6,3))
	upper.offset = Vector2i(-2,5)
	upper.terrain.fill("sand")
	upper.has_terrain = true
	upper.heights.fill(64.5)
	upper.influence.fill(1.0)
	stack.layers.append(upper)
	stack.select(ed,1)
	stack.compose(ed,stack.area(bg))
	stack.set_property(ed,1,"name","砂浜")
	ed.footprint.new_height = 64
	var states: Array[Dictionary] = [ed.map.to_dict()]
	for at: Vector2i in [Vector2i(-2,6),Vector2i(-1,5),Vector2i(45,7)]:
		ed.footprint.pending[at] = true
		ed.footprint.apply(ed)
		await settle()
		states.append(ed.map.to_dict())
	check("はみ出した上層の高さと地形が外周に現れる",ed.map.h_at(Vector2i(1,6))==65 and ed.map.terrain[ed.map.idx(Vector2i(1,6))]=="sand")
	var near: int = ed.map.idx(Vector2i(10,2))
	check("背景の小数のマスク・適用範囲を移動",stack.layers[0].mask[near]==0.875 and stack.layers[0].coverage[near]==0.875)
	var blends = ed.overview.blends
	var edges := blend_pixels(blends)
	ed.overview._build(ed)
	await settle()
	check("地形の縁を移した結果が全マスを描き直した絵と一致",blends._count>0 and edges==blend_pixels(ed.overview.blends))
	var layers: Dictionary = stack.export_layers().duplicate(true)
	for i in range(2,-1,-1):
		ed.undo()
		check("小地図の第%d筆の直前まで戻る" % (i+1),ed.map.to_dict()==states[i])
	ed.undo()
	check("拡張前のレイヤー編集まで取り消せる",stack.layers[1].name=="はみ出した砂")
	for i in 4: ed.redo()
	check("レイヤーと地図を保存する直前まで戻す",stack.export_layers()==layers and ed.map.to_dict()==states.back())
	var path := temp_dir.path_join("growth.work.json")
	ed.trim_void = false
	var written: bool = ed.files.write_text(path,ed.files.work_text())
	var reopened: int = ed.open_tab(path)
	check("作業地図を開き直しても全レイヤー・合成地図が同じ",written and reopened>=0 and ed.layer_stack.export_layers()==layers and ed.map.to_dict()==states.back())


# 素材の登録順が違っても比較できるよう、各マスが参照する実際の絵を調べる。
func blend_pixels(blends) -> Array:
	var values := []
	var patterns := {0:PackedByteArray()}
	for y in ed.map.height:
		for x in ed.map.width:
			var tile: Image = blends._indices[(y/blends._block)*blends._cols+x/blends._block]
			var id := int(tile.get_pixel(x%blends._block,y%blends._block).r)
			if not patterns.has(id):
				var origin: Vector2i = Vector2i(id%blends.COLUMNS,id/blends.COLUMNS)*blends.SIDE
				patterns[id] = blends._atlas.get_region(Rect2i(origin,Vector2i.ONE*blends.SIDE)).get_data()
			values.append(patterns[id])
	return values

# 大地図のミニマップを従来の座標式で別に描き、拡大後の全画素を照合する。
func check_large_minimap() -> void:
	var mini = ed.minimap
	var m = ed.map
	var size: Vector2i = mini._img.get_size()
	var reference := Image.create_empty(int(mini.MAX_W),ceili(size.y*mini._scale),false,Image.FORMAT_RGBA8)
	var peak := 1
	for h in m.heights: peak = maxi(peak,h)
	var palette := {}
	for id in m.terrain_defs: palette[id] = Color(String(m.terrain_defs[id].get("color","#808080")))
	for y in reference.get_height():
		for x in reference.get_width():
			var diff: float = ((x+.5)/mini._scale-mini._origin.x)/2.0
			var total: float = (y+.5)/mini._scale
			var c := Vector2i(floori((total+diff)*.5),floori((total-diff)*.5))
			if not m.in_bounds(c): continue
			var i: int = m.idx(c)
			var color: Color = palette.get(m.terrain[i],Color.GRAY)
			color = color.lightened(.35*clampf(float(m.heights[i])/peak,0,1))
			reference.set_pixel(x,y,color.darkened(.45) if m.blocked[i] else color)
	reference.resize(size.x,size.y,Image.INTERPOLATE_NEAREST)
	check("大地図のミニマップが従来の座標式の全画素と一致",reference.get_data()==mini._img.get_data())
