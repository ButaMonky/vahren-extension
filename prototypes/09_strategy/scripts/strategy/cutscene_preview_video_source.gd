# 編集用の透過動画候補と先読みへの貸出をつなぐ独立部品。
# 外部調査・編集画面・音声・作品の保存には接続しない。
extends RefCounted

const Queue := preload("cutscene_video_preview_queue.gd")
const Reader := preload("cutscene_video_frame_reader.gd")
const MAX_JSON_BYTES := 65536
const MAX_PROOF_FRAMES := 8
const MAX_TIME_PART := 1000000000
const MAX_SAFE_JSON_INT := 9007199254740991
const US := 1000000
const NOTICES := [&"eof", &"error", &"open_rejected", &"seek_budget", &"no_frame_before_target", &"stopped", &"retained_unavailable"]

var _queue: RefCounted = Queue.new()
var _active := false
var _closing := false
var _unsafe_exit := false
var _polling := false
var _source_epoch := 0
var _intent := 0
var _request := 0
var _descriptor: Dictionary = {}
var _notice := ""
var _accept_frames := false
var _still_limit := -1

# 調査外の欠損と、正しい 0 を区別する。
static func _natural(value: Variant, maximum: int) -> int:
	if value is int:
		return value if value >= 0 and value <= maximum else -1
	if not value is float or not is_finite(value) or value < 0 or value > maximum or floorf(value) != value:
		return -1
	return int(value)

# 未確定の文字や桁数の多すぎる値を整数として読まない。
static func _decimal(text: String, digits: int) -> int:
	if text.is_empty() or text.length() > digits:
		return -1
	for index in text.length():
		var code := text.unicode_at(index)
		if code < 48 or code > 57:
			return -1
	return int(text)

# FFprobeの十進秒を丸めずマイクロ秒で扱う。
static func _seconds_us(value: Variant) -> int:
	if not value is String:
		return -1
	var parts: PackedStringArray = value.split(".")
	if parts.size() > 2:
		return -1
	var whole := _decimal(parts[0], 10)
	if whole < 0 or whole > Reader.MAX_ALPHA_TIME_USEC / float(US):
		return -1
	var fraction := 0
	if parts.size() == 2:
		if _decimal(parts[1], 6) < 0:
			return -1
		fraction = int(parts[1].rpad(6, "0"))
	var result := whole * US + fraction
	return result if result <= Reader.MAX_ALPHA_TIME_USEC else -1

# 有理時刻を安全な商と余りで計算する。始点は厳密値のみ、表示上限は切り上げる。
@warning_ignore("integer_division")
static func _rational_us(pts: int, numerator: int, denominator: int, exact: bool) -> int:
	if pts < 0 or numerator < 1 or denominator < 1 or numerator > MAX_TIME_PART or denominator > MAX_TIME_PART:
		return -1
	var remainder := (pts % denominator) * numerator
	var high := pts / denominator
	var seconds_limit := Reader.MAX_ALPHA_TIME_USEC / US
	var extra := remainder / denominator
	if extra > seconds_limit or high > (seconds_limit - extra) / numerator:
		return -1
	var fraction := (remainder % denominator) * US
	var needs_rounding := fraction % denominator != 0
	if exact and needs_rounding:
		return -1
	var total := (high * numerator + extra) * US + fraction / denominator + int(needs_rounding)
	return total if total <= Reader.MAX_ALPHA_TIME_USEC else -1

# 制限内に収まる仮候補だけを返す。透過画素はまだ確認しない。
static func inspect_probe(json_text: String, expected_size: int) -> Dictionary:
	if expected_size <= 0 or expected_size > Reader.MAX_SOURCE_BYTES or json_text.length() > MAX_JSON_BYTES \
			or json_text.to_utf8_buffer().size() > MAX_JSON_BYTES:
		return {}
	var raw: Variant = JSON.parse_string(json_text)
	if not raw is Dictionary or not raw.get("format") is Dictionary or not raw.get("streams") is Array \
			or not raw.get("frames") is Array or raw.streams.size() != 1 \
			or not raw.streams[0] is Dictionary or raw.frames.is_empty() or raw.frames.size() > MAX_PROOF_FRAMES:
		return {}
	var stream: Dictionary = raw.streams[0]
	if stream.get("codec_name") != "vp9" or _natural(stream.get("index"), 1024) < 0 \
			or not stream.get("disposition") is Dictionary \
			or _natural(stream.disposition.get("attached_pic"), 1) != 0 or not stream.get("tags") is Dictionary:
		return {}
	var explicit := false
	for key: Variant in stream.tags:
		if String(key).nocasecmp_to("alpha_mode") == 0:
			if stream.tags[key] != "1":
				return {}
			explicit = true
	var width := _natural(stream.get("width"), Reader.MAX_SIZE.x)
	var height := _natural(stream.get("height"), Reader.MAX_SIZE.y)
	if not explicit or width < 2 or height < 2 or (width & 1) != 0 or (height & 1) != 0 \
			or not raw.format.get("size") is String or _decimal(raw.format.size, 10) != expected_size \
			or not stream.get("time_base") is String:
		return {}
	var basis: PackedStringArray = stream.time_base.split("/")
	if basis.size() != 2:
		return {}
	var numerator := _decimal(basis[0], 10)
	var denominator := _decimal(basis[1], 10)
	var first_pts := _natural(stream.get("start_pts"), MAX_SAFE_JSON_INT)
	var container_us := _seconds_us(raw.format.get("start_time"))
	var video_us := _rational_us(first_pts, numerator, denominator, true)
	if container_us < 0 or video_us < container_us or _seconds_us(stream.get("start_time")) != video_us:
		return {}
	var previous := -1
	for reported: Variant in raw.frames:
		if not reported is Dictionary:
			return {}
		var pts := _natural(reported.get("pts"), MAX_SAFE_JSON_INT)
		if pts <= previous or (previous < 0 and pts != first_pts) \
				or (reported.has("best_effort_timestamp") and _natural(reported.best_effort_timestamp, MAX_SAFE_JSON_INT) != pts):
			return {}
		previous = pts
	return {"container_us": container_us, "video_us": video_us, "size": Vector2i(width, height)}

