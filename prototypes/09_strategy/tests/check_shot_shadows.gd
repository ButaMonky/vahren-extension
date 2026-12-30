# #3212 影の前半・地表画像・後半を混ぜて、従来の描画と全画素で照合する。
extends SceneTree

var native: Object
var canvas: Node2D
var rows := PackedInt32Array()
var shots := PackedFloat32Array()
var looks := PackedFloat32Array()
var use_native := false
var consumed := -1
const OFF := Vector2(165,40)
const SCALE := Vector3(16,8,2)
const AREA := Rect2(0,0,320,220)


func _initialize() -> void:
	if DisplayServer.get_name() == "headless" or not ClassDB.class_has_method("TerrainNative", "draw_shadow_run"):
		print("SKIP 画面と新しいDLLが必要")
		quit()
		return
	check.call_deferred()


func check() -> void:
	native = ClassDB.instantiate("TerrainNative")
	root.size = Vector2i(320,220)
	canvas = Node2D.new()
	root.add_child(canvas)
	for i in 32:
		rows.append(i)
		shots.append_array(PackedFloat32Array([int(i==24), i%5+0.125 if i!=5 else 80, i%7, 0,0, i*3, 6, 0]))
		looks.append_array(PackedFloat32Array([10, 32+9*i, 0, 0]))
	canvas.draw.connect(draw_test)
	await RenderingServer.frame_post_draw
	var ref := root.get_texture().get_image().get_data()
	use_native = true
	canvas.queue_redraw()
	await RenderingServer.frame_post_draw
	var data := root.get_texture().get_image().get_data()
	var ok := consumed == 24 and not ref.is_empty() and ref == data
	print("shadow prefix ",consumed," byte match ",ok)
	quit(0 if ok else 1)


func draw_test() -> void:
	canvas.draw_rect(AREA, Color.WHITE)
	var styles := {0:{"ground":false,"ring_radius":0.0,"ground_layer":false},1:{"ground":true}}
	if use_native:
		consumed = native.draw_shadow_run(canvas.get_canvas_item(),rows,shots,looks,styles,OFF,SCALE,AREA,4.0)
	for i in range(maxi(0,consumed),32):
		if i==24:
			canvas.draw_rect(Rect2(150,65,35,35),Color.BLUE)
			continue
		var x := shots[i*8+1]
		var y := shots[i*8+2]
		var foot := Vector2((x-y)*16,(x+y)*8)+OFF
		if not AREA.grow(58+maxf(i*3,6)*0.5).has_point(foot): continue
		canvas.draw_set_transform(foot,0,Vector2(1,0.5))
		canvas.draw_circle(Vector2.ZERO,clampf(maxf(i*3,6)*0.4,3,24),Color(0,0,0,0.28*clampf(looks[i*4+1]/255.0,0,1)))
		canvas.draw_set_transform(Vector2.ZERO)
