extends "res://tests/editor_paint_engine.gd"
const Convert := preload("res://scripts/editor/image_height_convert.gd")
const PNG := preload("res://scripts/editor/height_png.gd")
const Dialog := preload("res://scripts/editor/image_layer_dialog.gd")

func _initialize() -> void:
	await settle()
	temp_dir=OS.get_temp_dir().path_join("height-image-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()
	root.mode=Window.MODE_WINDOWED
	root.borderless=true
	root.gui_embed_subwindows=true
	await settle()
	root.size=Vector2i(1920,1080)
	var img:=Image.create_empty(3,1,false,Image.FORMAT_RGBAF)
	img.set_pixel(0,0,Color.RED)
	img.set_pixel(1,0,Color.GREEN)
	img.set_pixel(2,0,Color(0,0,1,0.25))
	var sea: int=ed._height_ui.sea_level()
	var opts:={"radius":0,"center":false,"low":-sea,"high":255-sea}
	var methods:=true
	for m in 7:
		opts.method=m
		var l:=Convert.convert(ed,img,opts)
		methods=methods and absf(l.heights[0]-[54.213,85,255,255,0,0,255][m])<0.01
	opts.method=3
	opts.invert=true
	opts.radius=1
	var smooth:=Convert.convert(ed,img,opts)
	check("明るさ3種・RGBA・高さの範囲・反転・平滑化",methods and absf(smooth.heights[0]-127.5)<0.01)
	opts.erase("invert")
	opts.radius=0
	opts.method=7
	opts.legend=["ff0000","00ff00","ffffff"]
	opts.threshold=1
	var ramp:=Convert.convert(ed,img,opts)
	opts.reject=false
	check("凡例の低・中・高、遠い色の除外と最近色",ramp.heights[0]==0 and absf(ramp.heights[1]-127.5)<0.01 and ramp.influence[2]==0 and Convert.convert(ed,img,opts).influence[2]>0 and Convert.ramp_sample(Convert.lab(Color.WHITE),PackedVector3Array([Convert.lab(Color.RED),Convert.lab(Color.GREEN),Convert.lab(Color.WHITE)] )).x==1)
	var entries:=Convert.palette(img,3)
	var stable: bool=entries==Convert.palette(img,3)
	for e in entries:
		var c:=Color.from_string(e.color,Color.BLACK)
		e.height=30 if c.r>0.9 else -4
		e.terrain="rock" if c.r>0.9 else ""
	opts.method=8
	opts.palette=entries
	var mapped:=Convert.convert(ed,img,opts)
	var preset:=temp_dir.path_join("colors.json")
	Dialog.save_palette(entries,preset)
	check("3色の再現性・高さと地形・プリセットの往復",stable and entries.size()==3 and mapped.heights[0]==sea+30 and mapped.terrain[0]=="rock" and Dialog.load_palette(preset)==entries)
	var d:=Dialog.new()
	ed.add_child(d)
	d.setup(ed,img,"地形",true)
	d.opts=opts
	d.refresh()
	var before: Dictionary=d.original[0]
	var terrain_ok: bool=ed.map.terrain[0]=="rock" and ed.map.h_at(Vector2i.ZERO)==int(before.heights[0]) and ed.map.terrain[1]==before.terrain[1]
	var pics:=ProjectSettings.globalize_path("user://TASK-068")
	DirAccess.make_dir_recursive_absolute(pics)
	await settle()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(pics.path_join("import.png"))
	d.finish(true)
	var height_ok:bool=ed.map.h_at(Vector2i.ZERO)==int(before.heights[0]) and ed.map.terrain[0]=="rock"
	ed.undo()
	check("地形だけの下見と確定、取り消し",terrain_ok and height_ok and ed.map.h_at(Vector2i.ZERO)==int(before.heights[0]))
	opts.method=3
	opts.alpha=false
	opts.key=true
	opts.key_color=Color.GREEN
	var keyed:=Convert.convert(ed,img,opts)
	check("透明度・無視・指定色で抜く",mapped.influence[2]==0.25 and keyed.influence[2]==1 and keyed.influence[1]==0)
	var l:=ed.layer_stack.sheet("細かな高さ",Vector2i(2,1)) as Dictionary
	l.heights=PackedFloat32Array([64.125,64.25])
	l.influence.fill(1)
	var file:=temp_dir.path_join("height.png")
	var err:=PNG.save_height(file,l,16,true,false)
	var back:=PNG.load_image(file)
	opts={"low":-sea,"high":255-sea,"center":false}
	var reread:=Convert.convert(ed,back,opts)
	opts.size=Vector2i(4,2)
	var custom:=Convert.convert(ed,back,opts)
	opts.fit=true
	var fit:=Convert.convert(ed,back,opts)
	check("16ビットの小数を保存・再読込、元寸法・指定・地図に合わせる",err==OK and reread.size==Vector2i(2,1) and absf(reread.heights[0]-64.125)<0.003 and absf(reread.heights[1]-64.25)<0.003 and custom.size==Vector2i(4,2) and fit.size.x==mini(ed.map.width,ed.map.height*2))
	var settings=ed._height_ui.settings
	settings.set_thumb_size(96)
	var saved=JSON.parse_string(FileAccess.get_file_as_string(settings.storage_path))
	check("レイヤー見本の寸法と保存",ed._height_ui.layer_panel.thumbnail(ed.layer_stack.layers[0]).get_width()==96 and saved.thumb_size==96)
	DirAccess.remove_absolute(file)
	DirAccess.remove_absolute(preset)
	ed.queue_free()
	await settle()
	print("画像から高さの試験：成功 %d、失敗 %d"%[ok,ng])
	quit(0 if ng==0 else 1)
