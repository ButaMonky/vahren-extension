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
			await check_presets(d,easy)
			await push_button(d,easy.category_buttons["山岳・岩地"])
			await push_button(d,easy.buttons["山脈"])
			for k in easy.knobs:
				var old:PackedFloat32Array=d.result.heights.duplicate()
				var knob=easy.knobs[k]
				knob.value=knob.value+(7 if k!="seed" else 1);await settle()
				check(k+" が地図に効く",old!=d.result.heights)
				check(k+" 絵付きの説明",knob.bar.picture!=null and not knob.bar.tooltip_text.is_empty())
			await check_height_drag(d,easy)
		else:
			await push_button(d,easy.category_buttons["水辺・谷"])
			await push_button(d,easy.buttons["島"])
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

# 高さだけを続けて変え、下見と地図を通常の部品計算と照合する。
func check_height_drag(dialog,easy) -> void:
	var dims:Vector2i=dialog.result.size
	var sea:float=ed._height_ui.sea_level()
	var exact:=true
	for value:int in [1,2,3,64,191,255]:
		easy.knobs.height.value=value
		await settle()
		var expected:PackedFloat32Array=easy.sample(dialog.opts.parts,dims,dims,int(dialog.opts.seed))
		exact=exact and dialog.cached_field==expected
		exact=exact and easy.top.texture.get_image().get_data()==easy.gray(expected,dims).get_image().get_data()
		exact=exact and easy.iso.texture.get_image().get_data()==easy.relief(expected,dims).get_image().get_data()
		for i in expected.size():
			if not is_equal_approx(dialog.result.heights[i],clampf(sea+255*expected[i],0,255)):exact=false
	check("高さ1～255の下見と地図が部品の計算と一致",exact)

