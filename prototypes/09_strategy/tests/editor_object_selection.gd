# 実画面で物をクリックし、占有範囲を囲む。真上と斜めのどちらからも操作し、
# 選択だけでは地形・高さ・物・地図の履歴が変わらないことを確かめる。
extends "res://tests/editor_split_overlays.gd"

# テスト用の平地で、地図の頂点を各画面の入力位置に変換する。
func vertex(p: Vector2, side: String) -> Vector2:
	var height: int = ed.map.h_at(Vector2i(p.floor()))
	if not ed.split_view.enabled: return ed.get_canvas_transform() * ed.to_screen(p.x,p.y,height)
	var pane = ed.split_view.pane(side)
	return pane.global_position + pane.project(p,height)

# 押下・移動・解放を実際のビューポートに送る。
func select_frame(a: Vector2,b: Vector2) -> void:
	await motion(a,root.get_mouse_position())
	mouse(a,true)
	drag_event(a,b)
	mouse(b,false)
	await settle()

func _initialize() -> void:
	await launch()
	var raw: Dictionary = ed.BattleMap.blank_dict(32,24)
	raw.objects = [{"id":"house","x":14,"y":11},{"id":"wall_stone","x":19,"y":12,"h":9},
		{"id":"tree_round","x":19,"y":12}]
	ed.replace_map(raw,false)
	ed.set_mode("object")
	await settle()
	var tool = ed.tools[ed.tool_i]
	var entry: Button = ed.find_child("ObjectSelectToggle",true,false)
	await tap(entry.get_global_rect().get_center())
	var selection = tool.object_selection
	check("上の帯から物の選択に入れ、標準は全体を囲む方式",tool.mode == tool.Mode.SELECT and not selection.partial)
	var history: int = ed.history.undo_count()
	var before: Dictionary = ed.map.to_dict()
	for side: String in ["single-top","single-iso","top","iso"]:
		if side.begins_with("single"):
			ed.set_view_mode(side.trim_prefix("single-"))
		else:
			ed.split_view.set_enabled(true)
			if side=="top":
				ed.split_view.activate_kind("iso")
				ed.set_zoom_scale(2)
				await settle()
			ed.split_view.activate_kind(side)
		ed.set_zoom_scale(2)
		await settle()
		ed.look_at_cell(Vector2(17,12))
		await settle()
		# 2×2の家を4頂点から求めた画面枠で囲む。右から左へ引いても同じ。
		var box := Rect2(vertex(Vector2(14,11),side),Vector2.ZERO)
		for p: Vector2 in [Vector2(16,11),Vector2(16,13),Vector2(14,13)]: box=box.expand(vertex(p,side))
		box = box.grow(1.5)
		var center := vertex(Vector2(15,12),side)
		selection.partial = false
		await select_frame(center-Vector2(4,3),center+Vector2(4,3))
		check(side+"・物の一部だけが枠に入った時は選ばない",selection.selected.is_empty())
		var choice: OptionButton = ed.find_child("ObjectFrameRule",true,false)
		choice.select(1)
		choice.item_selected.emit(1)
		await select_frame(center+Vector2(4,3),center-Vector2(4,3))
		check(side+"・枠が家の内側でも「一部」で選べる",selection.selected == [0])
		choice.select(0)
		choice.item_selected.emit(0)
		await select_frame(box.end,box.position)
		check(side+"・全体を囲むと2×2の家を選ぶ",selection.selected == [0])
		var stack := vertex(Vector2(19.5,12.5),side)
		await tap(stack)
		check(side+"・同じ足元の手前の木を指して選ぶ",selection.selected == [2] and ed.tool_cursor.current=="section-hand")
		await tap(stack)
		check(side+"・同じ位置の二打目で下の城壁を選ぶ",selection.selected == [1])
		if side.ends_with("iso"):
			# 平地より上にある樹冠を、描画用の足元と倍率から指す。
			var scale_factor: float = ed.split_view.pane(side).zoom_value if ed.split_view.enabled else ed.camera.zoom.x
			var crown := stack - Vector2(0,ed.view.step*9 + 25) * scale_factor
			await tap(crown)
			check(side+"・足元から離れた樹冠の絵でも木を選ぶ",selection.selected == [2])
		var group := box
		for p: Vector2 in [Vector2(19,12),Vector2(20,12),Vector2(20,13),Vector2(19,13)]: group=group.expand(vertex(p,side))
		group=group.grow(2)
		await select_frame(group.position,group.end)
		check(side+"・家と積み重なった二つの物をまとめて選ぶ",selection.selected == [0,1,2])
		await tap(vertex(Vector2(15,12),side))
		if side=="top":
			await motion(Vector2(25,25),root.get_mouse_position())
			var regions: Array[Rect2] = []
			for k: String in ["top","iso"]:
				var near := vertex(Vector2(15,12),k)
				regions.append(Rect2(near-Vector2(34,24),Vector2(68,48)))
			var shown: Array[PackedByteArray]=[]
			for region in regions: shown.append(await snap(region))
			var screenshot := OS.get_environment("VAHREN_OBJECT_SELECTION_PNG")
			if not screenshot.is_empty(): root.get_texture().get_image().save_png(screenshot)
			await tap(vertex(Vector2(10,16),side))
			for i in regions.size():
				check("選んだ家の輪郭が"+["真上","斜め"][i]+"に描かれる",await snap(regions[i])!=shown[i])
	check("選択操作は地図と履歴とマス選択を変えない",ed.history.undo_count()==history and ed.map.to_dict()==before and not ed.selection_mask.active)
	await key(KEY_ESCAPE)
	await tap(vertex(Vector2(19.5,12.5),"iso"))
	await tap(vertex(Vector2(19.5,12.5),"iso"))
	var reuse: Button = ed.find_child("PlaceSelectedObject",true,false)
	await tap(reuse.get_global_rect().get_center())
	check("選んだ城壁と同じ高さの配置に戻る",tool.mode==tool.Mode.PLACE and tool.current=="wall_stone" and tool.height==9)
	await finish("物を選ぶ")
