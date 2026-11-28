extends "res://tests/editor_paint_engine.gd"

func launch() -> void:
	await settle()
	root.mode=Window.MODE_WINDOWED
	root.borderless=true
	root.size=Vector2i(1920,1080)
	temp_dir=OS.get_temp_dir().path_join("batch-ui-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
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

func _initialize() -> void:
	await launch()
	ed.set_mode("height")
	ed._height_ui.select_tool("brush")
	for kind in ["single","top","iso"]:
		ed.split_view.set_enabled(kind!="single")
		if kind!="single": ed.split_view.activate_kind(kind)
		await settle()
		var knob=panel_control("PaintOpacity")
		await accessible(knob)
		var area:Rect2=knob.bar.get_global_rect()
		var a:=area.position+area.size*Vector2(.22,.2)
		var b:=area.position+area.size*Vector2(.65,.2)
		mouse(a,true);drag_event(a,b);mouse(b,false)
		check(kind+" 上半分の位置",absf(knob.value-65)<2)
		a = area.position + area.size * Vector2(.22, .8)
		b = area.position + area.size * Vector2(.72, .8)
		mouse(a, true)
		drag_event(a, b)
		mouse(b, false)
		check(kind + " 下半分も位置どおり", absf(knob.value - 72) < 2)
		var blank := area.position + Vector2(1, area.size.y * .5)
		mouse(blank, true)
		check(kind + " 文字以外は押した時点で値を変える", knob.value < 2 and not knob.editing)
		mouse(blank, false)
		var label_pos: Vector2 = area.position + Vector2(6, area.size.y * .5)
		await tap(label_pos)
		check(kind + " 項目名から直接入力", knob.get_line_edit().has_focus())
		await key(KEY_ESCAPE)
		var number_pos: Vector2 = area.position + Vector2(area.size.x - 7, area.size.y * .5)
		await tap(number_pos)
		check(kind + " 数字から直接入力", knob.get_line_edit().has_focus())
		knob.get_line_edit().text="12.5";await key(KEY_ENTER)
		check(kind+" 確定",is_equal_approx(knob.value,12.5))
		var wheel:=InputEventMouseButton.new()
		wheel.button_index=MOUSE_BUTTON_WHEEL_UP;wheel.pressed=true;wheel.position=area.get_center();root.push_input(wheel,true);wheel.pressed=false;root.push_input(wheel,true)
		check(kind+" ホイール",is_equal_approx(knob.value,13.5))
		for i in [1,2,3]:
			var bp:Vector2=knob.strip.get_child(i).get_global_rect().get_center()
			await tap(bp)
			check(kind+" 増減・初期化 "+str(i),is_equal_approx(knob.value,[0,12.5,13.5,knob.initial][i]))
	await height_sliders()
	await extended_scale()
	await path_popup_at_zoom()
	ed._height_ui.select_tool("brush")
	var mask:=EditorSelectionMask.new(Vector2i(16,16))
	mask.set_value(Vector2i(8,8),1)
	var ops=preload("res://scripts/editor/selection_operations.gd")
	check("小数半径で選択率が変わる",ops.transform(mask,"feather",2.5).values!=ops.transform(mask,"feather",3).values)
	await click_control("BrushShapeChoice")
	await number("PaintBlur",12.5)
	check("筆先に12.5%が渡る",is_equal_approx(ed._height_ui.paint_options().hardness,.875))
	var old:=0
	for f in DirAccess.get_files_at("res://scripts/editor"):
		if f.ends_with(".gd"):
			var code:=FileAccess.get_file_as_string("res://scripts/editor/"+f)
			old+=code.count("SpinBox.new()")+code.count("HSlider.new()")
	check("遅れて開く窓も含め旧部品の作成は0",old==0)
	for field in ed.find_children("*","SpinBox",true,false):
		check("表示部品 "+field.name,field.get_script()==preload("res://scripts/editor/number_slider.gd"))
	await finish("数字のスライダー")

# 通常の道具箱から描画・背景を別々に変え、海面や交換にも追従するかを見る。
func height_sliders() -> void:
	var ui = ed._height_ui
	ui.select_tool("brush")
	await settle()
	var reference=panel_control("PaintOpacity")
	var old_sea: int = ed.map.sea
	ed.map.sea = 100
	ui.refresh_paint_values()
	for background in [false, true]:
		var id := "BackgroundHeightSlider" if background else "ForegroundHeightSlider"
		var knob = ui._swatches.find_child(id, true, false)
		await accessible(knob)
		var row_height:float=knob.get_parent().size.y
		print("%s %.0f px / 標準 %.0f px"%[id,row_height,reference.size.y])
		check(id+" 行全体が不透明度と同じ高さ",is_equal_approx(row_height,reference.size.y) and is_equal_approx(knob.size.y,reference.size.y))
		var rect: Rect2 = knob.bar.get_global_rect()
		var start := rect.position + Vector2(1, rect.size.y * .5)
		var fraction := .2 if background else .7
		var end := rect.position + rect.size * Vector2(fraction, .8)
		mouse(start, true)
		drag_event(start, end)
		mouse(end, false)
		var absolute: int = ui.background_height if background else ui.foreground_height
		check(id + " 地図の海面との差を表示", knob.is_visible_in_tree() and absf(absolute - 255 * fraction) <= 1 and knob.value == absolute - 100)
		check(id + " 高さの符号", knob._display_number().begins_with("-" if background else "+"))
	ui.swap_paint_values()
	var fg = ui._swatches.find_child("ForegroundHeightSlider", true, false)
	check("交換後にスライダーと四角が同期", fg.value == ui.foreground_height - 100 and ui._swatches._buttons[0].text == "%+d" % int(fg.value))
	ed.map.sea = old_sea
	ui.reset_paint_values()

# 短い曲線目盛りの内部・右端・外側を、押したまま順に通る。
func extended_scale() -> void:
	var knob := preload("res://scripts/editor/number_slider.gd").new()
	knob.min_value = 1
	knob.max_value = 1024
	knob.scale_limit = 256
	knob.curved = true
	knob.prefix = "サイズ"
	ed._ui.add_child(knob)
	knob.position = Vector2(500, 180)
	knob.size = Vector2(300, 32)
	await settle()
	var rect := knob.bar.get_global_rect()
	var start := rect.position + knob._label_bounds(knob._number_bounds()).get_center()
	mouse(start, true)
	var previous := start
	for sample in [[.5, 65], [1.0, 256], [1.5, 640], [2.2, 1024], [.25, 17]]:
		var pos := rect.position + rect.size * Vector2(sample[0], .8)
		drag_event(previous, pos)
		check("内外の目盛り %s" % sample[0], absf(knob.value - sample[1]) <= 1 and not knob.editing)
		previous = pos
	mouse(previous, false)
	knob.queue_free()
	await settle()

# 地図に実際に右クリックして、等倍でも拡大時でも画面メニューの寸法・文字を保つ。
func path_popup_at_zoom() -> void:
	ed.split_view.set_enabled(false)
	ed._height_ui.select_tool("path")
	var reference := Vector2i.ZERO
	for zoom in [1.0, 4.0]:
		ed.set_zoom_scale(zoom)
		ed.look_at_cell(Vector2(16, 12))
		await settle()
		var pos := pos_at(Vector2i(16, 12))
		await motion(pos, root.get_mouse_position())
		mouse(pos, true, false, false, false, MOUSE_BUTTON_RIGHT)
		await settle()
		var popup := ed._ui.get_node_or_null("PathActions") as PopupMenu
		check("倍率 %s で地図から右クリックメニューが開く" % zoom, popup != null and popup.visible)
		if popup:
			check("倍率 %s で本文が通常の文字サイズ" % zoom, popup.get_theme_font_size("font_size") >= 16 and popup.size.y >= popup.item_count * 16)
			if reference != Vector2i.ZERO: check("拡大してもメニュー実寸が一致", popup.size == reference)
			reference = popup.size
			popup.hide()
		mouse(pos, false, false, false, false, MOUSE_BUTTON_RIGHT)
		await settle()
	ed.set_zoom_scale(1.0)
