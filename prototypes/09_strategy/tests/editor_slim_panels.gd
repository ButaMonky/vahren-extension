# TASK-064。実際の端ボタン・帯・ウィンドウメニューから操作し、保存と地図の広さを確かめる。
extends "res://tests/editor_split_view.gd"

const STATES := {"normal":"ふつう","slim":"細い帯","hidden":"隠す"}
const RAIL_TABS := ["SlimLayers","SlimChannels","SlimPaths","SlimHistory"]
const TAB_NAMES := ["レイヤー","チャンネル","パス","履歴"]

func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920,1080)
	var old_pointer := root.get_mouse_position()
	temp_dir = OS.get_temp_dir().path_join("vahren-064-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(temp_dir)
	node_added.connect(intercept_dialog)
	await start_editor()
	await fresh_map()
	split = ed.split_view
	await state_cases()
	await left_cases()
	await right_cases()
	await geometry_cases()
	await other_modes()
	ed.queue_free()
	await settle()
	root.warp_mouse(old_pointer)
	for filename in DirAccess.get_files_at(temp_dir): DirAccess.remove_absolute(temp_dir.path_join(filename))
	DirAccess.remove_absolute(temp_dir)
	print("細い帯の試験：成功 %d、失敗 %d" % [ok,ng])
	quit(0 if ng == 0 else 1)

func widget(id: String) -> Control:
	return ed.find_child(id,true,false) as Control

func on_screen(id: String) -> bool:
	var widget_node := widget(id)
	return widget_node != null and widget_node.is_visible_in_tree()

func hit(id: String) -> void:
	var button := widget(id)
	if not button or not button.is_visible_in_tree():
		check("画面から押せる："+id,false)
		return
	await accessible(button)
	await tap(button.get_global_rect().get_center())

func side_state(side: String) -> String:
	return ed._height_ui.panels.state(side)

func displays(left: String,right: String) -> bool:
	return side_state("left") == left and side_state("right") == right

func panel_menu(side: String, value: String) -> void:
	var title := "左のパネル" if side == "left" else "右のパネル"
	var child := submenu("ウィンドウ",title)
	if not child: return
	var i := index_of(child,STATES[value])
	if i >= 0: await press_item(child,i)

func state_cases() -> void:
	check("初回は左右ともふつう",displays("normal","normal") and on_screen("HeightToolGrid") and not on_screen("RightSlimRail") and not on_screen("LeftSlimRail"))
	for side in ["left","right"]:
		await panel_menu(side,"normal")
		var other := "right" if side == "left" else "left"
		var previous := side_state(other)
		for state in ["slim","hidden","normal"]:
			await hit("LeftPanelEdge" if side == "left" else "RightPanelEdge")
			check(side+"の端ボタンで"+STATES[state]+"・他側はそのまま",side_state(side) == state and side_state(other) == previous)
		for state in ["hidden","slim","normal"]:
			await panel_menu(side,state)
			check(side+"のメニューから"+STATES[state],side_state(side) == state and side_state(other) == previous)
	await panel_menu("left","hidden")
	await panel_menu("right","slim")
	await key(KEY_TAB)
	check("Tabで左右とも隠れる",displays("hidden","hidden") and not on_screen("RightSlimRail") and not on_screen("LeftPanelEdge") and not on_screen("RightPanelEdge"))
	await key(KEY_TAB)
	check("もう一度Tabで左隠す・右細い帯をそれぞれ復元",displays("hidden","slim") and on_screen("RightSlimRail") and on_screen("LeftPanelEdge"))
	await panel_menu("left","slim")
	await panel_menu("right","normal")
	var path: String = ed._height_ui.settings.storage_path
	check("操作後に実際の設定ファイルができる",FileAccess.file_exists(path))
	ed.queue_free()
	await settle()
	await start_editor()
	split = ed.split_view
	check("新しいエディターが左の細い帯・右の通常パネルを再現",displays("slim","normal") and on_screen("LeftSlimRail") and on_screen("HeightDockTabs"))
	await fresh_map()

func flyout(side: String, id: String) -> bool:
	var popup := widget("PanelFlyout")
	var active := widget(id)
	return popup != null and popup.is_visible_in_tree() and active != null and active.is_visible_in_tree() and popup.is_ancestor_of(active) and ed._height_ui.panels.popup_side == side

func close_outside() -> void:
	var area := ed._map_space.get_global_rect()
	var popup := widget("PanelFlyout")
	for fraction: Vector2 in [Vector2(.5,.55),Vector2(.7,.35),Vector2(.3,.4)]:
		var point := area.position+area.size*fraction
		if popup and not popup.get_global_rect().has_point(point):
			await tap(point)
			return
	check("パネルの外にクリックできる地図がある",false)

func slim_tools() -> Array[Node]:
	var rail := widget("LeftSlimRail")
	return rail.find_children("SlimTool_*","Button",true,false) if rail else []

func switch_grouping(index: int) -> void:
	await choose("編集","エディターの設定")
	var win := dialog("エディターの設定")
	if not win: return
	var choice := win.find_child("ToolIconDisplay",true,false) as OptionButton
	if choice: await press_item(choice.get_popup(),index)
	await close_dialog(win)

func left_cases() -> void:
	await panel_menu("left","slim")
	var rail := widget("LeftSlimRail")
	if not rail:
		check("左の細い帯がある",false)
		return
	check("左の帯は約40pxで高さの四角が二つ",absf(rail.size.x-40) <= 10 and on_screen("SlimForegroundHeight") and on_screen("SlimBackgroundHeight"))
	for pair in [["SlimForegroundHeight","描画の高さ"],["SlimBackgroundHeight","背景の高さ"]]:
		await hit(pair[0])
		var win := dialog(pair[1])
		check(pair[1]+"を帯から編集できる",win != null and win.visible)
		if win: await close_dialog(win)
	var tools := slim_tools()
	var vertical := tools.size() > 1
	for i in range(1,tools.size()):
		vertical = vertical and absf(tools[i].global_position.x-tools[0].global_position.x) < 2 and tools[i].global_position.y > tools[i-1].global_position.y
	check("道具のアイコンを帯に縦一列に並べる",vertical)
	await hit("SlimTool_brush")
	check("左の帯でブラシを選ぶと実際のサイズ・硬さ設定を開く",ed._height_ui.selected_id == "brush" and flyout("left","HeightOptions") and shown("HeightBrushSize") and panel_control("PaintBlur")!=null)
	await number("HeightBrushSize",7)
	check("一時的な設定から筆の直径を変更",ed.brush_diameter == 7)
	await key(KEY_ESCAPE)
	check("左の一時的な設定をEscで閉じる",not on_screen("PanelFlyout") and side_state("left") == "slim")
	await hit("SlimTool_pencil")
	check("帯から鉛筆へ切り替えると固有の設定に変わる",ed._height_ui.selected_id == "pencil" and flyout("left","HeightOptions") and not shown("PaintHardness"))
	await close_outside()
	check("外を押すと左の設定を閉じる",not on_screen("PanelFlyout") and side_state("left") == "slim")
	var group := widget("SlimTool_pick")
	if group:
		await accessible(group)
		var pos := group.get_global_rect().get_center()
		await motion(pos,root.get_mouse_position())
		mouse(pos,true,false,false,false,MOUSE_BUTTON_RIGHT)
		mouse(pos,false,false,false,false,MOUSE_BUTTON_RIGHT)
		await settle()
		var popup := group.find_child("Choices",true,false) as PopupMenu
		check("帯のグループを右クリックすると候補が開く",popup != null and popup.visible)
		if popup:
			var i := index_of(popup,"定規")
			if i >= 0: await press_item(popup,i)
			check("グループ内の定規を実際に選択",ed._height_ui.selected_id == "ruler")
		await key(KEY_ESCAPE)
	else: check("帯にスポイトのグループがある",false)
	var n := tools.size()
	await switch_grouping(1)
	check("全部表示にすると帯が増え定規も単独アイコンになる",slim_tools().size() > n and on_screen("SlimTool_ruler"))
	await switch_grouping(0)
	check("グループ表示に戻ると元の数になる",slim_tools().size() == n)
	await hit("SlimTool_brush")
	await hit("PinPanel")
	check("左のピンで元の設定を通常パネルへ固定",side_state("left") == "normal" and not on_screen("PanelFlyout") and on_screen("HeightOptions") and not on_screen("LeftSlimRail"))


func right_cases() -> void:
	await panel_menu("right","slim")
	var rail := widget("RightSlimRail")
	if not rail:
		check("右の細い帯がある",false)
		return
	check("右の帯も約40px",absf(rail.size.x-40) <= 10)
	for i in RAIL_TABS.size():
		await hit(RAIL_TABS[i])
		var tabs := widget("HeightDockTabs") as TabContainer
		check("右の帯で"+TAB_NAMES[i]+"の既存の中身を表示",flyout("right","HeightDockTabs") and tabs.current_tab == i and tabs.get_tab_title(i) == TAB_NAMES[i] and tabs.get_current_tab_control().is_visible_in_tree() and tabs.get_current_tab_control().get_child_count() > 0)
		if i == 3:
			await hit("PinPanel")
			check("右のピンで選んだ履歴タブをそのまま固定",side_state("right") == "normal" and not on_screen("PanelFlyout") and on_screen("HeightDockTabs") and tabs.current_tab == 3 and not on_screen("RightSlimRail"))
		elif i == 1:
			await close_outside()
			check("外を押すと右の一時パネルを閉じる",not on_screen("PanelFlyout") and side_state("right") == "slim")
		else:
			await key(KEY_ESCAPE)
			check("Escで右の一時パネルを閉じる："+TAB_NAMES[i],not on_screen("PanelFlyout") and side_state("right") == "slim")

# 独立した計算用に横長の平らな地図を使う。真上・斜めとも下限は実区画に収まる自然倍率の半分。
func expected_zoom(side: String, area: Rect2) -> float:
	var span := Vector2(ed.map.width,ed.map.height)*ed.TOP_CELL
	if side == "iso":
		var length := float(ed.map.width+ed.map.height)
		span = Vector2(length*ed.tileset.tile_w/2.0,length*ed.tileset.tile_h/2.0+4.0*ed.view.step)
	return minf(4.0,minf(area.size.x/span.x,area.size.y/span.y)*0.5)

func shrink_with_keys(side: String) -> void:
	var area := section_rect(side) if split.enabled else ed._map_space.get_global_rect()
	await motion(area.get_center(),root.get_mouse_position())
	for i in 8: await key(KEY_MINUS)

func check_geometry(label: String) -> void:
	var a := section_rect("top")
	var b := section_rect("iso")
	var workspace := ed._map_space.get_global_rect()
	var divider := widget("SplitDivider").get_global_rect()
	check(label+"の左右と境目が地図区画を隙間なく分ける",absf(a.position.x-workspace.position.x) <= 1 and absf(a.end.x-divider.position.x) <= 1 and absf(divider.end.x-b.position.x) <= 1 and absf(b.end.x-workspace.end.x) <= 1 and a.size.y == workspace.size.y and b.size.y == workspace.size.y)
	for side in SIDES:
		await shrink_with_keys(side)
		var want := expected_zoom(side,section_rect(side))
		check(label+"の"+side+"は広さに合った縮小限界",absf(split.zoom_for(side)-want) <= 0.0001)

func geometry_cases() -> void:
	await panel_menu("left","normal")
	await panel_menu("right","normal")
	ed.replace_map(ed.BattleMap.blank_dict(160,16),false)
	ed.set_view_mode("top")
	var normal := ed._map_space.get_global_rect()
	await shrink_with_keys("top")
	check("1画面・通常パネルの縮小限界が地図の実幅に合う",absf(ed.camera.zoom.x-expected_zoom("top",normal)) <= 0.0001)
	await panel_menu("left","slim")
	var half := ed._map_space.get_global_rect()
	await panel_menu("right","slim")
	var broad := ed._map_space.get_global_rect()
	check("1画面は左を帯にすると左へ、右も帯にすると右へ広がる",half.position.x < normal.position.x and half.end.x == normal.end.x and broad.position.x == half.position.x and broad.end.x > half.end.x)
	check("帯にした直後も縮小限界を維持し、新しい広さで再計算",expected_zoom("top",broad) > expected_zoom("top",normal) and absf(ed.camera.zoom.x-expected_zoom("top",broad)) <= 0.0001)
	await key(KEY_F2,false,true)
	await check_geometry("両側の帯")
	var top_broad := section_rect("top").size.x
	var iso_broad := section_rect("iso").size.x
	await panel_menu("left","normal")
	await panel_menu("right","normal")
	check("2画面でも左右の帯が通常パネルより広く使える",section_rect("top").size.x < top_broad and section_rect("iso").size.x < iso_broad)
	await check_geometry("通常パネル")
	await panel_menu("left","slim")
	await panel_menu("right","slim")
	var start := widget("SplitDivider").get_global_rect().get_center()
	await swipe(start,start+Vector2(94,0))
	check("両側を帯にした後も仕切りを動かせる",absf(section_rect("top").size.x-top_broad-94) <= 3 and absf(section_rect("iso").size.x-iso_broad+94) <= 3)
	await check_geometry("仕切りを動かした後")
	ed.open_tab("res://data/maps/fort_workshop.json")
	await settle()
	if not split.enabled: await key(KEY_F2,false,true)
	for side in SIDES:
		await motion(section_rect(side).get_center(),root.get_mouse_position())
		await key(KEY_J,true,true)
	await key(KEY_P)
	await motion(section_rect("top").get_center(),root.get_mouse_position())
	await save_image("slim-panels")
	await hit("SlimTool_brush")
	await save_image("panel-flyout")
	await key(KEY_ESCAPE)

func save_image(filename: String) -> void:
	await settle()
	var capture := await rendered()
	var path := "user://TASK-064/"+filename+".png"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	check("1920×1080で画面写真を保存："+filename,capture.get_size() == Vector2i(1920,1080) and capture.save_png(path) == OK)
	print("画面写真 "+ProjectSettings.globalize_path(path))

func other_modes() -> void:
	ed.set_mode("terrain")
	await settle()
	check("地形でも共通設定の左右の細い帯を表示", ed.mode == "terrain" and displays("slim","slim") and on_screen("LeftSlimRail") and on_screen("RightSlimRail") and not ed._tool_strip.is_visible_in_tree() and not ed._inspector.is_visible_in_tree())
	# 物のモードも地形・高さと同じ画面になった（細い帯を使う）。
	ed.set_mode("object")
	await settle()
	check("物でも共通設定の左右の細い帯を表示", ed.mode == "object" and on_screen("LeftSlimRail") and on_screen("RightSlimRail") and not ed._tool_strip.is_visible_in_tree())
	for id in ["region","gimmick","assets"]:
		ed.set_mode(id)
		await settle()
		check(id+"は従来の道具と設定を表示",ed.mode == id and ed._tool_strip.get_parent().is_visible_in_tree() and ed._inspector.is_visible_in_tree() and not on_screen("LeftSlimRail") and not on_screen("RightSlimRail") and not on_screen("LeftPanelEdge") and not on_screen("RightPanelEdge"))
	ed.set_mode("height")
	await settle()
	check("高さモードに戻ると両側の帯を復元",displays("slim","slim") and on_screen("LeftSlimRail") and on_screen("RightSlimRail"))
