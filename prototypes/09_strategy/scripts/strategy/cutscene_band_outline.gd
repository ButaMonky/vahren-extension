# 選択枠は左上の画素中心から時計回りに描く。5周期で整数画素に戻る。
extends RefCounted

const PERIOD := 36
const DASH := PERIOD / 10.0
const INK := Color("e0e0e0")
# 実機の5周期分の縁。数値は各画素で線にかかる1/16単位の面積。
const ABOVE := "111100011110000111000011100001111000"
const BELOW := "122210002221000222100012220001222000"
const BEFORE := "011100001111000111100011110000111000"
const AFTER := "122210002221000222100012220001222000"
var _horizontal: ImageTexture
var _vertical: ImageTexture


# 画面に入る長さだけ用意する。長い帯でも各辺の描画回数は一定。
func _prepare(length: int) -> void:
	if _horizontal and _horizontal.get_width() >= length + PERIOD:
		return
	var strip := Image.create(PERIOD, 3, false, Image.FORMAT_RGBA8)
	for x in PERIOD:
		var start := floorf(x / (2.0 * DASH)) * 2.0 * DASH + 0.5
		# 実機の境界は1/16画素刻み。線の両端を同じ方向に丸める。
		var finish := ceilf((start + DASH) * 16.0) / 16.0
		var next := ceilf((start + 2.0 * DASH) * 16.0) / 16.0
		var coverage := minf(x + 1.0, finish) - maxf(x, ceilf(start*16.0)/16.0)
		coverage = maxf(0.0, maxf(coverage, x + 1.0 - next))
		strip.set_pixel(x, 0, Color(INK, int(ABOVE[x]) / 16.0))
		strip.set_pixel(x, 1, Color(INK, coverage))
		strip.set_pixel(x, 2, Color(INK, int(BELOW[x]) / 16.0))
	var width := ceili((length + PERIOD) / 256.0) * 256
	var line := Image.create(width, 3, false, Image.FORMAT_RGBA8)
	for at in range(0, width, PERIOD):
		line.blit_rect(strip, Rect2i(0, 0, mini(PERIOD, width-at), 3), Vector2i(at, 0))
	_horizontal = ImageTexture.create_from_image(line)
	for x in PERIOD:
		strip.set_pixel(x, 0, Color(INK, int(AFTER[x]) / 16.0))
		strip.set_pixel(x, 2, Color(INK, int(BEFORE[x]) / 16.0))
	for at in range(0, width, PERIOD):
		line.blit_rect(strip, Rect2i(0, 0, mini(PERIOD, width-at), 3), Vector2i(at, 0))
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
	# 下辺のすぐ下は段の罫線。細い帯は反対側の線を覆わない。
	var depth := 3 if h > 2 else 2
	# 右上で縦方向に曲がる破線は、角より先の上側の縁を塗らない。
	var turn := int(right == x+w and ABOVE[w % PERIOD] == "1" and BEFORE[w % PERIOD] == "0")
	if length > turn:
		canvas.draw_texture_rect_region(_horizontal, Rect2(left,y-1,length-turn,depth),
				Rect2(posmod(offset,PERIOD),0,length-turn,depth))
	if turn:
		canvas.draw_texture_rect_region(_horizontal, Rect2(right,y,1,depth-1),
				Rect2(w % PERIOD,1,1,depth-1))
	var bottom := 2 if h > 2 else 1
	canvas.draw_texture_rect_region(_horizontal, Rect2(left,y+h+1-bottom,length,bottom),
			Rect2(posmod(reverse+offset,PERIOD),2-bottom,length,bottom))
	# 一周した線が始点まで続く場合だけ、左上の半画素を閉じる。
	var phase := posmod(10*(w+h), PERIOD)
	if left == x and phase > 0 and phase <= PERIOD/2:
		canvas.draw_rect(Rect2(x,y,1,1), INK)
	if h < 2:
		return
	if right == x+w:
		canvas.draw_rect(Rect2(right+1,y,1,1), Color(INK, int(AFTER[w % PERIOD])/16.0))
		canvas.draw_rect(Rect2(right+1,y+h,1,1), Color(INK, int(AFTER[(w+h) % PERIOD])/16.0))
		var inset := int(w > 1)
		canvas.draw_texture_rect_region(_vertical, Rect2(right-inset,y+1,2+inset,h-1),
				Rect2(1-inset,posmod(w+1,PERIOD),2+inset,h-1))
	if left == x:
		var outside := int(x > labels)
		if outside and phase > 0 and phase <= PERIOD/2:
			canvas.draw_rect(Rect2(x-1,y,1,1), Color(INK, 1.0/16.0))
		if outside and BEFORE[posmod(reverse,PERIOD)] == "1":
			canvas.draw_rect(Rect2(x-1,y+h,1,1), Color(INK, 1.0/16.0))
		var width := 1 + outside + int(w > 1)
		# 角は上辺の縁と重なるので、最初の1画素だけ内側を半分にする。
		var corner := int(width > 1 + outside and h > 2)
		var source := posmod(reverse-h+1,PERIOD)
		canvas.draw_texture_rect_region(_vertical, Rect2(x-outside,y+1,width-corner,h-1),
				Rect2(1-outside,source,width-corner,h-1))
		if corner:
			canvas.draw_texture_rect_region(_vertical, Rect2(x+1,y+2,1,h-2), Rect2(2,source+1,1,h-2))
			canvas.draw_rect(Rect2(x+1,y+1,1,1),Color(INK, int(AFTER[source])/32.0))


