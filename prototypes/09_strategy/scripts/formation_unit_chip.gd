# 兵種データの戦闘チップを、編成画面に収まる大きさで表示する。
# 読み込んだ絵と人材一覧用の組み合わせを、同じ画面で使い回す。
extends RefCounted

const MotionRig := preload("res://scripts/motion_rig.gd")
const CHIP_SIZE := 36
const PAIR_GAP := 4

var _icons := {}
var _portraits := {}
var _pairs := {}


# 別の作品を開始したら、同じファイル名でも変更された顔を読み直す。
func reset_portraits() -> void:
	_portraits.clear()
	_pairs.clear()


# 陣営を指定して、候補と選択中に使う1体分のチップを返す。
func texture(units: Dictionary, id: String, team: int) -> Texture2D:
	var path := _path(units, id, team)
	if path.is_empty():
		return null
	if not _icons.has(path):
		var source := MotionRig.read_image("res://data/units.json", path)
		_icons[path] = _fit(source)
	return _icons[path]


# 拠点の人材欄では、登録済みの顔を隊長・兵のチップの左に置く。
func pair(units: Dictionary, leader: String, troop: String, team: int, portrait := "") -> Texture2D:
	var captain := texture(units, leader, team)
	var recruit := texture(units, troop, team)
	var face := _portrait(portrait)
	if captain == null and recruit == null and face == null:
		return null
	return _compose([captain, recruit] if face == null else [face, captain, recruit])


# 人材一覧では、名前の列に顔と隊長、部隊の列に兵のチップを置く。
func leader_icon(units: Dictionary, leader: String, team: int, portrait: String) -> Texture2D:
	var captain := texture(units, leader, team)
	var face := _portrait(portrait)
	return captain if face == null else _compose([face, captain])


func _portrait(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if not _portraits.has(path):
		var source := MotionRig.read_image("res://data/strategy/scenario.json", path)
		_portraits[path] = _fit(source, true)
	return _portraits[path]


func _compose(slots: Array) -> Texture2D:
	if not _pairs.has(slots):
		var width := slots.size() * (CHIP_SIZE + PAIR_GAP) - PAIR_GAP
		var canvas := Image.create_empty(width, CHIP_SIZE, false, Image.FORMAT_RGBA8)
		var tile := Rect2i(0, 0, CHIP_SIZE, CHIP_SIZE)
		for i in slots.size():
			var chip: Texture2D = slots[i]
			if chip != null:
				canvas.blit_rect(chip.get_image(), tile, Vector2i(i * (CHIP_SIZE + PAIR_GAP), 0))
		_pairs[slots] = ImageTexture.create_from_image(canvas)
	return _pairs[slots]


# 既存の陣営別パスと、陣営共通のパスを扱う。
func _path(units: Dictionary, id: String, team: int) -> String:
	var definition: Variant = units.get(id)
	if not definition is Dictionary:
		return ""
	var chip: Variant = definition.get("chip")
	if not chip is Dictionary or not chip.get("image") is String:
		return ""
	return String(chip.image).replace("%d", str(team))


# 原寸を基本にし、大きい絵だけ縮めて固定枠の中央に置く。
func _fit(source: Texture2D, fill := false) -> Texture2D:
	if source == null:
		return null
	var drawable := source.get_image()
	if drawable == null or drawable.is_empty():
		return null
	if drawable.is_compressed() and drawable.decompress() != OK:
		return null
	drawable.convert(Image.FORMAT_RGBA8)
	var longest := maxi(drawable.get_width(), drawable.get_height())
	if longest > CHIP_SIZE or (fill and longest < CHIP_SIZE):
		var scaled := Vector2(drawable.get_size()) * (float(CHIP_SIZE) / longest)
		drawable.resize(maxi(1, roundi(scaled.x)), maxi(1, roundi(scaled.y)), Image.INTERPOLATE_NEAREST)
	var box := Image.create_empty(CHIP_SIZE, CHIP_SIZE, false, Image.FORMAT_RGBA8)
	var offset := (box.get_size() - drawable.get_size()) / 2
	box.blit_rect(drawable, Rect2i(Vector2i.ZERO, drawable.get_size()), offset)
	return ImageTexture.create_from_image(box)
