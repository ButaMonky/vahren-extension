# ISSUE-2349: 生成したRIFFだけで表示範囲の極値と、実際に読んだ量を照合する。
# 音源の再生、既存の作品、タイムライン、外部ツールには依存しない。
extends SceneTree

const READER := "res://scripts/strategy/cutscene_visible_wav_waveform.gd"

var _reader: RefCounted
var _files: Array[String] = []
var _folder := ""
var _ok := 0
var _ng := 0


# SceneTreeが初期化されたあとに合成条件を始める。
func _initialize() -> void:
	call_deferred("_run")


# 判定理由を省かず、失敗時は最後に終了コードで伝える。
func _expect(condition: bool, description: String) -> void:
	if condition:
		_ok += 1
	else:
		_ng += 1
		print("FAIL: ", description)


# 起動ガードを確認し、対応部品があるときだけ一時試料を使う。
func _run() -> void:
	var private_root := OS.get_environment("DOT_WAV_2349_APPDATA")
	if not private_root.is_empty():
		var normalized := private_root.replace("\\", "/").trim_suffix("/") + "/"
		var guarded: bool = (
			OS.get_name() == "Windows"
			and int(Engine.get_version_info().get("hex", 0)) == 0x040702
			and DisplayServer.get_name() == "headless"
			and AudioServer.get_driver_name() == "Dummy"
			and OS.get_user_data_dir().replace("\\", "/").begins_with(normalized)
		)
		_expect(guarded, "isolation: Windows Godot 4.7.2, headless Dummy, dedicated user data")
		if not guarded:
			_finish()
			return
		print("ENV Windows 4.7.2 headless audio=Dummy isolated_userdata=true")
	_expect(ResourceLoader.exists(READER), "visible WAV reader is installed")
	if not ResourceLoader.exists(READER):
		_finish()
		return
	var program: GDScript = load(READER) as GDScript
	_expect(program != null and program.can_instantiate(), "visible WAV reader can instantiate")
	if program == null or not program.can_instantiate():
		_finish()
		return
	_reader = program.new() as RefCounted
	_folder = "user://wav2349_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var absolute_folder := ProjectSettings.globalize_path(_folder)
	if DirAccess.dir_exists_absolute(absolute_folder):
		_expect(false, "fixture directory already exists")
		_finish()
		return
	if DirAccess.make_dir_recursive_absolute(absolute_folder) != OK:
		_expect(false, "cannot create new fixture directory")
		_finish()
		return
	_test_mono()
	_test_stereo()
	_test_long()
	_test_invalid()
	_finish()


# 自分で生成したファイル名だけを消す。
func _finish() -> void:
	for file_path: String in _files:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file_path))
	if not _files.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_folder))
	print("WAV2349_RESULT ", _ok, " pass ", _ng, " fail")
	quit(0 if _ng == 0 else 1)


# 合成PCMの基本書式だけを組み立てる。
func _format(chan: int, fmt_tag: int = 1, bits: int = 16) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(16)
	data.encode_u16(0, fmt_tag)
	data.encode_u16(2, chan)
	data.encode_u32(4, 44100)
	var alignment: int = chan * (bits >> 3)
	data.encode_u32(8, 44100 * alignment)
	data.encode_u16(12, alignment)
	data.encode_u16(14, bits)
	return data


# 明示した符号付き標本を試料用のリトルエンディアンバイトへ変える。
func _pcm(values: PackedInt32Array) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(values.size() * 2)
	for i: int in range(values.size()):
		data.encode_s16(i * 2, values[i])
	return data


# 奇数長のチャンクにパディングを付けてRIFFの結合を試せるようにする。
func _chunk(tag: String, payload: PackedByteArray) -> PackedByteArray:
	var data := tag.to_ascii_buffer()
	data.resize(8)
	data.encode_u32(4, payload.size())
	data.append_array(payload)
	if (payload.size() & 1) != 0:
		data.append(0)
	return data


