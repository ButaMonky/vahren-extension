extends "res://tests/editor_paint_engine.gd"

func click_input(pos: Vector2,down: bool) -> void:
	var e:=InputEventMouseButton.new()
	e.position=pos
	e.global_position=pos
	e.button_index=MOUSE_BUTTON_LEFT
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	e.pressed=down
	root.push_input(e,true)

func fingerprint(label:String) -> void:
	var ctx:=HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for data in [ed.map.heights.to_byte_array(),var_to_bytes(ed.map.terrain),ed.map.edge]:ctx.update(data)
	var expected:Dictionary={"brush": "4074a3230dd355879d55efe2c70075638b99027b80e8b91aa264fa4596b00984", "move": "dfd63a1d5f8758e74e4d9befa7dc0e11e3a9e6a3702b172d701b0086cbdf182d", "noise": "939baa3014d1aea22a6aef14bcf0caa74a4ae00b83ca72b5e374c1598df56a19", "open": "939baa3014d1aea22a6aef14bcf0caa74a4ae00b83ca72b5e374c1598df56a19", "air-top": "2447358089398199e3475b9a23751b1ce092084ca6cc087bf7ab3a8f93cb7d6a", "air-iso": "09167f925d4c1534118988fb497a2080c32b1afa68c01657f4a6fd80af36c06c"}
	check(label+"・変更前の全マスと一致",ctx.finish().hex_encode()==expected[label])

