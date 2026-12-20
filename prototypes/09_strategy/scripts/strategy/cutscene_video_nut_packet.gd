# 既設FFmpegが出したNUT v3のヘッダーだけを受け取り、画素の境界と提示時刻を調べる。
# 画素本体、キュー、子プロセス、エラー表示はReader側に任せる。
extends RefCounted

const MAGIC := "6e75742f6d756c74696d6564696120636f6e7461696e657200"
const MAIN := "4e4d7a561f5f04ad"
const STREAM := "4e5311405bf2f9db"
const SYNC := "4e4be4adeeca4569"
const INFO := "4e49ab68b596ba78"
const ALPHA_TAG := "59340b08"
const MAX_META := 4096
const MAX_FRAME_HEADER := 192
const MAX_INT := 0x7fffffffffffffff
const FLAG_PTS := 8
const FLAG_STREAM := 16
const FLAG_SIZE := 32
const FLAG_CRC := 64
const FLAG_RESERVED := 128
const FLAG_INDEX := 1024
const FLAG_MATCH := 2048
const FLAG_CODED := 4096
const ALLOWED_FLAGS := 3321
enum Phase {MAGIC_BYTES, TOKEN, START_SUFFIX, META_LENGTH, META_BODY, FRAME, PAYLOAD, FAILED}

class Cursor:
	var bytes: PackedByteArray
	var at := 0
	var incomplete := false
	var invalid := false

	# 短い入力を壊れた整数と区別し、符号付き64bitに収まる分だけを受け取る。
	func _init(input_bytes: PackedByteArray) -> void:
		bytes = input_bytes

	func unsigned() -> int:
		var result := 0
		for i in 9:
			if at >= bytes.size():
				incomplete = true
				return 0
			var b := int(bytes[at])
			at += 1
			result = (result << 7) | (b & 127)
			if b < 128:
				return result
		invalid = true
		return 0

	# NUTの符号付き整数を、加算オーバーフローなしで戻す。
	func signed() -> int:
		var value := unsigned()
		return (value >> 1) + 1 if (value & 1) != 0 else -(value >> 1)

	# 固定サイズの小さなメタデータだけを切り出す。
	func fixed(count: int) -> PackedByteArray:
		if count < 0 or count > bytes.size() - at:
			incomplete = true
			return PackedByteArray()
		var result := bytes.slice(at, at + count)
		at += count
		return result

	func ok() -> bool:
		return not invalid and not incomplete

var _phase := Phase.MAGIC_BYTES
var _part := PackedByteArray()
var _marker := ""
var _expect := Vector2i.ZERO
var _bytes_per_packet := 0
var _body_size := 0
var _max_sync_distance := 32767
var _max_pts_distance := 0
var _frame_code := 0
var _table: Array = []
var _scales: Array[Vector2i] = []
var _main_original := PackedByteArray()
var _stream_original := PackedByteArray()
var _tb_id := -1
var _shift := 0
var _last_decode_pts := -1
var _last_output_pts := -1
var _seen_sync := false
var _packet := {}
var failure: StringName = &""

# Readerの新規セッションで1個だけ作り、期待する実寸を設定する。
func _init(dimensions: Vector2i) -> void:
	_expect = dimensions
	if _expect.x < 2 or _expect.y < 2 or _expect.x > 1920 or _expect.y > 1080 \
			or (_expect.x & 1) != 0 or (_expect.y & 1) != 0:
		_fail(&"dimensions")
		return
	_bytes_per_packet = (_expect.x * _expect.y * 5) >> 1

# 次のヘッダーに必要なバイト数。0なら画素の組み立て中か停止。
func wanted_header_bytes() -> int:
	match _phase:
		Phase.MAGIC_BYTES: return 25 - _part.size()
		Phase.TOKEN, Phase.META_LENGTH, Phase.FRAME: return 1
		Phase.START_SUFFIX: return 7 - _part.size()
		Phase.META_BODY: return _body_size - _part.size()
	return 0

# 非ブロッキングの短い読み取りも受け取る。画素本体をここに渡さない。
func consume_header(bytes: PackedByteArray) -> Error:
	var want := wanted_header_bytes()
	if bytes.is_empty() or bytes.size() > want:
		return _fail(&"header_chunk")
	_part.append_array(bytes)
	match _phase:
		Phase.MAGIC_BYTES:
			if _part.size() == 25:
				if _part.hex_encode() != MAGIC:
					return _fail(&"nut_magic")
				_to(Phase.TOKEN)
		Phase.TOKEN:
			var token: int = _part[0]
			if token == 78:
				_to(Phase.START_SUFFIX)
			else:
				if not _seen_sync or _table.is_empty() or _table[token] == null:
					return _fail(&"frame_code")
				_frame_code = token
				_phase = Phase.FRAME # 最初のframe codeもCRCへ含める。
		Phase.START_SUFFIX:
			if _part.size() == 7:
				_marker = "4e" + _part.hex_encode()
				if _marker not in [MAIN, STREAM, SYNC, INFO]:
					return _fail(&"start_code")
				_to(Phase.META_LENGTH)
		Phase.META_LENGTH:
			var cursor := Cursor.new(_part)
			var length := cursor.unsigned()
			if cursor.invalid:
				return _fail(&"metadata_length")
			if cursor.ok():
				if length < 4 or length > MAX_META:
					return _fail(&"metadata_length")
				_body_size = length
				_to(Phase.META_BODY)
		Phase.META_BODY:
			if _part.size() == _body_size:
				if _crc(_part) != 0:
					return _fail(&"metadata_crc")
				var valid := _metadata(_part.slice(0, _body_size - 4))
				if not valid:
					return _fail(&"metadata")
				_to(Phase.TOKEN)
		Phase.FRAME:
			if _part.size() > MAX_FRAME_HEADER:
				return _fail(&"frame_header_limit")
			return _read_frame_header()
	return OK

