# 地図ごとの遠景（#1793）。地形の一番奥に、画面に固定して1枚の絵を出す。
# 地図ファイル（vahren-map 版1）には省略できる欄 "backdrop": {"image": "./map-backdrop-<SHA256>.png"} を足すだけ。
#   画像は地図ファイルと同じフォルダーに置き、./名前 で指す（同梱のコマ画像と同じ決まり）。
#   作品へ書き出すときも地図の隣（assets）へ一緒にコピーするので、作品フォルダーごと移しても読める。
# 欄が無い地図・画像が欠けた地図は、遠景なしのまま編集・戦闘を続ける（警告だけ出す）。
# 遠景は見た目だけ。通行・当たり判定・高さ・地形の深度には一切かかわらない。
extends RefCounted

const Paths := preload("res://scripts/battle_cutscene.gd")
const FIELD := "backdrop"
# 実際に読む画像の場所。JSON に書かれた値は信用せず、地図を開いた側が付け直す（ファイルには保存しない）。
const SOURCE := "_backdrop_source"
const FILE_PREFIX := "map-backdrop-"
const MAX_SIZE := 16384
const PNG_SIGNATURE := [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]


# 地図の辞書に書かれた遠景の参照（./名前.png）。正しくない形なら空。
static func image_ref(map: Dictionary) -> String:
	var entry: Variant = map.get(FIELD)
	if not entry is Dictionary:
		return ""
	var ref: Variant = entry.get("image")
	if not ref is String or not valid_ref(ref):
		return ""
	return ref


# 地図の隣のPNGだけを指す参照か。別のフォルダーや絶対パスは受け付けない。
static func valid_ref(ref: String) -> bool:
	if not ref.begins_with("./"):
		return false
	var leaf := ref.trim_prefix("./")
	return leaf == leaf.get_file() and leaf.is_valid_filename() and leaf.get_extension().to_lower() == "png"


static func has_reference(map: Dictionary) -> bool:
	return not image_ref(map).is_empty()


# 開いた地図ファイルの場所から、画像の実際の場所を決め直す。
static func attach_origin(map: Dictionary, map_path: String) -> void:
	map.erase(SOURCE)
	var ref := image_ref(map)
	if ref.is_empty() or map_path.is_empty():
		return
	var path := Paths.adjacent_asset_path(map_path, ref, true)
	if not path.is_empty():
		map[SOURCE] = path


# PNG として開けるときだけ画像を返す（欠けている・壊れている・大きすぎるときは null）。
static func read_image(path: String) -> Image:
	if path.is_empty() or path.get_extension().to_lower() != "png" or not FileAccess.file_exists(path):
		return null
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() < PNG_SIGNATURE.size() or Array(bytes.slice(0, PNG_SIGNATURE.size())) != PNG_SIGNATURE:
		return null
	var image := Image.new()
	if image.load_png_from_buffer(bytes) != OK or image.is_empty():
		return null
	if image.get_width() > MAX_SIZE or image.get_height() > MAX_SIZE:
		return null
	return image


# 選んだPNGを地図の遠景にするときの参照名。同じ中身なら同じ名前になる。
static func ref_for_bytes(bytes: PackedByteArray) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return "./" + FILE_PREFIX + hash.finish().hex_encode() + ".png"


# 選んだファイルを遠景にできるか調べ、地図に入れる値 {"image", "source"} を返す。だめなら {"problem"}。
static func choose(path: String) -> Dictionary:
	if path.get_extension().to_lower() != "png":
		return {"problem": "遠景にはPNG画像を選んでください。"}
	if read_image(path) == null:
		return {"problem": "遠景の画像を開けません（PNG、縦横 %d 画素まで）：%s" % [MAX_SIZE, path.get_file()]}
	return {"image": ref_for_bytes(FileAccess.get_file_as_bytes(path)), "source": path}


# 欠けている遠景の案内。無ければ空。
static func issue(map: Dictionary, map_path := "") -> String:
	var ref := image_ref(map)
	if ref.is_empty():
		return ""
	var source := String(map.get(SOURCE, ""))
	if source.is_empty() and not map_path.is_empty():
		source = Paths.adjacent_asset_path(map_path, ref, true)
	if read_image(source) != null:
		return ""
	return "遠景の画像を開けません（遠景なしで続けます）：%s" % ref.trim_prefix("./")


# 保存の準備。画像を地図の隣へ置くための {ファイル名: 中身} を集め、非公開の欄を消す。
# 画像が欠けていても保存は止めず、参照だけを残す（後で画像を戻せば、また表示される）。
static func plan_map(map: Dictionary) -> Dictionary:
	var result := {"problem": "", "sheets": {}, "changed": false, "missing": false}
	var source := String(map.get(SOURCE, ""))
	map.erase(SOURCE)
	var ref := image_ref(map)
	if ref.is_empty():
		if map.has(FIELD):
			map.erase(FIELD)
			result.changed = true
		return result
	if read_image(source) == null:
		result.missing = true
		return result
	var bytes := FileAccess.get_file_as_bytes(source)
	var stored := ref_for_bytes(bytes)
	if stored != ref:
		map[FIELD] = {"image": stored}
		result.changed = true
	result.sheets[stored.trim_prefix("./")] = bytes
	return result


# 画面いっぱいを覆う大きさ（縦横比は保つ・中央ぞろえ・余白なし）。
# 視差などを足すときは、この計算だけを差し替えればよいようにしておく。
static func cover_rect(image_size: Vector2, view_size: Vector2) -> Rect2:
	if image_size.x <= 0.0 or image_size.y <= 0.0 or view_size.x <= 0.0 or view_size.y <= 0.0:
		return Rect2()
	var scale := maxf(view_size.x / image_size.x, view_size.y / image_size.y)
	var size := image_size * scale
	return Rect2((view_size - size) * 0.5, size)
