extends "res://tests/editor_paint_engine.gd"

func launch() -> void:
	await settle()
	root.mode=Window.MODE_WINDOWED
	root.borderless=true
	root.size=Vector2i(1920,1080)
	temp_dir=OS.get_temp_dir().path_join("batch-ui-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	ed.section_open = true  # #813：断面の窓は閉じて始まる。この試験は開いた窓を使う
	ed._select_tool(ed.tool_i)
	await settle()
	await fresh_map()

func pixel(c:Vector2i,kind:String) -> Vector2:
	if kind=="single":return pos_at(c)
	var pane=ed.split_view.pane(kind)
	return pane.global_position+pane.project_ground(Vector2(c)+Vector2.ONE*0.5)

func finish(title:String) -> void:
	ed.queue_free()
	await settle()
	for f in DirAccess.get_files_at(temp_dir):DirAccess.remove_absolute(temp_dir.path_join(f))
	DirAccess.remove_absolute(temp_dir)
	print("%s：成功 %d、失敗 %d"%[title,ok,ng])
	quit(int(ng!=0))

func find_button(node:Node,title:String) -> Button:
	for b:Button in node.find_children("*","Button",true,false):
		if b.text==title:return b
	return null

# 親窓の表示倍率を含め、編集面の四辺と地図の下端を実際の配置と照合する。
func check_dock(dialog: ConfirmationDialog, kind: String) -> void:
	var dock: Rect2 = ed._bottom_dock.get_global_rect()
	var bounds := dock
	if not dialog.is_embedded():
		bounds = root.get_final_transform() * dock
		bounds.position += Vector2(root.position)
	var actual := Rect2(dialog.position, dialog.size)
	check(kind+" 編集面の四辺が下部ドックに一致", dialog.borderless and actual.position.distance_to(bounds.position)<2 and actual.end.distance_to(bounds.end)<2)
	check(kind+" 地図と縦断の領域が重ならない", ed._map_space.get_global_rect().end.y <= dock.position.y + 1)
	check(kind+" 適用とキャンセルが表示範囲内", dialog.get_visible_rect().encloses(dialog.get_ok_button().get_global_rect()) and dialog.get_visible_rect().encloses(dialog.get_cancel_button().get_global_rect()))

# 表示中のボタンを実際に押して、下見を確定・取り消す。
func press_form_button(dialog: Window, button: Button) -> void:
	var point := button.get_global_rect().get_center()
	if dialog.is_embedded():
		# 親窓でのヒット判定を通すと、埋め込み窓のボタンにマウスが入る。
		await tap(Vector2(dialog.position) + dialog.get_final_transform() * point)
		return
	# 独立した窓のヒット判定では Windows 上のマウス位置も使う。
	dialog.warp_mouse(point)
	# ウィンドウ管理側の移動が届いてから押す。別のアプリの上ではクリックしない。
	var deadline := Time.get_ticks_msec()+1500
	while dialog.gui_get_hovered_control()!=button and Time.get_ticks_msec()<deadline:
		await process_frame
	var target := DisplayServer.get_window_at_screen_position(DisplayServer.mouse_get_position())
	check("独立窓のクリック位置にキャンセルボタンがある",target==dialog.get_window_id() and dialog.gui_get_hovered_control()==button)
	if target!=dialog.get_window_id() or dialog.gui_get_hovered_control()!=button: return
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		event.window_id = dialog.get_window_id()
		event.position = point
		event.global_position = point
		dialog.push_input(event, true)
	await settle()

# Windows の独立した子窓では、クリック位置に実際にある窓でホバーが決まる。
func test_native_dock() -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_SUBWINDOWS): return
	var embedded := root.gui_embed_subwindows
	var topmost := root.always_on_top
	var original_size := root.size
	root.gui_embed_subwindows = false
	root.always_on_top = true
	for direct_signal in [false,true]:
		root.size = original_size
		await settle()
		await check_native_cancel(direct_signal)
	root.always_on_top = topmost
	root.gui_embed_subwindows = embedded
	root.size = original_size
	await settle()