# 同じヘッダーに属するPTSと画素サイズ。パケット本体の読み取りはReaderで一度だけ。
func packet_meta() -> Dictionary:
	return _packet.duplicate() if _phase == Phase.PAYLOAD else {}

# 全ての画素が入った場合だけ次のヘッダーへ進める。
func finish_packet(actual_size: int) -> Error:
	if _phase != Phase.PAYLOAD or actual_size != _bytes_per_packet:
		return _fail(&"partial_packet")
	_last_output_pts = int(_packet["pts"])
	_packet.clear()
	_to(Phase.TOKEN)
	return OK

# 最後の画素からきちんと離れたことだけを示す。子のexitはReaderで別に判断。
func at_boundary() -> bool:
	return _phase == Phase.TOKEN and _seen_sync and _last_output_pts >= 0

# 小さいヘッダーの次段に切り替える。
func _to(next: Phase) -> void:
	_part = PackedByteArray()
	_phase = next

# 未知継続をせず、呼出側へ一般化した理由だけを返す。
func _fail(reason: StringName) -> Error:
	failure = reason
	_packet.clear()
	_to(Phase.FAILED)
	return ERR_INVALID_DATA

# CRC付きのメタ情報に限って解読する。反復回数は条件にしない。
func _metadata(body: PackedByteArray) -> bool:
	match _marker:
		MAIN: return _read_main(body)
		STREAM: return _read_stream(body)
		SYNC: return _read_sync(body)
		INFO: return _tb_id >= 0
	return false

# 固定ストリームのtime baseとframe code表。途中で別設定になったものは拒否。
func _read_main(body: PackedByteArray) -> bool:
	if not _main_original.is_empty():
		return _main_original == body
	var cursor := Cursor.new(body)
	if cursor.unsigned() != 3 or cursor.unsigned() != 1:
		return false
	var max_distance := cursor.unsigned()
	var clocks := cursor.unsigned()
	if not cursor.ok() or max_distance <= 0 or max_distance > 65536 or clocks <= 0 or clocks > 4:
		return false
	_max_sync_distance = max_distance
	for i in clocks:
		var num := cursor.unsigned()
		var den := cursor.unsigned()
		if num <= 0 or den <= 0 or num > 1000000000 or den > 1000000000:
			return false
		_scales.push_back(Vector2i(num, den))
	_table.resize(256)
	var pos := 0
	var delta := 0
	var multiplier := 1
	var sid := 0
	var elision := 0
	while pos < 256:
		var flags := cursor.unsigned()
		var fields := cursor.unsigned()
		if not cursor.ok() or fields > 16:
			return false
		if fields > 0: delta = cursor.signed()
		if fields > 1: multiplier = cursor.unsigned()
		if fields > 2: sid = cursor.unsigned()
		var low: int = cursor.unsigned() if fields > 3 else 0
		var reserved: int = cursor.unsigned() if fields > 4 else 0
		var count: int = cursor.unsigned() if fields > 5 else multiplier - low
		if fields > 6: cursor.signed()
		if fields > 7: elision = cursor.unsigned()
		for extra in maxi(fields - 8, 0):
			cursor.unsigned()
		var room := 256 - pos - (1 if pos <= 78 else 0)
		if not cursor.ok() or sid != 0 or count < 1 or count > room or multiplier > 65535 \
				or low > 65535 or reserved > 16 or elision > 127:
			return false
		for offset in count:
			if pos == 78: pos += 1
			_table[pos] = [flags, delta, multiplier, low + offset, reserved, elision]
			pos += 1
	_main_original = body
	return true

# YUVA 4:2:0のraw動画の寸法を実データから照合する。
func _read_stream(body: PackedByteArray) -> bool:
	if not _stream_original.is_empty():
		return _stream_original == body
	var cursor := Cursor.new(body)
	if _scales.is_empty() or cursor.unsigned() != 0 or cursor.unsigned() != 0 \
			or cursor.unsigned() != 4 or cursor.fixed(4).hex_encode() != ALPHA_TAG:
		return false
	var clock := cursor.unsigned()
	var shift := cursor.unsigned()
	var max_pts_distance := cursor.unsigned()
	var delay := cursor.unsigned()
	cursor.unsigned() # ストリームの追加フラグ
	if not cursor.ok() or clock >= _scales.size() or shift >= 16 or delay != 0 or cursor.unsigned() != 0:
		return false
	var width := cursor.unsigned()
	var height := cursor.unsigned()
	cursor.unsigned() # SAR分子
	cursor.unsigned() # SAR分母
	cursor.unsigned() # 色空間
	if not cursor.ok() or width != _expect.x or height != _expect.y:
		return false
	_tb_id = clock
	_shift = shift
	_max_pts_distance = max_pts_distance
	_stream_original = body
	return true

