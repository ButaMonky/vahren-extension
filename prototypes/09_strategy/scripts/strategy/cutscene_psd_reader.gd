# PSD・PSBの8ビットRGBレイヤーを奥から手前の順で読む。
# 合成やファイル生成は行わず、元の画像とクリッピングの関係を返す。
extends RefCounted

const MAX_FILE_BYTES := 128 * 1024 * 1024
const MAX_LAYER_BYTES := 128 * 1024 * 1024
const MAX_SIDE := 8192
const MAX_LAYERS := 512
const MAX_TAGS_PER_LAYER := 1024
const MAX_NAME_UNITS := 1024
const PSB_LONG_TAGS := ["LMsk", "Lr16", "Lr32", "Layr", "Mt16", "Mt32", "Mtrn",
	"Alph", "FMsk", "lnk2", "lnk3", "lnkE", "FEid", "FXid", "FELS", "PxSD",
	"pths", "extd", "extn", "cinf", "artd"]
const BAD_DATA := "PSDのレイヤー情報を読み取れません。"


# 画像、配置、奥から手前の記録を返す。合成済みプレビューは参照しない。
static func read(path: String) -> Dictionary:
	var input := FileAccess.open(path, FileAccess.READ)
	if input == null:
		return _failure("PSDファイルを開けません。")
	var file_end := input.get_length()
	if file_end < 26 or file_end > MAX_FILE_BYTES:
		return _failure("PSDファイルの大きさが対応範囲を外れています。")
	input.big_endian = true
	if _four(input) != "8BPS":
		return _failure(BAD_DATA)
	var version := input.get_16()
	if version != 1 and version != 2:
		return _failure(BAD_DATA)
	var psb := version == 2
	input.seek(14)
	var size := Vector2i(0, input.get_32())
	size.x = input.get_32()
	if input.get_16() != 8 or input.get_16() != 3:
		return _failure("RGB・8ビットのPSDまたはPSBを選んでください。")
	if size.x < 1 or size.y < 1 or size.x > MAX_SIDE or size.y > MAX_SIDE:
		return _failure("PSDの幅と高さは各8192ピクセルまで読み込めます。")
	if not _skip_section(input, file_end) or not _skip_section(input, file_end):
		return _failure(BAD_DATA)
	var mask_end := _section_end(input, file_end, psb)
	var layers_end := _section_end(input, mask_end, psb)
	if layers_end < input.get_position() + 2:
		return _failure("PSDに読み取れるレイヤー情報がありません。")
	var count := absi(_signed(input.get_16(), 16))
	if count == 0 or count > MAX_LAYERS:
		return _failure("PSDのレイヤー数が対応範囲を外れています。")

	var layers: Array[Dictionary] = []
	var rgba_bytes := 0
	for index in count:
		var layer := _layer_record(input, layers_end, psb, index)
		if layer.is_empty():
			return _failure(BAD_DATA)
		if layer.section == 0:
			var rect: Rect2i = layer.rect
			rgba_bytes += rect.size.x * rect.size.y * 4
			if rgba_bytes > MAX_LAYER_BYTES:
				return _failure("レイヤー画像の展開後の合計は128 MiBまでです。")
		layers.append(layer)
	for layer: Dictionary in layers:
		if not _layer_image(input, layers_end, layer, psb):
			return _failure(BAD_DATA + " " + String(layer.name))
		layer.erase("channels")
	if not _resolve_clipping(layers):
		return _failure("PSDのグループまたはクリッピング先を確認してください。")
	return {"problem": "", "size": size, "layers": layers}


