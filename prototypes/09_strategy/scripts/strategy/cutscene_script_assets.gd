# スクリプト制御が読む「ファイル・図形・大きさ」の道具（#2673 段階2e）。画面なしで動く。
# 部品ごとに分けてあるので、後の小段（文字・動画）は該当の関数を足すだけで済む。
#   1. resolve      … スクリプトから渡されたファイル名を、本物の場所に直す。ファイルを読む前に必ずここを通す（安全の決まり）。
#   2. read_image   … 画像を読んで、全部の物で共有して覚える（ファイルの変更時刻も鍵）。
#   3. image_size   … 画像の大きさだけを、ヘッダーから安く測る。
#   4. figure_ref   … load("figure") の図形の絵（今の cutscene_figure.gd の作り方）。
#   5. measure      … Lua から呼ばれる、大きさを測る道具。
#   6. object_size  … 物の元の画像の大きさ（obj.w・obj.h の最初の値）。
#   7. 文字（段階2f） … 書体を用意する（font_of）、本文の印を読む（parse_text）、行に並べて大きさを出す（text_layout）。
#                     測るのも描くのも同じ text_layout の結果を使う（大きさがずれない）。描くのは cutscene_script_render.gd。
# 絵の参照（ref）の形は cutscene_script_render.gd の plan_of と同じ：{kind: "texture", texture, size, region, src}。
extends RefCounted

