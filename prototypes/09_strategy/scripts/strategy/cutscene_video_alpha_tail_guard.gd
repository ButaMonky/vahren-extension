# 停止αの確認済みPTS列だけを照合する。実開口を証明する供給者はこの部品では作らない。
# 画素を保存せず、Readerが既に持つ二枠の制限を変更しない。
extends RefCounted

const LIMIT := 120 # 既存Queueの探索最大枚数を超えない。
const MAX_TIME_US := 1000000000000000
const MAX_I64 := 0x7fffffffffffffff
const US_PER_SECOND := 1000000

var _expected := PackedInt64Array()
var _size := Vector2i.ZERO
var _num := 0
var _den := 0
var _next := 0
var _last := -1
var _decoder_generation := 0
var _end := -1
var _cut := false

# 元PTSを整数マイクロ秒との厳密比較用に切り上げる。大きな絶対PTSとの積を先に作らない。
@warning_ignore("integer_division")
static func _ceil_us(value: int, num: int, den: int) -> int:
	if value < 0 or num < 1 or num > 1000000000 or den < 1 or den > 1000000000:
		return -1
	var whole := value / den
	var part := (value % den) * num
	var seconds := part / den
	if whole > (MAX_I64 / US_PER_SECOND - seconds) / num:
		return -1
	var base := (whole * num + seconds) * US_PER_SECOND
	var fractional := (part % den) * US_PER_SECOND
	var extra := fractional / den + int(fractional % den != 0)
	if base > MAX_TIME_US - extra:
		return -1
	return base + extra

# 既に専用供給者が照合した有限の原時刻列を固定する。ファイル長や宣言durationからは生成しない。
func pin(record: Dictionary, task: Dictionary) -> bool:
	if not _expected.is_empty() or not record.get("size") is Vector2i or not record.get("container_us") is int \
			or not record.get("video_us") is int or not record.get("preroll_us") is int \
			or not record.get("decoder_generation") is int or int(record.decoder_generation) <= 0 \
			or record.size != task.size or record.container_us != task.container_start \
			or record.get("video_us") != task.video_start or record.get("preroll_us") != task.preroll \
			or not record.get("pts") is PackedInt64Array \
			or not record.get("time_base_num") is int or not record.get("time_base_den") is int \
			or not record.get("source_end_pts") is int or not record.get("clip_end_us") is int:
		return false
	var proposed: PackedInt64Array = record.pts
	if proposed.is_empty() or proposed.size() > LIMIT:
		return false
	var fixed := proposed.duplicate()
	var previous := -1
	var n: int = record.time_base_num
	var d: int = record.time_base_den
	for current: int in fixed:
		if current <= previous or _ceil_us(current, n, d) < 0:
			return false
		previous = current
	var source_end := _ceil_us(int(record.source_end_pts), n, d)
	var clip_end: int = record.clip_end_us
	if int(record.source_end_pts) <= previous or source_end < 0 or clip_end <= 0 or clip_end > MAX_TIME_US:
		return false
	var end := mini(clip_end, source_end)
	var target: int = task.video_start + task.target
	if target >= end:
		return false
	_expected = fixed
	_size = task.size
	_num = n
	_den = d
	_end = end
	_decoder_generation = int(record.decoder_generation)
	return true

# 到着した完成行は同じ有理基準と次の元PTSだけを認める。欠落後のP/Sで絵を出さない。
func observe(frame: Dictionary) -> bool:
	if _cut or _next >= _expected.size() or not frame.get("pts") is int \
			or not frame.get("time_base_num") is int or not frame.get("time_base_den") is int \
			or int(frame.time_base_num) != _num or int(frame.time_base_den) != _den \
			or int(frame.pts) != _expected[_next] or frame.get("size") != _size \
			or not frame.get("generation") is int or int(frame.generation) != _decoder_generation \
			or frame.get("format") != &"yuva420p" or not frame.get("pixels") is PackedByteArray \
			or frame.pixels.size() != ((_size.x * _size.y * 5) >> 1):
		_cut = true
		return false
	_last = int(frame.pts)
	_next += 1
	return true

# 正常な輸送終了と独立に、列の完走・最後の選択画素・排他終端を照合する。
func terminal_end(frame: Dictionary, target_us: int) -> int:
	if _cut or _expected.is_empty() or _next != _expected.size() or frame.is_empty() \
			or frame.get("pts") != _last or target_us < _ceil_us(_last, _num, _den) or target_us >= _end:
		return -1
	return _end
