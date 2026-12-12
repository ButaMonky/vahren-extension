# 粒子のPNGを、元のファイルを参照しないアトラスとコマ情報にまとめる。
# 見た目を使う側は一度画像を開き、各粒の経過秒からコマを選ぶ。
extends RefCounted

const VERSION := 1
const MAX_FRAMES := 64
const MAX_FRAME_SIDE := 512
const MAX_SHEET_SIDE := 2048
const MAX_PNG_BYTES := 1024 * 1024
const MAX_FPS := 60.0
const MAX_BASE64_CHARS := ceili(float(MAX_PNG_BYTES) / 3.0) * 4
const PNG_PREFIX := [137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82]
const FIELDS := ["version", "png", "columns", "rows", "frames", "fps", "pivot"]
const VALIDATION_CACHE_SIZE := 8
static var _validated := {}
static var _base64_pattern := RegEx.create_from_string("\\A[A-Za-z0-9+/]++={0,2}\\z")


static func pack_png(png: PackedByteArray, pivot := Vector2(0.5, 0.5)) -> Dictionary:
	return pack_sheet(png, 1, 1, 1, 1.0, pivot)


# 外から選んだ素材は上限までだけ読む。作品には元の場所を保存しない。
static func read_png_file(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"bytes": PackedByteArray(), "problem": "PNGを開けません。"}
	var length := file.get_length()
	if length < 33 or length > MAX_PNG_BYTES:
		return {"bytes": PackedByteArray(), "problem": "PNG画像は1 MiBまでの正しい形式を選んでください。"}
	return {"bytes": file.get_buffer(length), "problem": ""}


# 格子の左上から行ごとに使う。末尾に空きセルがあればコマ数で除く。
static func pack_sheet(png: PackedByteArray, columns: int, rows: int, frames: int,
		fps := 12.0, pivot := Vector2(0.5, 0.5)) -> Dictionary:
	var sprite := _layout(columns, rows, frames, fps, pivot)
	var problem := _layout_problem(sprite)
	if not problem.is_empty():
		return _pack_failure(problem)
	var decoded := _decode(png)
	if not decoded.problem.is_empty():
		return _pack_failure(decoded.problem)
	return _encode(decoded.image, sprite)


# 指定順の連番を詰める。透明画素のRGBも含めてコピーし、色を重ねない。
static func pack_sequence(pngs: Array[PackedByteArray], fps := 12.0,
		pivot := Vector2(0.5, 0.5)) -> Dictionary:
	if pngs.is_empty() or pngs.size() > MAX_FRAMES:
		return _pack_failure("連番は1〜%dコマまで取り込めます。" % MAX_FRAMES)
	var first := _decode(pngs[0])
	if not first.problem.is_empty():
		return _pack_failure("1枚目の画像　" + String(first.problem))
	var part: Image = first.image
	var frame_size := part.get_size()
	if frame_size.x > MAX_FRAME_SIDE or frame_size.y > MAX_FRAME_SIDE:
		return _pack_failure("1コマは一辺%dピクセルまでです。" % MAX_FRAME_SIDE)
	var columns := mini(pngs.size(), floori(float(MAX_SHEET_SIDE) / frame_size.x))
	var rows := ceili(float(pngs.size()) / columns)
	var atlas_size := frame_size * Vector2i(columns, rows)
	if atlas_size.y > MAX_SHEET_SIDE:
		return _pack_failure("連番をまとめた画像は一辺%dピクセルまでです。" % MAX_SHEET_SIDE)
	var sprite := _layout(columns, rows, pngs.size(), fps, pivot)
	var problem := _layout_problem(sprite)
	if not problem.is_empty():
		return _pack_failure(problem)
	var atlas := Image.create_empty(atlas_size.x, atlas_size.y, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))
	for index in pngs.size():
		if index > 0:
			var loaded := _decode(pngs[index])
			if not loaded.problem.is_empty():
				return _pack_failure("%d枚目の画像　%s" % [index + 1, loaded.problem])
			part = loaded.image
		if part.get_size() != frame_size:
			return _pack_failure("%d枚目の画像の幅・高さを1枚目とそろえてください。" % (index + 1))
		atlas.blit_rect(part, Rect2i(Vector2i.ZERO, frame_size), frame_rect(sprite, atlas_size, index).position)
	return _encode(atlas, sprite)


