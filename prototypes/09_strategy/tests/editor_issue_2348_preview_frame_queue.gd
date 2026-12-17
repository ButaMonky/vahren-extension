extends SceneTree

const READER_PATH := "res://scripts/strategy/cutscene_video_frame_reader.gd"
const QUEUE_PATH := "res://scripts/strategy/cutscene_video_preview_queue.gd"
const SIZE := Vector2i(640, 360)
const ALPHA_SHA := "254907d19a92a0f8f6ec909a43c73100c54963b48eaeaf4986ad08a60ce6bd8b"
const OPAQUE_SHA := "bc1d2cb40ef22ccc45146579c045cfbf81adef19f49809f5c1e9a8734a8772ac"
const TAG_ONLY_SHA := "8ffc1c98fc038e7d0a5d66ec8ccef17d77d01382c7b40108c5f909121ccc7910"
const PTS := [379000, 411000, 502000, 545000, 654000, 730000, 801000, 887000]
const ALPHA_BYTES := 576000
const OPAQUE_BYTES := 345600
const F := 120000
const V0 := 379000

var _errors: Array[String] = []
var _checks := 0
var _queue: RefCounted
var _real_media := false


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, label: String) -> bool:
	if ok:
		_checks += 1
	else:
		_errors.append(label)
	return ok


func _wait(id: int, states: Array[StringName], ready_count := 0) -> Dictionary:
	var deadline := Time.get_ticks_msec() + 7000
	while Time.get_ticks_msec() < deadline:
		var data: Dictionary = _queue.status()
		if data.get("request_id", 0) == id and data.get("state", &"") in states and int(data.ready_frames) >= ready_count:
			return data
		OS.delay_usec(350)
	return {}


func _frame(id: int) -> Dictionary:
	var deadline := Time.get_ticks_msec() + 7000
	while Time.get_ticks_msec() < deadline:
		var row: Dictionary = _queue.acquire()
		if not row.is_empty():
			_expect(row.request_id == id, "最新要求の画素のみ")
			return row
		var data: Dictionary = _queue.status()
		if data.get("request_id", 0) == id and data.get("state", &"") in [
				&"error", &"open_rejected", &"eof", &"no_frame_before_target"]:
			return {}
		OS.delay_usec(350)
	_expect(false, "フレーム待ちの期限")
	return {}


func _release(row: Dictionary) -> void:
	if row.is_empty():
		return
	var lease: int = row.lease_id
	row.clear()
	_expect(_queue.release(lease), "貸出の返却")
	_expect(not _queue.release(lease), "同じ貸出を二度返却しない")


func _alpha_digest(row: Dictionary) -> bool:
	if row.is_empty() or row.format != &"yuva420p" or row.pixels.size() != ALPHA_BYTES:
		return false
	var pos := PTS.find(row.source_us)
	if pos < 0:
		return false
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(row.pixels)
	var expected := [
		"706e74549fdc7c8f859dd953d37099126fac2078cde2ce678fcde4569d758b9c",
		"8b18b92a60e92c87f625402c38513078dcda42222f34c0a6667e4439a8800755",
		"a6442e5f8b39e0b2e20eb063e53df69215ee2736c684c5831c754f36ce48fb8b",
		"12d9b46dd9bee35eaefb952168469d52a7697edf41493fc18d78eb48e0d12a93",
		"3bc1b99ceaf0deba66fd473937d1ac12f0913228c1fab43908280bacb926d18c",
		"7a7a74335bbdccf23b50f71bbebffc63871da48bc74b88f2b35800e74490003f",
		"9452b98538cb1b8cbf5c45d066b81a11a02e2c2ad85ad95d25d0966ef221718a",
		"a657d5215989fb54f7c664838fe4a0cfc937e92a7ec1fdbc10590d32ec59faab"]
	return hash.finish().hex_encode() == expected[pos]


func _win_inputs() -> Dictionary:
	if OS.get_name() != "Windows":
		return {}
	var env := ["VAHREN_2348_ALPHA", "VAHREN_2348_MP4", "VAHREN_2348_FAKE_ALPHA", "VAHREN_2348_FFMPEG"]
	var values := []
	for name: String in env:
		values.append(OS.get_environment(name))
	if values.has(""):
		return {}
	var meta := {"alpha": values[0], "opaque": values[1], "fake_alpha": values[2], "ffmpeg": values[3]}
	if FileAccess.get_sha256(meta.alpha) != ALPHA_SHA or FileAccess.get_sha256(meta.opaque) != OPAQUE_SHA \
			or FileAccess.get_sha256(meta.fake_alpha) != TAG_ONLY_SHA:
		return {}
	return meta