func check_native_cancel(direct_signal:bool) -> void:
	var via := "ボタンの信号" if direct_signal else "クリック"
	var heights:PackedInt32Array=ed.map.heights.duplicate()
	var terrain:Array=ed.map.terrain.duplicate()
	var past:Array=ed.history._past.duplicate()
	var future:Array=ed.history._future.duplicate()
	ed.path_tool.open_height_profile()
	await settle()
	var dialog=ed.path_tool.profile_window
	check(via+"で試す独立した子窓が開く",is_instance_valid(dialog) and not dialog.is_embedded())
	if not is_instance_valid(dialog): return
	root.size = Vector2i(1366,768)
	await settle()
	check_dock(dialog,via+"・縮小")
	dialog.longitudinal.curve.configure(PackedVector2Array([Vector2(0,.72),Vector2(1,.94)]),PackedByteArray([0,0]))
	dialog.longitudinal.update_curve()
	await settle()
	check(via+"の直前に地図に下見が反映される",ed.map.heights!=heights)
	var cancel:Button=dialog.get_cancel_button()
	if direct_signal:
		cancel.pressed.emit()
		await settle()
	else:
		await press_form_button(dialog,cancel)
	check(via+"で独立した子窓が閉じる",not is_instance_valid(dialog))
	check(via+"で全マスの高さと地形が元に戻る",ed.map.heights==heights and ed.map.terrain==terrain)
	check(via+"で取り消し・やり直しの履歴を保つ",ed.history._past==past and ed.history._future==future)
	if is_instance_valid(dialog):
		# 失敗した下見を次の試験に持ち込まない。
		dialog.finish(false)
		await settle()

# 空の地図から実際に曲線を引き、同じアイコンで既存の縦断曲線も開く。
func test_height_icon() -> void:
	var icon := ed._height_ui.grid.get_node_or_null("Group_path_height") as Button
	check("道具箱に専用のベジェ高さアイコンがある", icon != null and icon.icon != null and icon.is_visible_in_tree())
	if not icon: return
	await accessible(icon)
	await tap(icon.get_global_rect().get_center())
	check("空の地図でパスの作図を開始", ed._height_ui.selected_id == "path_height" and ed.path_tool.paths().is_empty())
	var start := pos_at(Vector2i(9, 10))
	var handle := pos_at(Vector2i(12, 8))
	await motion(start, root.get_mouse_position())
	mouse(start, true)
	drag_event(start, handle)
	mouse(handle, false)
	await tap(pos_at(Vector2i(23, 14)))
	var nodes: Array = ed.path_tool.current_line().get("nodes", [])
	check("ドラッグでベジェの取っ手を作れる", nodes.size() == 2 and Vector2(nodes[0][4], nodes[0][5]).length() > 1)
	await key(KEY_ENTER)
	await settle()
	var dialog = ed.path_tool.profile_window
	check("Enterで新規パスの縦断曲線を開く", is_instance_valid(dialog) and dialog.visible)
	if not is_instance_valid(dialog): return
	dialog.longitudinal.curve.configure(PackedVector2Array([Vector2(0,.2),Vector2(1,.8)]),PackedByteArray([0,0]))
	dialog.longitudinal.update_curve()
	await press_form_button(dialog, dialog.get_ok_button())
	check("新しいパスに高さ曲線を記録する", ed.path_tool.current_line().has("absolute_height"))
	ed._height_ui.select_tool("brush")
	var saved_heights: PackedInt32Array = ed.map.heights.duplicate()
	await accessible(icon)
	await tap(icon.get_global_rect().get_center())
	dialog = ed.path_tool.profile_window
	check("既存パスはアイコンから保存した高さ曲線を直接開く", is_instance_valid(dialog) and dialog.visible and is_equal_approx(dialog.longitudinal.curve.sample(1.0), .8))
	if is_instance_valid(dialog):
		dialog.longitudinal.curve.preset(0)
		dialog.longitudinal.update_curve()
		await settle()
		check("取り消す前に曲線の下見が地図に出る",ed.map.heights != saved_heights)
		ed.path_tool.open_height_profile()
		check("重ねて開いても下見が一つだけ", ed.path_tool.profile_window == dialog)
		await press_form_button(dialog, dialog.get_cancel_button())
		check("キャンセルで元の高さに戻る", ed.map.heights == saved_heights)
	ed._height_ui.select_tool("brush")
	await choose("ツール", "ベジェパスで高さを決める")
	dialog = ed.path_tool.profile_window
	check("ツールメニューからも専用道具を選べる", ed._height_ui.selected_id == "path_height" and is_instance_valid(dialog) and dialog.visible)
	if is_instance_valid(dialog): dialog.canceled.emit()
	await settle()

