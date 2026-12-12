# PSD と PSB のレイヤー情報を、試験で組み立てた実ファイルで照合する。
extends SceneTree

const READER_PATH := "res://scripts/strategy/cutscene_psd_reader.gd"
const CANVAS_SIZE := Vector2i(8, 6)
const LAYER_RECT := Rect2i(-2, 1, 4, 2)
const PIXELS := [12, 10, 200, 0, 30, 34, 100, 128, 240, 0, 51, 255, 203, 47, 82, 93,
	44, 15, 33, 199, 44, 15, 33, 199, 44, 15, 33, 199, 44, 15, 33, 199]

var _ok := 0
var _failed := 0


# 両形式とも外部ツールを呼ばず、同じレイヤーを実バイト列から読む。
func _initialize() -> void:
	var reader: Variant = load(READER_PATH)
	if not _check(reader != null, "PSDリーダーを読み込む"):
		quit(1)
		return
	var folder := ProjectSettings.globalize_path("user://psd-reader-%d-%d" % [
		OS.get_process_id(), Time.get_ticks_usec()])
	if not _check(DirAccess.make_dir_recursive_absolute(folder) == OK, "試験用フォルダーを作る"):
		quit(1)
		return
	for version in [1, 2]:
		var extension := "PSD" if version == 1 else "PSB"
		var path := folder.path_join("layers." + extension.to_lower())
		if _check(_write_fixture(path, version), extension + "の試験素材を生成する"):
			_verify(reader.read(path), extension)
			if version == 2:
				_verify_truncated(reader, path, folder.path_join("truncated.psb"))
				_verify_cross_group_clip(reader, folder.path_join("cross-group.psb"))
		DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(folder)
	print("PSD・PSB読込　成功 %d、失敗 %d" % [_ok, _failed])
	quit(int(_failed != 0))


# チャンネル画像は合成済みの全面画像と異なり、各コマが持つ元の色と透過を保つ。
func _verify(result: Dictionary, extension: String) -> void:
	if not _check(result.problem.is_empty(), "%sを開く %s" % [extension, result.problem]):
		return
	var layers: Array = result.layers
	if not _check(result.size == CANVAS_SIZE and layers.size() == 11, extension + "の文書寸法とレイヤー数"):
		return
	var labels: Array[String] = []
	var indexes: Array[int] = []
	var clipping: Array[int] = []
	for layer: Dictionary in layers:
		labels.append(layer.name)
		indexes.append(layer.index)
		clipping.append(layer.clip_base)
	_check(labels == ["下地", "Clipped RLE", "Hidden ZIP", "Clipped ZIP prediction", "Group boundary",
		"Child first", "Child base", "Child clipped", "Folder", "Parent base", "Parent clipped"]
		and indexes == range(11), extension + "で奥から手前にレイヤーと境界を保つ")
	_check(clipping == [-1, 0, -1, 2, -1, -1, -1, 6, -1, -1, 9],
		extension + "で非表示の下地を飛ばさず、グループをまたいで参照しない")
	_check(layers[0].rect == LAYER_RECT and layers[0].visible,
		extension + "の負の位置と表示状態を保つ")
	var name_tags := PackedStringArray(["zzzz", "cinf", "luni"] if extension == "PSB" else ["zzzz", "luni"])
	_check(layers[0].name == "下地" and layers[0].tags == name_tags,
		extension + "の奇数長タグとPSB専用の長さを読み分け、後続のUnicode名を保つ")
	_check(layers[1].clipped and layers[1].opacity == 137 and layers[1].blend == "mul "
		and not layers[2].visible and layers[2].has_pixel_mask and not layers[0].has_pixel_mask,
		extension + "のクリッピング、不透明度、合成、非表示、ピクセルマスク情報を保つ")
	_check(layers[4].section == 3 and layers[8].section == 2 and layers[4].image == null
		and layers[8].image == null and "lsct" in layers[8].tags,
		extension + "で空のグループ境界を画像にしない")
	for i in range(4):
		var image: Image = layers[i].image
		_check(image != null and image.get_size() == LAYER_RECT.size and image.get_format() == Image.FORMAT_RGBA8
			and image.get_data() == PackedByteArray(PIXELS),
			"%sの%sでRGBA・透明度0/128/255・2行の色を再現する" % [extension, ["RAW", "PackBits", "ZIP", "ZIP予測"][i]])


