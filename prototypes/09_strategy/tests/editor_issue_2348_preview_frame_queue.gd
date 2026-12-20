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
var _multikey_media := false


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, label: String) -> bool:
	if ok:
		_checks += 1
	else:
		_errors.append(label)
	return ok


func _wait(id: int, states: Array[StringName], ready_count := 0, pixel_bytes := -1) -> Dictionary:
	var deadline := Time.get_ticks_msec() + 7000
	while Time.get_ticks_msec() < deadline:
		var data: Dictionary = _queue.status()
		if data.get("request_id", 0) == id and data.get("state", &"") in states and int(data.ready_frames) >= ready_count \
				and (pixel_bytes < 0 or int(data.pixel_bytes) == pixel_bytes):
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
	var full := _wait(id, [&"reading", &"draining"], 2, 2 * ALPHA_BYTES)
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


func _active_zero_case(meta: Dictionary) -> void:
	var reader: RefCounted = load(READER_PATH).new()
	if not _expect(reader.open(meta.opaque, 0.0, SIZE, meta.ffmpeg) == OK, "通常の実デコーダーで0枠試験を開始"):
		return
	for i in 12:
		_expect(reader.pump_with_slot_limit(0) == OK, "読取中の0枠要求")
	var status: Dictionary = reader.stats()
	_expect(status.state == &"reading" and status.buffered_bytes == 0 and status.queued_frames == 0 \
		and status.decoded_frames == 0 and status.diagnostic_bytes == 0, "0枠では子が稼働中でもpipeを消費しない")
	var deadline := Time.get_ticks_msec() + 3500
	while Time.get_ticks_msec() < deadline and reader.stats().queued_frames == 0:
		reader.pump_with_slot_limit(1)
		OS.delay_usec(350)
	var frame: Dictionary = reader.take_frame()
	_expect(frame.get("pixels", PackedByteArray()).size() == OPAQUE_BYTES and frame.get("index", -1) == 0,
		"正対照の1枠で最初の実フレームが届く")
	reader.cancel()


func _mp4_cases(meta: Dictionary) -> void:
	var id: int = _queue.request_mp4(meta.opaque, meta.ffmpeg, SIZE, 0.0)
	var full := _wait(id, [&"reading", &"draining"], 4, 4 * OPAQUE_BYTES)
	_expect(not full.is_empty() and full.pixel_bytes == 4 * OPAQUE_BYTES, "通常4枠満杯で過剰に組み立てない")
	var frames := 0
	while true:
		var frame := _frame(id)
		if frame.is_empty():
			break
		_expect(frame.format == &"yuv420p" and frame.pixels.size() == OPAQUE_BYTES and frame.index == frames \
			and not frame.has("pts") and not frame.has("generation"), "通常I420の順序と時刻非生成")
		if frames == 0:
			_expect(_queue.acquire().is_empty() and _queue.status().ready_frames == 3, "通常でも貸出中は同じ4枠を守る")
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
	_bounded_scan_case()
	_termination_gate_case(false)
	_termination_gate_case(true)
	_fraction_case()
	_finalization_case(false)
	_finalization_case(true)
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
		_active_zero_case(meta)
		_alpha_cases(meta)
		_mp4_cases(meta)
		_real_media = true
		var multi := OS.get_environment("VAHREN_2348_MULTIKEY_ALPHA")
		if FileAccess.get_sha256(multi) == "bbdf9857dc35ce0df873103e74cf7589ccaed1b0f21b9e03fb22d845777b2671":
			_multikey_cases(meta, multi)
			_multikey_media = true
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
	print("PREVIEW_QUEUE ", JSON.stringify({"checks": _checks, "errors": _errors, "windows_media": _real_media, "windows_multikey": _multikey_media}))
	quit(int(not _errors.is_empty()))

