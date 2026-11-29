# 余白からの選択を、単画面と二画面の両方で入力して調べる。
# 楕円の判定には、切り取る前の中心・半径から求めた期待値を使う。
extends RefCounted

const Surface := preload("res://scripts/editor/selection_projection.gd")


# 同じ画面に投影した押下・解放をエディターの入力口へ渡す。
static func button(ed, point: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = Surface.screen_point(ed,point)
	event.global_position = event.position
	ed._input(event)
	if pressed: ed._unhandled_input(event)


# 標準の矩形・楕円を選び直し、前の形の取っ手をつかまない状態に戻す。
static func start_tool(ed, tool: String) -> void:
	ed._height_ui.select_tool(tool)
	ed.selection_ui.reset(ed)
	ed.selection_ui.antialias = false
	ed.selection_ui.rounded = false
	ed.selection_ui.feathered = false
	ed.selection_ui.mode = "replace"


# 高さ4の平地に対し、左右・上の余白から操作する。
static func run(ed, check: Callable, mode_name := "height") -> void:
	ed.split_view.set_enabled(false)
	ed.replace_map(ed.BattleMap.blank_dict(12,10),false)
	ed.set_mode(mode_name)
	for split in [false,true]:
		ed.split_view.set_enabled(split)
		for view_kind: String in ["top","iso"]:
			ed.set_view_mode(view_kind)
			ed.set_zoom_scale(ed.minimum_zoom())
			await ed.get_tree().process_frame
			ed.look_at_cell(Vector2(6,5))
			ed.camera.force_update_scroll()
			await ed.get_tree().process_frame
			var label := ("二画面" if split else "単画面")+view_kind
			start_tool(ed,"rect")
			button(ed,Vector2(-3.5,1.5),true)
			button(ed,Vector2(2.5,3.5),false)
			check.call(label+"・余白を始点にした矩形",ed.selection_mask.bounds()==Rect2i(0,1,3,3))
			start_tool(ed,"ellipse")
			button(ed,Vector2(-3.5,0.5),true)
			button(ed,Vector2(3.5,7.5),false)
			var matches := true
			for y in ed.map.height:
				for x in ed.map.width:
					var inside := Vector2(x+0.5,y+0.5).distance_squared_to(Vector2(0,4))<=16
					if (ed.selection_mask.value(Vector2i(x,y))>0)!=inside: matches=false
			check.call(label+"・余白を含む円の中心と半径を保つ",matches)
			start_tool(ed,"free")
			for point in [Vector2(-2,2),Vector2(3,2),Vector2(3,5),Vector2(-2,5),Vector2(-2,2)]:
				button(ed,point,true)
				button(ed,point,false)
			check.call(label+"・自由選択を余白の始点で閉じる",ed.selection_ui.freehand.points.is_empty() and ed.selection_mask.bounds()==Rect2i(0,2,3,3))
			start_tool(ed,"scissors")
			for point in [Vector2(-2.5,-2.5),Vector2(14.5,-2.5),Vector2(14.5,12.5),Vector2(-2.5,12.5)]:
				button(ed,point,true)
				button(ed,point,false)
			ed.selection_extras.commit_scissors()
			check.call(label+"・はさみの全頂点が外でも地図を囲める",ed.selection_mask.values.count(1.0)==120)
			var before_values: PackedFloat32Array = ed.selection_mask.values.duplicate()
			start_tool(ed,"fuzzy")
			var before: int = ed.history.undo_count()
			button(ed,Vector2(-2.5,2.5),true)
			button(ed,Vector2(-2.5,2.5),false)
			check.call(label+"・地図外をファジー選択の見本にしない",ed.history.undo_count()==before and ed.selection_mask.values==before_values)
	ed.split_view.set_enabled(false)
	if mode_name == "terrain": return
	ed.set_mode("terrain")
	ed._select_tool(ed._tool_numbers.tool_select)
	ed.selection_tool().terrain_choice = 0
	for split in [false,true]:
		ed.split_view.set_enabled(split)
		for view_kind: String in ["top","iso"]:
			ed.set_view_mode(view_kind)
			ed.set_zoom_scale(ed.minimum_zoom())
			await ed.get_tree().process_frame
			ed.look_at_cell(Vector2(6,5))
			ed.camera.force_update_scroll()
			await ed.get_tree().process_frame
			button(ed,Vector2(-2.5,3.5),true)
			button(ed,Vector2(13.5,4.5),false)
			check.call("地形・二画面%s・%s・余白から余白へ帯状に選択"%[split,view_kind],ed.selection_mask.bounds()==Rect2i(0,3,12,2))
			button(ed,Vector2(-4.5,1.5),true)
			button(ed,Vector2(-1.5,6.5),false)
			check.call("地形・二画面%s・%s・地図に掛からない矩形は空"%[split,view_kind],ed.selection_mask.active and ed.selection_mask.is_empty())
	ed.split_view.set_enabled(false)
