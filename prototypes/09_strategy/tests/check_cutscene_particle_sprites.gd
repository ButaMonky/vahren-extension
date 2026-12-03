# 粒子画像の透過、コマ順、持ち運べる保存形式と取込検査を確認する。
extends SceneTree

const HELPER := "res://scripts/strategy/cutscene_particle_sprites.gd"
var good := 0
var bad := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	# 機能追加前に同じ試験を起動できるように、ここで読み込む。
	var helper: GDScript = load(HELPER) if FileAccess.file_exists(HELPER) else null
	if _check(helper != null, "粒子画像の取り込みを利用できる"):
		_static_image(helper)
		_sequence(helper)
		_grid_sheet(helper)
		_invalid(helper)
	print("check_cutscene_particle_sprites: 成功 %d、失敗 %d" % [good, bad])
	quit(int(bad > 0))


func _static_image(helper: GDScript) -> void:
	var png := _sprite(Color8(17, 78, 127, 136))
	var packed: Dictionary = helper.pack_png(png.save_png_to_buffer(), Vector2(1.0 / 3.0, 1.0))
	if not _check(packed.problem.is_empty(), "透過PNG一枚を取り込む"):
		return
	var sprite: Dictionary = packed.sprite
	var restored: Dictionary = helper.read(JSON.parse_string(JSON.stringify(sprite)))
	if not _check(restored.problem.is_empty(), "画像の登録先も元のファイルもない辞書からPNGを復元する"):
		return
	var image: Image = restored.image
	_check(image.get_size() == Vector2i(3, 2) and image.get_data() == png.get_data(),
		"非正方形、元の色、半透明、透明箇所のRGBを保つ")
	_check(helper.pivot_px(sprite, image.get_size()).is_equal_approx(Vector2(1.0, 2.0)),
		"透明画素を含むフレーム全体を基準に支点を保つ")
	_check(helper.frame_at(sprite, -1.0) == 0 and helper.frame_at(sprite, 42.0) == 0,
		"静止画は時刻に関係なく同じコマ")
	_check(not sprite.has("source") and not sprite.has("path"), "画像の元パスを保存しない")


func _sequence(helper: GDScript) -> void:
	var colors := [Color8(203, 32, 12, 88), Color8(56, 31, 207, 255), Color8(8, 167, 88, 220)]
	var ordered: Array[PackedByteArray] = []
	for color: Color in colors:
		ordered.append(_sprite(color).save_png_to_buffer())
	var packed: Dictionary = helper.pack_sequence(ordered, 8.0, Vector2(0.5, 0.5))
	if not _check(packed.problem.is_empty(), "寸法の合った連番を取り込む"):
		return
	var sprite: Dictionary = packed.sprite
	var decoded: Dictionary = helper.read(sprite)
	if not _check(decoded.problem.is_empty(), "連番のアトラスを復元する"):
		return
	var image: Image = decoded.image
	var order: Array[Color] = []
	for frame in range(3):
		var region: Rect2i = helper.frame_rect(sprite, image.get_size(), frame)
		order.append(image.get_pixelv(region.position + Vector2i.ONE))
	_check(order == colors, "連番は渡した順と各コマのRGBAを保存する")
	_check(helper.frame_at(sprite, 0.1249) == 0 and helper.frame_at(sprite, 0.125) == 1
		and helper.frame_at(sprite, 0.25) == 2, "各粒の秒数に応じてコマが切り替わる")
	_check(helper.frame_at(sprite, 9999999.0) == 2 and helper.frame_at(sprite, 0.05) == 0
		and helper.frame_at(sprite, 0.125) == 1, "逆向きのシークをしても同じ時刻に同じコマを表示する")

	var odd_rate := sprite.duplicate()
	odd_rate.fps = 49.0
	var boundary := 1.0 / 49.0
	_check(helper.frame_at(odd_rate, boundary - 1e-12) == 0
		and helper.frame_at(odd_rate, boundary) == 1, "小数のコマ境界でも切り替え直前と切り替え時刻を区別する")

	var strip := Image.create_empty(512, 1, false, Image.FORMAT_RGBA8)
	var wide: Array[PackedByteArray] = []
	for color: Color in [Color.RED, Color.YELLOW, Color.BLUE, Color.GREEN, Color.MAGENTA]:
		strip.fill(color)
		wide.append(strip.save_png_to_buffer())
	var multirow: Dictionary = helper.pack_sequence(wide)
	if _check(multirow.problem.is_empty(), "連番は画像の幅を超える前に次の行へ送る"):
		var data: Dictionary = helper.read(multirow.sprite)
		var wide_image: Image = data.image
		var fifth: Rect2i = helper.frame_rect(multirow.sprite, wide_image.get_size(), 4)
		_check(fifth == Rect2i(0, 1, 512, 1) and wide_image.get_pixelv(fifth.position) == Color.MAGENTA
			and is_zero_approx(wide_image.get_pixel(513, 1).a), "折り返したコマと未使用部分の透過を保つ")


