# 単画面・分割の各投影で、ガイドとメニューから始める地図操作を確認する。
extends "res://tests/editor_split_overlays.gd"

func _initialize() -> void:
	await launch()
	for kind in ["single-top","single-iso","top","iso"]:
		var single:bool=kind.begins_with("single")
		ed.split_view.set_enabled(not single)
		if single:ed.set_view_mode(kind.trim_prefix("single-"))
		else:ed.split_view.activate_kind(kind)
		ed.look_at_cell(Vector2(16,12))
		ed.set_bottom_panel(null)
		await settle()
		await guide_drag(kind)
		await symmetry_point(kind)
		await section_point(kind)
		await paste_preview(kind)
	await finish("ガイド・対称中心・断面・貼付の4表示")

# 定規と同じ投影から画面上のマウス位置を取る。
func projected(p:Vector2,kind:String) -> Vector2:
	if kind.begins_with("single"):return ed.screen_at_ground(p)
	var pane=ed.split_view.pane(kind)
	return pane.global_position+pane.project_ground(p)

# ガイドを押して離すまでの操作と、一度の取消で戻ることを確認する。
func guide_drag(kind:String) -> void:
	ed._height_ui.select_tool("move")
	ed.guides.shown=true
	ed.guides.edit([[0,12]])
	var first:=projected(Vector2(12,9.5),kind)
	var last:=projected(Vector2(17,9.5),kind)
	await motion(first,root.get_mouse_position())
	check(kind+" ガイド線を指すカーソル",ed.tool_cursor.resolve(ed,"move")=="guide-horizontal")
	var history:int=ed.history.undo_count()
	mouse(first,true)
	await motion(last,first,true)
	mouse(last,false)
	await settle()
	var lines:Array=ed.guides.items()
	check(kind+" ガイドを5マス移動",lines.size()==1 and absf(float(lines[0][1])-17)<.2 and ed.history.undo_count()==history+1)
	ed.undo()
	check(kind+" ガイドを元の位置に戻す",ed.guides.items()==[[0,12]])
	ed.guides.edit([])

# 地図メニューの「中心をここに」で、その画面のマスを指定する。
func symmetry_point(kind:String) -> void:
	ed._height_ui.select_tool("brush")
	await choose("地図","対称に描く")
	var dialog=ed._ui.get_child(-1)
	if not dialog is AcceptDialog:
		check(kind+" 対称設定を開く",false);return
	for button:Button in dialog.find_children("*","Button",true,false):
		if button.text=="中心をここに":
			button.pressed.emit();break
	await settle()
	var cell:=Vector2i(13,10)
	var pos:=projected(Vector2(cell)+Vector2(.5,.5),kind)
	await motion(pos,root.get_mouse_position())
	await tap(pos)
	check(kind+" 地図上で対称中心を指定",not ed._pick_symmetry_center and ed.symmetry_center==Vector2(cell))

# 断面の窓を開き、地図の別の横列へ右ダブルクリックで移す。
func section_point(kind:String) -> void:
	if ed._section.is_visible_in_tree():ed.set_bottom_panel(null)
	await settle()
	await choose("ウィンドウ","断面の窓")
	var section=ed._section
	section._choose_mode("row")
	var cell:=Vector2i(16,15)
	ed.look_at_cell(Vector2(cell)+Vector2(.5,.5))
	await settle()
	var pos:=projected(Vector2(cell)+Vector2(.5,.5),kind)
	await motion(pos,root.get_mouse_position())
	var press:=InputEventMouseButton.new()
	press.position=pos;press.global_position=pos;press.pressed=true;press.double_click=true;press.button_index=MOUSE_BUTTON_RIGHT
	root.push_input(press,true);mouse(pos,false,false,false,false,MOUSE_BUTTON_RIGHT)
	await settle()
	if not section.is_visible_in_tree() or not section.cells().has(cell):
		print("断面の状態 ",kind," 表示 ",section.is_visible_in_tree()," 行 ",section._row," 座標 ",pos," 読取 ",ed._hover)
	check(kind+" メニューで開いた断面が指定マスを通る",section.is_visible_in_tree() and section.cells().has(cell))
	await choose("ウィンドウ","断面の窓")

# 同じ位置で貼付中だけ描かれる黄色の境界・半透明の領域を読み取る。
func paste_preview(kind:String) -> void:
	var tool=ed.selection_tool()
	tool.rect=Rect2i(4,4,3,3);tool.clipboard_action("copy");tool.rect=Rect2i()
	ed._height_ui.select_tool("rect")
	ed.look_at_cell(Vector2(15,12))
	await settle()
	var pos:=projected(Vector2(14.5,11.5),kind)
	await motion(pos,root.get_mouse_position())
	var before:PackedInt32Array=ed.map.heights.duplicate()
	var area:=Rect2(pos-Vector2(92,64),Vector2(184,128))
	var normal:=await snap(area)
	tool.clipboard_action("paste")
	await settle()
	pos=projected(Vector2(14.5,11.5),kind)
	await motion(pos,root.get_mouse_position())
	var painted:=await snap(Rect2(pos-Vector2(92,64),area.size))
	if not tool.pasting or yellow_count(painted)<=yellow_count(normal)+5:
		print("貼付の状態 ",kind," 表示 ",tool.pasting," 座標 ",pos," 対象 ",ed._hover," 寸法 ",tool.clip_size," 黄色 ",yellow_count(normal)," → ",yellow_count(painted))
	check(kind+" 貼付前の黄色い下見を地図上に描画",tool.pasting and ed.map.heights==before and yellow_count(painted)>yellow_count(normal)+5)
	tool.set_pasting(false)

# 文字やカーソルの変化を除き、黄色い地図の輪郭だけを数える。
func yellow_count(bytes:PackedByteArray) -> int:
	var count:=0
	var channels:int=bytes.size()/(184*128)
	if channels<3:return 0
	for i in range(0,bytes.size(),channels):
		if bytes[i]>178 and bytes[i+1]>178 and bytes[i+2]<75:count+=1
	return count
