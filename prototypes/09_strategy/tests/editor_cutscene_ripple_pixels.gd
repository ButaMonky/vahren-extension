# 描画結果の画素と波の重ね方を、同じ時刻で比べる。
extends SceneTree

const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Model := preload("res://scripts/strategy/cutscene_sample.gd")
var canvas: Canvas
var viewport: SubViewport
var directory := ""
var passed := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func capture() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()

func track(id: String, kind: String, values: Dictionary) -> Dictionary:
	return {"id":id, "kind":kind, "start":0.0, "end":6.0, "properties":values}

func ripple(id: String, box: Rect2, values: Dictionary) -> Dictionary:
	var item := track(id, "region_distortion", values)
	item.region = {"x": box.position.x, "y": box.position.y, "width": box.size.x, "height": box.size.y}
	return item

func shot(tracks: Array) -> Dictionary:
	return {"duration":6.0, "tracks":tracks}

func check(ok: bool, note: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", note)

func eq(a: Color, b: Color) -> bool:
	return absf(a.r-b.r)<0.012 and absf(a.g-b.g)<0.012 and absf(a.b-b.b)<0.012 and absf(a.a-b.a)<0.012

func texture(name: String, resolution: Vector2i, tint: Color) -> String:
	var image := Image.create_empty(resolution.x,resolution.y,false,Image.FORMAT_RGBA8)
	image.fill(tint)
	var file := directory.path_join(name + ".png")
	check(image.save_png(file) == OK, "試験画像 " + name)
	return file

func run() -> void:
	directory = ProjectSettings.globalize_path("user://ripple-pixels-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(directory)
	var pattern := Image.create_empty(1920,1080,false,Image.FORMAT_RGBA8)
	for y in range(0,1080,32):
		for x in range(0,1920,32):
			pattern.fill_rect(Rect2i(x,y,32,mini(32,1080-y)),
				Color(float((x/32+1)%9)/8.0,float((y/32+1)%9)/8.0,0.125))
	var art_file := directory.path_join("grid.png")
	check(pattern.save_png(art_file)==OK,"目盛りのある試験画像を作る")
	var red := texture("red", Vector2i(200,200), Color.RED)
	var blue := texture("blue", Vector2i(4,4), Color.BLUE)

	viewport = SubViewport.new()
	viewport.size = Vector2i(1920,1080)
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	canvas = Canvas.new()
	canvas.size = Vector2(1920,1080)
	viewport.add_child(canvas)

	var art := track("image","background",{})
	art.source = art_file
	var area := Rect2(400,300,600,450)
	var wave := ripple("first",area,{"amount":48.0,"wavelength":64.0,"rate":1.0,"angle":0.0,"feather":0.0})
	canvas.present(shot([art]))
	var baseline := await capture()
	canvas.present(shot([art,wave]))
	check(Model.validate(shot([art,wave])).is_empty(),"波の設定を保存できる")
	var a := await capture()
	var point := Vector2i(610,316)
	var start := a.get_pixelv(point)
	check(eq(start,baseline.get_pixel(point.x+48,point.y)) and not eq(start,baseline.get_pixelv(point)), "波は設定された方向へ色を動かす")
	check(eq(a.get_pixel(350,316),baseline.get_pixel(350,316)), "波の外側の画素が変わらない")
	canvas.seek(0.5)
	a = await capture()
	check(eq(a.get_pixelv(point),baseline.get_pixel(point.x-48,point.y)), "半周期で波が反対に動く")
	canvas.seek(0.0)
	a = await capture()
	check(eq(a.get_pixelv(point),start), "巻き戻すと同じ画素になる")
	var second := wave.duplicate(true)
	second.id = "second"
	canvas.present(shot([art,wave,second]))
	a = await capture()
	check(eq(a.get_pixelv(point),baseline.get_pixel(point.x+96,point.y)), "2本目は1本目の結果を使う")
	var gray := track("gray","region_grayscale",{"strength":100.0})
	gray.region = wave.region.duplicate()
	canvas.present(shot([art,gray,wave,second]))
	a = await capture()
	var input := baseline.get_pixel(point.x+96,point.y)
	var luminance := input.r*0.2126+input.g*0.7152+input.b*0.0722
	check(eq(a.get_pixelv(point), Color(luminance,luminance,luminance)), "波をかけた結果を白黒にできる")

	var vertical := ripple("vertical",area,{"amount":48.0,"wavelength":64.0,"rate":0.0,"angle":90.0,"feather":0.0})
	canvas.present(shot([art,vertical]))
	a = await capture()
	check(eq(a.get_pixel(416,516),baseline.get_pixel(416,468)), "角度を変えると揺れる方向が変わる")
	var feather := ripple("feather",Rect2(383,300,600,450),{"amount":48.0,"wavelength":64.0,"rate":0.0,"angle":0.0,"feather":64.0})
	canvas.present(shot([art,feather]))
	a = await capture()
	check(eq(a.get_pixel(386,316),baseline.get_pixel(386,316)) and not eq(a.get_pixel(386,316),baseline.get_pixel(434,316)), "ぼかした縁で元の画像へ戻る")
	feather.properties.amount = 0.0
	canvas.seek(0.0)
	a = await capture()
	check(eq(a.get_pixelv(point),baseline.get_pixelv(point)) and canvas._ripples.all(func(p): return p.copy.copy_mode == BackBufferCopy.COPY_MODE_DISABLED),
		"揺れの幅が0なら画面をコピーしない")

	var under := track("under","background",{})
	under.source = blue
	# 200×200 の一枚絵は X・Y が絵の中央なので、x 500〜700、y 400〜600 に出る。
	var figure := track("figure","portrait",{"x":600.0,"y":500.0,"scale":1.0,"opacity":0.5})
	figure.source = red
	var lens := ripple("lens",Rect2(400,428,600,450),{"amount":48.0,"wavelength":64.0,"rate":0.0,"angle":0.0,"feather":0.0})
	var nested := track("nested","composition",{})
	nested.shot = shot([figure,lens])
	canvas.present(shot([under,nested]))
	a = await capture()
	check(eq(a.get_pixel(460,444),Color(0.5,0,0.5)) and eq(a.get_pixel(680,444), Color.BLUE),
		"入れ子の波でも半透明と透明な画素が保たれる")

	canvas.position = Vector2(300,100)
	canvas.size = Vector2(960,720)
	var edge := ripple("edge",Rect2(0,0,550,180),{"amount":96.0,"wavelength":64.0,"rate":0.0,"angle":90.0,"feather":0.0})
	canvas.present(shot([art]))
	var letterbox_base := await capture()
	canvas.present(shot([art,edge]))
	a = await capture()
	check(eq(a.get_pixel(308,194),letterbox_base.get_pixel(308,190))
		and eq(a.get_pixel(308,188),letterbox_base.get_pixel(308,188)), "描画範囲の外にある余白を拾わない")

	canvas.position = Vector2.ZERO
	canvas.size = Vector2(1920,1080)
	for count in [0,1,4]:
		var tracks := [art]
		for i in count:
			tracks.append(ripple("band%d" % i,Rect2(120+300*i,260+100*(i%2),680,460),wave.properties.duplicate()))
		canvas.present(shot(tracks))
		for i in 12:
			canvas.seek(float(i)/30.0)
			await RenderingServer.frame_post_draw
		var times: Array[float] = []
		for i in 36:
			var begin := Time.get_ticks_usec()
			canvas.seek(float(i+15)/30.0)
			await RenderingServer.frame_post_draw
			times.append(float(Time.get_ticks_usec()-begin)/1000)
		times.sort()
		print("patches=",count,", median=",times[18]," ms, P95=",times[34]," ms")
	viewport.queue_free()
	await process_frame
	for filename: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(filename))
	DirAccess.remove_absolute(directory)
	print("波の画素確認　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed!=0))
