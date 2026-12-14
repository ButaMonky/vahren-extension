# #2020 台詞の窓の顔の絵：決まった色（face_colorkey）を透明にする（クロマキー）の試験。自作の絵だけを使う。
#   ・背景の色の点は透明になる。背景から離れた所の同じような緑（服など）は残る。
#   ・縁で背景と混ざった点は半分透明になり、背景の緑が抜ける（緑の縁取りが残らない）。
#   ・原作と同じく、つながっていない所の、ちょうど同じ色の点も透明になる。
#   ・書き方（"0, 255, 131"・配列）を読める。舞台の face_colorkey が台詞の知らせに載る。
# 使い方：godot --headless --path . --script res://tests/check_issue_2020_face_colorkey.gd
extends SceneTree

const ChromaKey := preload("res://scripts/chroma_key.gd")
const KEY := Color(0.0, 1.0, 131.0 / 255.0)

var passed := 0
var failed := 0


func _initialize() -> void:
	_image()
	_parse()
	_event()
	print("check_issue_2020_face_colorkey: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


# 32×32：背景は key。真ん中に肌色の四角（10〜21）。その縁（9 と 22 の列・行）は肌色と key を半々に混ぜた色。
# 四角の中の (14..17, 14..17) は濃い緑の服。左上の離れた点 (2, 2) は背景と同じ色（つながっている）、
# 四角の中の (12, 12) もちょうど key の色（つながっていない所）。
func _make() -> Image:
	var skin := Color(1.0, 0.8, 0.7)
	var cloth := Color(0.1, 0.6, 0.25)
	var image := Image.create(32, 32, false, Image.FORMAT_RGB8)
	image.fill(KEY)
	for y in range(9, 23):
		for x in range(9, 23):
			var edge := x == 9 or x == 22 or y == 9 or y == 22
			image.set_pixel(x, y, skin.lerp(KEY, 0.5) if edge else skin)
	for y in range(14, 18):
		for x in range(14, 18):
			image.set_pixel(x, y, cloth)
	image.set_pixel(12, 12, KEY)
	return image


func _image() -> void:
	var image := _make()
	ChromaKey.apply(image, KEY)
	_check(image.get_format() == Image.FORMAT_RGBA8, "RGBA8 になる")
	_check(image.get_pixel(0, 0).a == 0.0 and image.get_pixel(31, 31).a == 0.0, "背景は透明")
	_check(image.get_pixel(12, 12).a == 0.0, "つながっていない所の、ちょうど同じ色も透明（原作と同じ）")
	var inner := image.get_pixel(15, 15)
	_check(inner.a == 1.0 and is_equal_approx(inner.g, 0.6), "背景から離れた服の緑は残る")
	_check(image.get_pixel(11, 15).a == 1.0, "肌は残る")
	var edge := image.get_pixel(9, 15)
	_check(edge.a > 0.2 and edge.a < 0.9, "縁の混ざった点は半分透明（%.2f）" % edge.a)
	_check(edge.g < 0.9 and edge.r > 0.8, "縁の点から背景の緑が抜けている（%s）" % edge)
	# 透明な点の色は、となりの見える点の色で埋まっている（縮めても緑がにじまない）。
	var small := image.duplicate() as Image
	small.resize(16, 16, Image.INTERPOLATE_BILINEAR)
	var green_halo := false
	for y in 16:
		for x in 16:
			var c := small.get_pixel(x, y)
			if c.a > 0.1 and c.g > c.r + 0.3:
				green_halo = green_halo or not (x >= 7 and x <= 8 and y >= 7 and y <= 8)
	_check(not green_halo, "縮めても縁に緑がにじまない")


func _parse() -> void:
	_check(ChromaKey.parse("0, 255, 131") == KEY, "\"0, 255, 131\" を読める")
	_check(ChromaKey.parse([0, 255, 131]) == KEY, "配列を読める")
	_check(ChromaKey.parse("") == null and ChromaKey.parse([1, 2]) == null and ChromaKey.parse("a,b,c") == null, "読めない値は null")


func _event() -> void:
	var src := FileAccess.get_file_as_string("res://scripts/battle_sim.gd")
	_check(src.contains("rules[\"face_colorkey\"] = stage.face_colorkey") and src.contains("ev[\"face_key\"] = rules.face_colorkey"),
			"舞台の face_colorkey が台詞の知らせに載る")