func _alpha_cases(meta: Dictionary) -> void:
	var id: int = _queue.request_alpha(meta.alpha, meta.ffmpeg, SIZE, F, V0, 0, 0)
	var full := _wait(id, [&"reading", &"draining"], 2)
	_expect(not full.is_empty() and full.pixel_bytes == 2 * ALPHA_BYTES, "二枠とも同じ ready に到達")
	var old := _frame(id)
	var generation: int = old.get("generation", -1)
	_expect(_alpha_digest(old) and old.get("source_us", -1) == PTS[0], "初回の絶対PTSと元画素")
	_expect(_queue.acquire().is_empty(), "未返却中に二重引き渡しをしない")
	var reverse: int = _queue.request_alpha(meta.alpha, meta.ffmpeg, SIZE, F, V0, 318000, 241000, true)
	_expect(_queue.acquire().is_empty(), "旧世代を表示しない")
	_release(old)
	var still := _frame(reverse)
	_expect(_alpha_digest(still) and still.get("source_us", -1) == 654000 \
		and still.get("following_source_us", -1) == 730000 and still.get("generation", 0) > generation,
		"素材開始の異なる停止位置で最後のPTSと次を選ぶ")
	_release(still)
	var early: int = _queue.request_alpha(meta.alpha, meta.ffmpeg, SIZE, F, V0, 80000, 30000, true)
	still = _frame(early)
	_expect(_alpha_digest(still) and still.get("source_us", -1) == 411000 \
		and still.get("following_source_us", -1) == 502000, "逆方向も厳密PTS")
	_release(still)
	var tail: int = _queue.request_alpha(meta.alpha, meta.ffmpeg, SIZE, F, V0, 700000, 395000, true)
	still = _frame(tail)
	_expect(_alpha_digest(still) and still.get("source_us", -1) == 887000 and still.get("source_eof", false),
		"正常EOFで最後の画素を返す")
	_release(still)
	var fake: int = _queue.request_alpha(meta.fake_alpha, meta.ffmpeg, SIZE, 0, 0, 0, 0)
	var denied := _wait(fake, [&"error"])
	_expect(not denied.is_empty() and denied.exit_code != 0 and _queue.acquire().is_empty(),
		"偽のアルファタグは画素として返さない")


func _mp4_cases(meta: Dictionary) -> void:
	var id: int = _queue.request_mp4(meta.opaque, meta.ffmpeg, SIZE, 0.0)
	var frames := 0
	while true:
		var frame := _frame(id)
		if frame.is_empty():
			break
		_expect(frame.format == &"yuv420p" and frame.pixels.size() == OPAQUE_BYTES and frame.index == frames \
			and not frame.has("pts") and not frame.has("generation"), "通常I420の順序と時刻非生成")
		if frames == 0:
			var h := HashingContext.new()
			h.start(HashingContext.HASH_SHA256)
			h.update(frame.pixels)
			_expect(h.finish().hex_encode() == "1e0ba654150ed9396d3500453caa61a9b8d8f0539d2f78638fb5559952711252",
				"通常動画の最初の画素")
		frames += 1
		_release(frame)
	var ended := _wait(id, [&"eof"])
	_expect(frames == 29 and not ended.is_empty() and ended.exit_code == 0 \
		and ended.peak_pixel_bytes <= 4 * OPAQUE_BYTES, "不透明のEOFと四枠")


func _run() -> void:
	var reader: RefCounted = load(READER_PATH).new()
	if not _expect(reader.has_method("pump_with_slot_limit") and ResourceLoader.exists(QUEUE_PATH), "追加入口"):
		quit(1)
		return
	_expect(reader.pump_with_slot_limit(-1) == ERR_INVALID_PARAMETER and reader.pump_with_slot_limit(5) == ERR_INVALID_PARAMETER \
		and reader.pump_with_slot_limit(0) == OK, "既定上限から外れる値を拒否")
	_queue = load(QUEUE_PATH).new()
	_expect(_queue.request_stop() == 0 and _queue.acquire().is_empty() and not _queue.release(0), "開始前に所有資源なし")
	if not _expect(_queue.start() == OK, "単一作業スレッド"):
		quit(1)
		return
	var stop: int = _queue.request_stop()
	_expect(stop > 0 and not _wait(stop, [&"stopped"]).is_empty(), "停止を非同期で完了")
	var meta := _win_inputs()
	if not meta.is_empty():
		_alpha_cases(meta)
		_mp4_cases(meta)
		_real_media = true
	else:
		print("MEDIA_SKIP: Windows と指定の自作素材・既設FFmpegの証拠がない")
	_queue.request_close()
	var deadline := Time.get_ticks_msec() + 5000
	var joined := false
	while Time.get_ticks_msec() < deadline:
		if _queue.reclaim():
			joined = true
			break
		OS.delay_msec(1)
	_expect(joined and _queue.status().get("state", &"") == &"closed", "停止後だけスレッドを回収")
	print("PREVIEW_QUEUE ", JSON.stringify({"checks": _checks, "errors": _errors, "windows_media": _real_media}))
	quit(int(not _errors.is_empty()))
