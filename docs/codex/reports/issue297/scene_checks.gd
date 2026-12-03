# 岬の四場面を、1920×1080の実際の画素で点検する。
# 字幕・戦略画面の操作欄を避け、翅、枠、映写幕、測量士の画面内の位置を使う。
extends RefCounted

const GRID := 6


# verify.gd の TIMES に並ぶ3時刻の全画面。失敗時は、違った箇所を返す。
static func stage_samples(index: int, frames: Array) -> String:
	if frames.size() != 3:
		return "三つの時刻の画像が必要"
	for frame: Variant in frames:
		if not frame is Image or frame.get_size() != Vector2i(1920, 1080):
			return "全画面の画像が1920×1080ではない"
	match index:
		0:
			var wings := Rect2i(380, 235, 1160, 540)
			if _changes(frames[0], frames[1], wings) < 1000:
				return "0.4秒から1.6秒で翅が動いていない"
			if _changes(frames[0], frames[2], wings) > 5:
				return "0.4秒と2.0秒で同じ羽ばたきの姿勢へ戻っていない"
		1:
			if _changes(frames[0], frames[1], Rect2i(640, 195, 645, 216)) < 400:
				return "帽子が枠の上辺を越えていない"
			if _changes(frames[0], frames[1], Rect2i(625, 460, 670, 333)) < 1000:
				return "枠の内側に灯守が現れない"
			for border: Rect2i in [Rect2i(590, 825, 740, 11), Rect2i(505, 445, 89, 359), Rect2i(1330, 445, 91, 359)]:
				if _changes(frames[0], frames[1], border) > 3 or _changes(frames[1], frames[2], border) > 3:
					return "枠の下または左右に灯守が漏れている"
		2:
			return _heron(frames)
		3:
			return _surveyor(frames)
		_:
			return "未知の場面番号"
	return ""


# 水色の羽根を持つ人形と、幕に暗く大きく映る影を独立して探す。
static func _heron(frames: Array) -> String:
	var wall := Rect2i(720, 216, 895, 575)
	var ink := Color8(48, 40, 27)
	var faint := _pigment(frames[0], wall, ink)
	var middle := _pigment(frames[1], wall, ink)
	var late := _pigment(frames[2], wall, ink)
	if middle.x < 1200 or late.x < 1200 or faint.x > middle.x * 0.25:
		return "投影された鳥影が浮かび上がらない"
	if late.y < middle.y + 35:
		return "幕の鳥影が右へ移動していない"
	for frame: Image in frames:
		if _pigment(frame, Rect2i(420, 459, 371, 350), Color8(61, 116, 116)).x < 35:
			return "左手前の色付きの鳥が消えている"
	return ""


# 接写、人物の全身、顔のアップで実際に写る色と位置が切り替わるか。
static func _surveyor(frames: Array) -> String:
	var dial := Rect2i(680, 350, 350, 300)
	var dial_ink := Color8(60, 89, 100)
	if _pigment(frames[0], dial, dial_ink).x < 900 or _pigment(frames[1], dial, dial_ink).x > 100:
		return "方位計の文字盤から人物の全身へ切り替わらない"
	var coat := Color8(54, 108, 113)
	var right := Rect2i(1130, 325, 260, 465)
	var left := Rect2i(355, 220, 580, 570)
	var full := _pigment(frames[1], right, coat).x
	if full < 220 or _pigment(frames[0], right, coat).x > 45:
		return "二つ目のカットで右側に測量士が立たない"
	if _pigment(frames[2], left, coat).x < full * 1.5 or _pigment(frames[2], right, coat).x > 45:
		return "最後のカットが左側の測量士のアップにならない"
	return ""


# 小さな丸め誤差を許しながら、見た目の変わった格子点を数える。
static func _changes(first: Image, second: Image, area: Rect2i) -> int:
	var count := 0
	for y in range(area.position.y, area.end.y, GRID):
		for x in range(area.position.x, area.end.x, GRID):
			if _distance(first.get_pixel(x, y), second.get_pixel(x, y)) > 8.0 / 255.0:
				count += 1
	return count


# x に色の近い格子点の個数、y にその画面上の横座標の平均を返す。
static func _pigment(frame: Image, area: Rect2i, pigment: Color) -> Vector2:
	var count := 0
	var sum_x := 0
	for y in range(area.position.y, area.end.y, GRID):
		for x in range(area.position.x, area.end.x, GRID):
			if _distance(frame.get_pixel(x, y), pigment) <= 12.0 / 255.0:
				count += 1
				sum_x += x
	return Vector2(count, float(sum_x) / maxi(count, 1))


# 一番大きく変化した色成分で色の距離を測る。
static func _distance(a: Color, b: Color) -> float:
	return maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b)))