# ObjectHover の中心は不透明度160/255。両脇は半分、外角は1/4、内角は3/4。
# 見切れた帯の左端に新しい枠を作らないよう、各辺を描く直前に切る。
func draw_hover(canvas: Control, band: Rect2, labels: int) -> void:
	var x := roundi(band.position.x)
	var y := roundi(band.position.y)
	var w := roundi(band.end.x) - x
	var h := roundi(band.end.y) - y
	if w < 1 or h < 1:
		return
	var clip := Rect2i(labels, y-1, maxi(0, floori(canvas.size.x)-labels), h+1)
	_hover_strip(canvas, clip, Rect2i(x,y-1,w,1), 80)
	for side in [x-1,x+w]:
		_hover_strip(canvas, clip, Rect2i(side,y-1,1,1), 40)
		_hover_strip(canvas, clip, Rect2i(side,y,1,h), 80)
	_hover_ring(canvas, clip, Rect2i(x,y,w,h), 160, 160)
	if w > 2 and h > 2:
		_hover_ring(canvas, clip, Rect2i(x+1,y+1,w-2,h-2), 80, 120)


func _hover_ring(canvas: Control, clip: Rect2i, box: Rect2i, alpha: int, corner: int) -> void:
	var x := box.position.x
	var y := box.position.y
	var w := box.size.x
	var h := box.size.y
	for row in range(y, y+h, maxi(1,h-1)):
		if alpha == corner:
			_hover_strip(canvas, clip, Rect2i(x,row,w,1), alpha)
		else:
			_hover_strip(canvas, clip, Rect2i(x,row,1,1), corner)
			if w > 1:
				_hover_strip(canvas, clip, Rect2i(x+w-1,row,1,1), corner)
			if w > 2:
				_hover_strip(canvas, clip, Rect2i(x+1,row,w-2,1), alpha)
	if h > 2:
		for col in range(x, x+w, maxi(1,w-1)):
			_hover_strip(canvas, clip, Rect2i(col,y+1,1,h-2), alpha)


func _hover_strip(canvas: Control, clip: Rect2i, strip: Rect2i, alpha: int) -> void:
	var visible := strip.intersection(clip)
	if visible.has_area():
		canvas.draw_rect(Rect2(visible), Color(1,1,1,alpha/255.0))