func _grid_sheet(helper: GDScript) -> void:
	var colors := [Color.RED, Color.BLUE, Color.YELLOW, Color.MAGENTA]
	var sheet := Image.create_empty(6, 4, false, Image.FORMAT_RGBA8)
	for index in colors.size():
		var tile := _sprite(colors[index])
		sheet.blit_rect(tile, Rect2i(Vector2i.ZERO, tile.get_size()), Vector2i((index % 2) * 3, (index >> 1) * 2))
	var packed: Dictionary = helper.pack_sheet(sheet.save_png_to_buffer(), 2, 2, 3, 6.0, Vector2(0.0, 0.5))
	if not _check(packed.problem.is_empty(), "非正方形のコマがある2段のシートを取り込む"):
		return
	var sprite: Dictionary = packed.sprite
	var decoded: Dictionary = helper.read(sprite)
	if not _check(decoded.problem.is_empty(), "複数段のシートを復元する"):
		return
	var image: Image = decoded.image
	var left_second: Rect2i = helper.frame_rect(sprite, image.get_size(), 2)
	_check(left_second == Rect2i(0, 2, 3, 2) and image.get_pixelv(left_second.position + Vector2i.ONE) == Color.YELLOW,
		"シートを左から右へ読み、次の行の左に移る")
	_check(helper.frame_at(sprite, 9.0) == 2 and not helper.frame_rect(sprite, image.get_size(), 3).has_area(),
		"指定したコマ数を守り、余ったセルは使わない")


func _invalid(helper: GDScript) -> void:
	var bytes := _sprite(Color.RED).save_png_to_buffer()
	var wrong_size: Array[PackedByteArray] = [bytes,
		Image.create_empty(2, 2, false, Image.FORMAT_RGBA8).save_png_to_buffer()]
	var too_many: Array[PackedByteArray] = []
	too_many.resize(65)
	too_many.fill(bytes)
	var too_wide := Image.create_empty(513, 1, false, Image.FORMAT_RGBA8).save_png_to_buffer()
	_check(not helper.pack_sequence(wrong_size, 8.0).problem.is_empty()
		and not helper.pack_sequence(too_many, 8.0).problem.is_empty(), "連番の寸法違いと上限超過を検出する")
	_check(not helper.pack_sheet(bytes, 2, 1, 2, 6.0).problem.is_empty()
		and not helper.pack_sheet(bytes, 1, 1, 2, 6.0).problem.is_empty(),
		"割り切れない画像と格子数を超えたコマ数を検出する")
	_check(not helper.pack_png(too_wide).problem.is_empty(), "1コマの一辺の上限を守る")
	_check(not helper.pack_sheet(bytes, 1, 1, 1, INF).problem.is_empty()
		and not helper.pack_sheet(bytes, 1, 1, 1, 60.01).problem.is_empty()
		and not helper.pack_png(bytes, Vector2(-0.1, 0.5)).problem.is_empty(), "速さや支点の不正値を検出する")
	_check(not helper.pack_png(bytes.slice(0, 24)).problem.is_empty()
		and not helper.pack_png(PackedByteArray([1, 2, 3])).problem.is_empty(), "壊れたPNGと別形式を検出する")
	var too_large := bytes.duplicate()
	too_large[16] = 1
	_check("2048" in helper.pack_png(too_large).problem, "復号前に大き過ぎるPNGの寸法を検出する")
	var large := bytes.duplicate()
	large.resize(1024 * 1024 + 1)
	_check("1 MiB" in helper.pack_png(large).problem, "復号前に圧縮データの上限を確認する")
	var packed: Dictionary = helper.pack_png(bytes)
	if not packed.problem.is_empty():
		return
	var sprite: Dictionary = packed.sprite
	var wrong_version := sprite.duplicate()
	wrong_version.version = 2
	var wrong_count := sprite.duplicate()
	wrong_count.frames = 1.5
	var broken_bytes := sprite.duplicate()
	broken_bytes.png = "abc!"
	_check(not helper.validate(wrong_version).is_empty() and not helper.validate(wrong_count).is_empty()
		and not helper.validate(broken_bytes).is_empty(), "持ち運んだ辞書の版・コマ・壊れたデータを検出する")
	var unused_tail := sprite.duplicate()
	unused_tail["path"] = "C:/old/sprite.png"
	_check(not helper.validate(unused_tail).is_empty(), "外部参照入りの辞書を受け付けない")


func _sprite(color: Color) -> Image:
	var image := Image.create_empty(3, 2, false, Image.FORMAT_RGBA8)
	image.fill(Color8(99, 43, 135, 0))
	image.set_pixel(1, 1, color)
	return image


func _check(condition: bool, label: String) -> bool:
	if condition:
		good += 1
		print("OK " + label)
	else:
		bad += 1
		printerr("NG " + label)
	return condition