# 帯やプリセットを開いたときに画像まで検査する。描画中は復元後の画像を使う。
static func read(sprite: Variant) -> Dictionary:
	var problem := _saved_layout_problem(sprite)
	if not problem.is_empty():
		return _read_failure(problem)
	var encoded: String = sprite.png
	if encoded.length() % 4 != 0 or _base64_pattern.search(encoded) == null:
		return _read_failure("保存した粒子画像のデータを読み込めません。")
	var bytes := Marshalls.base64_to_raw(encoded)
	if bytes.is_empty() or Marshalls.raw_to_base64(bytes) != encoded:
		return _read_failure("保存した粒子画像のデータを読み込めません。")
	var decoded := _decode(bytes)
	if not decoded.problem.is_empty():
		return decoded
	var image: Image = decoded.image
	problem = _grid_problem(sprite, image.get_size())
	return decoded if problem.is_empty() else _read_failure(problem)


static func validate(sprite: Variant) -> String:
	var problem := _saved_layout_problem(sprite)
	if not problem.is_empty():
		return problem
	var key := image_key(sprite)
	if not _validated.has(key):
		if _validated.size() >= VALIDATION_CACHE_SIZE:
			_validated.erase(_validated.keys()[0])
		_validated[key] = read(sprite).problem
	return _validated[key]


# FPSと支点を動かしても画像と格子は変わらない。
static func image_key(sprite: Dictionary) -> Array:
	return [String(sprite.png).sha256_text(), int(sprite.columns), int(sprite.rows), int(sprite.frames)]


# 形式と格子を変更せず、PNGの差し替えだけで直せる内容を扱う。
static func repairable_image_problem(sprite: Variant) -> String:
	if not _saved_metadata_problem(sprite).is_empty() or not sprite.png is String:
		return ""
	if sprite.png.length() > MAX_BASE64_CHARS:
		return ""
	return validate(sprite)


static func _saved_metadata_problem(sprite: Variant) -> String:
	if not sprite is Dictionary or sprite.size() != FIELDS.size():
		return "粒子画像の保存形式を確認してください。"
	for field: String in FIELDS:
		if not sprite.has(field):
			return "粒子画像の保存形式を確認してください。"
	if not _number(sprite.version) or sprite.version != VERSION:
		return "粒子画像の保存形式の版を確認してください。"
	return _layout_problem(sprite)


static func _saved_layout_problem(sprite: Variant) -> String:
	var problem := _saved_metadata_problem(sprite)
	if not problem.is_empty():
		return problem
	var encoded: Variant = sprite.png
	if not encoded is String or encoded.is_empty() or encoded.length() > MAX_BASE64_CHARS:
		return "保存した粒子画像のデータが空か大き過ぎます。"
	return ""


# 0秒で最初のコマを出し、最後のコマの後は同じ絵を保つ。再生履歴を持たない。
static func frame_at(sprite: Dictionary, age_seconds: float) -> int:
	if not is_finite(age_seconds) or age_seconds <= 0.0:
		return 0
	var last := int(sprite.frames) - 1
	var fps := float(sprite.fps)
	if age_seconds >= float(last) / fps:
		return last
	var offset := age_seconds * fps
	var nearest := roundi(offset)
	# 境界の近くでは、乗算の丸めではなく境界の秒数そのものと比べる。
	if absf(offset - nearest) <= 1e-9:
		return nearest if age_seconds >= float(nearest) / fps else maxi(0, nearest - 1)
	return floori(offset)


# 読込済みの格子から、指定コマのUVに使う元画像の範囲を返す。
@warning_ignore("integer_division")
static func frame_rect(sprite: Dictionary, atlas_size: Vector2i, index: int) -> Rect2i:
	if index < 0 or index >= int(sprite.frames):
		return Rect2i()
	var columns := int(sprite.columns)
	var frame_size := atlas_size / Vector2i(columns, int(sprite.rows))
	return Rect2i(Vector2i(index % columns, index / columns) * frame_size, frame_size)