# 調査が完了するより先に現在世代を切り替え、古い画素を失効させる。
func begin_source(epoch: int) -> bool:
	_capture_unconfirmed()
	if _closing or _unsafe_exit or epoch <= _source_epoch:
		return false
	_source_epoch = epoch
	_intent = 0
	_notice = ""
	_still_limit = -1
	_accept_frames = false
	_descriptor = {}
	if _active and _request != 0:
		_queue.request_stop()
	_request = 0
	return true

# 既に宣言した世代と一致する未採用の結果だけを使う。
func adopt(epoch: int, source_path: String, executable: String, evidence: Dictionary) -> bool:
	_capture_unconfirmed()
	if _closing or _unsafe_exit or epoch <= 0 or epoch != _source_epoch or not _descriptor.is_empty():
		return false
	if evidence.get("epoch") != epoch or evidence.get("ok") != true \
			or not evidence.get("json") is String or not evidence.get("before") is Dictionary \
			or evidence.before != evidence.get("after") or not source_path.is_absolute_path() \
			or source_path.get_extension().to_lower() != "webm" or not executable.is_absolute_path() \
			or executable.get_file().to_lower() != "ffmpeg.exe":
		return false
	var input_size := _natural(evidence.before.get("bytes"), Reader.MAX_SOURCE_BYTES)
	if _natural(evidence.before.get("modified"), MAX_SAFE_JSON_INT) < 0:
		return false
	var checked := inspect_probe(evidence.json, input_size)
	if checked.is_empty():
		return false
	checked["path"] = source_path
	checked["executable"] = executable
	_descriptor = checked
	return true

# 帯が決めた時刻と操作番号から、既存の一つの読み取りへ要求を渡す。
func request(epoch: int, intent: int, media_us: int, preroll_us: int, still: bool) -> int:
	_capture_unconfirmed()
	if _closing or _unsafe_exit or epoch != _source_epoch or intent <= _intent or _descriptor.is_empty() \
			or preroll_us < 0 or media_us < preroll_us or media_us > Reader.MAX_ALPHA_TIME_USEC - int(_descriptor.video_us):
		return 0
	if not _active:
		if _queue.start() != OK:
			return 0
		_active = true
	var serial: int = _queue.request_alpha(_descriptor.path, _descriptor.executable, _descriptor.size,
		_descriptor.container_us, _descriptor.video_us, media_us, preroll_us, still)
	if serial > 0:
		_intent = intent
		_request = serial
		_notice = ""
		_still_limit = media_us if still else -1
		_accept_frames = true
	return serial

# 既定のSourceには実素材の同版を供給する所有者がない。通常requestと混ぜない。
func request_retained_still(epoch: int, intent: int, media_us: int, band: int, proof: RefCounted) -> int:
	_capture_unconfirmed()
	if _closing or _unsafe_exit or _polling or epoch != _source_epoch or intent <= _intent or media_us < 0 \
			or band <= 0 or not is_instance_valid(proof) or _descriptor.is_empty() \
			or media_us > Reader.MAX_ALPHA_TIME_USEC - int(_descriptor.video_us) or not _queue.supports_retained_still():
		return 0
	if not _active:
		if _queue.start() != OK:
			return 0
		_active = true
	var serial: int = _queue.request_retained_still(_descriptor.path, _descriptor.size,
		_descriptor.video_us, media_us, epoch, band, proof)
	if serial > 0:
		_intent = intent
		_request = serial
		_notice = ""
		_still_limit = media_us
		_accept_frames = true
	return serial


# 現在の操作までを無効化し、画面を待たせず終了処理へ進める。
func stop(epoch: int, intent: int) -> int:
	if _closing or not _active or epoch != _source_epoch or intent <= _intent:
		return 0
	_capture_unconfirmed()
	if _unsafe_exit:
		return 0
	var serial: int = _queue.request_stop()
	if serial > 0:
		_intent = intent
		_request = serial
		_notice = ""
		_still_limit = -1
		_accept_frames = false
	return serial

