# クォータービュー（ひし形）のタイル素材を読み込む。
# 画像は「ただの PNG ファイル」として読むので、後でユーザーのシナリオフォルダからも同じ仕組みで読める。
extends RefCounted

var tile_w := 32
var tile_h := 16
var step_px := 8                         # 高さ1段の画面上の高さ
var layer_ids: Array[String] = []        # 下から順の地形の層（水→草→土→岩）
var layer_tiles: Array = []              # 層ごとに、番号0〜15のタイル画像（32x16）
var layer_liquid: Array[bool] = []       # 層ごとに、水面のように平らな液体か（水・マグマ・毒沼・浅瀬）
var layer_fall: Array = []               # 層ごとに、段を落ちるときの色 [上, 下]
var terrain_layer := {}                  # 地形ID → 層の番号
var _original_layers := {}
var cliff := {}                          # "L"/"R" → 面1段ぶんの画像（16x16）
var stairs := {}
var cliff_pattern: Image                 # 斜面の崖に貼る、くり返せる模様
var stairs_on := {}
var waterfall_frames: Array = []         # コマごとの {"L","R"}
var waterfall_fps := 8.0
var decos := {}
var scatter := {}
var _banks := {}


static func load_png(path: String) -> Image:
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null:
		push_error("画像が読めません: %s" % path)
		return Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	img.convert(Image.FORMAT_RGBA8)
	return img


func setup(def: Dictionary) -> void:
	tile_w = int(def.get("tile_w", 32))
	tile_h = int(def.get("tile_h", 16))
	step_px = int(def.get("height_px", 8))
	for l in def["layers"]:
		layer_ids.append(String(l["id"]))
		layer_liquid.append(bool(l.get("liquid", false)))
		var fall: Array = l.get("fall", ["#73c7ed", "#4f9ed9"])
		layer_fall.append([Color(String(fall[0])), Color(String(fall[1]))])
		var sheet := load_png(l["image"])
		var tiles: Array[Image] = []
		for bits in 16:
			tiles.append(sheet.get_region(Rect2i((bits % 4) * tile_w, (bits / 4) * tile_h, tile_w, tile_h)))
		layer_tiles.append(tiles)
	for t in def["terrain_layer"]:
		terrain_layer[String(t)] = layer_ids.find(String(def["terrain_layer"][t]))
	_original_layers=terrain_layer.duplicate()
	cliff = _split_faces(load_png(def["cliff"]), 0)
	stairs = _split_faces(load_png(def["stairs"]), 0)
	if def.has("cliff_pattern"):
		cliff_pattern = load_png(def["cliff_pattern"])
	for t in def.get("stairs_on", []):
		stairs_on[layer_ids.find(String(t))] = true
	var wf: Dictionary = def["waterfall"]
	var wimg := load_png(wf["image"])
	for f in int(wf.get("frames", 4)):
		waterfall_frames.append(_split_faces(wimg, f))
	waterfall_fps = float(wf.get("fps", 8))
	for id in def.get("decorations", {}):
		var d: Dictionary = def["decorations"][id]
		var img := load_png(d["image"])
		decos[id] = {"image": img, "texture": ImageTexture.create_from_image(img), "foot": Vector2(d["foot"][0], d["foot"][1]), "object": d.has("object")}
	scatter = def.get("scatter", {})


# 面の画像：左の面と右の面が横に並んでいる（コマがあればさらに横へ）
func _split_faces(img: Image, frame: int) -> Dictionary:
	var fw := tile_w / 2
	var fh := img.get_height()   # 縦 = 8 + 段の高さ
	return {
		"L": img.get_region(Rect2i(frame * tile_w, 0, fw, fh)),
		"R": img.get_region(Rect2i(frame * tile_w + fw, 0, fw, fh)),
	}


# ひし形の中央の不透明な範囲を縦面に使う。縁は4画素の短い帯にする。
static func face_pattern(tile: Image, lip: bool) -> Image:
	var size := tile.get_size()
	var pattern := tile.get_region(Rect2i(size / 4, size / 2))
	if lip:
		pattern.resize(16, 4, Image.INTERPOLATE_NEAREST)
		# 下端の凹凸は絵の明るさに従い、帯の下にある崖の面を少し見せる。
		for x in pattern.get_width():
			var bottom := 2 + roundi(2 * pattern.get_pixel(x, 2).get_luminance())
			for y in range(bottom, 4): pattern.set_pixel(x, y, Color.TRANSPARENT)
	else:
		pattern.resize(16, 16, Image.INTERPOLATE_NEAREST)
	return pattern


func layer_of(terrain_id: String) -> int:
	if terrain_layer.has(terrain_id):
		return int(terrain_layer[terrain_id])
	return maxi(0, layer_ids.find(terrain_id))   # 地形と同じ id の層があればそれ（素材ライブラリのタイル）


# 地図を切り替えるたび素材本来の対応から始め、明示された地形タイルだけ差し替える。
func apply_terrain_definitions(definitions:Dictionary) -> void:
	terrain_layer=_original_layers.duplicate()
	for id in definitions:
		var tile: String=definitions[id].get("tile","")
		if tile.is_empty(): continue
		var layer:=layer_ids.find(tile)
		if layer>=0: terrain_layer[id]=layer


# 1段差の「土手」の面。素材が無くても、崖の形にその地形の色を塗って自動で作る
func bank_face(layer: int, side: String) -> Image:
	var key := "%d%s" % [layer, side]
	if _banks.has(key):
		return _banks[key]
	var shape: Image = cliff[side]
	var full: Image = layer_tiles[layer][15]
	var img := Image.create_empty(shape.get_width(), shape.get_height(), false, Image.FORMAT_RGBA8)
	var dark := 0.30 if side == "L" else 0.45
	for y in shape.get_height():
		for x in shape.get_width():
			if shape.get_pixel(x, y).a < 0.5:
				continue
			var c := full.get_pixel(tile_w / 2 + (x % 8) - 4, tile_h / 2 + (y % 4) - 2).darkened(dark)
			img.set_pixel(x, y, c)
	# 上の縁を少し明るく
	for x in shape.get_width():
		for y in shape.get_height():
			if shape.get_pixel(x, y).a >= 0.5:
				img.set_pixel(x, y, img.get_pixel(x, y).lightened(0.25))
				break
	_banks[key] = img
	return img