# RIFFの宣言長を元データに合わせる。
func _riff(chunks: PackedByteArray) -> PackedByteArray:
	var data := "RIFF".to_ascii_buffer()
	data.resize(8)
	data.encode_u32(4, chunks.size() + 4)
	data.append_array("WAVE".to_ascii_buffer())
	data.append_array(chunks)
	return data


# 試料の保存先は新規user://ディレクトリに限る。
func _write(label: String, data: PackedByteArray) -> String:
	var path := _folder.path_join(label + ".wav")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_expect(false, "write fixture " + label)
		return ""
	file.store_buffer(data)
	file.close()
	_files.append(path)
	return path


# 空・短い範囲・正負片側だけの列・同じ区間の1列集約を確認する。
func _test_mono() -> void:
	var chunks := _chunk("fmt ", _format(1))
	chunks.append_array(_chunk("data", _pcm(PackedInt32Array([200, 1000, -5, -400, 32767, -32768, 0]))))
	var path := _write("mono", _riff(chunks))
	var result: Variant = _reader.call("read_peaks", path, -5, 7, 3)
	_expect(result.error == OK, "mono accepted")
	_expect(result.channels == 1 and result.sample_rate == 44100 and result.frame_count == 7, "mono metadata")
	_expect(result.first_frame == 0 and result.end_frame == 7, "negative start clamps")
	_expect(result.minima == PackedInt32Array([200, -400, -32768]), "lowest exact signed values")
	_expect(result.maxima == PackedInt32Array([1000, -5, 32767]), "negative-only maximum stays negative")
	_expect(result.header_bytes_read == 44 and result.pcm_bytes_read == 14, "canonical header and payload counters")
	var begin: Variant = _reader.call("read_peaks", path, 0, 2, 1)
	_expect(begin.minima == PackedInt32Array([200]) and begin.maxima == PackedInt32Array([1000]), "first two frames one peak")
	var edge: Variant = _reader.call("read_peaks", path, 5, 999, 100)
	_expect(edge.error == OK and edge.end_frame == 7 and edge.pcm_bytes_read == 4, "EOF clamped")
	_expect(edge.minima == PackedInt32Array([-32768, 0]) and edge.maxima == edge.minima, "no extra columns at EOF")
	for extents: Vector2i in [Vector2i(2, 2), Vector2i(4, 2), Vector2i(100, 200), Vector2i(-5, -1)]:
		var empty: Variant = _reader.call("read_peaks", path, extents.x, extents.y, 4)
		_expect(empty.error == OK and empty.minima.is_empty() and empty.maxima.is_empty() and empty.pcm_bytes_read == 0,
			"empty range %s never reads PCM" % extents)
	for width: int in [-1, 0, 2049]:
		var refused: Variant = _reader.call("read_peaks", path, 0, 7, width)
		_expect(refused.error == ERR_INVALID_PARAMETER and refused.minima.is_empty() and refused.pcm_bytes_read == 0,
			"width limit %d" % width)


