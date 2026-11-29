# 左右の地図で、実際に描いた道路の縁・ぼかし・測点と、クリックの距離を調べる。
extends "res://tests/editor_path_lane_input.gd"

# 元の地面より高い路面を用意し、斜め表示での高さに合わせた描画も見る。
func _initialize() -> void:
	await launch()
	root.gui_embed_subwindows=true
	var pointer:=root.get_mouse_position()
	ed._height_ui.select_tool("path")
	var tool=ed.path_tool
	tool.command("新規")
	var line:={"closed":false,"nodes":[tool.Model.node(Vector2(4.5,12.5)),tool.Model.node(Vector2(28.5,12.5))]}
	tool.active().lines=[line]
	tool.line_index=0
	ed.split_view.set_enabled(true)
	ed.split_view.look_at(Vector2(16.5,12.5))
	await settle()
	if await open_tracks():
		form.set_track_range("height",12,12)
		form.set_track_range("width",4,4)
		form.set_track_range("soft",2,2)
		await select_track("width")
		form.refresh()
		await settle()
		var frame:=await view_picture()
		for kind:String in ["top","iso"]:
			for side:float in [-1.,1.]:
				var solid:=_edge_coverage(kind,side*4,form.tracks_panel.COLORS.width,frame)
				var dots:=_edge_coverage(kind,side*2,form.tracks_panel.COLORS.soft,frame)
				check("%s・片側%+dで外縁の実線と内側の点線を地表に描く"%[kind,int(side)],solid>.70 and dots>.12 and dots<.87)
		for kind:String in ["top","iso"]:
			var x:=12 if kind=="top" else 21
			await tap(pixel(Vector2i(x,15),kind))
			var t:float=(x-4.)/24.
			check(kind+"の路面をクリックすると幅方向のずれを除いた距離を選ぶ",absf(form.tracks_panel.station-t)<.015)
			await tap(pixel(Vector2i(x,19),kind))
			check(kind+"の道外をクリックしても距離は変わらない",absf(form.tracks_panel.station-t)<.015)
		await select_track("soft")
		await tap(pixel(Vector2i(17,12),"iso"))
		check("ぼかしの編集中も中心線の距離を拾う",absf(form.tracks_panel.station-13./24.)<.015)
		await select_track("height")
		frame=await view_picture()
		for kind:String in ["top","iso"]:
			check(kind+"の高さ編集で道幅の縁を消す",_edge_coverage(kind,4,form.tracks_panel.COLORS.width,frame)<.1)
			var pane=ed.split_view.pane(kind)
			var center:Vector2=pane.global_position+pane.project_ground(Vector2(17.5,12.5))
			check(kind+"の高さ編集でも測点の丸を表示",_ink_near(frame,center+Vector2.UP*6.,form.tracks_panel.COLORS.height,2))
		form.set_track_range("width",2,7)
		await select_track("width")
		await press_form_button(form,form.tracks_panel.compare)
		var lane:Rect2=form.tracks_panel.lane_rect("width")
		await double_at(form_point(form.width_editor.canvas.global_position+lane.get_center()))
		check("2画面を表示したまま幅の段を拡大", form.tracks_panel.lane_rect("width").size.y>lane.size.y)
		await tap(pixel(Vector2i(19,12),"top"))
		frame=await view_picture()
		check("拡大した段に真上の地図から測点を移す",absf(form.tracks_panel.station-15./24.)<.015)
		frame.save_png("user://path-easing-compare.png")
		await key_state(KEY_ENTER,true)
		await key_state(KEY_ENTER,false)
		check("地図側にフォーカスがあってもEnterで適用",not is_instance_valid(form))
		if is_instance_valid(form): form.finish(false)
	if DisplayServer.has_feature(DisplayServer.FEATURE_SUBWINDOWS):
		root.gui_embed_subwindows=false
		ed.path_tool.open_height_profile()
		await settle()
		form=ed.path_tool.profile_window
		check("独立窓と二つの地図を同時に操作できる", is_instance_valid(form) and not form.is_embedded() and not form.exclusive)
		if is_instance_valid(form):
			for kind:String in ["top","iso"]:
				var x:=9 if kind=="top" else 22
				await tap(pixel(Vector2i(x,12),kind))
				check("独立窓でも"+kind+"で選んだ道の位置に移動",absf(form.tracks_panel.station-(x-4.)/24.)<.02)
			await key_state(KEY_ENTER,true)
			await key_state(KEY_ENTER,false)
			check("独立窓でも地図からEnterで適用",not is_instance_valid(form))
			if is_instance_valid(form): form.finish(false)
		root.gui_embed_subwindows=true
	root.warp_mouse(pointer)
	await finish("道路の境界線と地図からの測点指定")

# 境界上に沿って約1ピクセル刻みで調べ、点線の色と切れ目を区別する。
func _edge_coverage(kind:String,lateral:float,color:Color,frame:Image) -> float:
	var pane=ed.split_view.pane(kind)
	var first:Vector2=pane.project_ground(Vector2(13.,12.5+lateral))
	var last:Vector2=pane.project_ground(Vector2(20.,12.5+lateral))
	var steps:=maxi(1,roundi(first.distance_to(last)))
	var hits:=0
	for i in steps:
		var x:=lerpf(13.,20.,float(i)/steps)
		var pos:Vector2=pane.global_position+pane.project_ground(Vector2(x,12.5+lateral))
		if _ink_near(frame,pos,color,0):hits+=1
	return float(hits)/steps

# 表示倍率で実際の画素座標に直し、アンチエイリアスを含む色を調べる。
func _ink_near(frame:Image,position:Vector2,color:Color,radius:int) -> bool:
	var scale:=Vector2(frame.get_size())/root.get_visible_rect().size
	var center:=Vector2i((position*scale).floor())
	for y in range(-radius,radius+1):
		for x in range(-radius,radius+1):
			var p:=center+Vector2i(x,y)
			if not Rect2i(Vector2i.ZERO,frame.get_size()).has_point(p):continue
			var value:=frame.get_pixelv(p)
			if Vector3(value.r-color.r,value.g-color.g,value.b-color.b).length()<.29:return true
	return false
