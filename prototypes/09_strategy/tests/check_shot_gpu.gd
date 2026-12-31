# #3210 透明な区画を除いた技画像を、回転・左右反転・重なりのある条件で比較する。
extends SceneTree

const ShaderFactory := preload("res://scripts/shot_gpu.gd")
const Blend := preload("res://scripts/classic_shot_blend.gd")
var native: Object
var tex: CanvasTexture
var node: Node2D
var enabled := false


func _initialize() -> void:
	if not ClassDB.class_has_method("TerrainNative", "begin_gpu_images") or DisplayServer.get_name() == "headless":
		print("SKIP 画面付きの新版ライブラリが必要")
		quit()
		return
	check.call_deferred()


func check() -> void:
	root.size = Vector2i(960,600)
	native = ClassDB.instantiate("TerrainNative")
	node = Node2D.new()
	root.add_child(node)
	var img := Image.create(64,64,false,Image.FORMAT_RGBA8)
	for x in 64:
		for y in 64:
			var d := Vector2(x-31,y-31).length()
			if d < 18:
				img.set_pixel(x,y,Color(x/64.0,y/64.0,1.0,1.0-d/18))
	tex = CanvasTexture.new()
	tex.diffuse_texture = preload("res://scripts/classic_shot_looks.gd").shot_texture_from_image(img)
	tex.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	node.draw.connect(paint)
	for add in [false,true]:
		var before: Vector3 = native.gpu_image_stats()
		var ref := PackedByteArray()
		for mode in [false,true]:
			enabled = mode
			node.material = ShaderFactory.material(add) if enabled else (Blend.material() if add else null)
			node.queue_redraw()
			await RenderingServer.frame_post_draw
			var data := root.get_texture().get_image().get_data()
			if not enabled:
				ref = data
				continue
			var worst := 0
			if ref.is_empty() or ref.size() != data.size():
				quit(1)
				return
			for i in data.size():
				worst = maxi(worst, absi(data[i]-ref[i]))
			var stats: Vector3 = native.gpu_image_stats() - before
			print("shot_gpu ", add, " max ", worst, " stats ", stats)
			if worst > 2 or stats.x == 0 or stats.z < stats.y*0.5:
				quit(1)
				return
	quit()


func paint() -> void:
	var images := []
	for i in 18:
		images.append_array([tex.get_rid(),Rect2(0,0,64,64),Vector2(50+i%6*163,64+i/6*200),
				Vector2(380+i*5,305+i*3),i*0.153,Color(0.5,0.26,0.9,0.8),i%3==0,tex])
	native.begin_gpu_images(node.get_canvas_item(), enabled)
	native.draw_image_run(node.get_canvas_item(), images)
	native.begin_gpu_images(node.get_canvas_item(), false)
