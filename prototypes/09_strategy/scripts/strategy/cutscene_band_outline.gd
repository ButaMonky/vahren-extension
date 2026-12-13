# 選択枠は左上の画素中心から時計回りに描く。5周期で整数画素に戻る。
extends RefCounted

const PERIOD := 36
const DASH := PERIOD / 10.0
const INK := Color("e0e0e0")
var _horizontal: ImageTexture
var _vertical: ImageTexture


# 画面に入る長さだけ用意する。長い帯でも辺ごとに描画は1回。
func _prepare(length: int) -> void:
	if _horizontal and _horizontal.get_width() >= length + PERIOD:
		return
	var strip := Image.create(PERIOD, 1, false, Image.FORMAT_RGBA8)
	for x in PERIOD:
		var start := floorf(x / (2.0 * DASH)) * 2.0 * DASH + 0.5
		# 実機の境界は1/16画素刻み。線の両端を同じ方向に丸める。
		var finish := ceilf((start + DASH) * 16.0) / 16.0
		var next := ceilf((start + 2.0 * DASH) * 16.0) / 16.0
		var coverage := minf(x + 1.0, finish) - maxf(x, ceilf(start*16.0)/16.0)
		strip.set_pixel(x, 0, Color(INK, maxf(0.0, maxf(coverage, x + 1.0 - next))))
	var width := ceili((length + PERIOD) / 256.0) * 256
	var line := Image.create(width, 1, false, Image.FORMAT_RGBA8)
	for at in range(0, width, PERIOD):
		line.blit_rect(strip, Rect2i(0, 0, mini(PERIOD, width-at), 1), Vector2i(at, 0))
	_horizontal = ImageTexture.create_from_image(line)
	line.rotate_90(CLOCKWISE)
	_vertical = ImageTexture.create_from_image(line)


func draw(canvas: Control, band: Rect2, labels: int) -> void:
	var x := roundi(band.position.x)
	var y := roundi(band.position.y)
	var w := roundi(band.end.x) - x - 1
	var h := roundi(band.end.y) - y - 1
	var left := maxi(labels, x)
	var right := mini(floori(canvas.size.x)-1, x+w)
	if left > right or h < 1:
		return
	var length := right - left + 1
	_prepare(maxi(length, h+1))
	var offset := left - x
	# 反対向きの辺は半周期ずらした模様を逆順の起点から読む。
	var reverse := 18 - 2*w - h
	canvas.draw_texture_rect_region(_horizontal, Rect2(left,y,length,1),
			Rect2(posmod(offset,PERIOD),0,length,1))
	canvas.draw_texture_rect_region(_horizontal, Rect2(left,y+h,length,1),
			Rect2(posmod(reverse+offset,PERIOD),0,length,1))
	if h < 2:
		return
	if right == x+w:
		canvas.draw_texture_rect_region(_vertical, Rect2(right,y+1,1,h-1),
				Rect2(0,posmod(w+1,PERIOD),1,h-1))
	if left == x:
		canvas.draw_texture_rect_region(_vertical, Rect2(x,y+1,1,h-1),
				Rect2(0,posmod(reverse-h+1,PERIOD),1,h-1))