# 同期点。時刻変換に丸めや積のオーバーフローが必要なら、この限定経路では拒否。
@warning_ignore("integer_division")
func _read_sync(body: PackedByteArray) -> bool:
	if _tb_id < 0:
		return false
	var cursor := Cursor.new(body)
	var coded := cursor.unsigned()
	cursor.unsigned() # 後方同期点、前方向の読み取りでは使わない。
	if not cursor.ok():
		return false
	var count := _scales.size()
	var source_tb: Vector2i = _scales[coded % count]
	var stream_tb: Vector2i = _scales[_tb_id]
	var den := source_tb.y * stream_tb.x
	var numer := _multiply(coded / count, source_tb.x * stream_tb.y)
	if numer < 0 or numer % den != 0:
		return false
	_last_decode_pts = numer / den
	if _last_decode_pts > MAX_INT - 65535:
		return false
	_seen_sync = true
	return true

# 可変長のフレームヘッダー。全て揃うまでPTSを確定しない。
func _read_frame_header() -> Error:
	var code: Array = _table[_frame_code]
	var cursor := Cursor.new(_part)
	cursor.at = 1
	var flags: int = code[0]
	if (flags & FLAG_CODED) != 0:
		flags = (flags ^ cursor.unsigned()) & ~FLAG_CODED
	if cursor.incomplete:
		return OK
	if not cursor.ok() or (flags & ~ALLOWED_FLAGS) != 0:
		return _fail(&"frame_flags")
	if (flags & FLAG_STREAM) != 0 and cursor.unsigned() != 0:
		return _fail(&"video_stream_id")
	var ts := -1
	if (flags & FLAG_PTS) != 0:
		var encoded := cursor.unsigned()
		var span := 1 << _shift
		var lower := _last_decode_pts - ((span - 1) >> 1)
		ts = (((encoded - (lower & (span - 1))) & (span - 1)) + lower) if encoded < span else encoded - span
	else:
		var delta: int = code[1]
		if delta > 0 and _last_decode_pts > MAX_INT - delta:
			return _fail(&"pts_range")
		ts = _last_decode_pts + delta
	var extent: int = code[3]
	if (flags & FLAG_SIZE) != 0:
		var hi := cursor.unsigned()
		var sized := _multiply(int(code[2]), hi)
		if sized < 0 or sized > _bytes_per_packet:
			return _fail(&"packet_size")
		extent += sized
	if (flags & FLAG_MATCH) != 0: cursor.signed()
	var elision: int = cursor.unsigned() if (flags & FLAG_INDEX) != 0 else code[5]
	var reserved: int = cursor.unsigned() if (flags & FLAG_RESERVED) != 0 else code[4]
	if cursor.incomplete:
		return OK
	if not cursor.ok() or reserved > 16:
		return _fail(&"frame_fields")
	for i in reserved:
		cursor.unsigned()
	if (flags & FLAG_CRC) != 0:
		cursor.fixed(4)
	if cursor.incomplete:
		return OK
	if not cursor.ok() or cursor.at != _part.size() or extent != _bytes_per_packet \
			or (extent <= 4096 and elision != 0):
		return _fail(&"packet_size")
	if (flags & FLAG_CRC) != 0 and _crc(_part) != 0:
		return _fail(&"frame_crc")
	# 許容するPTSは非負で昇順。分数時刻はmsに丸めず元の整数とtime baseで返す。
	if ts < 0 or ts <= _last_output_pts or ts > MAX_INT - 65535:
		return _fail(&"pts_range")
	var pts_distance := absi(ts - _last_decode_pts)
	if (extent > 2 * _max_sync_distance or pts_distance > _max_pts_distance) and (flags & FLAG_CRC) == 0:
		return _fail(&"missing_frame_crc")
	var clock: Vector2i = _scales[_tb_id]
	_last_decode_pts = ts
	_packet = {"pts": ts, "time_base_num": clock.x, "time_base_den": clock.y, "bytes": extent}
	_to(Phase.PAYLOAD)
	return OK

# 64bit正整数の積。負やオーバーフローなら既定の失敗値。
@warning_ignore("integer_division")
static func _multiply(a: int, b: int) -> int:
	if a < 0 or b < 0 or (b > 0 and a > MAX_INT / b):
		return -1
	return a * b

# NUTのヘッダー検査。画素本体のチェックサムではない。
static func _crc(bytes: PackedByteArray) -> int:
	var remainder := 0
	for byte in bytes:
		remainder ^= int(byte) << 24
		for i in 8:
			remainder = ((remainder << 1) ^ (0x04c11db7 if (remainder & 0x80000000) != 0 else 0)) & 0xffffffff
	return remainder
