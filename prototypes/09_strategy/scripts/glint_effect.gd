extends Node2D

# 物の上に重ねる光。反射用画像や影には含めない。
const Pixels = preload("res://scripts/glint_pixels.gd")
const ICE := 1
const SWEET := 2
const SIDE := 24
const FRAMES := 16
const RATE := 24.0
const CACHE_LIMIT := 512
const CRYSTALS := ["am44_fan", "am44_twin", "am44_spray", "am44_geode", "am44_vein",
	"am44_frost", "am44_rosette", "am44_column", "am44_wedge", "am44_lens",
	"am44_spire", "prism44_crown"]
const SUGAR := ["dream45_slipper", "dream45_heart", "sug45_swan", "sug45_gummy",
	"cake45_candy", "cake45_macaron", "choc45_bonbon"]

var _sheets: Dictionary = {}
var _cache: Dictionary = {}
var _items: Array[Dictionary] = []
var _time := 0.0
var _tick := 0
var _was_used := false
var _screen := Transform2D.IDENTITY
var _bounds := Rect2()


# 停止したまま視点を動かしても、光の時刻を変えずに描画範囲を更新する。
func _process(_delta: float) -> void:
	var screen := get_global_transform_with_canvas()
	var bounds := get_viewport_rect()
	if screen != _screen or bounds != _bounds:
		_screen = screen
		_bounds = bounds
		queue_redraw()


static func style_for(id: String, definition: Dictionary) -> int:
	# 既存アニメ、地表、破損差分は対象外。
	# 氷の宮殿は既存演出を残す。
	if definition.get("decal", false) or definition.has("anim") or definition.has("glint_host"):
		return 0
	if not (id.begins_with("raw44_") or id.begins_with("am44_") or id.begins_with("prism44_") or id.begins_with("dream45_") or id.begins_with("sug45_") or id.begins_with("cake45_") or id.begins_with("choc45_")):
		return 0
	if id.length() < 3 or id[-2] != "_" or id[-1] not in ["0", "1", "2", "3"]:
		return 0
	var stem := id.left(-2)
	if stem.begins_with("raw44_") or stem in CRYSTALS:
		return ICE
	if stem in SUGAR:
		return SWEET
	return 0

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func begin_batch() -> void:
	_was_used = not _items.is_empty()
	_items.clear()

# at は描画する画像の左上。
# 表示対象の通常状態の物だけを登録する。
func register_item(at: Vector2, image: Image, kind: int) -> void:
	if kind not in [ICE, SWEET] or image == null or image.is_empty() or image.is_compressed():
		return
	var key := image.get_instance_id()
	if not _cache.has(key):
		if _cache.size() >= CACHE_LIMIT:
			_cache.clear()
		_cache[key] = _highlights(image)
	var points: PackedVector2Array = _cache[key]
	if points.is_empty():
		return
	if not _sheets.has(kind):
		var source: String = Pixels.ICE if kind == ICE else Pixels.SWEET
		var data := source.hex_decode()
		if data.size() != SIDE * SIDE * FRAMES * 4:
			push_error("きらめきの画像サイズが不正です")
			return
		_sheets[kind] = ImageTexture.create_from_image(Image.create_from_data(
			SIDE * FRAMES, SIDE, false, Image.FORMAT_RGBA8, data))
	# 物ごとに異なる位相で発光面を順に切り替える。
	var salt := hash(Vector2i(at.round())) & 0x7fffffff
	var period := 54 + (salt % 32)
	_items.append({"at":at, "points":points, "kind":kind, "period":period,
		"phase":(salt >> 6) % (period * points.size())})

func end_batch() -> void:
	set_process(not _items.is_empty())
	if _was_used or not _items.is_empty():
		queue_redraw()

# 停止中は進めない。
func advance(delta: float) -> void:
	if delta <= 0.0:
		return
	_time += delta
	var next := floori(_time * RATE)
	if next != _tick:
		_tick = next
		if not _items.is_empty():
			queue_redraw()

static func _highlights(image: Image) -> PackedVector2Array:
	# 不透明な明部を縦の帯ごとに探す。
	# 大きな絵も調べる点数に上限を設ける。
	var bounds := image.get_used_rect()
	var points := PackedVector2Array()
	if not bounds.has_area():
		return points
	var stride := maxi(1, ceili(sqrt(bounds.size.x * bounds.size.y / 5000.0)))
	var scores := [0.46, 0.46, 0.46]
	var best := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	for y in range(bounds.position.y, bounds.end.y, stride):
		var height_bias := 0.055 * (bounds.end.y - y) / bounds.size.y
		for x in range(bounds.position.x, bounds.end.x, stride):
			var c := image.get_pixel(x, y)
			if c.a < 0.94:
				continue
			var band := floori((x - bounds.position.x) * 3.0 / bounds.size.x)
			var score := 0.28*c.r + 0.48*c.g + 0.24*c.b + height_bias
			if score > scores[band]:
				scores[band] = score
				best[band] = Vector2(x, y)
	var top := float(scores.max())
	for i in 3:
		var slot := scores.find(scores.max())
		if scores[slot] <= 0.46 or scores[slot] < top * 0.78:
			break
		scores[slot] = 0.0
		var candidate: Vector2 = best[slot]
		var separated := true
		for point in points:
			if point.distance_squared_to(candidate) < 24.0 * 24.0:
				separated = false
				break
		if separated:
			points.append(candidate)
	return points

func _draw() -> void:
	if _items.is_empty():
		return
	var visible_area := get_viewport_rect().grow(SIDE)
	var to_screen := get_global_transform_with_canvas()
	var padding := SIDE * 0.5 * maxf(to_screen.x.length(), to_screen.y.length())
	visible_area = visible_area.grow(padding)
	for item in _items:
		var age: int = _tick + item.phase
		var frame: int = age % item.period
		if frame >= FRAMES:
			continue
		var points: PackedVector2Array = item.points
		var index := floori(age / float(item.period)) % points.size()
		var pos: Vector2 = item.at + points[index]
		if not visible_area.has_point(to_screen * pos):
			continue
		draw_texture_rect_region(_sheets[item.kind],
			Rect2(pos.round() - Vector2(12, 12), Vector2(SIDE, SIDE)),
			Rect2(frame * SIDE, 0, SIDE, SIDE))