const Bundled := preload("bundled_path.gd")
const Figure := preload("cutscene_figure.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const TextFace := preload("cutscene_text_face.gd")
const Message := preload("cutscene_message.gd")

# 同梱のデータのフォルダ。作品のフォルダに無い素材・部品はここも見る（#2673 段階6a）。
const BUNDLED_ROOT := "res://data/strategy"
# 読める場所の基準（作品のフォルダ）。開いている作品で cutscene_script_root.gd が切り替える。試験では一時フォルダに替えてよい。
static var root := BUNDLED_ROOT
# 読める書体ファイルの種類（拡張子）。
const FONT_EXTENSIONS := ["ttf", "otf", "woff", "woff2"]
# 文字の上限：1つの文字の絵に使う文字数と、文字の大きさ（画素）、字間・行間の幅。
const TEXT_CHAR_LIMIT := 4096
const TEXT_SIZE_LIMIT := 4096
# 読める画像の種類（拡張子）。ほかは断る。
const IMAGE_EXTENSIONS := ["png", "jpg", "jpeg", "webp", "bmp", "tga", "svg"]
const FIGURE_NAMES := ["背景", "円", "四角形", "三角形", "五角形", "六角形", "星型", "ハート"]
# ファイルの大きさ（バイト）と、画像の縦横（画素）の上限。
const FILE_LIMIT := 64 * 1024 * 1024
const SIDE_LIMIT := 4096
# 共有の記憶の上限（今の cutscene_figure.gd と同じ考え。古い物から捨てる）。
const CACHE_ENTRIES := 64
const CACHE_PIXELS := 16777216
const STAGE := Vector2(1920.0, 1080.0)

# 共有の記憶：鍵 [場所, 変更時刻] → {texture, size}。作った順に並ぶので、先頭が一番古い。
static var _images := {}
static var _pixels := 0
# 大きさだけ測った記憶：鍵 [場所, 変更時刻] → Vector2i。
static var _sizes := {}
static var _figure := Figure.new()
# 同じファイルのログは1回だけ。
static var _warned := {}
const WARN_LIMIT := 256
# 作者の画像の大きさの記憶：鍵 [場所, 変更時刻] → Vector2。
static var _own_sizes := {}


# ---- 1. 場所を決める ----
# 返すのは読んでよい場所（作品のフォルダの中）。断るときは空の文字。書き込む関数は作らない。
# 限界：シンボリックリンク（別の場所を指すファイル）の先はたどって確かめない（bundled_path.gd と同じ）。
static func resolve(path: String, extensions: Array = IMAGE_EXTENSIONS) -> String:
	var text := path.strip_edges()
	if text.is_empty():
		return ""
	for i in text.length():
		var code := text.unicode_at(i)
		if code < 32 or code == 127:
			return ""
	text = text.replace("\\", "/")
	# //server・\\server の形は断る。
	if text.begins_with("//"):
		return ""
	var rest := text
	var absolute := false
	if text.begins_with("res://") or text.begins_with("user://"):
		rest = text.substr(text.find("//") + 2)
		absolute = true
	elif text.length() >= 3 and text[1] == ":" and text[2] == "/" and _is_letter(text.unicode_at(0)):
		rest = text.substr(2)
		absolute = true
	elif text.begins_with("/"):
		absolute = true
	# ドライブ名以外の「:」は断る（Windows の別の流れ a.png:x を防ぐ）。
	if rest.contains(":"):
		return ""
	# 部品が「.」か空白で終わる名前は断る（Windows で正規化されて別のファイルになる恐れ。「.」「..」自体は別の決まりで扱う）。
	for part: String in rest.split("/"):
		if part != "." and part != ".." and not part.is_empty() and (part.ends_with(".") or part.ends_with(" ")):
			return ""
	if text.get_extension().to_lower() not in extensions:
		return ""
	var full := text if absolute else root.path_join(text)
	var ignore_case := OS.get_name() == "Windows" or OS.get_name() == "macOS"
	for base: String in _bases():
		if Bundled.is_inside(full, base, ignore_case):
			var found := Bundled.normalize(full, false)
			# 相対の書き方で作品のフォルダに無ければ、同梱の同じ場所を見る。
			if not absolute and root != BUNDLED_ROOT and not _present(found):
				var shared := BUNDLED_ROOT.path_join(text)
				if Bundled.is_inside(shared, BUNDLED_ROOT, ignore_case) and _present(Bundled.normalize(shared, false)):
					return Bundled.normalize(shared, false)
			return found
	# 絶対の書き方でも、同梱のフォルダの中（res://）は作品のフォルダが別でも読める。
	if text.begins_with("res://") and Bundled.is_inside(text, BUNDLED_ROOT, ignore_case):
		return Bundled.normalize(text, false)
	return ""


# 書き出したゲームの取り込み済みの画像は file_exists だけでは見つからないので、両方で確かめる。
static func _present(path: String) -> bool:
	return FileAccess.file_exists(path) or ResourceLoader.exists(path)


# 基準の場所の書き方の一覧（res:// と、その絶対パス）。
static func _bases() -> Array[String]:
	var result: Array[String] = [root]
	if root.begins_with("res://") or root.begins_with("user://"):
		result.append(ProjectSettings.globalize_path(root))
	return result


static func _is_letter(code: int) -> bool:
	return (code >= 65 and code <= 90) or (code >= 97 and code <= 122)


# ---- 2. 画像を読む（共有の記憶つき） ----
# 返す形：{texture, size（Vector2）}。断った・読めなかったときは空の辞書（ログは同じ名前で1回だけ）。
static func read_image(path: String) -> Dictionary:
	var resolved := _checked(path)
	if resolved.is_empty():
		return {}
	var key := [resolved, _stamp(resolved)]
	if _images.has(key):
		return _images[key]
	var texture: Texture2D = null
	if ResourceLoader.exists(resolved, "Texture2D"):
		texture = ResourceLoader.load(resolved, "Texture2D") as Texture2D
		if texture != null and (texture.get_width() > SIDE_LIMIT or texture.get_height() > SIDE_LIMIT):
			_warn(path, "画像が大きすぎます（縦横 %d まで）" % SIDE_LIMIT)
			return {}
	else:
		var bytes := _file_bytes(resolved)
		if bytes.is_empty():
			_warn(path, "画像を読めません")
			return {}
		var image := _decode(bytes, resolved.get_extension().to_lower())
		if image == null or image.is_empty() or image.get_width() > SIDE_LIMIT or image.get_height() > SIDE_LIMIT:
			_warn(path, "画像を読めないか、大きすぎます（縦横 %d まで）" % SIDE_LIMIT)
			return {}
		texture = ImageTexture.create_from_image(image)
	if texture == null:
		_warn(path, "画像を読めません")
		return {}
	var result := {"texture": texture, "size": Vector2(texture.get_size())}
	_remember(key, result)
	return result


# 共有の記憶に入れる。上限を超えたら古い物から捨てる。
static func _remember(key: Array, result: Dictionary) -> void:
	var size: Vector2 = result.size
	var pixels := int(size.x * size.y)
	while not _images.is_empty() and (_pixels + pixels > CACHE_PIXELS or _images.size() >= CACHE_ENTRIES):
		var oldest: Variant = _images.keys()[0]
		var old_size: Vector2 = _images[oldest].size
		_pixels -= int(old_size.x * old_size.y)
		_images.erase(oldest)
	_images[key] = result
	_pixels += pixels


# 共有の記憶の数（試験用）。
static func cache_count() -> int:
	return _images.size()


# 共有の記憶を全部空にする（作品を出し直すとき）。
static func clear() -> void:
	_images.clear()
	_pixel_images.clear()
	_pixel_total = 0
	_sizes.clear()
	_own_sizes.clear()
	_movies.clear()
	_pixels = 0
	_figure = Figure.new()
	_warned.clear()
	_layouts.clear()
	_fonts.clear()
	_font_files.clear()
	_font_bytes = 0
	_font_costs.clear()
	_reader_stamp = ""
	_layer_stamp = ""
	_layer_slots.clear()
	_readers.clear()


# 場所の決まりと、ファイルの大きさの上限を確かめる。通れば本物の場所、だめなら空の文字。
static func _checked(path: String, extensions: Array = IMAGE_EXTENSIONS) -> String:
	var resolved := resolve(path, extensions)
	if resolved.is_empty():
		_warn(path, "作品のフォルダの外か、読めない種類なので読みません")
		return ""
	if not ResourceLoader.exists(resolved, "Texture2D") and not FileAccess.file_exists(resolved):
		_warn(path, "ファイルがありません")
		return ""
	return resolved


static func _stamp(resolved: String) -> int:
	return FileAccess.get_modified_time(resolved) if FileAccess.file_exists(resolved) else 0


# ファイルの中身。64 MiB を超えるなら空（読まない）。
static func _file_bytes(resolved: String) -> PackedByteArray:
	var file := FileAccess.open(resolved, FileAccess.READ)
	if file == null:
		return PackedByteArray()
	if file.get_length() > FILE_LIMIT:
		file.close()
		_warn(resolved, "ファイルが大きすぎます（64 MiB まで）")
		return PackedByteArray()
	var bytes := file.get_buffer(file.get_length())
	file.close()
	return bytes


# 拡張子に合わせて画像にする。縦横が上限を超えるものは、全部を広げる前にヘッダーで断る。
static func _decode(bytes: PackedByteArray, extension: String) -> Image:
	var head := _header_size(bytes, extension)
	if head.x > SIDE_LIMIT or head.y > SIDE_LIMIT:
		return null
	# webp・svg はヘッダーで測れないものは広げずに断る（巨大な確保を防ぐ）。
	if (extension == "webp" or extension == "svg") and (head.x <= 0 or head.y <= 0):
		return null
	var image := Image.new()
	var status := ERR_FILE_UNRECOGNIZED
	match extension:
		"png":
			status = image.load_png_from_buffer(bytes)
		"jpg", "jpeg":
			status = image.load_jpg_from_buffer(bytes)
		"webp":
			status = image.load_webp_from_buffer(bytes)
		"bmp":
			status = image.load_bmp_from_buffer(bytes)
		"tga":
			status = image.load_tga_from_buffer(bytes)
		"svg":
			status = image.load_svg_from_buffer(bytes)
	return image if status == OK else null


# ---- 3. 大きさだけ測る ----
# 画像の縦横。読めない・断る・大きすぎるときは Vector2i.ZERO。ヘッダーだけ見て覚える（読めない種類は全部読む）。
static func image_size(path: String) -> Vector2i:
	var resolved := _checked(path)
	if resolved.is_empty():
		return Vector2i.ZERO
	var key := [resolved, _stamp(resolved)]
	if _sizes.has(key):
		return _sizes[key]
	var size := Vector2i.ZERO
	var extension := resolved.get_extension().to_lower()
	var file := FileAccess.open(resolved, FileAccess.READ) if FileAccess.file_exists(resolved) else null
	var head := Vector2i.ZERO
	if file != null:
		if file.get_length() > FILE_LIMIT:
			file.close()
			_warn(path, "ファイルが大きすぎます（64 MiB まで）")
			return Vector2i.ZERO
		head = _header_size(file.get_buffer(mini(file.get_length(), 262144)), extension)
		file.close()
	if head.x > 0 and head.y > 0:
		# ヘッダーで分かった。上限を超えていたら断る。
		if head.x > SIDE_LIMIT or head.y > SIDE_LIMIT:
			_warn(path, "画像が大きすぎます（縦横 %d まで）" % SIDE_LIMIT)
			return Vector2i.ZERO
		size = head
	else:
		# ヘッダーから分からない種類は、全部読んで測る。
		var loaded := read_image(path)
		if not loaded.is_empty():
			size = Vector2i(loaded.size)
	if size != Vector2i.ZERO:
		_sizes[key] = size
	return size


# ヘッダーに書いてある縦横（分からなければ ZERO）。png・jpeg・bmp・tga・svg を見る。
static func _header_size(bytes: PackedByteArray, extension: String) -> Vector2i:
	match extension:
		"png":
			if bytes.size() >= 24 and bytes[0] == 137 and bytes[1] == 80:
				return Vector2i(_be32(bytes, 16), _be32(bytes, 20))
		"bmp":
			if bytes.size() >= 26 and bytes[0] == 66 and bytes[1] == 77:
				return Vector2i(absi(bytes.decode_s32(18)), absi(bytes.decode_s32(22)))
		"tga":
			if bytes.size() >= 18:
				return Vector2i(bytes.decode_u16(12), bytes.decode_u16(14))
		"jpg", "jpeg":
			return _jpeg_size(bytes)
		"webp":
			return _webp_size(bytes)
		"svg":
			return _svg_size(bytes)
	return Vector2i.ZERO


static func _be32(bytes: PackedByteArray, at: int) -> int:
	return (bytes[at] << 24) | (bytes[at + 1] << 16) | (bytes[at + 2] << 8) | bytes[at + 3]


# webp の縦横（VP8X・VP8L・VP8 のヘッダー）。読めなければ ZERO。
static func _webp_size(bytes: PackedByteArray) -> Vector2i:
	if bytes.size() < 30 or bytes.slice(0, 4).get_string_from_ascii() != "RIFF" or bytes.slice(8, 12).get_string_from_ascii() != "WEBP":
		return Vector2i.ZERO
	match bytes.slice(12, 16).get_string_from_ascii():
		"VP8X":
			return Vector2i((bytes[24] | (bytes[25] << 8) | (bytes[26] << 16)) + 1, (bytes[27] | (bytes[28] << 8) | (bytes[29] << 16)) + 1)
		"VP8L":
			if bytes[20] != 0x2f:
				return Vector2i.ZERO
			var bits := bytes[21] | (bytes[22] << 8) | (bytes[23] << 16) | (bytes[24] << 24)
			return Vector2i((bits & 0x3fff) + 1, ((bits >> 14) & 0x3fff) + 1)
		"VP8 ":
			if bytes[23] != 0x9d or bytes[24] != 0x01 or bytes[25] != 0x2a:
				return Vector2i.ZERO
			return Vector2i(bytes.decode_u16(26) & 0x3fff, bytes.decode_u16(28) & 0x3fff)
	return Vector2i.ZERO


# jpeg の印（マーカー）をたどって、画像の枠（SOF）の縦横を読む。
static func _jpeg_size(bytes: PackedByteArray) -> Vector2i:
	if bytes.size() < 4 or bytes[0] != 0xFF or bytes[1] != 0xD8:
		return Vector2i.ZERO
	var at := 2
	while at + 9 < bytes.size():
		if bytes[at] != 0xFF:
			at += 1
			continue
		var marker := bytes[at + 1]
		if marker == 0xFF:
			at += 1
			continue
		if marker >= 0xC0 and marker <= 0xCF and marker != 0xC4 and marker != 0xC8 and marker != 0xCC:
			return Vector2i((bytes[at + 7] << 8) | bytes[at + 8], (bytes[at + 5] << 8) | bytes[at + 6])
		at += 2 + ((bytes[at + 2] << 8) | bytes[at + 3])
	return Vector2i.ZERO


# svg の先頭の width・height（数だけ読む。単位や % は読めないので ZERO）。
static func _svg_size(bytes: PackedByteArray) -> Vector2i:
	var text := bytes.slice(0, 2048).get_string_from_utf8()
	var pattern := RegEx.new()
	pattern.compile("<svg[^>]*?\\swidth=\"([0-9.]+)(?:px)?\"[^>]*?\\sheight=\"([0-9.]+)(?:px)?\"")
	var found := pattern.search(text)
	if found == null:
		return Vector2i.ZERO
	return Vector2i(ceili(found.get_string(1).to_float()), ceili(found.get_string(2).to_float()))


# ---- 4. 図形の絵 ----
# args は load("figure", 名前, 色, 大きさ, 線の幅, 角丸, 縦横比) の引数（0 から数える）。名前が図形の名前なら今の図形の作り方、
# SVG のファイルなら画像として読む。返す形は texture_ref の形。作れなければ空の辞書。
static func figure_ref(args: Array) -> Dictionary:
	if args.is_empty():
		return {}
	var name := str(args[0])
	if not name in FIGURE_NAMES:
		return image_ref(name)
	var color := Color.WHITE
	if args.size() > 1 and (args[1] is float or args[1] is int):
		var rgb := int(args[1]) & 0xffffff
		color = Color((rgb >> 16 & 255) / 255.0, (rgb >> 8 & 255) / 255.0, (rgb & 255) / 255.0, 1.0)
	var pose := {"color": color, "figure_size": _arg(args, 2, 100.0), "figure_ratio": _arg(args, 5, 0.0),
		"figure_line": _arg(args, 3, 0.0)}
	# 線の幅 0 は塗りつぶし（cutscene_figure.gd は線の幅が最大のとき塗りつぶす）。
	if float(pose.figure_line) <= 0.0:
		pose.figure_line = 4000.0
	var art := _figure.art({"figure": {"type": name, "rounded": _arg(args, 4, 0.0) != 0.0}, "pose": pose})
	if art.is_empty():
		return {}
	var size: Vector2 = (art.region as Rect2).size
	return {"kind": "texture", "texture": art.texture, "size": size, "region": Rect2(), "src": size}


static func _arg(args: Array, at: int, fallback: float) -> float:
	return float(args[at]) if at < args.size() and (args[at] is float or args[at] is int) else fallback


# 画像の絵の参照。読めなければ空の辞書。
static func image_ref(path: String) -> Dictionary:
	var loaded := read_image(path)
	if loaded.is_empty():
		return {}
	return {"kind": "texture", "texture": loaded.texture, "size": loaded.size, "region": Rect2(), "src": loaded.size}


# ---- 画素の関数が読む絵（#2673 段階3a） ----
# 画素の係（cutscene_script_pixels.gd）が CPU で下地にする絵。RGBA8 の Image を返す（読めなければ null）。
# resolve の安全の決まりを通す。中身はファイルから決まるので canvas の間で共有してよい（static）。
# 記憶は 16 個・合計 8,388,608 画素まで（古い物から捨てる）。ファイルの更新の確かめ方は read_image と同じ（変更時刻も鍵）。
const PIXEL_ENTRIES := 16
const PIXEL_TOTAL := 8388608
static var _pixel_images := {}
static var _pixel_total := 0


static func pixel_image(path: String) -> Image:
	var resolved := _checked(path)
	if resolved.is_empty():
		return null
	var key := "image|%s|%d" % [resolved, _stamp(resolved)]
	if _pixel_images.has(key):
		return _pixel_images[key]
	var image: Image = null
	var bytes := _file_bytes(resolved)
	if not bytes.is_empty():
		image = _decode(bytes, resolved.get_extension().to_lower())
	if image == null and ResourceLoader.exists(resolved, "Texture2D"):
		var texture := ResourceLoader.load(resolved, "Texture2D") as Texture2D
		if texture != null and texture.get_width() <= SIDE_LIMIT and texture.get_height() <= SIDE_LIMIT:
			image = texture.get_image()
	if image == null or image.is_empty():
		_warn(path, "画像を読めません")
		return null
	return _pixel_remember(key, image)


# load("figure") の名前の図形（今の図形の作り方）か、SVG ファイルの絵。読めなければ null。
static func pixel_figure(args: Array) -> Image:
	if args.is_empty():
		return null
	if not str(args[0]) in FIGURE_NAMES:
		return pixel_image(str(args[0]))
	var key := "figure|%s" % [args]
	if _pixel_images.has(key):
		return _pixel_images[key]
	var ref := figure_ref(args)
	if ref.is_empty():
		return null
	var image := _ref_image(ref)
	if image == null:
		return null
	return _pixel_remember(key, image)


# 動画（コマ送り素材）の、秒（index が 0 以上ならその番号）のコマの絵。読めなければ null。
static func pixel_movie(path: String, seconds: float, index: int = -1) -> Image:
	var info := movie_info(path)
	if info.is_empty():
		return null
	var count: int = info["count"]
	var at := clampi(index, 0, count - 1) if index >= 0 else FrameTiming.frame_at(info["timing"], snappedf(seconds, 0.000000001))
	var sources: Array = info["sources"]
	var sheet := sources.size() == 1
	var loaded := pixel_image(str(info["clip"]["images"][0 if sheet else at]["source"]))
	if loaded == null:
		return null
	if not sheet:
		return loaded
	var size: Vector2 = info["size"]
	var rect := Rect2i(Vector2i(int(at * size.x), 0), Vector2i(size)).intersection(Rect2i(Vector2i.ZERO, loaded.get_size()))
	if not rect.has_area():
		return null
	return loaded.get_region(rect)


# 絵の参照（texture と region）から RGBA8 の Image を作る。
static func _ref_image(ref: Dictionary) -> Image:
	var texture := ref.get("texture") as Texture2D
	if texture == null:
		return null
	var image := texture.get_image()
	if image == null or image.is_empty():
		return null
	var region: Rect2 = ref.get("region", Rect2())
	if region.has_area():
		image = image.get_region(Rect2i(region))
	return image


static func _pixel_remember(key: String, image: Image) -> Image:
	if image.get_format() != Image.FORMAT_RGBA8:
		image.convert(Image.FORMAT_RGBA8)
	var count := image.get_width() * image.get_height()
	# 1枚で上限を超える絵は記憶に入れず返すだけ（ほかを全部捨てても上限を超えるため）。
	if count > PIXEL_TOTAL:
		return image
	while not _pixel_images.is_empty() and (_pixel_images.size() >= PIXEL_ENTRIES or _pixel_total + count > PIXEL_TOTAL):
		var oldest: Variant = _pixel_images.keys()[0]
		var old: Image = _pixel_images[oldest]
		_pixel_total -= old.get_width() * old.get_height()
		_pixel_images.erase(oldest)
	_pixel_images[key] = image
	_pixel_total += count
	return image


# 画素の関数用の記憶の数（試験用）。
static func pixel_cache_count() -> int:
	return _pixel_images.size()


# ---- 5. Lua から呼ぶ測る道具 ----
# kind："image" は [w, h]（読めなければ [0, 0]）。ほかの種類は今は [0, 0]（文字・動画は後の小段）。
# args は Lua の表（配列、または 1 からの番号を鍵にした辞書）。結果は同じ入力なら同じ（大きさは覚えている）。
static func measure(kind: String, args: Variant) -> Array:
	var list := _arguments(args)
	if kind == "frame":
		# 下の絵を読む物の枠（1コマ 4 個まで）。取れたら舞台の大きさ、取れなければ 0,0。
		return [STAGE.x, STAGE.y] if frame_reader(str(list[0]) if not list.is_empty() else "") else [0, 0]
	if kind == "layer_slot":
		# ほかの段の絵の枠（1コマ LAYER_PICTURE_LIMIT 個まで）。args は [その時刻|物の番号, 段, 効果の後なら1]。
		return [1, 1] if layer_picture(str(list[0]) if not list.is_empty() else "", list.slice(1)) else [0, 0]
	if kind == "text":
		var laid := text_layout(list)
		return [laid.w, laid.h, laid.cx, laid.cy]
	if kind == "movie":
		# [総時間, 総コマ数, コマの速さ, w, h]。読めなければ [0, 0]。
		var movie := movie_info(str(list[0]) if not list.is_empty() else "")
		if movie.is_empty():
			return [0, 0]
		return [movie["total"], movie["count"], movie["fps"], (movie["size"] as Vector2).x, (movie["size"] as Vector2).y]
	if kind == "image" and not list.is_empty():
		var size := image_size(str(list[0]))
		return [size.x, size.y]
	return [0, 0]


# ---- 動画（#2673 段階2j）：作品のフォルダの中の「コマ送り」素材（JSON）だけを動画として読む ----
# 素材の形は cutscene_frame_clip.gd の valid が確かめる。images[].source は作品のフォルダからの相対（png）。
# mp4 などの本物の動画は読まない（空の辞書＝呼び出し側は 0 を返す）。
const FrameClip := preload("cutscene_frame_clip.gd")
const FrameTiming := preload("res://scripts/map_anim_clip.gd")
const MOVIE_EXTENSIONS := ["json"]
const MOVIE_ENTRIES := 32
# 鍵 [場所, 変更時刻] → {clip, timing, total, count, fps, size}。
static var _movies := {}


# 返す形：{clip, timing, total（秒）, count, fps, size（Vector2、1コマの大きさ）, sources（解決済みの場所）}。読めなければ空。
static func movie_info(path: String) -> Dictionary:
	var resolved := _checked(path, MOVIE_EXTENSIONS)
	if resolved.is_empty():
		return {}
	var key := [resolved, _stamp(resolved)]
	if _movies.has(key):
		return _movies[key]
	# 読めなかった素材も空の結果として覚え、壊れた JSON を毎回読み直して重くならないようにする。
	var result := _read_movie(path, resolved)
	while _movies.size() >= MOVIE_ENTRIES:
		_movies.erase(_movies.keys()[0])
	_movies[key] = result
	return result


# コマ送り素材を読んで確かめる（記憶はしない）。読めなければ空。
static func _read_movie(path: String, resolved: String) -> Dictionary:
	var bytes := _file_bytes(resolved)
	if bytes.is_empty():
		_warn(path, "コマ送りの素材を読めません")
		return {}
	var parser := JSON.new()
	var clip: Variant = parser.data if parser.parse(bytes.get_string_from_utf8()) == OK else null
	if not FrameClip.valid(clip):
		_warn(path, "コマ送りの素材の形ではありません")
		return {}
	var sources: Array[String] = []
	for image: Dictionary in clip["images"]:
		var place := resolve(str(image["source"]))
		if place.is_empty():
			_warn(path, "コマの画像が作品のフォルダの外か、読めない種類です")
			return {}
		sources.append(place)
	var count := int(clip["frames"])
	var first := image_size(str(clip["images"][0]["source"]))
	if first == Vector2i.ZERO:
		_warn(path, "コマの画像を読めません")
		return {}
	var sheet := sources.size() == 1
	var size := Vector2(floorf(float(first.x) / count) if sheet else float(first.x), float(first.y))
	if size.x < 1.0:
		_warn(path, "コマの画像が細すぎます")
		return {}
	var timing := FrameTiming.timing(clip, count)
	var total := 0.0
	for seconds: float in timing["times"]:
		total += seconds
	# 記憶には使う欄（コマの画像の場所）だけを入れ、素材の余分な欄で記憶が膨らまないようにする。
	var images: Array = []
	for image: Dictionary in clip["images"]:
		images.append({"source": str(image["source"])})
	return {"clip": {"images": images}, "timing": timing, "total": total, "count": count, "fps": float(clip["fps"]),
		"size": size, "sources": sources}


# 秒（または番号）のコマの絵の参照。index が 0 以上ならその番号（範囲に収める）、負なら秒から決める（繰り返す）。読めなければ空。
static func movie_ref(path: String, seconds: float, index: int = -1) -> Dictionary:
	var info := movie_info(path)
	if info.is_empty():
		return {}
	var count: int = info["count"]
	var at := clampi(index, 0, count - 1) if index >= 0 else FrameTiming.frame_at(info["timing"], snappedf(seconds, 0.000000001))
	var sources: Array = info["sources"]
	var sheet := sources.size() == 1
	var loaded := read_image(str(info["clip"]["images"][0 if sheet else at]["source"]))
	if loaded.is_empty():
		return {}
	var size: Vector2 = info["size"]
	var texture_size: Vector2 = loaded["size"]
	var region := Rect2(Vector2(at * size.x if sheet else 0.0, 0.0), size)
	if not sheet:
		size = texture_size
		region = Rect2()
	return {"kind": "texture", "texture": loaded["texture"], "size": size, "region": region, "src": texture_size}


# ---- 下の絵を読む物の数（#2673 段階2h） ----
# 下の絵（フレームバッファ）は舞台と同じ大きさの子画面を物ごとに作るので重い。1コマで読める物は 4 個まで。
# key は「その時刻|物の番号」。時刻が変わったら数え直す。同じ物が同じ時刻にもう一度聞いても枠は増えない。
# key が空（画面なしの試験など）なら数えずに許す。
const FRAME_READER_LIMIT := 4
static var _reader_stamp := ""
static var _readers := {}


static func frame_reader(key: String) -> bool:
	if key.is_empty():
		return true
	var cut := key.find("|")
	var stamp := key.substr(0, cut) if cut >= 0 else key
	var id := key.substr(cut + 1) if cut >= 0 else ""
	if stamp != _reader_stamp:
		_reader_stamp = stamp
		_readers.clear()
	if _readers.has(id):
		return true
	if _readers.size() >= FRAME_READER_LIMIT:
		_warn("load(\"framebuffer\")", "下の絵を読める物は1コマに %d 個までです" % FRAME_READER_LIMIT)
		return false
	_readers[id] = true
	return true


# ほかの段の絵（load("layer")・load("before")）の子画面も重いので、1コマに作る種類（段×効果の後か）は 8 個まで。
# 同じ種類を別の物が読むのは枠を増やさない。key が空なら数えずに許す。超えたらログを1回出して false。
const LAYER_PICTURE_LIMIT := 8
static var _layer_stamp := ""
static var _layer_slots := {}


static func layer_picture(key: String, ask: Array) -> bool:
	if key.is_empty():
		return true
	var cut := key.find("|")
	var stamp := key.substr(0, cut) if cut >= 0 else key
	if stamp != _layer_stamp:
		_layer_stamp = stamp
		_layer_slots.clear()
	var slot := "%d|%d" % [int(ask[0]) if ask.size() > 0 else 0, int(ask[1]) if ask.size() > 1 else 0]
	if _layer_slots.has(slot):
		return true
	if _layer_slots.size() >= LAYER_PICTURE_LIMIT:
		_warn("load(\"layer\")", "ほかの段の絵は1コマに %d 種類までです" % LAYER_PICTURE_LIMIT)
		return false
	_layer_slots[slot] = true
	return true


static func _arguments(args: Variant) -> Array:
	if args is Array:
		return args
	var list := []
	if args is Dictionary:
		var keys: Array = args.keys()
		keys.sort()
		for key: Variant in keys:
			list.append(args[key])
	return list


# ---- 6. 物の元の画像の大きさ ----
# kind は物の種類、track は帯、pose はその時の物の値。測れなければ Vector2.ZERO。
static func object_size(kind: String, track: Dictionary, pose: Dictionary) -> Vector2:
	var zoom := maxf(float(pose.get("scale", 1.0)), 0.0)
	match kind:
		"message_window":
			if pose.has("width") and pose.has("height"):
				return Vector2(float(pose.width), float(pose.height))
		"portrait":
			var source := str(track.get("source", ""))
			if not source.is_empty():
				return _own_image_size(source)
		"frame_clip":
			var figure: Variant = track.get("figure")
			if figure is Dictionary:
				var art := _figure.art({"figure": figure, "pose": pose})
				if not art.is_empty():
					return (art.region as Rect2).size
		"background", "choice", "composition", "particle", "gpu_particle", "image_composite":
			return STAGE * zoom
	return Vector2.ZERO


# 帯の持ち主（作者）が選んだ画像の大きさ。スクリプトが選んだ名前ではないので場所の決まりは通さず、ヘッダーだけ読む。
static func _own_image_size(source: String) -> Vector2:
	var path := Rig.image_path(root.path_join("scenario.json"), source)
	var key := [path, _stamp(path)]
	if _own_sizes.has(key):
		return _own_sizes[key]
	var extension := path.get_extension().to_lower()
	var result := Vector2.ZERO
	if FileAccess.file_exists(path):
		var file := FileAccess.open(path, FileAccess.READ)
		if file != null:
			var head := _header_size(file.get_buffer(262144), extension)
			file.close()
			if head.x > 0 and head.y > 0:
				result = Vector2(head)
	if result == Vector2.ZERO:
		var texture := Rig.read_image(root.path_join("scenario.json"), source)
		if texture != null:
			result = Vector2(texture.get_size())
	if result != Vector2.ZERO and _own_sizes.size() < 1024:
		_own_sizes[key] = result
	return result


# ---- 7. 文字 ----
# 文字の絵の入力（args）は Lua が作る12個の並び（描画リストにもそのまま入る）：
#   [0]本文 [1]大きさ [2]装飾(0〜6) [3]色1 [4]色2 [5]太字(0/1) [6]斜体(0/1) [7]字間 [8]行間 [9]書体名 [10]出す文字数(-1は全部) [11]揃え(-1は指定なし)
const TEXT_DEFAULT_FONTS := ["Yu Gothic UI", "Meiryo", "Noto Sans CJK JP", "sans-serif"]
static var _layouts := {}
static var _fonts := {}
static var _font_files := {}
static var _font_bytes := 0
static var _font_costs := {}
const FONT_BYTES_LIMIT := 256 * 1024 * 1024
const RUNS_PER_ROW_LIMIT := 1024
static var _default_font: Font


# 既定の書体（今のテキストの物と同じ OS の書体。無い文字は Godot 内蔵の書体で補う）。
static func default_font() -> Font:
	if _default_font == null:
		var system := SystemFont.new()
		system.font_names = PackedStringArray(TEXT_DEFAULT_FONTS)
		if ThemeDB.fallback_font != null:
			system.fallbacks = [ThemeDB.fallback_font]
		_default_font = system
	return _default_font


# 書体名から書体を用意する。空は既定の書体、書体ファイル（ttf など）は作品のフォルダの中だけ、それ以外は OS の書体名。
# bold・italic・spacing（字間）を掛けた書体を返す。同じ指定は使い回す。
static func font_of(name: String, bold: bool, italic: bool, spacing: int) -> Font:
	var key := [name, bold, italic, spacing]
	if _fonts.has(key):
		return _fonts[key]
	var base := default_font()
	if not name.is_empty():
		if name.get_extension().to_lower() in FONT_EXTENSIONS:
			base = _font_file(name)
		else:
			var system := SystemFont.new()
			system.font_names = PackedStringArray([name])
			system.fallbacks = [default_font()]
			base = system
	var font := TextFace.styled(base, "", spacing, bold, italic)
	if _fonts.size() >= 64:
		_fonts.clear()
	_fonts[key] = font
	return font


# 書体ファイルを読む（3.5 の決まり：resolve を通り、64 MiB まで）。読めなければ既定の書体。
static func _font_file(name: String) -> Font:
	var resolved := resolve(name, FONT_EXTENSIONS)
	if resolved.is_empty() or not FileAccess.file_exists(resolved):
		_warn(name, "書体ファイルを読めないので既定の書体にします")
		return default_font()
	var key := [resolved, _stamp(resolved)]
	if _font_files.has(key):
		return _font_files[key]
	var bytes := _file_bytes(resolved)
	var font: Font = default_font()
	var cost := bytes.size()
	if not bytes.is_empty():
		var file := FontFile.new()
		file.data = bytes
		file.fallbacks = [default_font()]
		font = file
	else:
		_warn(name, "書体ファイルを読めないので既定の書体にします")
	# 件数（16）と合計の大きさ（256 MiB）の両方に上限。古い物（辞書の先頭）から捨てる。
	while not _font_files.is_empty() and (_font_files.size() >= 16 or _font_bytes + cost > FONT_BYTES_LIMIT):
		var oldest: Variant = _font_files.keys()[0]
		_font_bytes -= int(_font_costs.get(oldest, 0))
		_font_costs.erase(oldest)
		_font_files.erase(oldest)
	_font_files[key] = font
	_font_costs[key] = cost
	_font_bytes += cost
	return font


# 文字の絵の入力から、行・大きさ・描く位置を決める。結果は同じ入力なら同じ（覚えておく）。
# 返す形：{w, h, cx, cy, pad, thickness, shadow, deco, lines: [{x, top, base, runs: [{text, x, size, font, ink, edge}]}]}。
# 文字が1つも出ないとき（空・0文字）は w・h が 0。
static func text_layout(args: Array) -> Dictionary:
	if _layouts.has(args):
		return _layouts[args]
	var made := _make_layout(args)
	if _layouts.size() >= 128:
		_layouts.clear()
	_layouts[args.duplicate()] = made
	return made


static func _make_layout(args: Array) -> Dictionary:
	var empty := {"w": 0, "h": 0, "cx": 0.0, "cy": 0.0, "pad": 0, "thickness": 0, "shadow": 0, "deco": 0, "lines": []}
	if args.size() < 12:
		return empty
	var size := clampi(roundi(_arg(args, 1, 34.0)), 1, TEXT_SIZE_LIMIT)
	var deco := clampi(roundi(_arg(args, 2, 0.0)), 0, 6)
	var rgb1 := int(_arg(args, 3, 16777215.0)) & 0xffffff
	var rgb2 := int(_arg(args, 4, 0.0)) & 0xffffff
	var bold := _arg(args, 5, 0.0) != 0.0
	var italic := _arg(args, 6, 0.0) != 0.0
	var spacing := clampi(roundi(_arg(args, 7, 0.0)), -256, 256)
	var line_gap := clampf(_arg(args, 8, 0.0), -1024.0, 1024.0)
	var face := str(args[9]).left(256)
	var limit := int(_arg(args, 10, -1.0))
	var align := int(_arg(args, 11, -1.0))
	var base := {"size": size, "font": face, "ink": _rgb(rgb1), "edge": _rgb(rgb2)}
	var rows := parse_text(str(args[0]).left(TEXT_CHAR_LIMIT), base, limit)
	if rows.is_empty():
		return empty
	# 装飾ごとの縁取りの太さ・影のずれ（今のテキストの物の cutscene_text_style.gd と同じ割合）。
	var thickness := 0
	var shadow := 0
	match deco:
		1, 2:
			shadow = maxi(1, roundi(size * 0.06))
		3, 6:
			thickness = maxi(1, roundi(size * 0.08))
		4:
			thickness = maxi(1, roundi(size * 0.04))
		5:
			thickness = maxi(1, roundi(size * 0.14))
	var pad := thickness + shadow + 1 + (1 if deco == 6 else 0)
	# 太字（輪郭が太る）と斜体（下へ突き出る字は左へ傾く）の分の余白。大きい字でも端が切れないように。
	var biggest := size
	for row: Array in rows:
		for part: Dictionary in row:
			biggest = maxi(biggest, int(part.size))
	if bold:
		pad += ceili(biggest * 0.1) + 1
	if italic:
		pad += ceili(biggest * 0.12)
	var right := ceili(biggest * 0.3) if italic else 0
	var lines := []
	var widest := 0.0
	var top := 0.0
	for row: Array in rows:
		var runs := []
		var x := 0.0
		var height := 0.0
		var ascent := 0.0
		if row.is_empty():
			var font := font_of(face, bold, italic, spacing)
			height = font.get_height(size)
			ascent = font.get_ascent(size)
		for part: Dictionary in row:
			var font := font_of(str(part.font), bold, italic, spacing)
			var width := font.get_string_size(part.text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(part.size)).x
			runs.append({"text": part.text, "x": x, "size": int(part.size), "font": font, "ink": part.ink, "edge": part.edge})
			x += width
			height = maxf(height, font.get_height(int(part.size)))
			ascent = maxf(ascent, font.get_ascent(int(part.size)))
		lines.append({"x": 0.0, "width": x, "top": top, "base": top + ascent, "runs": runs})
		widest = maxf(widest, x)
		top += height + line_gap
	var total_h := maxf(top - line_gap, 1.0)
	var width_px := clampi(ceili(widest) + pad * 2 + right, 1, TEXT_SIZE_LIMIT)
	var height_px := clampi(ceili(total_h) + pad * 2, 1, TEXT_SIZE_LIMIT)
	# 揃え（0〜17）：横書き 0〜8 は 3×3、縦書き 9〜17 は近い横書きで代用する（おおよそ）。列が行の中の揃え方、行が絵の置き所。
	var column := 0
	var row_at := 0
	if align >= 9:
		column = 2 - (align - 9) / 3
		row_at = (align - 9) % 3
	elif align >= 0:
		column = align % 3
		row_at = align / 3
	for line: Dictionary in lines:
		var room := float(width_px - pad * 2 - right) - float(line.width)
		line.x = float(pad) + (0.0 if column == 0 else (room * 0.5 if column == 1 else room))
		line.top += pad
		line.base += pad
	var center_x := 0.0
	var center_y := 0.0
	if align >= 0:
		center_x = float(width_px) * 0.5 * (1.0 - column)
		center_y = float(height_px) * 0.5 * (1.0 - row_at)
	return {"w": width_px, "h": height_px, "cx": center_x, "cy": center_y, "pad": pad, "thickness": thickness,
		"shadow": shadow, "deco": deco, "lines": lines}


# 本文を行ごとの「区間」に分ける。区間 = {text, size, font, ink, edge}（印で大きさ・書体・色が変わる所で切る）。
# 読む印は今のテキストの物と同じ <<（「<」そのもの）と <#色>・<#>、それに <s大きさ[,書体]>・<s>（大きさと書体を元に戻す）。
# 読めない印は文字のまま。limit が 0 以上なら、画面で一つに見える文字をその数だけ出す（改行は数えない）。
static func parse_text(source: String, base: Dictionary, limit: int) -> Array:
	var rows := []
	var row := []
	var paint := {"size": int(base.size), "font": str(base.font), "ink": base.ink, "edge": base.edge}
	var words := ""
	var shown := 0
	var index := 0
	var finished := false
	while index < source.length() and not finished:
		var letter := source[index]
		var piece := ""
		if source.substr(index, 2) == Message.ESCAPED_TAG:
			piece = "<"
			index += 2
		elif source.substr(index, 2) == Message.COLOR_TAG and not Message.color_tag(source, index).is_empty():
			var tag := Message.color_tag(source, index)
			_flush(row, words, paint)
			words = ""
			if bool(tag.reset):
				paint.ink = base.ink
				paint.edge = base.edge
			else:
				paint.ink = tag.color
				if tag.has("edge"):
					paint.edge = tag.edge
			index += int(tag.length)
			continue
		elif source.substr(index, 2) == "<s" and _size_tag(source, index, paint, base) > 0:
			_flush(row, words, paint)
			words = ""
			index += _size_tag(source, index, paint, base, true)
			continue
		elif letter == "\n":
			_flush(row, words, paint)
			words = ""
			rows.append(row)
			row = []
			index += 1
			continue
		elif letter == "\r":
			index += 1
			continue
		else:
			piece = letter
			index += 1
		if limit >= 0 and shown >= limit:
			finished = true
			break
		words += piece
		shown += 1
	_flush(row, words, paint)
	rows.append(row)
	if shown == 0:
		return []
	return rows


# 溜めた文字を区間として行に足す。
static func _flush(row: Array, words: String, paint: Dictionary) -> void:
	if words.is_empty():
		return
	# 1行の区間は 1024 まで。超えた分は最後の区間に足して1つにまとめる。
	if row.size() >= RUNS_PER_ROW_LIMIT:
		row[row.size() - 1].text += words
		return
	row.append({"text": words, "size": paint.size, "font": paint.font, "ink": paint.ink, "edge": paint.edge})


# index の位置の <s…> を読む。読めれば印の長さ（apply が真なら paint も変える）、読めなければ 0。
static func _size_tag(source: String, index: int, paint: Dictionary, base: Dictionary, apply := false) -> int:
	var close := source.find(">", index + 2)
	if close < 0:
		return 0
	var inside := source.substr(index + 2, close - index - 2)
	if inside.contains("<") or inside.contains("\n"):
		return 0
	var length := close - index + 1
	if inside.is_empty():
		if apply:
			paint.size = int(base.size)
			paint.font = str(base.font)
		return length
	var parts := inside.split(",", true, 1)
	if not parts[0].strip_edges().is_valid_float():
		return 0
	if apply:
		paint.size = clampi(roundi(parts[0].to_float()), 1, TEXT_SIZE_LIMIT)
		if parts.size() > 1:
			paint.font = parts[1].strip_edges().left(256)
	return length


static func _rgb(code: int) -> Color:
	return Color((code >> 16 & 255) / 255.0, (code >> 8 & 255) / 255.0, (code & 255) / 255.0, 1.0)


static func _warn(name: String, text: String) -> void:
	var line := "%s：%s" % [name, text]
	if not _warned.has(line) and _warned.size() < WARN_LIMIT:
		_warned[line] = true
		print("[スクリプト制御] ", line)
