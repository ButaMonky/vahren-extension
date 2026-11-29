# 7筆後の大きさで作成時間を測り、同じ色の連続と細かい模様で従来の画像と照合する。
extends "res://tests/editor_layered_growth.gd"

func grid(width:int,height:int):
	var m = ed.BattleMap.new()
	m.width = width
	m.height = height
	m.terrain_defs = ed.data.terrains
	m.terrain.resize(width*height)
	m.heights.resize(width*height)
	m.blocked.resize(width*height)
	return m

func _initialize() -> void:
	await settle()
	temp_dir = OS.get_temp_dir().path_join("vahren-mini-sampling-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	var previous = ed.map
	var m = grid(554,512)
	for y: int in m.height:
		for x: int in m.width:
			var i: int = y*m.width+x
			m.terrain[i] = "grass" if x<512 else "sand"
			m.heights[i] = 17 if x<512 else 137
	ed.minimap.hide()
	ed.map = m
	var view := {"sim":{"map":m,"n":0}}
	var times := PackedFloat64Array()
	for i in 5:
		var start := Time.get_ticks_usec()
		ed.minimap.setup(view,ed.camera,m.terrain_defs)
		times.append((Time.get_ticks_usec()-start)/1000.0)
	print("ミニマップ ms ",times)
	check_large_minimap()

	m = grid(517,289)
	for y: int in m.height:
		for x: int in m.width:
			var i: int = y*m.width+x
			var band: int = x if y%3 else x/40
			m.terrain[i] = "grass" if band%2 else "sand"
			m.heights[i] = (band*19+y*7)%256
			m.blocked[i] = int((band+y)%5 == 0)
	ed.map = m
	ed.minimap.setup({"sim":{"map":m,"n":0}},ed.camera,m.terrain_defs)
	check_large_minimap()
	ed.map = previous
	ed.queue_free()
	await settle()
	for file in DirAccess.get_files_at(temp_dir): DirAccess.remove_absolute(temp_dir.path_join(file))
	DirAccess.remove_absolute(temp_dir)
	print("ミニマップの境界と陰影：成功 %d、失敗 %d" % [ok,ng])
	quit(int(ng>0))
