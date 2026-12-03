# 帯の先頭を0コマとして、一斉発生の予定から指定時刻に残る粒だけを取り出す。
extends RefCounted

const FPS := 30
const LIMIT := 256
const MAX_FRAME := 18000


# JSONを読み直した小数型の整数も受け付ける。
static func _integer(value: Variant, lo: int, hi: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value == floorf(value) and value >= lo and value <= hi


# 同じコマは1行にまとめ、周期の末端は次の周期の先頭で表す。
static func valid(emitter: Dictionary) -> bool:
	var rows: Variant = emitter.get("bursts", [])
	var period: Variant = emitter.get("burst_period", 0)
	if not rows is Array or rows.size() > LIMIT or not _integer(period, 0, MAX_FRAME) or not emitter.get("continuous", true) is bool:
		return false
	var previous := -1
	var total := 0
	for row: Variant in rows:
		if not row is Array or row.size() != 2 or not _integer(row[0], 0, MAX_FRAME) or not _integer(row[1], 1, LIMIT):
			return false
		if row[0] <= previous or (period > 0 and row[0] >= period):
			return false
		previous = int(row[0])
		total += int(row[1])
	return total <= LIMIT


# 新しい出生から上限までを選び、描画順は古い出生から返す。
static func living(emitter: Dictionary, age: float, max_lifetime := -1.0, is_alive := Callable()) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var rows: Array = emitter.get("bursts", [])
	if rows.is_empty():
		return result
	var last := floori(age * FPS + 1e-7)
	var window: float = emitter.lifetime if max_lifetime < 0.0 else max_lifetime
	var first := maxi(0, floori((age - window) * FPS + 1e-7) + 1)
	var period := int(emitter.get("burst_period", 0))
	@warning_ignore("integer_division")
	var newest := last / period if period > 0 else 0
	@warning_ignore("integer_division")
	var oldest := first / period if period > 0 else 0
	for cycle in range(newest, oldest - 1, -1):
		for i in range(rows.size() - 1, -1, -1):
			var frame := cycle * period + int(rows[i][0])
			if frame < first:
				break
			if frame > last:
				continue
			var room := LIMIT - result.size()
			if is_alive.is_valid():
				var live: Array[Vector2i] = []
				for j in int(rows[i][1]):
					var event := Vector2i(frame, j)
					if is_alive.call(event):
						live.append(event)
						if live.size() == room:
							break
				live.reverse()
				result.append_array(live)
			else:
				var remaining := mini(int(rows[i][1]), room)
				for j in range(remaining - 1, -1, -1):
					result.append(Vector2i(frame, j))
			if result.size() == LIMIT:
				result.reverse()
				return result
	result.reverse()
	return result
