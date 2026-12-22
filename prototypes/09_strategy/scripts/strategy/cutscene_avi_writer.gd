# 「AVIファイル出力」用の小さな AVI 書き出し（#1563）。映像だけの Motion JPEG（各コマが JPEG）にする。
# 音は入れない。コマを1枚ずつファイルへ書き足し、最後に大きさと索引（idx1）を書き込む。
# AVI の形：RIFF 'AVI ' ＝ LIST 'hdrl'（avih・LIST 'strl'（strh・strf））＋ LIST 'movi'（'00dc' のコマ）＋ idx1。
extends RefCounted

# AVI（RIFF）の大きさの欄は 32 bit なので、4GB 少し手前で書き足しを断る。
const LIMIT := 4_000_000_000
var _file: FileAccess
var _failed := false
var _width := 0
var _height := 0
var _frames := 0
var _largest := 0
var _index := PackedByteArray()
var _movi_start := 0
# avih と strh の中で、最後に書き直す欄の位置。
var _avih_frames_at := 0
var _avih_buffer_at := 0
var _strh_length_at := 0
var _strh_buffer_at := 0
var _riff_size_at := 0
var _movi_size_at := 0


# 書き出しを始める。rate は1秒のコマ数（29.97 のような端数も可）。失敗なら false。
func open(path: String, width: int, height: int, rate: float) -> bool:
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		return false
	_width = width
	_height = height
	var scale := 1000
	var rate_n := maxi(1, roundi(rate * scale))
	_file.store_buffer("RIFF".to_ascii_buffer())
	_riff_size_at = _file.get_position()
	_file.store_32(0)
	_file.store_buffer("AVI ".to_ascii_buffer())
	# hdrl の中身の大きさは決まっている：avih（8+56）＋ LIST strl（12 + strh 8+56 + strf 8+40）。
	_list("hdrl", 4 + 64 + 12 + 64 + 48)
	_chunk_head("avih", 56)
	_file.store_32(roundi(1000000.0 * scale / rate_n))  # 1コマのマイクロ秒
	_file.store_32(0)  # 最大の転送量（使わない）
	_file.store_32(0)
	_file.store_32(0x10)  # 索引あり
	_avih_frames_at = _file.get_position()
	_file.store_32(0)  # コマ数（最後に書く）
	_file.store_32(0)
	_file.store_32(1)  # 流れ（映像だけ）
	_avih_buffer_at = _file.get_position()
	_file.store_32(0)  # 一番大きいコマ（最後に書く）
	_file.store_32(width)
	_file.store_32(height)
	for i in 4:
		_file.store_32(0)
	_list("strl", 4 + 64 + 48)
	_chunk_head("strh", 56)
	_file.store_buffer("vidsMJPG".to_ascii_buffer())
	_file.store_32(0)  # 旗
	_file.store_16(0)  # 優先度
	_file.store_16(0)  # 言語
	_file.store_32(0)  # 最初のコマ
	_file.store_32(scale)
	_file.store_32(rate_n)
	_file.store_32(0)  # 開始
	_strh_length_at = _file.get_position()
	_file.store_32(0)  # 長さ（最後に書く）
	_strh_buffer_at = _file.get_position()
	_file.store_32(0)
	_file.store_32(0xFFFFFFFF)  # 品質（既定）
	_file.store_32(0)
	_file.store_16(0)
	_file.store_16(0)
	_file.store_16(width)
	_file.store_16(height)
	_chunk_head("strf", 40)
	_file.store_32(40)
	_file.store_32(width)
	_file.store_32(height)
	_file.store_16(1)
	_file.store_16(24)
	_file.store_buffer("MJPG".to_ascii_buffer())
	_file.store_32(width * height * 3)
	for i in 4:
		_file.store_32(0)
	_file.store_buffer("LIST".to_ascii_buffer())
	_movi_size_at = _file.get_position()
	_file.store_32(0)
	_movi_start = _file.get_position()
	_file.store_buffer("movi".to_ascii_buffer())
	return true


# 1コマ（JPEG のバイト列）を書き足す。4GB を超える・書けないときは false（以後は書き足さない）。
func add_jpeg(bytes: PackedByteArray) -> bool:
	if _failed or bytes.is_empty() or _file.get_position() + bytes.size() + _index.size() + 64 > LIMIT:
		_failed = true
		return false
	var offset := _file.get_position() - _movi_start
	_chunk_head("00dc", bytes.size())
	_file.store_buffer(bytes)
	if bytes.size() % 2 == 1:
		_file.store_8(0)
	var entry := StreamPeerBuffer.new()
	entry.put_data("00dc".to_ascii_buffer())
	entry.put_u32(0x10)  # 毎コマが要（キーフレーム）
	entry.put_u32(offset)
	entry.put_u32(bytes.size())
	_index.append_array(entry.data_array)
	_frames += 1
	_largest = maxi(_largest, bytes.size())
	if _file.get_error() != OK:
		_failed = true
	return not _failed


# 画像を JPEG にして書き足す。quality は 0〜1。
func add_image(image: Image, quality: float) -> bool:
	if image == null or image.is_empty():
		_failed = true
		return false
	var picture := image
	if picture.get_width() != _width or picture.get_height() != _height:
		picture = image.duplicate()
		picture.resize(_width, _height)
	return add_jpeg(picture.save_jpg_to_buffer(quality))


# 索引と大きさを書いて閉じる。書いたコマ数を返す（途中で失敗していたら 0）。
func close() -> int:
	if _file == null:
		return 0
	var movi_end := _file.get_position()
	_file.store_buffer("idx1".to_ascii_buffer())
	_file.store_32(_index.size())
	_file.store_buffer(_index)
	var end := _file.get_position()
	_put(_riff_size_at, end - 8)
	_put(_movi_size_at, movi_end - _movi_start)
	_put(_avih_frames_at, _frames)
	_put(_avih_buffer_at, _largest + 8)
	_put(_strh_length_at, _frames)
	_put(_strh_buffer_at, _largest + 8)
	_failed = _failed or _file.get_error() != OK
	_file.close()
	_file = null
	return 0 if _failed else _frames


func _put(at: int, value: int) -> void:
	_file.seek(at)
	_file.store_32(value)


func _chunk_head(id: String, size: int) -> void:
	_file.store_buffer(id.to_ascii_buffer())
	_file.store_32(size)


func _list(id: String, size: int) -> void:
	_file.store_buffer("LIST".to_ascii_buffer())
	_file.store_32(size)
	_file.store_buffer(id.to_ascii_buffer())
