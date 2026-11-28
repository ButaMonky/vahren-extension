# 地図の形の一筆を、同じ寸法・位置・実入力で計測する。
# 描き始めから確定するまでの処理時間と、描画の完了までの時間を分けて記録する。
extends "res://tests/editor_split_view.gd"

# 作業用設定を分け、計測後に窓と一時ファイルを片付ける。
func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920,1080)
	var pointer := root.get_mouse_position()
	temp_dir = OS.get_temp_dir().path_join("vahren-footprint-speed-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()
	await measure_footprint()
	split = ed.split_view
	await large_brushes()
	await spaced_strokes()
	root.warp_mouse(pointer)
	ed.queue_free()
	await settle()
	for file in DirAccess.get_files_at(temp_dir): DirAccess.remove_absolute(temp_dir.path_join(file))
	DirAccess.remove_absolute(temp_dir)
	print("地図の形と境目の試験：成功 %d、失敗 %d" % [ok,ng])
	quit(int(ng > 0))

# 整地した中央を横に四マス引き、空白にする・地面に戻す操作を交互に行う。
func measure_footprint() -> void:
	ed.replace_map(ed.BattleMap.blank_dict(256,256),false)
	ed.set_mode("height")
	ed.set_view_mode("top")
	ed._height_ui.select_tool("footprint")
	var cpu := PackedFloat64Array()
	var frame := PackedFloat64Array()
	var center := Vector2i(128,128)
	for i in 5:
		ed.camera.zoom = Vector2.ONE
		ed.look_at_cell(Vector2(center))
		ed.camera.force_update_scroll()
		ed.set_brush_diameter(25)
		await settle()
		var p := pos_at(center)
		var q := pos_at(center + Vector2i(4,0))
		var remove := i % 2 == 0
		await motion(p,root.get_mouse_position(),false,remove)
		await RenderingServer.frame_post_draw
		var start := Time.get_ticks_usec()
		mouse(p,true,remove)
		drag_event(p,q)
		mouse(q,false,remove)
		var returned := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		frame.append((Time.get_ticks_usec()-start)/1000.0)
		cpu.append((returned-start)/1000.0)
		check("実入力の一筆 %d 回目の両端" % (i+1),ed.map.is_void(center) == remove and ed.map.is_void(center+Vector2i(4,0)) == remove)
	print("地図の形 256×256・直径25・4マスの一筆（ms） 入力処理 ",cpu," ／ 描画完了 ",frame)

# 同じ回転した長方形を四つの画面で押し、描画・編集結果・履歴の往復を検査する。
func large_brushes() -> void:
	ed.replace_map(ed.BattleMap.blank_dict(64,64),false)
	var c := Vector2i(31,31)
	var far := c + Vector2i(0,21)
	var outside := c + Vector2i(21,0)
	for layout: String in ["真上","斜め","左","右"]:
		var dual := layout in ["左","右"]
		var side := "top" if layout in ["真上","左"] else "iso"
		split.set_enabled(dual)
		if dual: split.activate_kind(side)
		else: ed.set_view_mode(side)
		ed.look_at_cell(Vector2(c)+Vector2.ONE*.5)
		ed.camera.force_update_scroll()
		for id: String in ["footprint","edge_slope"]:
			ed.edge_slope.method = 1
			ed.edge_slope.value = 2
			ed._height_ui.select_tool(id)
			ed._height_ui._choose_brush(ed._height_ui.Catalog.BRUSH_IDS.find("square"))
			ed._height_ui._paint.aspect = 2.0
			ed._height_ui._paint.angle = 90.0
			ed.set_brush_diameter(64)
			await settle()
			var p := screen_at(side,c) if dual else pos_at(c)
			await motion(p,root.get_mouse_position(),false,id=="footprint")
			var old := await rendered()
			var count := ed.history.undo_count()
			mouse(p,true,id=="footprint")
			await settle()
			var preview := await rendered()
			var views: Array = SIDES if dual else [side]
			for view_side: String in views:
				var area: Rect2 = section_rect(view_side) if dual else ed._map_space.get_global_rect()
				check(layout+"から"+view_side+"に"+id+"の下見を描画",changed_pixels(old,preview,area.grow(-8),2)>0)
			if id=="footprint": check(layout+"の地図の形は確定前",not ed.map.is_void(far) and ed.footprint.pending.has(far))
			else: check(layout+"の境目は確定前",edge_at(far)==0 and ed.edge_slope.changed.has(Vector3i(far.x,far.y,0)))
			mouse(p,false,id=="footprint")
			await settle()
			if id == "footprint":
				var committed := await rendered()
				var sample_cell := c + Vector2i(0,6)
				for view_side: String in views:
					var point := screen_at(view_side,sample_cell) if dual else pos_at(sample_cell)
					var region := Rect2(point-Vector2(3,3),Vector2(6,6))
					check(layout+"から"+view_side+"に確定した空白を表示",changed_pixels(old,committed,region)>0)
			check(layout+"の直径64・回転した"+id,brush_value(id,far) and not brush_value(id,outside) and ed.history.undo_count()==count+1)
			ed.undo()
			check(layout+"の"+id+"を取り消す",not brush_value(id,far))
			ed.redo()
			check(layout+"の"+id+"をやり直す",brush_value(id,far))
			ed.undo()
			await settle()
	split.set_enabled(false)

# 右隣との境目に入っている指定を調べる。
func edge_at(cell: Vector2i) -> int:
	return ed.map.borders.get_value(cell,cell+Vector2i.RIGHT,ed.map.width)

# 二つの道具で同じ位置に効果が届いたかを比べる。
func brush_value(id: String, cell: Vector2i) -> bool:
	return ed.map.is_void(cell) if id=="footprint" else edge_at(cell)==2

# イベントごとに間隔をリセットすると途切れる経路を、小分けに送る。
func spaced_strokes() -> void:
	ed.set_view_mode("top")
	ed.look_at_cell(Vector2(32,32))
	ed.camera.force_update_scroll()
	for id: String in ["footprint","edge_slope"]:
		ed.edge_slope.method = 1
		ed.edge_slope.value = 2
		ed._height_ui.select_tool(id)
		ed._height_ui._choose_brush(ed._height_ui.Catalog.BRUSH_IDS.find("round"))
		ed._height_ui._paint.aspect = 1.0
		ed._height_ui._paint.angle = 0.0
		ed._height_ui._paint.spacing = 300.0
		ed.set_brush_diameter(3)
		await settle()
		var p := pos_at(Vector2i(22,32))
		await motion(p,root.get_mouse_position(),false,id=="footprint")
		mouse(p,true,id=="footprint")
		for x in [27,32,40]:
			var next := pos_at(Vector2i(x,32))
			drag_event(p,next)
			p = next
		mouse(p,false,id=="footprint")
		await settle()
		check(id+"を9マスおきに押す",brush_value(id,Vector2i(22,32)) and brush_value(id,Vector2i(31,32)) and brush_value(id,Vector2i(40,32)) and not brush_value(id,Vector2i(26,32)) and not brush_value(id,Vector2i(35,32)))
		ed.undo()
