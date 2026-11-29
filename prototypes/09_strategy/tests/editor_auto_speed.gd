# 256四方をふつうの塗りつぶしで林にし、確定に伴う再配置と画面更新を計測する。
extends "res://tests/editor_gimp_keys.gd"

func _initialize() -> void:
	await settle()
	root.size=Vector2i(1920,1080)
	temp_dir=OS.get_temp_dir().path_join("forest-speed-%d"%Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	ed.replace_map(ed.BattleMap.blank_dict(256,256),false)
	ed.set_mode("terrain")
	ed.set_view_mode("top")
	ed.split_view.set_enabled(true)
	ed.split_view.look_at(Vector2(128,128))
	ed._height_ui.select_tool("fill")
	ed._height_ui.set_paint_terrain("forest")
	await settle()
	await RenderingServer.frame_post_draw
	var t0:=Time.get_ticks_usec()
	ed.begin_edit()
	var brush=ed.tools[ed._tool_numbers.tool_terrain]
	brush.paint_engine.fill(ed,Vector2i(128,128),"forest")
	var written:=Time.get_ticks_usec()
	ed.end_edit("林をすべて塗る")
	var flushed:=Time.get_ticks_usec()
	await RenderingServer.frame_post_draw
	var ms:=(Time.get_ticks_usec()-written)/1000.0
	print("林256×256・二画面　塗りつぶし %.2f ms　確定 %.2f ms　確定から描画完了 %.2f ms　木 %d 本"%[(written-t0)/1000.0,(flushed-written)/1000.0,ms,ed.map.auto_object_count()])
	check("65,536マス全部が林になり木が生えた",ed.map.terrain.count("forest")==65536 and ed.map.auto_object_count()>40000)
	check("林の全域の再描画が100ms以内",ms<=100)
	ed.queue_free()
	await settle()
	print("林の描き直し：成功 %d、失敗 %d"%[ok,ng])
	quit(int(ng>0))