static func pivot_px(sprite: Dictionary, frame_size: Vector2i) -> Vector2:
	return Vector2(float(sprite.pivot[0]), float(sprite.pivot[1])) * Vector2(frame_size)


static func _layout(columns: int, rows: int, frames: int, fps: float, pivot: Vector2) -> Dictionary:
	return {"version": VERSION, "columns": columns, "rows": rows, "frames": frames, "fps": fps,
		"pivot": [pivot.x, pivot.y]}


static func _layout_problem(sprite: Dictionary) -> String:
	for field: String in ["columns", "rows", "frames"]:
		var value: Variant = sprite[field]
		if not _number(value) or value != floorf(float(value)) or value < 1 or value > MAX_FRAMES:
			return "行・列・コマ数は1〜%dで指定してください。" % MAX_FRAMES
	if sprite.frames > sprite.rows * sprite.columns:
		return "コマ数が格子に入りません。"
	if not _number(sprite.fps) or sprite.fps < 1.0 or sprite.fps > MAX_FPS:
		return "1秒あたりのコマ数は1〜%dにしてください。" % int(MAX_FPS)
	var pivot: Variant = sprite.pivot
	if not pivot is Array or pivot.size() != 2:
		return "画像の支点を確認してください。"
	for coordinate: Variant in pivot:
		if not _number(coordinate) or coordinate < 0.0 or coordinate > 1.0:
			return "画像の支点はコマの内側か縁に置いてください。"
	return ""


static func _grid_problem(sprite: Dictionary, size: Vector2i) -> String:
	var columns := int(sprite.columns)
	var rows := int(sprite.rows)
	if size.x % columns != 0 or size.y % rows != 0:
		return "画像の幅・高さを列数・行数で割り切れるようにしてください。"
	var frame := size / Vector2i(columns, rows)
	if frame.x > MAX_FRAME_SIDE or frame.y > MAX_FRAME_SIDE:
		return "1コマは一辺%dピクセルまでです。" % MAX_FRAME_SIDE
	return ""


static func _number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))


# IHDRの宣言を先に読む。巨大な展開サイズをデコーダーに渡さない。
static func _decode(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() > MAX_PNG_BYTES:
		return _read_failure("粒子に使うPNGは1 MiBまでです。")
	if bytes.size() < 33:
		return _read_failure("PNG画像の先頭を読み込めません。")
	for index in PNG_PREFIX.size():
		if bytes[index] != PNG_PREFIX[index]:
			return _read_failure("PNG画像を選んでください。")
	var width := _big_endian_u32(bytes, 16)
	var height := _big_endian_u32(bytes, 20)
	if width < 1 or width > MAX_SHEET_SIDE or height < 1 or height > MAX_SHEET_SIDE:
		return _read_failure("粒子に使うPNGは一辺%dピクセルまでです。" % MAX_SHEET_SIDE)
	var image := Image.new()
	if image.load_png_from_buffer(bytes) != OK or image.is_empty():
		return _read_failure("PNG画像を読み込めません。")
	image.convert(Image.FORMAT_RGBA8)
	return {"image": image, "problem": ""}


static func _big_endian_u32(bytes: PackedByteArray, offset: int) -> int:
	return (bytes[offset] << 24) | (bytes[offset + 1] << 16) | (bytes[offset + 2] << 8) | bytes[offset + 3]


static func _encode(image: Image, sprite: Dictionary) -> Dictionary:
	var problem := _grid_problem(sprite, image.get_size())
	if not problem.is_empty():
		return _pack_failure(problem)
	var bytes := image.save_png_to_buffer()
	if bytes.is_empty() or bytes.size() > MAX_PNG_BYTES:
		return _pack_failure("保存する粒子のPNGは1 MiBまでです。")
	sprite["png"] = Marshalls.raw_to_base64(bytes)
	return {"sprite": sprite, "problem": ""}


static func _pack_failure(problem: String) -> Dictionary:
	return {"sprite": {}, "problem": problem}


static func _read_failure(problem: String) -> Dictionary:
	return {"image": null, "problem": problem}