# 左右の大きな振幅を平均で消さず、前後の奇数チャンクを飛ばせることを確認する。
func _test_stereo() -> void:
	var padded_fmt := _format(2)
	padded_fmt.append_array(PackedByteArray([0, 0]))
	var chunks := _chunk("JUNK", PackedByteArray([1, 2, 3]))
	chunks.append_array(_chunk("fmt ", padded_fmt))
	chunks.append_array(_chunk("data", _pcm(PackedInt32Array([27, 11, -31000, 31001, -4, -3, 9, 400]))))
	chunks.append_array(_chunk("LIST", PackedByteArray([1, 2, 3, 4, 5])))
	var path := _write("stereo", _riff(chunks))
	var result: Variant = _reader.call("read_peaks", path, 1, 4, 2)
	_expect(result.error == OK and result.channels == 2 and result.frame_count == 4, "stereo fmt18 with odd ancillary chunks")
	_expect(result.minima == PackedInt32Array([-31000, -4]) and result.maxima == PackedInt32Array([31001, 400]),
		"both channels participate, no mixing")
	_expect(result.header_bytes_read == 62 and result.pcm_bytes_read == 12 and result.largest_pcm_read == 12,
		"skip bytes, padded ancillary data, and outside window are excluded")
	var block := PackedByteArray()
	block.resize(4097 * 4)
	block.encode_s16(4096 * 4, -32768)
	block.encode_s16(4096 * 4 + 2, 32767)
	var block_path := _write("stereo_blocks", _riff(_chunk("fmt ", _format(2)) + _chunk("data", block)))
	var stereo_block: Variant = _reader.call("read_peaks", block_path, 0, 4097, 1)
	_expect(stereo_block.error == OK and stereo_block.pcm_bytes_read == 16388 and stereo_block.largest_pcm_read == 16384,
		"stereo reads no more than 16384 bytes per block")
	_expect(stereo_block.minima == PackedInt32Array([-32768]) and stereo_block.maxima == PackedInt32Array([32767]),
		"both final-block extremes are retained")
	var zero_path := _write("zero_valid", _riff(_chunk("fmt ", _format(1)) + _chunk("data", PackedByteArray())))
	var valid_empty: Variant = _reader.call("read_peaks", zero_path, 0, 9, 1)
	_expect(valid_empty.error == OK and valid_empty.frame_count == 0 and valid_empty.minima.is_empty()
		and valid_empty.pcm_bytes_read == 0, "valid empty WAV has empty waveform")


# 対照だけ全PCMを読み、候補とは独立に列ごとの極値を求める。
func _reference(file_path: String, frames: int, first: int, last: int, columns: int) -> Array[PackedInt32Array]:
	var file := FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		return []
	file.seek(44)
	var data := file.get_buffer(frames * 2)
	file.close()
	_expect(data.size() == frames * 2, "independent reference did read all PCM")
	var low := PackedInt32Array()
	var high := PackedInt32Array()
	for i: int in range(columns):
		var first_in_col := first + floori(float(i * (last - first)) / float(columns))
		var last_in_col := first + floori(float((i + 1) * (last - first)) / float(columns))
		var col_min := 32767
		var col_max := -32768
		for f: int in range(first_in_col, last_in_col):
			var value := data.decode_s16(f * 2)
			col_min = mini(col_min, value)
			col_max = maxi(col_max, value)
		low.append(col_min)
		high.append(col_max)
	return [low, high]


# 長い未表示音源と複数の読取ブロックを含む窓で効果・保存不変を確かめる。
func _test_long() -> void:
	const TOTAL := 1048576
	const FIRST := 521000
	const LAST := 530000
	var data := PackedByteArray()
	data.resize(TOTAL * 2)
	for frame: int in range(FIRST - 1, LAST + 1):
		data.encode_s16(frame * 2, (frame * 7919) % 64001 - 32000)
	data.encode_s16((FIRST - 1) * 2, -32768)
	data.encode_s16(LAST * 2, 32767)
	var chunks := _chunk("fmt ", _format(1))
	chunks.append_array(_chunk("data", data))
	var path := _write("long", _riff(chunks))
	var sha_before := FileAccess.get_sha256(path)
	var result: Variant = _reader.call("read_peaks", path, FIRST, LAST, 137)
	var reference := _reference(path, TOTAL, FIRST, LAST, 137)
	_expect(result.error == OK and result.frame_count == TOTAL and result.minima.size() == 137, "mid-file range accepted")
	_expect(reference.size() == 2 and result.minima == reference[0] and result.maxima == reference[1],
		"all peaks equal independent full-read reference")
	_expect(not result.minima.has(-32768) and not result.maxima.has(32767), "one-before and one-after sentinels excluded")
	_expect(result.header_bytes_read == 44 and result.pcm_bytes_read == 18000 and result.largest_pcm_read == 8192,
		"actual 18000 PCM bytes, never more than 4096 mono frames in one read")
	var at_limit: Variant = _reader.call("read_peaks", path, 0, 262144, 2048)
	_expect(at_limit.error == OK and at_limit.minima.size() == 2048 and at_limit.maxima.size() == 2048
		and at_limit.pcm_bytes_read == 524288 and at_limit.largest_pcm_read == 8192, "upper limits themselves are valid")
	var excess: Variant = _reader.call("read_peaks", path, 0, 262145, 1)
	_expect(excess.error == ERR_INVALID_PARAMETER and excess.minima.is_empty() and excess.pcm_bytes_read == 0,
		"one frame above limit is refused before PCM")
	_expect(not sha_before.is_empty() and sha_before == FileAccess.get_sha256(path), "input file byte hash unchanged")
	print("IO midrange_pcm=18000 reference_pcm=2097152 peak_columns=137 max_single_buffer=8192")