# 表示されている選択肢から選び、通常の操作と同じ通知を送る。
func pick_option(parent: Node, title: String) -> bool:
	for menu: OptionButton in parent.find_children("*","OptionButton",true,false):
		for i in menu.item_count:
			if menu.get_item_text(i) == title:
				menu.select(i)
				menu.item_selected.emit(i)
				return true
	return false

# 地図上で蛇行する線と、路面が上下する縦断を別々に作って確かめる。
func test_road_waves() -> void:
	await fresh_map()
	var tool = ed.path_tool
	var model = tool.Model
	tool.command("新規")
	var line := {"nodes":[model.node(Vector2(4.5,12.5)),model.node(Vector2(28.5,12.5))],"closed":false}
	var unused := {"nodes":[model.node(Vector2(4.5,2.5)),model.node(Vector2(28.5,2.5))],"closed":false,"absolute_height":{"points":[[0,.9,false],[1,.9,false]]}}
	tool.active().lines = [line,unused]
	tool.line_index = 0
	ed._height_ui.select_tool("path_height")
	tool.profile_window.finish(false)
	await settle()
	var pattern_button := find_button(ed._height_ui._preview,"地図上の波形")
	check("専用道具に地図上の波形の設定がある",pattern_button!=null)
	if not pattern_button: return
	pattern_button.button_pressed = true
	line.nodes[0][5]=6.0
	check("地図上でベジェを選ぶと取っ手が線を曲げる",pick_option(ed._height_ui._preview,"ベジェ") and model.curve(line).get_baked_length()>24.1)
	check("直線にすると同じ2点を直結する",pick_option(ed._height_ui._preview,"直線（折れ線）") and is_equal_approx(model.curve(line).get_baked_length(),24.0))
	tool.set_pattern("repeat",1)
	tool.set_pattern("amplitude",6)
	for title in ["サイン波","コサイン波","三角波"]:
		check(title+"を地図上の波形に選べる",pick_option(ed._height_ui._preview,title))
		var curve: Curve2D = model.curve(line)
		if title=="コサイン波":
			var actual = model.profile(line,func(p):return int(floor(p.y)),false)
			check("コサイン波の縦断の初期値は実際に通る始点・終点の地面高",roundi(actual.sample(0)*255)==18 and roundi(actual.sample(1)*255)==18)
		var y: float = 12.5 + (3.0 if title=="三角波" else 6.0*sin(PI/4.0))
		check(title+"の中心線が八分の一周期の指定位置を通る",curve.get_closest_point(Vector2(7.5,y)).distance_to(Vector2(7.5,y))<0.12)
		tool.open_height_profile()
		var preview = tool.profile_window
		preview.opts.width=1
		preview.opts.soft=0
		preview.longitudinal.curve.configure(PackedVector2Array([Vector2(0,.4),Vector2(1,.4)]),PackedByteArray([0,0]))
		preview.longitudinal.update_curve()
		preview.refresh()
		var peak_x := 4 if title=="コサイン波" else 10
		check(title+"で蛇行した道が山・谷を通る",ed.map.h_at(Vector2i(peak_x,18))==102 and ed.map.h_at(Vector2i(peak_x+12,6))==102 and ed.map.h_at(Vector2i(peak_x,12))!=102)
		check("選んでいない線はそのまま",ed.map.h_at(Vector2i(12,2))==4)
		preview.finish(false)
		await settle()
	check("地図上の波形から直線に一回で戻せる",pick_option(ed._height_ui._preview,"直線（折れ線）") and line.pattern.wave==0)
	var terrain: Array = ed.map.terrain
	for i in terrain.size(): terrain[i] = "grass" if i%2==0 else "dirt"
	ed.map.heights.fill(64)
	for title in ["サイン波","コサイン波","三角波"]:
		tool.open_height_profile()
		var preview = tool.profile_window
		var terrain_before: Array = terrain.duplicate()
		check(title+"を縦断の高さに選べる",pick_option(preview.longitudinal,title))
		check("断面に平ら（道）を選べる",pick_option(preview.panel,"平ら（道）"))
		preview.opts.width=3
		preview.opts.soft=0
		preview.refresh()
		var slope: int = 72 if title=="三角波" else 75
		var peak_x := 4 if title=="コサイン波" else 10
		check(title+"の縦断が路面全幅に反映される",ed.map.h_at(Vector2i(7,12))==slope and ed.map.h_at(Vector2i(peak_x,15))==80 and ed.map.h_at(Vector2i(peak_x+12,12))==48 and ed.map.h_at(Vector2i(peak_x,16))==64)
		check("道の下見で全マスの地形を保持",ed.map.terrain==terrain_before and not preview.result.has_terrain)
		preview.finish(true)
		await settle()
		check("確定後も地形を保持して高さレイヤーに道と命名",ed.map.terrain==terrain_before and ed.layer_stack.layers.back().name=="道")
		var saved = model.profile(line,func(_p):return 0,false)
		check(title+"の高さ曲線が保存される",roundi(saved.sample(.125)*255)==slope)

	tool.open_height_profile()
	var feather = tool.profile_window
	pick_option(feather.panel,"平ら（道）")
	check("縦断で直線を選ぶと始点と終点を直結する",pick_option(feather.longitudinal,"直線") and feather.longitudinal.curve.nodes.size()==2)
	check("縦断でベジェを選ぶと取っ手を動かせる",pick_option(feather.longitudinal,"ベジェ") and feather.longitudinal.curve.smooth[0]==1)
	feather.longitudinal.curve.set_control(0,1,Vector2(.33,.8))
	check("縦断のベジェの取っ手が途中の高さを変える",feather.longitudinal.curve.sample(.25)>feather.longitudinal.curve.nodes[0].y+.05)
	feather.longitudinal.curve.handles.clear()
	feather.opts.width=6
	feather.opts.soft=4
	feather.longitudinal.curve.configure(PackedVector2Array([Vector2(0,120.0/255),Vector2(1,120.0/255)]),PackedByteArray([0,0]))
	feather.longitudinal.update_curve()
	feather.refresh()
	check("ぼかしの内側は平らな路面",ed.map.h_at(Vector2i(16,12))==120 and ed.map.h_at(Vector2i(16,10))==120 and ed.map.h_at(Vector2i(16,14))==120)
	check("左右ともぼかしの中間で元の高さと半分ずつ混合",ed.map.h_at(Vector2i(16,8))==92 and ed.map.h_at(Vector2i(16,16))==92)
	check("左右とも指定幅の端と外は元の高さ",ed.map.h_at(Vector2i(16,6))==64 and ed.map.h_at(Vector2i(16,18))==64 and ed.map.h_at(Vector2i(16,19))==64)
	feather.opts.width=2
	feather.opts.soft=0
	feather.refresh()
	check("道幅を縮めると以前の縁が元に戻る",ed.map.h_at(Vector2i(16,16))==64 and ed.map.h_at(Vector2i(16,14))==120)
	feather.opts.width=6
	feather.opts.soft=4
	feather.refresh()
	check("道幅とぼかしを戻すと縁の高さが再現する",ed.map.h_at(Vector2i(16,16))==92)

	feather.finish(false)
	await settle()
	var selected: Dictionary = ed.layer_stack.layers[ed.layer_stack.selected]
	selected.name = "既存の丘"
	var mark: int = 12*ed.map.width+16
	selected.terrain[mark] = "dirt"
	selected.has_terrain = true
	selected.influence[mark] = .1
	ed.layer_stack.compose(ed,ed.layer_stack.area(selected))
	var before_ids: Array = ed.map.terrain.duplicate()
	tool.open_height_profile()
	var inplace = tool.profile_window
	pick_option(inplace.panel,"平ら（道）")
	inplace.opts.new=false
	inplace.schedule()
	inplace.finish(true)
	await settle()
	check("既存レイヤーの名前と地形を保ったまま道の高さが効く",ed.layer_stack.layers.back().name=="既存の丘" and ed.map.terrain==before_ids and ed.layer_stack.layers.back().influence[mark] > .1)