# 最後の合成画像ではなく、途中で途切れたレイヤー情報はエラーにする。
func _verify_truncated(reader: Variant, original: String, path: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not _check(file != null, "途中で切れたPSBの試験ファイルを作る"):
		return
	file.store_buffer(FileAccess.get_file_as_bytes(original).slice(0, 70))
	file.close()
	var result: Dictionary = reader.read(path)
	_check(not result.problem.is_empty(), "レイヤー情報が途中で切れたPSBを拒む")
	DirAccess.remove_absolute(path)


# 子グループに下地がないとき、外側のレイヤーをクリッピング先として補わない。
func _verify_cross_group_clip(reader: Variant, path: String) -> void:
	if _check(_write_fixture(path, 2, true), "グループ外にだけ下地があるPSBを作る"):
		var result: Dictionary = reader.read(path)
		_check(not result.problem.is_empty(), "別のグループにだけ下地があるクリッピングを拒む")
	DirAccess.remove_absolute(path)


# クリッピング先が隠れた場合と、フォルダー内外で変わる場合を同じ並びに用意する。
func _records() -> Array[Dictionary]:
	return [
		{"name": "Base", "unicode": "下地", "compression": 0},
		{"name": "Clipped RLE", "clipped": true, "compression": 1, "opacity": 137, "blend": "mul "},
		{"name": "Hidden ZIP", "hidden": true, "compression": 2, "mask": true},
		{"name": "Clipped ZIP prediction", "clipped": true, "compression": 3},
		{"name": "Group boundary", "section": 3},
		{"name": "Child first"},
		{"name": "Child base"},
		{"name": "Child clipped", "clipped": true},
		{"name": "Folder", "section": 2},
		{"name": "Parent base"},
		{"name": "Parent clipped", "clipped": true},
	]


# RGB 8ビットのヘッダー、レイヤー記録、チャンネル、合成画像を順に書く。
func _write_fixture(path: String, version: int, invalid_clip := false) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.big_endian = true
	file.store_buffer("8BPS".to_ascii_buffer())
	file.store_16(version)
	file.store_buffer(PackedByteArray([0, 0, 0, 0, 0, 0]))
	file.store_16(4)
	file.store_32(CANVAS_SIZE.y)
	file.store_32(CANVAS_SIZE.x)
	file.store_16(8)
	file.store_16(3)
	file.store_32(0)
	file.store_32(0)
	var layer_mask_at := file.get_position()
	_store_size(file, 0, version)
	var layer_info_at := file.get_position()
	_store_size(file, 0, version)
	var records := _records()
	if invalid_clip:
		records[5].clipped = true
	file.store_16(records.size() if version == 1 else -records.size())
	var plane_data: Array[PackedByteArray] = []
	for record in records:
		_write_layer(file, record, version, plane_data)
	for plane in plane_data:
		file.store_buffer(plane)
	if (file.get_position() - layer_info_at) % 2:
		file.store_8(0)
	_finish_size(file, layer_info_at, version)
	file.store_32(0)
	_finish_size(file, layer_mask_at, version)
	file.store_16(0)
	for value in [205, 4, 245, 255]:
		var plane := PackedByteArray()
		plane.resize(CANVAS_SIZE.x * CANVAS_SIZE.y)
		plane.fill(value)
		file.store_buffer(plane)
	var problem := file.get_error()
	file.close()
	return problem == OK


# グループ境界は画素を持たず、追加情報のlsctに種類が入る。
func _write_layer(file: FileAccess, record: Dictionary, version: int, plane_data: Array[PackedByteArray]) -> void:
	var section: int = record.get("section", 0)
	var masked: bool = record.get("mask", false)
	var rect := LAYER_RECT if section == 0 else Rect2i()
	_store_rect(file, rect)
	file.store_16((5 if masked else 4) if section == 0 else 0)
	if section == 0:
		for channel in [-1, 0, 1, 2]:
			var plane := PackedByteArray()
			for pixel in range(rect.size.x * rect.size.y):
				plane.append(PIXELS[pixel * 4 + (3 if channel == -1 else channel)])
			var encoded := _encode_plane(plane, rect.size, int(record.get("compression", 0)), version)
			file.store_16(channel)
			_store_size(file, encoded.size(), version)
			plane_data.append(encoded)
		if masked:
			file.store_16(-2)
			_store_size(file, 6, version)
			plane_data.append(PackedByteArray([0, 0, 255, 255, 255, 255]))
	file.store_buffer("8BIM".to_ascii_buffer())
	file.store_buffer(String(record.get("blend", "norm")).to_ascii_buffer())
	file.store_8(int(record.get("opacity", 255)))
	file.store_8(int(bool(record.get("clipped", false))))
	file.store_8(2 if record.get("hidden", false) else 0)
	file.store_8(0)
	var extra_at := file.get_position()
	file.store_32(0)
	if masked:
		file.store_32(20)
		_store_rect(file, Rect2i(Vector2i.ZERO, Vector2i(2, 2)))
		file.store_32(0)
	else:
		file.store_32(0)
	file.store_32(0)
	var name_at := file.get_position()
	var label := String(record.name).to_ascii_buffer()
	file.store_8(label.size())
	file.store_buffer(label)
	while (file.get_position() - name_at) % 4:
		file.store_8(0)
	if record.has("unicode"):
		file.store_buffer("8BIMzzzz".to_ascii_buffer())
		file.store_32(3)
		file.store_buffer(PackedByteArray([1, 35, 69]))
		if version == 2:
			file.store_buffer("8BIMcinf".to_ascii_buffer())
			file.store_64(20)
			file.store_32(16)
			file.store_32(0)
			file.store_32(0)
			file.store_buffer("null".to_ascii_buffer())
			file.store_32(0)
		var unicode := String(record.unicode)
		file.store_buffer("8BIMluni".to_ascii_buffer())
		file.store_32(4 + unicode.length() * 2)
		file.store_32(unicode.length())
		for character in unicode.length():
			file.store_16(unicode.unicode_at(character))
	if section != 0:
		file.store_buffer("8BIMlsct".to_ascii_buffer())
		file.store_32(4)
		file.store_32(section)
	_finish_size(file, extra_at, 1)


# PackBitsは1行目をリテラル、2行目を反復にし、ZIP予測は行頭で差分をリセットする。
func _encode_plane(samples: PackedByteArray, size: Vector2i, compression: int, version: int) -> PackedByteArray:
	var result := PackedByteArray([0, compression])
	match compression:
		0:
			result.append_array(samples)
		1:
			for row_length in [5, 2]:
				if version == 2:
					result.append_array(PackedByteArray([0, 0]))
				result.append_array(PackedByteArray([0, row_length]))
			result.append(size.x - 1)
			result.append_array(samples.slice(0, size.x))
			result.append(257 - size.x)
			result.append(samples[size.x])
		2:
			result.append_array(samples.compress(FileAccess.COMPRESSION_DEFLATE))
		3:
			var differences := samples.duplicate()
			for y in range(size.y):
				for x in range(1, size.x):
					var index := y * size.x + x
					differences[index] = (int(samples[index]) - int(samples[index - 1])) & 255
			result.append_array(differences.compress(FileAccess.COMPRESSION_DEFLATE))
	return result


# PSDの画素矩形は上、左、下、右の順で記録される。
func _store_rect(file: FileAccess, rect: Rect2i) -> void:
	for coordinate in [rect.position.y, rect.position.x, rect.end.y, rect.end.x]:
		file.store_32(coordinate)


# PSBのレイヤーチャンネルと主要な区画では長さが8バイトになる。
func _store_size(file: FileAccess, value: int, version: int) -> void:
	if version == 2:
		file.store_64(value)
	else:
		file.store_32(value)


# 実際に書いた区画の長さを、先頭で確保していた欄へ戻して入れる。
func _finish_size(file: FileAccess, offset: int, version: int) -> void:
	var end := file.get_position()
	file.seek(offset)
	_store_size(file, end - offset - (8 if version == 2 else 4), version)
	file.seek(end)


# 失敗した比較だけを表示する。
func _check(ok: bool, caption: String) -> bool:
	if ok:
		_ok += 1
	else:
		_failed += 1
		push_error(caption)
	return ok