# 失敗が途中の波形を結果として返さないことを確認する。
func _refuse(label: String, data: PackedByteArray, expected_error: Error) -> void:
	var result: Variant = _reader.call("read_peaks", _write(label, data), 0, 8, 2)
	_expect(result.error == expected_error and result.minima.is_empty() and result.maxima.is_empty()
		and result.pcm_bytes_read == 0, label + ": safe refusal")


# 不完全なRIFF、メタデータ、未対応形式、走査上限を独立に壊す。
func _test_invalid() -> void:
	var valid_fmt := _chunk("fmt ", _format(1))
	var valid_data := _chunk("data", _pcm(PackedInt32Array([1, -1, 4])))
	_refuse("short", "RIFF".to_ascii_buffer(), ERR_FILE_CORRUPT)
	var truncated := _riff(valid_fmt + valid_data)
	truncated.resize(truncated.size() - 1)
	_refuse("truncated", truncated, ERR_FILE_CORRUPT)
	var overlong := _riff(valid_fmt + valid_data)
	overlong.encode_u32(40, 4096)
	_refuse("bad_data_length", overlong, ERR_FILE_CORRUPT)
	_refuse("short_fmt", _riff(_chunk("fmt ", PackedByteArray([1, 0])) + valid_data), ERR_FILE_CORRUPT)
	_refuse("no_data", _riff(valid_fmt), ERR_FILE_CORRUPT)
	_refuse("wrong_order", _riff(valid_data + valid_fmt), ERR_FILE_CORRUPT)
	_refuse("duplicate_data", _riff(valid_fmt + valid_data + valid_data), ERR_FILE_CORRUPT)
	_refuse("duplicate_fmt", _riff(valid_fmt + valid_fmt + valid_data), ERR_FILE_CORRUPT)
	_refuse("partial_frame", _riff(valid_fmt + _chunk("data", PackedByteArray([1, 0, 3]))), ERR_FILE_CORRUPT)
	var invalid_fmt := _format(1)
	invalid_fmt.encode_u32(8, 3)
	_refuse("inconsistent_rate", _riff(_chunk("fmt ", invalid_fmt) + valid_data), ERR_FILE_CORRUPT)
	var wrong_magic := _riff(valid_fmt + valid_data)
	wrong_magic[0] = 82
	wrong_magic[1] = 70
	_refuse("non_riff", wrong_magic, ERR_FILE_UNRECOGNIZED)
	_refuse("float", _riff(_chunk("fmt ", _format(1, 3, 32)) + valid_data), ERR_FILE_UNRECOGNIZED)
	_refuse("third_channel", _riff(_chunk("fmt ", _format(3)) + valid_data), ERR_FILE_UNRECOGNIZED)
	_refuse("eight_bit", _riff(_chunk("fmt ", _format(1, 1, 8)) + valid_data), ERR_FILE_UNRECOGNIZED)
	var excessive := valid_fmt.duplicate()
	for i: int in range(127):
		excessive.append_array(_chunk("JUNK", PackedByteArray()))
	_refuse("too_many_chunks", _riff(excessive + valid_data), ERR_FILE_CORRUPT)
	var missing: Variant = _reader.call("read_peaks", _folder.path_join("missing.wav"), 0, 1, 1)
	_expect(missing.error != OK and missing.minima.is_empty() and missing.pcm_bytes_read == 0, "missing file safe refusal")