# 管理下の実行ファイルをわざと止め損ねる代わりに、Reader境界の状態だけを制御する。
class ScriptedReader extends RefCounted:
	var lock := Mutex.new()
	var openings: Array[StringName] = []
	var phase := &"idle"
	var reason := &""
	var exit_code := -1
	var alpha := false
	var finish_allowed := false
	var zero_stop_polls := 0
	var fail_confirmation := false
	var synthetic_pts := false
	var bulk_pts := false
	var rows: Array[Dictionary] = []
	var index := 0

	func open(_src: String, _time: float, _size: Vector2i, _executable: String) -> Error:
		return _begin(&"mp4")

	func open_alpha_webm(_src: String, _size: Vector2i, _executable: String, _f: int,
			_v0: int, _t: int, _p: int) -> Error:
		return _begin(&"alpha")

	func open_alpha_webm_keyframe(_src: String, _size: Vector2i, _executable: String, _f: int,
			_v0: int, _t: int, _p: int) -> Error:
		return _begin(&"alpha")

	func _begin(kind: StringName) -> Error:
		lock.lock()
		openings.push_back(kind)
		lock.unlock()
		alpha = kind == &"alpha"
		phase = &"reading" if alpha else &"error"
		reason = &"" if alpha else &"decoder_exit"
		exit_code = -1 if alpha else 7
		index = 0
		rows.clear()
		return OK

	func count() -> int:
		lock.lock()
		var result := openings.size()
		lock.unlock()
		return result

	func stopping_polls() -> int:
		lock.lock()
		var count := zero_stop_polls
		lock.unlock()
		return count

	func permit_exit() -> void:
		lock.lock()
		finish_allowed = true
		lock.unlock()

	func pump_with_slot_limit(limit: int) -> Error:
		if phase == &"stopping":
			lock.lock()
			var allowed := finish_allowed
			zero_stop_polls += int(limit == 0)
			lock.unlock()
			if allowed:
				phase = &"error" if fail_confirmation else &"cancelled"
				reason = &"stop_unconfirmed" if fail_confirmation else &""
			return OK
		if phase == &"reading" and synthetic_pts and rows.size() < limit:
			if index < (121 if bulk_pts else 3):
				var ts: Array = [index, 1, 1000] if bulk_pts else [index, 1, 3000]
				rows.push_back({"pts": ts[0], "time_base_num": ts[1], "time_base_den": ts[2],
					"pixels": PackedByteArray([index + 1]), "generation": 1})
				index += 1
			else:
				phase = &"eof"
				exit_code = 0
		return OK

	func cancel() -> void:
		rows.clear()
		phase = &"stopping" if alpha else &"cancelled"
		reason = &""
		exit_code = -1

	func stats() -> Dictionary:
		return {"state": phase, "failure": reason, "exit_code": exit_code,
			"queued_frames": rows.size(), "buffered_bytes": rows.size(), "frame_bytes": 1}

	func take_frame() -> Dictionary:
		return {} if rows.is_empty() else rows.pop_front()


class TestQueue extends "res://scripts/strategy/cutscene_video_preview_queue.gd":
	var scripted := ScriptedReader.new()

	func _new_reader() -> RefCounted:
		return scripted


func _reclaim_test_queue() -> bool:
	_queue.request_close()
	var deadline := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline:
		if _queue.reclaim():
			return true
		OS.delay_msec(1)
	return false


func _termination_gate_case(expect_failure: bool) -> void:
	var temporary := TestQueue.new()
	var reader := temporary.scripted
	reader.fail_confirmation = expect_failure
	_queue = temporary
	if not _expect(_queue.start() == OK, "専用Readerの障害対照を開始"):
		return
	var start: int = _queue.request_alpha("", "", SIZE, 0, 0, 0, 0)
	_expect(not _wait(start, [&"reading"]).is_empty() and reader.count() == 1, "透過の旧子だけ起動")
	var replacement: int = _queue.request_mp4("", "", SIZE, 0.0)
	# 許可前の実際の0枠退出ポーリングを、時間でなく件数で観測する。
	var deadline := Time.get_ticks_msec() + 3500
	while reader.stopping_polls() < 2 and Time.get_ticks_msec() < deadline:
		OS.delay_usec(350)
	var during: Dictionary = _queue.status()
	_expect(reader.stopping_polls() >= 2 and during.request_id == replacement and reader.count() == 1 \
		and _queue.acquire().is_empty(),
		"退出確認中は通常の子を起動しない")
	reader.permit_exit()
	var regular := _wait(replacement, [&"error", &"open_rejected"])
	if expect_failure:
		_expect(not regular.is_empty() and regular.failure == &"stop_unconfirmed" and reader.count() == 1,
			"透過退出未確認で通常の新規起動を阻止")
		var again: int = _queue.request_alpha("", "", SIZE, 0, 0, 0, 0)
		var alpha := _wait(again, [&"reading", &"error", &"open_rejected"])
		_expect(not alpha.is_empty() and alpha.failure == &"stop_unconfirmed" and reader.count() == 1,
			"同じ未確認で透過の新規起動も阻止")
		var stop: int = _queue.request_stop()
		var still_unsafe := _wait(stop, [&"error", &"stopped"])
		_expect(not still_unsafe.is_empty() and still_unsafe.failure == &"stop_unconfirmed" and reader.count() == 1,
			"確認されないまま停止完了にしない")
	else:
		_expect(not regular.is_empty() and regular.failure == &"decoder_exit" and regular.exit_code == 7 \
			and reader.count() == 2, "透過が既に退出した正対照は通常を1回起動して自身の失敗を伝える")
		var stop: int = _queue.request_stop()
		var clean := _wait(stop, [&"stopped"])
		_expect(not clean.is_empty() and clean.failure == &"" and clean.exit_code == -1,
			"通常デコーダーの旧失敗を新しい停止IDに移さない")
	_expect(_reclaim_test_queue(), "障害対照スレッドの回収")
	_expect(_queue.status().state == (&"stop_unconfirmed" if expect_failure else &"closed"),
		"回収時の物理退出未確認を失わない")


