# 桜吹雪と紅葉。木ごとのノードを作らず、表示中の樹冠だけをまとめて描く。
extends Node2D

const Pixels := preload("res://scripts/leaf_pixels.gd")
const CHERRY := 1
const MAPLE := 2
const CHERRIES := ["higan", "oshima", "shidare", "yaebeni", "yama", "kanzan", "gyoiko",
	"kawazu", "kanhi", "mame", "shirotae", "fugen", "amano", "somei"]
const MAPLES := ["iroha", "kawa", "itaya", "hauchi", "oo", "ko"]
const RATE := 16
const HISTORY := 256

var _trees: Array[Rect2] = []
var _kinds := PackedByteArray()
var _sheets: Dictionary = {}
var _time := 0.0
var _distance := 0.0
var _history := PackedFloat64Array()
var _oldest := 0
var _had_trees := false


static func species(id: String) -> int:
	if not (id.begins_with("est_sakura_") or id.begins_with("sakura52_") or id.begins_with("tr171_maple171_")):
		return 0
	if id.right(2) not in ["_0", "_1", "_2", "_3"]:
		return 0
	var base := id.left(-2)
	if base == "est_sakura" or base.trim_prefix("sakura52_") in CHERRIES:
		return CHERRY
	if base.trim_prefix("tr171_maple171_") in MAPLES:
		return MAPLE
	return 0


static func old_overlay(id: String) -> bool:
	# 湖上の霧 x52_haze_0～2 は残す。
	return id in ["spring_breeze_0", "spring_breeze_1", "spring_breeze_2", "spring_breeze_3",
		"spring_breeze_4", "x52_haze_3", "x52_haze_4", "x52_haze_5"]


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_history.resize(HISTORY)


func begin_batch() -> void:
	_trees.clear()
	_kinds.clear()


func register_tree(at: Vector2, size: Vector2, kind: int) -> void:
	if (kind != CHERRY and kind != MAPLE) or size.x <= 0 or size.y <= 0:
		return
	_trees.append(Rect2(at, size))
	_kinds.append(kind)


func end_batch() -> void:
	var active := not _trees.is_empty()
	if active or _had_trees:
		queue_redraw()
	_had_trees = active


# 風向変更で飛行中の粒を瞬間移動させないよう、風速の積分値を過去16秒分保持。
# 表示外でも木に依存せず進む。巻き戻した時点より先の風は次の再生時に上書き。
func advance(delta: float, wind: float) -> void:
	if delta == 0.0:
		return
	var next := maxf(_time + delta, 0.0)
	var tick := floori(next * RATE)
	if delta < 0:
		_distance = _distance_at(next)
		if tick < _oldest:
			_oldest = tick
			_history[tick % HISTORY] = _distance
	else:
		var speed := clampf(wind, -1.0, 1.0)
		_oldest = maxi(_oldest, tick - HISTORY + 1)
		for i in range(maxi(_oldest, floori(_time * RATE) + 1), tick + 1):
			_history[i % HISTORY] = _distance + speed * (float(i) / RATE - _time)
		_distance += speed * delta
	_time = next
	if not _trees.is_empty():
		queue_redraw()


func _distance_at(t: float) -> float:
	var tick := floori(t * RATE)
	if tick < _oldest:
		return _history[_oldest % HISTORY]
	var a := _history[tick % HISTORY]
	if tick == floori(_time * RATE):
		var span := _time * RATE - tick
		return lerpf(a, _distance, (t * RATE - tick) / span) if span > 0 else a
	return lerpf(a, _history[(tick + 1) % HISTORY], t * RATE - tick)


func _sheet(kind: int) -> Texture2D:
	if not _sheets.has(kind):
		var data: String = Pixels.PETAL if kind == CHERRY else Pixels.MAPLE
		var image := Image.create_from_data(96, 12, false, Image.FORMAT_RGBA8, data.hex_decode())
		_sheets[kind] = ImageTexture.create_from_image(image)
	return _sheets[kind]


func _draw() -> void:
	for i in _trees.size():
		var tree := _trees[i]
		var kind := _kinds[i]
		var sheet := _sheet(kind)
		var cherry := kind == CHERRY
		var count := 8 if cherry else 3
		# 配列の順番に依存しない。画面に再入したときも位相を保つ。
		var key := hash(Vector2i(tree.position.round())) & 0xffff
		for j in count:
			var seed := (key + j * 40503) & 0xffff
			var duration := (5.2 if cherry else 3.4) + float(seed & 15) * 0.083
			var progress := fposmod(_time / duration + seed / 65536.0, 1.0)
			var alpha := minf(1.0, minf(progress * 9.0, (1.0 - progress) * 6.0))
			var turn := progress * (2.7 if cherry else 1.65) + ((seed >> 5) & 63) / 64.0
			var phase := turn * 64.0
			var n := floori(phase)
			var wave: Vector2 = Pixels.SWAY[n & 63]
			wave = wave.lerp(Pixels.SWAY[(n + 1) & 63], phase - n)
			var x := 0.20 + 0.60 * float((seed >> 4) & 31) / 31.0
			var y := 0.14 + 0.28 * float((seed >> 9) & 15) / 15.0
			var pos := tree.position + tree.size * Vector2(x, lerpf(y, 0.96, progress))
			pos += wave * (Vector2(7, 2) if cherry else Vector2(13, 5))
			pos.x += (_distance - _distance_at(_time - progress * duration)) * (18.0 if cherry else 12.0)
			var frame := (floori(turn * (16.0 if cherry else 24.0)) + seed) & 7
			draw_texture_rect_region(sheet, Rect2(pos.round() - Vector2(6, 6), Vector2(12, 12)),
				Rect2(frame * 12, 0, 12, 12), Color(1, 1, 1, alpha))
