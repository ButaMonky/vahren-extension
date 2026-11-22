# タイル素材（tileset.json と画像）を読み込む。
# 画像は「ただの PNG ファイル」として読むので、後でユーザーのシナリオフォルダから読むときも同じ仕組みが使える。
extends RefCounted

var cell := 16
var layer_ids: Array[String] = []        # 下から順の地形の層（水→草→土→岩）
var layer_images: Array[Image] = []      # 各層の16枚形式の画像（64x64）
var terrain_layer := {}                  # 地形ID → 層の番号
var cliff: Image                          # 崖の面（単独・左端・中・右端）
var stairs: Image
var stairs_on := {}                       # 階段にする地形の層番号
var waterfall: Image
var waterfall_frames := 4
var waterfall_fps := 8.0
var decos := {}                           # 飾りID → {"image": Image, "texture": Texture2D, "foot": Vector2}
var scatter := {}                         # 地形ID → [{"deco", "chance"}]


static func load_png(path: String) -> Image:
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null:
		push_error("画像が読めません: %s" % path)
		return Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	img.convert(Image.FORMAT_RGBA8)
	return img


func setup(def: Dictionary) -> void:
	cell = int(def.get("cell", 16))
	for l in def["layers"]:
		layer_ids.append(String(l["id"]))
		layer_images.append(load_png(l["image"]))
	for t in def["terrain_layer"]:
		terrain_layer[String(t)] = layer_ids.find(String(def["terrain_layer"][t]))
	cliff = load_png(def["cliff"])
	stairs = load_png(def["stairs"])
	for t in def.get("stairs_on", []):
		stairs_on[layer_ids.find(String(t))] = true
	var wf: Dictionary = def["waterfall"]
	waterfall = load_png(wf["image"])
	waterfall_frames = int(wf.get("frames", 4))
	waterfall_fps = float(wf.get("fps", 8))
	for id in def.get("decorations", {}):
		var d: Dictionary = def["decorations"][id]
		var img := load_png(d["image"])
		decos[id] = {"image": img, "texture": ImageTexture.create_from_image(img), "foot": Vector2(d["foot"][0], d["foot"][1])}
	scatter = def.get("scatter", {})


var _banks := {}


# 1段差の「土手」の面。素材が無くても、その地形の絵を暗くして自動で作る
func bank_image(layer: int) -> Image:
	if _banks.has(layer):
		return _banks[layer]
	var src: Image = layer_images[layer]
	var img := src.get_region(Rect2i(3 * cell, 3 * cell, cell, cell))   # 番号15＝全部その地形
	for y in cell:
		for x in cell:
			var c := img.get_pixel(x, y)
			var k := 0.30 + 0.25 * float(y) / cell     # 下ほど暗く
			c = c.darkened(k)
			if y == 0:
				c = src.get_pixel(3 * cell + x, 3 * cell).lightened(0.15)
			elif y == cell - 1:
				c = c.darkened(0.3)
			img.set_pixel(x, y, c)
	_banks[layer] = img
	return img


func layer_of(terrain_id: String) -> int:
	return int(terrain_layer.get(terrain_id, 0))


# 16枚形式の画像から、番号 bits のタイルの中の、4分の1（qx,qy: 0か1）の範囲
func quad_rect(bits: int, qx: int, qy: int) -> Rect2i:
	var h := cell / 2
	return Rect2i((bits % 4) * cell + qx * h, (bits / 4) * cell + qy * h, h, h)