func _initialize() -> void:
	await launch()
	ed.set_mode("height")
	await test_height_icon()
	ed._height_ui.select_tool("path")
	ed.path_tool.command("新規")
	var m=ed.path_tool.Model
	ed.path_tool.active().lines=[{"nodes":[m.node(Vector2(8.5,12.5)),m.node(Vector2(24.5,12.5))],"closed":false}]
	ed.path_tool.line_index=0
	for kind in ["single","top","iso"]:
		ed.split_view.set_enabled(kind!="single")
		if kind!="single":ed.split_view.activate_kind(kind)
		await settle()
		if kind=="single":
			var b:=find_button(ed._height_ui._preview,"高さを決める");await accessible(b);await tap(b.get_global_rect().get_center())
		elif kind=="top":await press_item(submenu("フィルター","パス"),0)
		else:
			ed.set_bottom_panel(ed._section)
			await settle();await tap(ed._section._mode_buttons.path.get_global_rect().get_center());await settle()
			await tap(ed._section.path_height_button.get_global_rect().get_center())
		await settle()
		var d=ed.path_tool.profile_window
		check(kind+" 同じ縦断の窓",is_instance_valid(d) and d.visible and d.height_controls.is_visible_in_tree())
		if not is_instance_valid(d):continue
		var headings:Array=[]
		for label in d.panel.find_children("*","Label",true,false):
			headings.append(label.text)
		check(kind+" 高さの3つの欄",d.panel.find_child("Track_height",true,false).is_visible_in_tree() and d.panel.find_child("Track_width",true,false).is_visible_in_tree() and d.panel.find_child("Track_soft",true,false).is_visible_in_tree() and headings.has("断面の形") and find_button(d.panel,"地形も塗る")==null)
		check(kind+" 断面は選択中のパスに沿う",ed._section.line_mode=="path")
		check_dock(d, kind)
		root.size=Vector2i(1366,768)
		await settle()
		check_dock(d, kind+" 窓を縮小")
		root.size=Vector2i(1920,1080)
		await settle()
		d.longitudinal.curve.configure(PackedVector2Array([Vector2(0,.2),Vector2(1,.8)]),PackedByteArray([0,0]))
		d.longitudinal.update_curve();await settle()
		await press_form_button(d, d.get_ok_button())
		check(kind+" 曲線の高さ",abs(ed.map.h_at(Vector2i(8,12))-51)<=1 and abs(ed.map.h_at(Vector2i(16,12))-128)<=1 and abs(ed.map.h_at(Vector2i(24,12))-204)<=1)
	await test_native_dock()
	await test_road_waves()
	await finish("パスで高さを決める")
