# #3208 通常の技の絵。画面付きでは個別・一括描画を全画素比較する。
extends SceneTree

const Looks := preload("res://scripts/classic_shot_looks.gd")
const Images := preload("res://scripts/classic_visual.gd")
var native: Object
var textures: Array[Texture2D] = []


func _initialize() -> void:
	if not ClassDB.class_has_method("TerrainNative", "draw_image_run"):
		print("SKIP 旧版ライブラリ")
		quit()
		return
	native = ClassDB.instantiate("TerrainNative")
	check.call_deferred()


func check() -> void:
	var node := Node2D.new()
	root.add_child(node)
	var item := node.get_canvas_item()
	if native.draw_image_run(item, []) != 0 or native.draw_image_run(item, [1]) != -1:
		quit(1)
		return
	for k in 4:
		var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
		for x in 24:
			for y in 24:
				img.set_pixel(x,y,Color(float(k)/3, x/24.0, y/24.0, float((x+y)%9)/9.0))
		textures.append(ImageTexture.create_from_image(img))
	var commands := []
	for i in [0, 1, 0]:
		commands.append_array([textures[i].get_rid(), Rect2(0,0,24,24), Vector2(60*i,0),
			Vector2(24,24), 0.0, Color.WHITE, false, textures[i]])
	if native.draw_image_run(item, commands) != 1:
		quit(1)
		return
	commands[10] = Vector2(20,0)
	if native.draw_image_run(item, commands) != 0:
		quit(1)
		return
	RenderingServer.canvas_item_clear(item)
	commands[10] = Vector2.INF
	if native.draw_image_run(item, commands) != -1:
		quit(1)
		return
	commands[10] = Vector2.ZERO
	commands[8] = RID()
	if native.draw_image_run(item, commands) != -1:
		quit(1)
		return
	print("shot_batch order OK")
	if DisplayServer.get_name() == "headless":
		quit()
		return
	root.size = Vector2i(960, 600)
	var reference := PackedByteArray()
	for enabled in [false, true]:
		var paint := draw_test.bind(node, enabled)
		node.draw.connect(paint)
		node.queue_redraw()
		await RenderingServer.frame_post_draw
		node.draw.disconnect(paint)
		var data := root.get_texture().get_image().get_data()
		print("shot_batch GPU ", enabled, " calls ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		if enabled and (data.is_empty() or data != reference):
			push_error("通常画像が不一致")
			quit(1)
			return
		reference = data
	print("shot_batch pixels OK")
	quit()


func draw_test(node: Node2D, enabled: bool) -> void:
	var images := Images.new()
	images.image_server = native
	for i in 512:
		var tex := textures[i % 4]
		var size := Vector2(20, 20) if i < 256 else Vector2(75, 46)
		var pos := Vector2(25 + (i % 32) * 29, 25 + (i / 32) * 36)
		var src := Rect2(0,0,24,24)
		var look := {"alpha_tip": -1.0, "alpha_butt": -1.0}
		var rot := 0.0 if i < 256 else i * 0.017
		var mirror := i >= 256 and i % 3 == 0
		if enabled:
			images.image(node, tex, src, pos, size, rot, Color(1,1,1,0.72), look, mirror)
		else:
			Looks.draw_image(node, tex, src, pos, size, rot, Color(1,1,1,0.72), look, mirror)
	images.flush_images(node)
