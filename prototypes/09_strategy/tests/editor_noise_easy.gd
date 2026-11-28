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
			check("12種以上が異なる下見",images.size()>=12 and images.size()==easy.buttons.size())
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
	await finish("かんたんノイズ")
