# レイヤーの編集、合成、選択、タブをまたぐ貼り付け、移動と履歴を検査する。
extends "res://tests/editor_paint_engine.gd"

func _initialize() -> void:
	await settle()
	temp_dir = OS.get_temp_dir().path_join("layers-ops-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()
	var o = ed.layer_ops
	var s = ed.layer_stack
	var levels := []
	for fill in 4:
		o.create(ed,"試験",Vector2i(4,4),fill,0,1)
		var l: Dictionary = s.layers[s.selected]
		levels.append(l.heights[0] if l.influence[0] else -1.0)
	check("追加時の4つの中身",levels == [-1.0,float(ed._height_ui.sea_level()),float(ed._height_ui.foreground_height),float(ed._height_ui.background_height)])
	var n: int = s.layers.size()
	o.command(ed,"レイヤーの複製")
	s.set_property(ed,s.selected,"name","複製")
	o.command(ed,"下へ")
	check("複製・改名・順番",s.layers.size()==n+1 and s.layers[n-1].name=="複製")
	o.command(ed,"レイヤーの削除")
	ed.undo()
	check("削除を元に戻せる",s.layers.size()==n+1)
	var blends := true
	for title in ["下のレイヤーと統合","見えているレイヤーを重ねて新しいレイヤーに","見えているレイヤーの統合","画像の統合"]:
		var before: Dictionary = ed.map.to_dict()
		o.command(ed,title)
		blends = blends and ed.map.to_dict()==before
		ed.undo()
	check("4つの統合で見た目を保持",blends)
	var m := EditorSelectionMask.new(Vector2i(ed.map.width,ed.map.height))
	m.active = true
	m.set_value(Vector2i(1,1),0.5)
	m.set_value(Vector2i(2,1),1)
	ed.apply_selection(m,"選択")
	o.copy_cells(ed)
	ed.new_tab(12,12)
	o.paste(ed,true)
	s=ed.layer_stack
	check("別タブの貼り付けは選択の濃淡を持つ移動中のレイヤー",s.layers.size()==2 and s.layers[1].offset==Vector2i(1,1) and s.layers[1].influence[0]==0.5 and ed._height_ui.selected_id=="move")
	var combinations := true
	for how in ["replace","add","subtract","intersect"]:
		ed.selection_ui.mode=how
		var expected = ed.selection_mask.copy()
		var ink := EditorSelectionMask.new(Vector2i(12,12))
		ink.active=true
		ink.set_value(Vector2i(1,1),0.5)
		ink.set_value(Vector2i(2,1),1)
		expected.combine(ink,how)
		o.command(ed,"影響度を選択範囲に")
		combinations = combinations and ed.selection_mask.values==expected.values
	check("影響度を選択にする4つのモード",combinations)
	var shift := InputEventKey.new()
	shift.keycode=KEY_RIGHT
	shift.shift_pressed=true
	o.key(ed,shift)
	var moved: bool = s.layers[1].offset==Vector2i(11,1)
	ed.undo()
	s.set_property(ed,1,"lock_position",true)
	o.key(ed,shift)
	check("マスによる移動、取り消し、位置の鍵と背景",moved and s.layers[1].offset==Vector2i(1,1) and o.hit(ed,Vector2i(1,1))==1 and not o.movable(ed,0))
	o.command(ed,"固定")
	check("貼ったものを背景に固定",s.layers.size()==1)
	var image_dir := ProjectSettings.globalize_path("user://TASK-066")
	DirAccess.make_dir_recursive_absolute(image_dir)
	ed._height_ui.panels.set_state("right","normal",false)
	await settle()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(image_dir.path_join("layers.png"))
	ed.queue_free()
	await settle()
	print("レイヤー操作の試験：成功 %d、失敗 %d"%[ok,ng])
	quit(0 if ng==0 else 1)