# レイヤーの矩形と各チャンネルが占める長さ、共通の表示情報を読む。
static func _layer_record(input: FileAccess, limit: int, psb: bool, index: int) -> Dictionary:
	if limit - input.get_position() < 18:
		return {}
	var top := _signed(input.get_32(), 32)
	var left := _signed(input.get_32(), 32)
	var bottom := _signed(input.get_32(), 32)
	var right := _signed(input.get_32(), 32)
	# 調整や塗りつぶしのレイヤーは、画素がないことを右端・下端が小さい矩形で示すことがある。
	var width := maxi(0, right - left)
	var height := maxi(0, bottom - top)
	var count := input.get_16()
	var channel_size := 10 if psb else 6
	if width > MAX_SIDE or height > MAX_SIDE or count > 56 \
			or limit - input.get_position() < count * channel_size + 16:
		return {}
	var channels: Array[Vector2i] = []
	for channel in count:
		var id := _signed(input.get_16(), 16)
		var length := input.get_64() if psb else input.get_32()
		if length < 0 or length > MAX_FILE_BYTES:
			return {}
		channels.append(Vector2i(id, length))
	if _four(input) != "8BIM":
		return {}
	var blend := _four(input)
	var opacity := input.get_8()
	var clipped := input.get_8()
	var visible := (input.get_8() & 2) == 0
	input.get_8()
	var extra_end := _section_end(input, limit)
	var layer := {"index": index, "rect": Rect2i(left, top, width, height), "blend": blend,
		"opacity": opacity, "clipped": clipped == 1, "visible": visible, "channels": channels,
		"clip_base": -1, "section": 0, "group_blend": "", "image": null}
	if clipped > 1 or not _layer_tags(input, extra_end, psb, layer):
		return {}
	input.seek(extra_end)
	return layer


# 通常の名前に加え、Unicode名やグループ境界があれば読み替える。
static func _layer_tags(input: FileAccess, limit: int, psb: bool, layer: Dictionary) -> bool:
	var mask_end := _section_end(input, limit)
	if mask_end < 0:
		return false
	layer.has_pixel_mask = mask_end > input.get_position()
	input.seek(mask_end)
	if not _skip_section(input, limit) or input.get_position() >= limit:
		return false
	var name_length := input.get_8()
	var padded := ((name_length + 4) >> 2) * 4 - 1
	if padded > limit - input.get_position():
		return false
	layer.name = input.get_buffer(name_length).get_string_from_ascii()
	input.seek(input.get_position() + padded - name_length)
	var tags := PackedStringArray()
	while limit - input.get_position() >= 12:
		if tags.size() >= MAX_TAGS_PER_LAYER:
			return false
		var signature := _four(input)
		var key := _four(input)
		if signature != "8BIM" and signature != "8B64":
			return false
		var end := _section_end(input, limit, psb and key in PSB_LONG_TAGS)
		if end < 0:
			return false
		var start := input.get_position()
		var length := end - start
		tags.append(key)
		if key == "luni" and length >= 4:
			var chars := input.get_32()
			if chars <= MAX_NAME_UNITS and chars <= (length - 4) >> 1:
				var chars_be := input.get_buffer(chars * 2)
				if chars_be.size() >= 2 and chars_be[-2] == 0 and chars_be[-1] == 0:
					chars_be.resize(chars_be.size() - 2)
				var name_bytes := PackedByteArray([0xfe, 0xff])
				name_bytes.append_array(chars_be)
				layer.name = name_bytes.get_string_from_utf16()
		elif key in ["lsct", "lsdk"] and length >= 4:
			layer.section = input.get_32()
			if length >= 12 and _four(input) == "8BIM":
				layer.group_blend = _four(input)
		input.seek(end)
		# 奇数長のデータのあとにパディングを書かないPSD生成器もある。
		if (length & 1) != 0 and end < limit and input.get_8() != 0:
			input.seek(end)
	layer.tags = tags
	return true


# レイヤー内部のRGBと透過チャンネルをRGBA画像にまとめる。
static func _layer_image(input: FileAccess, limit: int, layer: Dictionary, psb: bool) -> bool:
	var size: Vector2i = layer.rect.size
	var bitmap: bool = layer.section == 0 and size.x > 0 and size.y > 0
	var planes := {}
	for channel: Vector2i in layer.channels:
		var start := input.get_position()
		if channel.y > limit - start:
			return false
		var channel_end := start + channel.y
		if bitmap and channel.x >= -1 and channel.x <= 2:
			var bytes := _plane(input, channel_end, size, psb)
			if bytes.size() != size.x * size.y or planes.has(channel.x):
				return false
			planes[channel.x] = bytes
		input.seek(channel_end)
	if not bitmap or planes.is_empty():
		return true
	if not planes.has(0) or not planes.has(1) or not planes.has(2):
		return false
	var red: PackedByteArray = planes[0]
	var green: PackedByteArray = planes[1]
	var blue: PackedByteArray = planes[2]
	var alpha: PackedByteArray = planes.get(-1, PackedByteArray())
	var transparent := not alpha.is_empty()
	var rgba := PackedByteArray()
	rgba.resize(red.size() * 4)
	for index in red.size():
		var offset := index * 4
		rgba[offset] = red[index]
		rgba[offset + 1] = green[index]
		rgba[offset + 2] = blue[index]
		rgba[offset + 3] = alpha[index] if transparent else 255
	layer.image = Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, rgba)
	return layer.image != null


