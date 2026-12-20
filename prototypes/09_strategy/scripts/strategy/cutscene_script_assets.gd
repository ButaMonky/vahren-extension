# スクリプト制御が読む「ファイル・図形・大きさ」の道具（#2673 段階2e）。画面なしで動く。
# 部品ごとに分けてあるので、後の小段（文字・動画）は該当の関数を足すだけで済む。
#   1. resolve      … スクリプトから渡されたファイル名を、本物の場所に直す。ファイルを読む前に必ずここを通す（安全の決まり）。
#   2. read_image   … 画像を読んで、全部の物で共有して覚える（ファイルの変更時刻も鍵）。
#   3. image_size   … 画像の大きさだけを、ヘッダーから安く測る。
#   4. figure_ref   … load("figure") の図形の絵（今の cutscene_figure.gd の作り方）。
#   5. measure      … Lua から呼ばれる、大きさを測る道具。
#   6. object_size  … 物の元の画像の大きさ（obj.w・obj.h の最初の値）。
# 絵の参照（ref）の形は cutscene_script_render.gd の plan_of と同じ：{kind: "texture", texture, size, region, src}。
extends RefCounted

const Bundled := preload("bundled_path.gd")
const Figure := preload("cutscene_figure.gd")
const Rig := preload("res://scripts/motion_rig.gd")

# 読める場所の基準（作品のフォルダ）。今は canvas の SOURCE_BASE のフォルダと同じ。試験では一時フォルダに替えてよい。
static var root := "res://data/strategy"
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
			return Bundled.normalize(full, false)
	return ""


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
	_sizes.clear()
	_own_sizes.clear()
	_pixels = 0
	_figure = Figure.new()
	_warned.clear()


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


# ---- 5. Lua から呼ぶ測る道具 ----
# kind："image" は [w, h]（読めなければ [0, 0]）。ほかの種類は今は [0, 0]（文字・動画は後の小段）。
# args は Lua の表（配列、または 1 からの番号を鍵にした辞書）。結果は同じ入力なら同じ（大きさは覚えている）。
static func measure(kind: String, args: Variant) -> Array:
	var list := _arguments(args)
	if kind == "image" and not list.is_empty():
		var size := image_size(str(list[0]))
		return [size.x, size.y]
	return [0, 0]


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


static func _warn(name: String, text: String) -> void:
	var line := "%s：%s" % [name, text]
	if not _warned.has(line) and _warned.size() < WARN_LIMIT:
		_warned[line] = true
		print("[スクリプト制御] ", line)