# 全分類で一覧の絵、選択した下見、実際の高さが各地形に対応するか確かめる。
func check_presets(dialog,easy) -> void:
	var thumbs:={}
	var previews:={}
	var outputs:={}
	var total:int=easy.Parts.PRESETS.size()
	var all_selected:=true
	var thumbnails_match:=true
	var ground_matches:=true
	var last_icon:Texture2D
	for group:String in easy.GROUPS:
		var previous_title:String=easy.title
		await push_button(dialog,easy.category_buttons[group])
		all_selected=all_selected and easy.title==previous_title
		for preset:String in easy.GROUPS[group]:
			var button:Button=easy.buttons[preset]
			await push_button(dialog,button)
			check(preset+" が選べる",button.is_visible_in_tree() and easy.title==preset and button.button_pressed)
			var heights:PackedFloat32Array=dialog.result.heights
			var dims:Vector2i=dialog.result.size
			var field:PackedFloat32Array=easy.sample(dialog.parts_ui.parts,dims,dims,int(dialog.opts.seed))
			var sea:float=ed._height_ui.sea_level()
			for i in heights.size():
				if not is_equal_approx(heights[i],clampf(sea+255*field[i],0,255)):ground_matches=false
			var reference:Image=easy.contrast_thumbnail(field,dims).get_image()
			var actual:Image=button.icon.get_image()
			var top_view:Image=easy.top.texture.get_image()
			thumbnails_match=thumbnails_match and actual.get_data()==reference.get_data() and top_view.get_data()==easy.gray(field,dims).get_image().get_data()
			thumbs[actual.get_data().hex_encode().sha256_text()]=true
			previews[easy.top.texture.get_image().get_data().hex_encode().sha256_text()]=true
			outputs[heights.to_byte_array().hex_encode().sha256_text()]=true
			last_icon=button.icon
	check("36種類を分類から選べる",all_selected and total>=36 and easy.buttons.size()==total)
	check("地形一覧・下見・実地図がすべて異なる",thumbs.size()==total and previews.size()==total and outputs.size()==total)
	check("各見本が選んだ地形の実寸の模様に一致する",thumbnails_match and ground_matches)
	await push_button(dialog,easy.category_buttons["平野・丘陵"])
	await push_button(dialog,easy.category_buttons["水辺・谷"])
	check("同じ広さでは見本を再利用",easy.buttons["干潟の水路"].icon==last_icon)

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
	var last:Button=easy.buttons["片裾の丘"]
	check("1920×1080の作成窓で両方の下見と地形一覧を表示",
		dialog.size.x>=1000 and dialog.size.y<=1080 and scroll.get_global_rect().encloses(top_view)
		and scroll.get_global_rect().encloses(iso_view) and scroll.get_global_rect().encloses(last.get_global_rect()))
	check("地形の絵の幅は100画素以上",first.icon.get_width()>=100)
	check("未表示の分類は見本の計算を待つ",easy.buttons["山脈"].icon==null and easy.buttons["島"].icon==null)
	var wide_columns:=first_row_count(easy)
	root.size=Vector2i(760,640)
	await settle()
	check("小さい親窓に作成窓が収まる",dialog.size.x<=root.size.x and dialog.size.y<=root.size.y)
	var narrow_columns:=first_row_count(easy)
	check("小さい作成窓で地形の絵が折り返す（先頭行 %d→%d枚・右端 %d／%d）"%[
		wide_columns,narrow_columns,roundi(last.get_global_rect().end.x),roundi(scroll.get_global_rect().end.x)],
		narrow_columns<wide_columns and easy.gallery.get_line_count()>1
		and last.get_global_rect().end.x<=scroll.get_global_rect().end.x+1)
	check("小さい作成窓でも確定できる",Rect2(Vector2.ZERO,Vector2(dialog.size)).encloses(dialog.get_ok_button().get_global_rect()))
	root.size=Vector2i(1920,1080)
	await settle()
	var panel=ui.layer_panel
	var background:Texture2D=panel._rows[0].get_icon(1)
	var previous:Texture2D=panel._rows[1].get_icon(1)
	easy.knobs.height.value=3
	await settle()
	check("高さ変更はノイズ自身の見本だけ更新",panel._rows[0].get_icon(1)==background and panel._rows[1].get_icon(1)!=previous)
	easy.knobs.height.value=2
	var dims:Vector2i=dialog.result.size
	var expected:PackedFloat32Array=easy.sample(dialog.opts.parts,dims,dims,int(dialog.opts.seed))
	var sea:float=ed._height_ui.sea_level()
	for i in expected.size():expected[i]=clampf(sea+255*expected[i],0,255)
	dialog.confirmed.emit()
	await settle()
	check("操作直後の確定にも最後の高さと設定を使う",ed.layer_stack.layers[1].heights==expected and ed.layer_stack.layers[1].noise_recipe.easy_values.height==2)
	ed.undo()
	check("高さ変更をまとめて元に戻せる",ed.layer_stack.layers.size()==1)
	ed.redo()
	check("やり直しで確定した高さに戻る",ed.layer_stack.layers[1].heights==expected)
	var img:Image=panel._rows[1].get_icon(1).get_image()
	check("選択範囲2×10のノイズに読める幅と濃淡がある",readable(img))
	var saved:Dictionary=ed.layer_stack.export_layers()
	ui.dock_tabs.current_tab=1
	ed.layer_stack.reset(ed)
	check("保存したノイズを再読込",ed.layer_stack.import_layers(ed,saved))
	ui.dock_tabs.current_tab=0
	await settle()
	var reopened:Image=panel._rows[1].get_icon(1).get_image()
	check("再読込とタブ復帰で同じ見本と高さ設定",reopened.get_data()==img.get_data() and ed.layer_stack.layers[1].noise_recipe.easy_values.height==2)
	var thin:Dictionary=ed.layer_stack.sheet("細いノイズ",Vector2i(1,256))
	thin.noise_recipe={}
	thin.influence.fill(1.0)
	for i in 256:thin.heights[i]=65.0+i/255.0
	check("幅1マス・高低差1でもノイズを判別",readable(panel.thumbnail(thin).get_image()))

# 最初の行に実際に並んだ枚数を数え、ウィンドウ幅で列数が変わるか調べる。
func first_row_count(easy) -> int:
	var count:=0
	var first_y:float=easy.buttons["なだらかな丘"].get_global_rect().position.y
	for button:Button in easy.buttons.values():
		if button.visible and is_equal_approx(button.get_global_rect().position.y,first_y):count+=1
	return count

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