func _fraction_case() -> void:
	var temporary := TestQueue.new()
	temporary.scripted.synthetic_pts = true
	temporary.scripted.permit_exit()
	_queue = temporary
	if not _expect(_queue.start() == OK, "有理PTSの対照を開始"):
		return
	var timeline: int = _queue.request_alpha("", "", SIZE, 0, 0, 0, 0)
	var ready := _wait(timeline, [&"reading", &"draining"], 2)
	_expect(not ready.is_empty(), "整数境界試験に2枚が到着")
	var first: Dictionary = _queue.acquire(0)
	_expect(not first.is_empty() and first.pts == 0 and first.source_us == 0, "厳密等値の初枚は表示")
	_release(first)
	var early: Dictionary = _queue.acquire(333)
	_expect(early.is_empty(), "333⅓usは整数333usの時点でまだ表示しない")
	_release(early)
	var due: Dictionary = _queue.acquire(334)
	_expect(not due.is_empty() and due.pts == 1 and due.time_base_den == 3000 and due.source_us == 334,
		"334usから表示し元の分数PTSは変えない")
	_release(due)
	var reverse: int = _queue.request_alpha("", "", SIZE, 0, 0, 333, 0, true)
	var still := _frame(reverse)
	_expect(not still.is_empty() and still.pts == 0 and still.following_source_us == 334,
		"停止位置333usにも先の333⅓usを選ばない")
	_release(still)
	var later: int = _queue.request_alpha("", "", SIZE, 0, 0, 400, 334)
	var after_cut := _frame(later)
	_expect(not after_cut.is_empty() and after_cut.pts == 2 and after_cut.source_us == 667,
		"開始下限334usに333⅓usを出さず、次の666⅔usまで進める")
	_release(after_cut)
	_expect(_reclaim_test_queue(), "時刻対照スレッドの回収")
	var edge := {"pts": 333, "time_base_num": 1, "time_base_den": 1000000}
	_expect(temporary._frame_source_us(edge) == 333, "有理変換の整数等値はずらさない")
	var high := {"pts": 9223372036854700000, "time_base_num": 1000000000, "time_base_den": 1}
	_expect(temporary._frame_source_us(high) == 9223372036854775807, "大きな元PTSは負数に巻き戻さず飽和")
	var fractional := {"pts": 999999999999999999, "time_base_num": 1, "time_base_den": 1000000000}
	_expect(temporary._frame_source_us(fractional) == 1000000000000000, "上限近傍の整数マイクロ秒を厳密に判定")

