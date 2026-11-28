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

func push_button(window:Window,b:BaseButton) -> void:
	b.grab_focus()
	for down in [true,false]:
		var e:=InputEventKey.new();e.keycode=KEY_SPACE;e.physical_keycode=KEY_SPACE;e.pressed=down
		window.push_input(e,true)
	await settle()

func _initialize() -> void:
	await launch();ed.set_mode("height")
	for kind in ["single","top","iso"]:
		ed.split_view.set_enabled(kind!="single")
		if kind!="single":ed.split_view.activate_kind(kind)
		preload("res://scripts/editor/height_noise.gd").show_noise(ed);await settle()
		var d=ed.get_child(-1);var easy=d.easy
		check(kind+" かんたんが初期",easy.visible and not d.advanced.button_pressed)
		if kind=="single":
			var images:Dictionary={}
			for preset in easy.buttons:
				await push_button(d,easy.buttons[preset])
				check(preset+" が選べる",easy.title==preset)
				images[easy.top.texture.get_image().get_data().hex_encode().sha256_text()]=true
			check("18種以上が異なる下見",images.size()>=18 and images.size()==easy.buttons.size())
			await push_button(d,easy.buttons["山脈"])
			for k in easy.knobs:
				var old:PackedFloat32Array=d.result.heights.duplicate()
				var knob=easy.knobs[k]
				knob.value=knob.value+(7 if k!="seed" else 1);await settle()
				check(k+" が地図に効く",old!=d.result.heights)
				check(k+" 絵付きの説明",knob.bar.picture!=null and not knob.bar.tooltip_text.is_empty())
		else:await push_button(d,easy.buttons["島"])
		check(kind+" 2枚の下見",easy.top.texture!=null and easy.iso.texture!=null)
		var output:PackedFloat32Array=d.result.heights.duplicate();var recipe:Array=d.parts_ui.parts.duplicate(true)
		await push_button(d,d.advanced)
		check(kind+" くわしくへ引き継ぐ",d.advanced.button_pressed and d.parts_ui.is_visible_in_tree() and recipe==d.parts_ui.parts and output==d.result.heights)
		if kind=="single":
			d.parts_ui.open_gallery();await settle()
			var gallery=d.get_child(-1);var choices=gallery.find_children("*","Button",true,false)
			var added:=false
			for choice:Button in choices:
				if choice.text=="ぼかし":
					var count:int=d.parts_ui.parts.size();await push_button(gallery,choice)
					added=d.parts_ui.parts.size()==count+1;break
			check("絵でぼかしの部品を追加",added)
			d.parts_ui.parts.back().radius=2.5
			var fractional:PackedFloat32Array=d.parts_ui.render(Vector2i(32,24),Vector2i(32,24)).back()
			d.parts_ui.parts.back().radius=3
			check("ノイズの小数ぼかし",fractional!=d.parts_ui.render(Vector2i(32,24),Vector2i(32,24)).back())
		d.finish(false);await settle()
	await layer_dialog_and_thumbnails()
	await finish("かんたんノイズ")

# 作成窓の実際の幅と折り返し、行に割り当てられた画像を確かめる。
func layer_dialog_and_thumbnails() -> void:
	await fresh_map()
	var ui=ed._height_ui
	ui.panels.set_state("right","normal")
	ui.dock_tabs.current_tab=0
	for y in range(4,14):
		for x in range(8,10):ed.selection_mask.set_value(Vector2i(x,y),1.0)
	ed.layer_ops.creation_dialog(ed)
	await settle()
	var dialog=ed.get_child(-1)
	dialog.content.select(4);dialog.content.item_selected.emit(4)
	await settle()
	var easy=dialog.easy
	var scroll:ScrollContainer=dialog.noise_scroll
	var top_view:Rect2=easy.top.get_global_rect()
	var iso_view:Rect2=easy.iso.get_global_rect()
	var first:Button=easy.buttons["なだらかな丘"]
	var last:Button=easy.buttons["分水嶺"]
	check("1920×1080の作成窓で両方の下見と地形一覧を表示",
		dialog.size.x>=1000 and dialog.size.y<=1080 and scroll.get_global_rect().encloses(top_view)
		and scroll.get_global_rect().encloses(iso_view) and scroll.get_global_rect().encloses(last.get_global_rect()))
	check("地形の絵の幅は100画素以上",first.icon.get_width()>=100)
	var wide_rows:int=easy.gallery.get_line_count()
	root.size=Vector2i(760,640)
	await settle()
	check("小さい親窓に作成窓が収まる",dialog.size.x<=root.size.x and dialog.size.y<=root.size.y)
	check("小さい作成窓で地形の絵が折り返す",easy.gallery.get_line_count()>wide_rows
		and last.get_global_rect().end.x<=scroll.get_global_rect().end.x+1)
	check("小さい作成窓でも確定できる",Rect2(Vector2.ZERO,Vector2(dialog.size)).encloses(dialog.get_ok_button().get_global_rect()))
	root.size=Vector2i(1920,1080)
	await settle()
	dialog.confirmed.emit()
	await settle()
	var panel=ui.layer_panel
	var img:Image=panel._rows[1].get_icon(1).get_image()
	check("選択範囲2×10のノイズに読める幅と濃淡がある",readable(img))
	var saved:Dictionary=ed.layer_stack.export_layers()
	ui.dock_tabs.current_tab=1
	ed.layer_stack.reset(ed)
	check("保存したノイズを再読込",ed.layer_stack.import_layers(ed,saved))
	ui.dock_tabs.current_tab=0
	await settle()
	var reopened:Image=panel._rows[1].get_icon(1).get_image()
	check("再読込とタブ復帰で同じ見本",reopened.get_data()==img.get_data())
	var thin:Dictionary=ed.layer_stack.sheet("細いノイズ",Vector2i(1,256))
	thin.noise_recipe={}
	thin.influence.fill(1.0)
	for i in 256:thin.heights[i]=65.0+i/255.0
	check("幅1マス・高低差1でもノイズを判別",readable(panel.thumbnail(thin).get_image()))

# 透明な余白以外に十分な幅と明暗差が実際にあるかを見る。
func readable(img:Image) -> bool:
	var area:=img.get_used_rect()
	var low_value:=1.0
	var high_value:=0.0
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var v:=img.get_pixel(x,y).r
			low_value=minf(low_value,v);high_value=maxf(high_value,v)
	return area.size.x>=img.get_width()/3 and high_value-low_value>.5
