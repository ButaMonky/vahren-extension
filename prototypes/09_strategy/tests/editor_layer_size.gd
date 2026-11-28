extends "res://tests/editor_paint_engine.gd"

const SizeTools := preload("res://scripts/editor/layer_size.gd")

func _initialize() -> void:
	await settle()
	temp_dir = OS.get_temp_dir().path_join("layer-size-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()
	var s = ed.layer_stack
	var l: Dictionary = s.sheet("丘",Vector2i(4,2))
	l.offset = Vector2i(-1,1)
	l.heights = PackedFloat32Array([0,40,200,40,8,28,68,108])
	l.influence.fill(1)
	l.terrain = ["rock","water","rock","water","water","rock","water","rock"] as Array[String]
	l.has_terrain = true
	s.insert(ed,l,1,"丘")
	var samples := []
	var exact := true
	var history := true
	for method in 3:
		SizeTools.transform(ed,SizeTools.MENU[0],Vector2i(8,4),Vector2i.ZERO,method)
		var grown: Dictionary = s.layers[1]
		samples.append(grown.heights[3])
		exact = exact and grown.terrain[3] == "water" and (method != 0 or grown.heights[grown.heights.size()/2-4] == 200)
		ed.undo()
		history = history and s.layers[1] == l
	check("2倍・3種類の補間・最近傍の山頂と地形",exact and samples[0]!=samples[1] and samples[1]!=samples[2])
	SizeTools.command(ed,SizeTools.MENU[0])
	var dialog = ed.get_child(-1)
	var spins = dialog.find_children("*","SpinBox",true,false)
	var chain = dialog.find_children("*","CheckButton",true,false)[0]
	spins[0].value=2
	var linked: bool = spins[1].value==1
	chain.button_pressed=false
	spins[1].value=2
	dialog.confirmed.emit()
	dialog.hide()
	check("半分・縦横比の連動と解除",linked and s.layers[1].size==Vector2i(2,2))
	ed.undo()
	SizeTools.transform(ed,SizeTools.MENU[1],Vector2i(8,6),Vector2i(2,2))
	var padded: Dictionary = s.layers[1]
	var placed: bool = padded.influence[0]==0 and padded.heights[20]==200 and padded.offset==Vector2i(-3,-1)
	SizeTools.transform(ed,SizeTools.MENU[3])
	check("枠を広げて配置し、内容で切り抜く",placed and s.layers[1].size==l.size and s.layers[1].offset==l.offset and s.layers[1].heights==l.heights)
	ed.undo()
	ed.undo()
	SizeTools.transform(ed,SizeTools.MENU[2])
	check("地図の枠に揃える",s.layers[1].offset==Vector2i.ZERO and s.layers[1].size==Vector2i(ed.map.width,ed.map.height) and s.layers[1].heights[ed.map.width]==40)
	ed.undo()
	var moved := true
	for op in range(4,9):
		SizeTools.transform(ed,SizeTools.MENU[op])
		var changed: Dictionary = s.layers[1]
		moved = moved and changed.heights[[1,6,5,2,5][op-4]]==200
		ed.undo()
		history = history and s.layers[1]==l
	check("反転2方向・回転3方向",moved)
	check("枠・補間・向きを元に戻せる",history and s.layers[1]==l)
	preload("res://tests/layer_file_cases.gd").run(ed,func(label,passed): if label.begins_with("二つのファイル"): check("地図からはみ出す部分も保存・再読込で保持",passed))
	ed.queue_free()
	await settle()
	print("レイヤーサイズの試験：成功 %d、失敗 %d"%[ok,ng])
	quit(0 if ng==0 else 1)