func _initialize() -> void:
	await settle()
	root.mode=Window.MODE_WINDOWED
	root.borderless=true
	root.size=Vector2i(1920,1080)
	temp_dir=OS.get_temp_dir().path_join("editor-large-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	ed.replace_map(ed.BattleMap.blank_dict(512,512),false)
	ed.set_mode("height")
	var s=ed.layer_stack
	for i in 9:
		var l:Dictionary=s.sheet("高さ %d"%i,Vector2i(512,512))
		l.heights.fill(10+i)
		l.influence.fill(0.4)
		s.layers.append(l)
	s.select(ed,9)
	ed.split_view.set_enabled(true)
	ed.split_view.activate_kind("top")
	ed.set_zoom_scale(0.125)
	ed.look_at_cell(Vector2(256.5,256.5))
	s.compose(ed,Rect2i(0,0,512,512))
	ed._height_ui.select_tool("brush")
	ed.set_brush_diameter(128)
	ed._height_ui.set_paint_height(140)
	await settle()
	var pane=ed.split_view.pane("top")
	var pos:Vector2=pane.global_position+pane.project(Vector2(256.5,256.5),0)
	root.warp_mouse(pos)
	await settle()
	await RenderingServer.frame_post_draw
	var prior:int=ed.map.h_at(Vector2i(256,256))
	var start:=Time.get_ticks_usec()
	click_input(pos,true)
	click_input(pos,false)
	var input_ms:=(Time.get_ticks_usec()-start)/1000.0
	await RenderingServer.frame_post_draw
	var ms:=(Time.get_ticks_usec()-start)/1000.0
	print("描く %.3f ms（入力 %.3f ms）"%[ms,input_ms])
	check("直径128が中心を塗る",ed.map.h_at(Vector2i(256,256))!=prior)
	fingerprint("brush")
	ed._height_ui.select_tool("move")
	start=Time.get_ticks_usec()
	s.set_property(ed,9,"offset",Vector2i(2,1))
	var moved:=Time.get_ticks_usec()
	await RenderingServer.frame_post_draw
	print("移動内訳 合成 %.3f ms 表示待ち %.3f ms"%[(moved-start)/1000.0,(Time.get_ticks_usec()-moved)/1000.0])
	print("移動 %.3f ms"%((Time.get_ticks_usec()-start)/1000.0))
	fingerprint("move")
	start=Time.get_ticks_usec()
	preload("res://scripts/editor/height_noise.gd").show_noise(ed,{"target":1,"seed":9182},true)
	var applied:=Time.get_ticks_usec()
	await RenderingServer.frame_post_draw
	print("ノイズ内訳 生成・適用 %.3f ms 表示待ち %.3f ms"%[(applied-start)/1000.0,(Time.get_ticks_usec()-applied)/1000.0])
	print("ノイズ %.3f ms"%((Time.get_ticks_usec()-start)/1000.0))
	fingerprint("noise")
	var file:=temp_dir.path_join("large.work.json")
	start=Time.get_ticks_usec()
	var doc_text:String=ed.files.work_text()
	var encoded:=Time.get_ticks_usec()
	var written:bool=ed.files.write_text(file,doc_text)
	print("保存内訳 辞書・圧縮・文字列 %.3f ms 書込 %.3f ms"%[(encoded-start)/1000.0,(Time.get_ticks_usec()-encoded)/1000.0])
	print("保存 %.3f ms"%((Time.get_ticks_usec()-start)/1000.0))
	var disk:=FileAccess.open(file,FileAccess.READ)
	print("作業ファイル %d bytes"%disk.get_length())
	disk.close()
	start=Time.get_ticks_usec()
	var content:=FileAccess.get_file_as_string(file)
	var read_done:=Time.get_ticks_usec()
	var decoded=JSON.parse_string(content)
	var parsed:=Time.get_ticks_usec()
	var fields=preload("res://scripts/editor/work_archive.gd").unpack(decoded.editor_layers)
	print("開く内訳 読込 %.3f ms JSON %.3f ms 展開 %.3f ms"%[(read_done-start)/1000.0,(parsed-read_done)/1000.0,(Time.get_ticks_usec()-parsed)/1000.0])
	fields={};decoded={};content=""
	start=Time.get_ticks_usec()
	var opened:int=ed.open_tab(file)
	await RenderingServer.frame_post_draw
	print("開く %.3f ms"%((Time.get_ticks_usec()-start)/1000.0))
	check("512×512・10枚の往復",written and opened>=0 and ed.map.width==512 and ed.layer_stack.layers.size()==10)
	fingerprint("open")
	ed.replace_map(ed.BattleMap.blank_dict(96,64),false)
	ed._height_ui.select_tool("airbrush")
	ed._height_ui.set_paint_height(90)
	ed.set_brush_diameter(17)
	for kind in ["top","iso"]:
		ed.split_view.set_enabled(true)
		ed.split_view.activate_kind(kind)
		ed.look_at_cell(Vector2(45.5,30.5))
		await settle()
		var canvas=ed.split_view.pane(kind)
		var mouse_pos:Vector2=canvas.global_position+canvas.project_ground(Vector2(45.5,30.5))
		root.warp_mouse(mouse_pos)
		await settle()
		await RenderingServer.frame_post_draw
		start=Time.get_ticks_usec()
		click_input(mouse_pos,true);click_input(mouse_pos,false)
		var input_done:=Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		print("エアブラシ %s 入力 %.3f ms 描画まで %.3f ms"%[kind,(input_done-start)/1000.0,(Time.get_ticks_usec()-start)/1000.0])
		fingerprint("air-"+kind)
	for kind in ["top","iso"]:
		ed.split_view.activate_kind(kind)
		ed._height_ui.select_tool("move")
		ed.layer_stack.add(ed)
		ed.layer_ops.move_mode=1
		ed.look_at_cell(Vector2(40.5,25.5))
		await settle()
		var pane_move=ed.split_view.pane(kind)
		var from:Vector2=pane_move.global_position+pane_move.project_ground(Vector2(40.5,25.5))
		var to:Vector2=pane_move.global_position+pane_move.project_ground(Vector2(43.5,26.5))
		await motion(from,root.get_mouse_position())
		mouse(from,true);drag_event(from,to);mouse(to,false);await settle()
		check(kind+"・移動ツールでドラッグ",ed.layer_stack.layers.back().offset==Vector2i(3,1))
	ed.queue_free()
	await settle()
	DirAccess.remove_absolute(file);DirAccess.remove_absolute(temp_dir)
	print("高速化と全マス：成功 %d、失敗 %d"%[ok,ng])
	quit(int(ng>0))