# チャンネルはRAW、行単位のPackBits、ZIPのいずれかで保存される。
static func _plane(input: FileAccess, end: int, size: Vector2i, psb: bool) -> PackedByteArray:
	if end - input.get_position() < 2:
		return PackedByteArray()
	var compression := input.get_16()
	var pixels := size.x * size.y
	match compression:
		0:
			if end - input.get_position() >= pixels:
				return input.get_buffer(pixels)
		1:
			return _rle_plane(input, end, size, psb)
		2, 3:
			var bytes := input.get_buffer(end - input.get_position()).decompress(pixels, FileAccess.COMPRESSION_DEFLATE)
			if bytes.size() == pixels and compression == 3:
				for row in size.y:
					var offset := row * size.x
					for x in range(1, size.x):
						var index := offset + x
						bytes[index] = (bytes[index] + bytes[index - 1]) & 255
			return bytes
	return PackedByteArray()


# RLEはPSDとPSBで行の長さ欄が異なる。展開は行ごとに決まった幅で止める。
static func _rle_plane(input: FileAccess, end: int, size: Vector2i, psb: bool) -> PackedByteArray:
	if end - input.get_position() < size.y * (4 if psb else 2):
		return PackedByteArray()
	var lengths := PackedInt32Array()
	for row in size.y:
		var length := input.get_32() if psb else input.get_16()
		if length > MAX_FILE_BYTES:
			return PackedByteArray()
		lengths.append(length)
	var bytes := PackedByteArray()
	bytes.resize(size.x * size.y)
	for row in size.y:
		if lengths[row] > end - input.get_position():
			return PackedByteArray()
		var packed := input.get_buffer(lengths[row])
		var start := row * size.x
		var written := 0
		var index := 0
		while index < packed.size() and written < size.x:
			var code := packed[index]
			index += 1
			if code == 128:
				continue
			var take := code + 1 if code < 128 else 257 - code
			var used := take if code < 128 else 1
			if take > size.x - written or used > packed.size() - index:
				return PackedByteArray()
			for offset in take:
				bytes[start + written + offset] = packed[index + (offset if code < 128 else 0)]
			written += take
			index += used
		if written != size.x:
			return PackedByteArray()
	return bytes


# 下にある土台を同じグループ内で引き継ぎ、クリッピング先のレコード番号を付ける。
static func _resolve_clipping(layers: Array[Dictionary]) -> bool:
	var bases: Array[int] = [-1]
	for layer: Dictionary in layers:
		match layer.section:
			3:
				bases.append(-1)
				continue
			1, 2:
				if bases.size() < 2:
					return false
				bases.pop_back()
			0:
				pass
			_:
				return false
		if layer.clipped:
			if bases.back() < 0:
				return false
			layer.clip_base = bases.back()
		else:
			bases[bases.size() - 1] = layer.index
	return bases.size() == 1


# 長さ欄も内部のデータも親セクションの境界に収まることを確認する。
static func _section_end(input: FileAccess, limit: int, wide := false) -> int:
	if limit - input.get_position() < (8 if wide else 4):
		return -1
	var length := input.get_64() if wide else input.get_32()
	return input.get_position() + length if length >= 0 and length <= limit - input.get_position() else -1


# 使わないセクションは親の範囲を確かめて飛ばす。
static func _skip_section(input: FileAccess, limit: int) -> bool:
	var end := _section_end(input, limit)
	if end < 0:
		return false
	input.seek(end)
	return true


# PSDの符号付き値をFileAccessの符号なし値から戻す。
static func _signed(value: int, bits: int) -> int:
	return value - (1 << bits) if value & (1 << (bits - 1)) else value


# 4文字の署名、キー、モードを読む。
static func _four(input: FileAccess) -> String:
	return input.get_buffer(4).get_string_from_ascii()


# 空の結果と理由を返し、途中まで読んだレイヤーは公開しない。
static func _failure(problem: String) -> Dictionary:
	return {"problem": problem, "size": Vector2i.ZERO, "layers": []}