# 子の終了未確認だけは、旧要求でも所有者全体の事故として保つ。
func _capture_unconfirmed() -> void:
	if _active and _queue.status().get("failure") == &"stop_unconfirmed":
		_unsafe_exit = true

# 画素や色変換の外部コピーを持たず、今の期限内の候補だけを貸す。
func _valid_row(row: Dictionary, ceiling: int) -> bool:
	if row.get("request_id") != _request or row.get("format") != Reader.ALPHA_FORMAT \
			or row.get("size") != _descriptor.size or not row.get("pixels") is PackedByteArray:
		return false
	var timestamp := _rational_us(_natural(row.get("pts"), 0x7fffffffffffffff),
		_natural(row.get("time_base_num"), MAX_TIME_PART), _natural(row.get("time_base_den"), MAX_TIME_PART), false)
	var dimensions: Vector2i = _descriptor.size
	return timestamp >= int(_descriptor.video_us) and timestamp <= ceiling and row.get("source_us") == timestamp \
		and row.pixels.size() == ((dimensions.x * dimensions.y * 5) >> 1)

# 終端状態は一操作につき同じ内容を繰り返し通知しない。
func _terminal(state: Dictionary) -> Dictionary:
	var phase: StringName = state.get("state", &"")
	var reason: StringName = state.get("failure", &"")
	if _unsafe_exit:
		phase = &"error"
		reason = &"stop_unconfirmed"
	elif state.get("request_id") != _request:
		return {}
	var label := "%s:%s" % [phase, reason]
	if phase not in NOTICES or _notice == label:
		return {}
	_notice = label
	return {"state": phase, "failure": reason, "source_epoch": _source_epoch, "intent": _intent}

# 引き渡しは短い同期処理だけ。画素と貸出票を保存しない。表示は戻り値で採用を確認してから。
func poll(media_us: int, consume := Callable()) -> Dictionary:
	if _closing or not _active or _polling:
		return {}
	_capture_unconfirmed()
	var view: Dictionary = _queue.status()
	if _unsafe_exit:
		return _terminal(view)
	if _request == 0:
		return {}
	if _accept_frames and consume.is_valid() and not _descriptor.is_empty() and media_us >= 0 \
			and media_us <= Reader.MAX_ALPHA_TIME_USEC - int(_descriptor.video_us):
		var relative := media_us if _still_limit < 0 else mini(media_us, _still_limit)
		var ceiling := int(_descriptor.video_us) + relative
		var row: Dictionary = _queue.acquire(ceiling)
		if not row.is_empty():
			var lease_id: int = row.lease_id
			var recorded := [_source_epoch, _intent, _request]
			var result: Dictionary = {}
			var retained := bool(row.get("retained_still", false))
			_polling = true
			if _valid_row(row, ceiling):
				var confirmation := {"state": &"frame", "source_epoch": _source_epoch, "intent": _intent,
					"source_us": row.source_us, "pts": row.pts, "time_base_num": row.time_base_num,
					"time_base_den": row.time_base_den, "source_eof": row.get("source_eof", false)}
				if consume.call(row) == true:
					result = confirmation
			row.clear()
			if retained:
				_capture_unconfirmed()
				var accepted := not result.is_empty() and not _closing and not _unsafe_exit \
					and recorded == [_source_epoch, _intent, _request]
				var confirmed: bool = _queue.finish_retained_still(lease_id, accepted)
				_polling = false
				return result if confirmed else {}
			var returned: bool = _queue.release(lease_id)
			_polling = false
			_capture_unconfirmed()
			if returned and not _closing and not _unsafe_exit and recorded == [_source_epoch, _intent, _request]:
				return result
			return {}
	return _terminal(view)

# 閉じる際も同期の wait を呼ばない。所有者が回収までインスタンスを残す。
func close() -> void:
	if _closing:
		return
	_closing = true
	_descriptor.clear()
	if _active:
		_queue.request_close()

# スレッドの参照回収と、旧子が消えて次の所有者に切り替えられるかは別。
# can_replace が false の間は、別インスタンスの生成による再起動もしない。
func reclaim() -> Dictionary:
	if not _closing or _polling:
		return {"worker_reclaimed": false, "can_replace": false, "state": &"closing" if _closing else &"open"}
	var worker_reclaimed: bool = not _active or _queue.reclaim()
	_capture_unconfirmed()
	if _unsafe_exit:
		return {"worker_reclaimed": worker_reclaimed, "can_replace": false, "state": &"stop_unconfirmed"}
	if not worker_reclaimed:
		return {"worker_reclaimed": false, "can_replace": false, "state": &"closing"}
	if _active and _queue.status().get("state") != &"closed":
		return {"worker_reclaimed": true, "can_replace": false, "state": &"terminal_not_confirmed"}
	return {"worker_reclaimed": true, "can_replace": true, "state": &"closed"}
