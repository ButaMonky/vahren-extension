# #3230　拡大するコマの転送、隣との境界、再利用と解放を確認する。
# 通常の画面付き実行でGPU、互換描画では従来の切り出しを通す。
extends SceneTree

const Looks := preload("res://scripts/classic_shot_looks.gd")
var reference: Array[Image] = []
var sprites: Array[Sprite2D] = []
var passed := 0
var failed := 0

# 不一致の条件を記録し残る項目も調べる。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("失敗 ", label)

# 端の半透明画素と透明部分の色も含めて照合する。
func _frames(format: Image.Format, draw: bool) -> Array[RID]:
	var ids: Array[RID] = []
	var image := Image.create(99, 35, false, format)
	for y in 35:
		for x in 99:
			image.set_pixel(x, y, Color8(2*x, 7*y, x+y, (3*x+2*y)%256))
	var tex := ImageTexture.create_from_image(image)
	var source := tex.get_image()
	_check(Looks.linear_frame_texture(tex, Rect2(0,0,33,35), 1.0) == null, "等倍")
	_check(Looks.linear_frame_texture(tex, Rect2(0,0,33.5,35), 2.0) == null, "小数")
	_check(Looks.linear_frame_texture(tex, Rect2(0,0,99,35), 2.0) == null, "全体")
	_check(Looks.linear_frame_texture(tex, Rect2(67,0,33,35), 2.0) == null, "範囲外")
	for i in 3:
		var rect := Rect2i(33*i, 0, 33, 35)
		var tile := Looks.linear_frame_texture(tex, Rect2(rect), 2.0)
		_check(tile != null, "切り出し")
		if tile == null: continue
		_check(tile == Looks.linear_frame_texture(tex, Rect2(rect), 3.0), "再利用")
		_check(tile.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR, "補間")
		var part := tile.diffuse_texture
		_check(part.get_image().get_data() == source.get_region(rect).get_data(), "画素")
		if part is Texture2DRD:
			ids.append(part.texture_rd_rid)
			_check(format == Image.FORMAT_RGBA8, "形式")
		if draw:
			var sprite := Sprite2D.new()
			sprite.texture = tile
			sprite.position = Vector2(70+90*i, 70)
			sprite.scale = Vector2(2,2)
			reference.append(source.get_region(rect))
			sprites.append(sprite)
			root.add_child(sprite)
	_check(tex.get_image().get_data() == source.get_data(), "元画像")
	return ids

# 戦闘中の解放と、画面に出したままの終了を分けて確認する。
func _run() -> void:
	Looks.forget_textures()
	Looks.scale_filter = "smooth"
	Looks.smooth_from = 1.0
	if DisplayServer.get_name() == "headless":
		var tex := ImageTexture.create_from_image(Image.create(32,16,false,Image.FORMAT_RGBA8))
		_check(Looks._copy_frame_on_gpu(tex, Rect2i(0,0,16,16)) == null, "画面なし")
	else:
		var ids := _frames(Image.FORMAT_RGBA8, false)
		_frames(Image.FORMAT_RGB8, false)
		Looks.forget_textures()
		await RenderingServer.frame_post_draw
		var rd := RenderingServer.get_rendering_device()
		for id in ids:
			_check(not rd.texture_is_valid(id), "解放")
		var drawn := _frames(Image.FORMAT_RGBA8, true)
		_check(drawn.size() == ids.size(), "再読込")
		if "--require-gpu" in OS.get_cmdline_user_args():
			_check(ids.size() == 3 and drawn.size() == 3, "GPUで3コマずつ転送")
		print("GPU copies ", ids.size(), " + ", drawn.size())
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		# 画面出力には拡大補間と半透明の合成結果も含まれる。同じ位置で旧方式と照合する。
		var pixels := root.get_texture().get_image().get_data()
		for i in sprites.size():
			var old := CanvasTexture.new()
			old.diffuse_texture = Looks.shot_texture_from_image(reference[i])
			old.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			sprites[i].texture = old
		await RenderingServer.frame_post_draw
		_check(not pixels.is_empty() and pixels == root.get_texture().get_image().get_data(), "合成後の画面")
	print("check_shot_frame_copy: ", passed, " passed, ", failed, " failed")
	quit(1 if failed else 0)

# 描画機器が使える最初のフレームから調べる。
func _initialize() -> void:
	_run.call_deferred()