func _finalization_case(fail_confirmation: bool) -> void:
	var temporary := TestQueue.new()
	temporary.scripted.synthetic_pts = true
	temporary.scripted.fail_confirmation = fail_confirmation
	_queue = temporary
	if not _expect(_queue.start() == OK, "終了反復と残貸出の対照を開始"):
		return
	var id: int = _queue.request_alpha("", "", SIZE, 0, 0, 0, 0)
	var ready := _wait(id, [&"reading", &"draining"], 2)
	_expect(not ready.is_empty(), "終了要求前に貸出画素を準備")
	var loan: Dictionary = _queue.acquire()
	_expect(loan.has("lease_id"), "終了要求の間だけ1画素枠を貸出中にする")
	temporary.scripted.permit_exit()
	_expect(_reclaim_test_queue(), "貸出中でも専用スレッドは回収可能")
	var expected := &"stop_unconfirmed" if fail_confirmation else &"closed"
	var terminal: Dictionary = _queue.status()
	_expect(terminal.state == expected and terminal.pixel_bytes == 1,
		"回収後も実際の終端と未返却の画素1枠を表示")
	_release(loan)
	var after_release: Dictionary = _queue.status()
	_expect(after_release.state == expected and after_release.lease_request_id == 0 and after_release.pixel_bytes == 0,
		"終端後の返却でもどちらの終端も保持して画素計上を0にする")
	_queue.request_close()
	_queue.request_close()
	_expect(_queue.reclaim() and _queue.status().state == expected,
		"終了要求を繰り返しても終端からclosingへ戻らない")

func _bounded_scan_case() -> void:
	var temporary := TestQueue.new()
	temporary.scripted.synthetic_pts = true
	temporary.scripted.bulk_pts = true
	temporary.scripted.permit_exit()
	_queue = temporary
	if not _expect(_queue.start() == OK, "上限対照の作業スレッド"):
		return
	var id: int = _queue.request_alpha("", "", SIZE, 0, 0, 500000, 0, true)
	var state := _wait(id, [&"seek_budget", &"still_ready", &"no_frame_before_target", &"error"])
	var row: Dictionary = _queue.acquire()
	_expect(not state.is_empty() and state.state == &"seek_budget" and state.get("seek_frames", -1) == 120
		and state.get("seek_bytes", -1) == 120 and temporary.scripted.index == 120 and row.is_empty(),
		"探索121枚目はReaderに読ませず、途中の画素と誤ったEOFを返さない")
	_release(row)
	_expect(_reclaim_test_queue(), "上限後に作業を回収")
	var insufficient := {"started": -1, "frames": 1, "bytes": 536870911}
	_expect(not temporary._seek_read_allowed(insufficient, 2), "残り1Bに2B画素を予約しない")
	var expired := {"started": Time.get_ticks_usec() - 3000001, "frames": 0, "bytes": 0}
	_expect(not temporary._seek_read_allowed(expired, 1), "探索3秒経過後に1Bでも追加予約しない")

func _multikey_cases(meta: Dictionary, path: String) -> void:
	for sample in [[165000,155000,502000,545000], [166000,160000,545000,654000],
			[420000,410000,730000,801000], [422000,415000,801000,887000], [700000,480000,887000,-1]]:
		var id: int = _queue.request_alpha(path, meta.ffmpeg, SIZE, F, V0, sample[0], sample[1], true)
		var frame := _frame(id)
		_expect(not frame.is_empty() and frame.source_us == sample[2] and frame.following_source_us == sample[3]
			and bool(frame.source_eof) == (sample[3] == -1) and frame.pixels.size() == ALPHA_BYTES,
			"複数キーの中間/等値/末尾で直前と次を元のPTSから決める: %s" % sample[0])
		_release(frame)
	var id: int = _queue.request_alpha(path, meta.ffmpeg, SIZE, F, V0, 155000, 155000)
	var frames: Array[int] = []
	var first := _frame(id)
	if not first.is_empty():
		frames.push_back(first.source_us)
		OS.delay_msec(30)
		var held: Dictionary = _queue.status()
		_expect(held.state != &"eof" and _queue.acquire().is_empty(), "貸出中は新しい画素を渡さずEOFを早めない")
		_release(first)
	while true:
		var frame := _frame(id)
		if frame.is_empty():
			break
		frames.push_back(frame.source_us)
		_release(frame)
	var ended := _wait(id, [&"eof"])
	_expect(frames == [545000,654000,730000,801000,887000] and not ended.is_empty()
		and ended.peak_pixel_bytes <= 2 * ALPHA_BYTES and ended.seek_frames == 4,
		"再生開始前のフレームを破棄し、先頭以降だけ返し、EOFと二枠を守る")
