# #2251、#2245 実際の戦闘描画と下見の子ノードで、自作の単色画像を合成する。
# --headless は分類だけ。画素試験は --rendering-method gl_compatibility で実行する。
extends SceneTree

const Looks := preload("res://scripts/classic_shot_looks.gd")
const View := preload("res://scripts/battle_view.gd")
const Preview := preload("res://scripts/strategy/classic_skill_playback_view.gd")
var failures := 0
var checks := 0


class Board:
	var cull_rect := Rect2(0, 0, 512, 512)
	var renderer:
		get: return self

	func ground_at(_x, _y) -> float:
		return 0.0

	func world(x, y, _z) -> Vector2:
		return Vector2(x, y)


class Sample:
	var board := Vector2i(4, 4)
	var problem := ""
	var caster := Vector2.ZERO
	var target := Vector2.ZERO
	var frames := [PackedFloat32Array([0, 2, 2, 1, 0, 24, 24, -1])]
	var looks := [PackedFloat32Array([0, 128, 0, 0])]
	var ages := []
	var rays := []
	var headings := []
	var style: Dictionary

	func style_of(_part) -> Dictionary:
		return style

	func flashes_at(_frame) -> Array:
		return []

	func part_label(_part) -> String:
		return ""


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("NG ", label)


func run() -> void:
	var part := {"vt_draw": true, "image": "a", "bright": true, "ground": "on*0", "color": "0,0,0"}
	var look := Looks.style(part)
	check(look.ground and not look.ground_layer and look.texture_add and look.color == Color.BLACK, "接地と発光")
	check(look.flash_color == Color.WHITE, "命中光は白を維持")
	for b in [true, "on"]:
		var plain := Looks.style({"image": "a", "bright": b, "color": "255,255,255"})
		check(plain.texture_add and not plain.bright, "印なしの発光は画像ありで原作式 %s" % str(b))
		var lineonly := Looks.style({"bright": b})
		check(not lineonly.texture_add and lineonly.bright, "印なしの発光は画像なしで従来 %s" % str(b))
	for g in [0, 1, 2, "on*0", "on*1", "on*2", true, false]:
		var s := Looks.style({"vt_draw": true, "image": "a", "ground": g})
		var group := int(g) if g is int else (int(g.get_slice("*", 1)) if g is String else 0)
		check(s.ground == (g is String or is_same(g, true)) and s.ground_layer == (group == 0)
				and s.texture_add == (group == 2), "分類 %s" % str(g))
	part.image = "@@"
	look = Looks.style(part)
	check(look.ground_layer and look.ground and not look.texture_add, "術者画像")
	if DisplayServer.get_name() != "headless":
		await pixels()
	print("check_issue_2251_blend ", checks, " checks, ", failures, " failed")
	quit(1 if failures else 0)


func pixels() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(640, 384)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var layer := View.ClassicShotLayer.new()
	layer.view = Board.new()
	var expected := {}
	var src := Color8(55, 120, 200)
	var id := 0
	for bg in [Color.BLACK, Color8(128,128,128), Color.WHITE, Color8(25,100,190)]:
		for tint in [Color.BLACK, Color.WHITE, Color8(80, 50, 120)]:
			for ta in [0, 128, 255]:
				var img := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
				img.fill(Color(src, ta / 255.0))
				var path := "synthetic_%d" % ta
				Looks._textures[path] = ImageTexture.create_from_image(img)
				for a in [0, 128, 255]:
					var point := Vector2i(16 + (id % 12) * 32, 16 + (id / 12) * 32)
					var box := ColorRect.new()
					box.color = bg
					box.position = Vector2(point) - Vector2(16, 16)
					box.size = Vector2(32, 32)
					vp.add_child(box)
					layer._styles[id] = Looks.style({"image": path, "color": [tint.r8,tint.g8,tint.b8],
							"vt_draw": true, "bright": true})
					layer.shots.append_array(PackedFloat32Array([id, point.x, point.y + 9, 1, 0, 16, 16, -1]))
					layer.looks.append_array(PackedFloat32Array([0, a, 0, 0]))
					expected[point] = bg.lerp((src + tint).clamp(), ta * a / 65025.0)
					id += 1
	# 一覧で先に登録した発光弾が通常弾の上に重なる。後から登録した地面の弾は下。
	for fields in [{"bright": true, "color": "80,50,120"}, {"color": "255,255,255"}, {"ground": 0, "color": "0,0,0"}]:
		layer._styles[id] = Looks.style({"vt_draw": true, "image": "synthetic_255"}.merged(fields))
		layer.shots.append_array(PackedFloat32Array([id, 64, 345, 1, 0, 24, 24, -1]))
		layer.looks.append_array(PackedFloat32Array([0, 128 if fields.has("bright") else 255, 0, 0]))
		id += 1
	expected[Vector2i(64, 336)] = src.lerp(Color8(135,170,255), 128.0/255.0)
	# 接地on*0の中心は持ち上げず、数値0の中心は9px上。描画層だけが同じ。
	for gx in [128, 192]:
		layer._styles[id] = Looks.style({"vt_draw": true, "image": "synthetic_255", "ground": "on*0" if gx == 128 else 0})
		layer.shots.append_array(PackedFloat32Array([id, gx, 345, 1, 0, 8, 8, -1]))
		layer.looks.append_array(PackedFloat32Array([0, 255, 0, 0]))
		expected[Vector2i(gx, 345 if gx == 128 else 336)] = src
		id += 1
	vp.add_child(layer)
	var preview := Preview.new()
	var sample := Sample.new()
	sample.style = Looks.style({"image": "synthetic_128", "vt_draw": true, "bright": true, "color": "80,50,120"})
	preview._playback = sample
	preview.position = Vector2(400, 0)
	preview.size = Vector2(128, 128)
	vp.add_child(preview)
	expected[Vector2i(464, 64)] = Color(0.2,0.26,0.2).lerp(Color8(135,170,255), 128.0*128.0/65025.0)
	for i in 4:
		await RenderingServer.frame_post_draw
	var image := vp.get_texture().get_image()
	for point: Vector2i in expected:
		var got := image.get_pixelv(point)
		var want: Color = expected[point]
		check(maxi(absi(got.r8-want.r8), maxi(absi(got.g8-want.g8), absi(got.b8-want.b8))) <= 3,
				"%s %s / %s" % [point, got, want])
	vp.queue_free()
