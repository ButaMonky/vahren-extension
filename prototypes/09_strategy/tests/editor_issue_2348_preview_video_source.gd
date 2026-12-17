# 独立透過素材の入力・貸出回帰。画面と音声は起動しない。
extends SceneTree

const PATH := "res://scripts/strategy/cutscene_preview_video_source.gd"
const REAL_SHA := "bbdf9857dc35ce0df873103e74cf7589ccaed1b0f21b9e03fb22d845777b2671"
const SPOOF_SHA := "8ffc1c98fc038e7d0a5d66ec8ccef17d77d01382c7b40108c5f909121ccc7910"
var _passed := 0
var _failed := 0
var _got: Array[int] = []
var _real_media := false

class FakeQueue extends RefCounted:
	var _serial := 0
	var opened := 0
	var stopped := 0
	var finished := 0
	var released := 0
	var held := false
	var worker_done := true
	var closes_as := &"closed"
	var visible: Dictionary = {}
	var row: Dictionary = {}
	func start() -> Error:
		return OK
	func request_alpha(_path: String, _exe: String, _size: Vector2i, _c: int, _v: int, _t: int, _p: int, _still: bool) -> int:
		opened += 1
		_serial += 1
		row = {}
		visible = {"request_id": _serial, "state": &"reading", "failure": &""}
		return _serial
	func request_stop() -> int:
		stopped += 1
		_serial += 1
		visible = {"request_id": _serial, "state": &"stopped", "failure": &""}
		return _serial
	func status() -> Dictionary:
		return visible
	func acquire(_ceiling: int) -> Dictionary:
		if held:
			return {}
		var offered := row
		row = {}
		held = not offered.is_empty()
		return offered
	func release(lease_id: int) -> bool:
		if not held or lease_id != 1:
			return false
		released += 1
		held = false
		return true
	func request_close() -> void:
		finished += 1
		visible = {"request_id": _serial, "state": closes_as,
			"failure": &"stop_unconfirmed" if closes_as == &"stop_unconfirmed" else &""}
	func reclaim() -> bool:
		return not held and worker_done

# 非同期の実媒体待ちをメインループの開始から動かす。
func _initialize() -> void:
	call_deferred("_run")

# 項目名を残し、すべての期待をまとめる。
func _expect(valued: bool, label: String) -> void:
	if valued:
		_passed += 1
	else:
		_failed += 1
		printerr("NG: " + label)

# FFprobe が返した最小の証拠をつくる。
func _metadata(pts := 379, container := "0.120000", base := "1/1000", pix := Vector2i(2, 2)) -> Dictionary:
	return {"format": {"start_time": container, "size": "96"},
		"streams": [{"index": 0, "codec_name": "vp9", "width": pix.x, "height": pix.y,
			"time_base": base, "start_time": "0.379000", "start_pts": pts,
			"disposition": {"attached_pic": 0}, "tags": {"ALPHA_MODE": "1"}}],
		"frames": [{"pts": pts, "best_effort_timestamp": pts}, {"pts": pts + 32}]}

# 調査前後で一致した資料の形。
func _evidence(epoch: int, meta: Dictionary, bytes := 96, modified := 123) -> Dictionary:
	return {"epoch": epoch, "ok": true, "json": JSON.stringify(meta),
		"before": {"bytes": bytes, "modified": modified}, "after": {"bytes": bytes, "modified": modified}}

# 仮に貸し出した擬似画素。意図的に時刻上限を無視するQueue対照にも使う。
func _row(request_id: int, source_us: int, pts: int, den := 1000) -> Dictionary:
	return {"request_id": request_id, "source_us": source_us, "pts": pts, "time_base_num": 1, "time_base_den": den,
		"format": &"yuva420p", "size": Vector2i(2, 2), "lease_id": 1,
		"pixels": PackedByteArray([0, 0, 0, 0, 128, 128, 0, 64, 192, 255])}

# 画素内容を持ち出さず参照した件数だけ記録する。
func _consume(frame: Dictionary) -> bool:
	_got.append(int(frame.source_us))
	return true

# 静的検査は古いタグだけの判定に戻ると落ちる。
func _metadata_cases(src: Script) -> void:
	var valid := _metadata()
	var extracted: Dictionary = src.inspect_probe(JSON.stringify(valid), 96)
	_expect(extracted.get("container_us") == 120000 and extracted.get("video_us") == 379000, "コンテナ先頭と映像先頭を区別")
	_expect(extracted.get("size") == Vector2i(2, 2), "偶数の素材寸法")
	var bad := valid.duplicate(true)
	bad.frames[0].pts = 380
	_expect(src.inspect_probe(JSON.stringify(bad), 96).is_empty(), "先頭コマとメタが異なる")
	bad = valid.duplicate(true)
	bad.streams[0].start_time = "0.379001"
	_expect(src.inspect_probe(JSON.stringify(bad), 96).is_empty(), "表示起点の十進表現が矛盾する")
	bad = _metadata(1, "0.000000", "1/3000")
	bad.streams[0].start_time = "0.000333"
	_expect(src.inspect_probe(JSON.stringify(bad), 96).is_empty(), "分数µsの先頭を丸めて受けない")
	bad = _metadata(0, "0.000000")
	bad.streams[0].start_time = "0.000000"
	_expect(src.inspect_probe(JSON.stringify(bad), 96).get("video_us", -1) == 0, "有効なゼロは許可")
	bad = valid.duplicate(true)
	bad.streams[0].tags.alpha_mode = "0"
	_expect(src.inspect_probe(JSON.stringify(bad), 96).is_empty(), "矛盾する透過タグ")
	bad = valid.duplicate(true)
	bad.streams[0].disposition.attached_pic = 1
	_expect(src.inspect_probe(JSON.stringify(bad), 96).is_empty(), "添付表紙")
	bad = valid.duplicate(true)
	bad.frames.append_array([{}, {}, {}, {}, {}, {}, {}])
	_expect(src.inspect_probe(JSON.stringify(bad), 96).is_empty(), "8コマより多い")
	bad = _metadata(379, "0.400000")
	_expect(src.inspect_probe(JSON.stringify(bad), 96).is_empty(), "C0より前のV0")
	_expect(src.inspect_probe(JSON.stringify(valid), 95).is_empty(), "サイズ不一致")
	_expect(src.inspect_probe(" ".repeat(65537), 96).is_empty(), "JSONサイズ制限")
	_expect(src.inspect_probe("[1]", 96).is_empty(), "JSONの形を検査")
	_expect(src.inspect_probe(JSON.stringify(_metadata(379, "0.120000", "1/1000", Vector2i(3, 2))), 96).is_empty(), "奇数画素")
	_expect(src.inspect_probe(JSON.stringify(valid), 1073741825).is_empty(), "既存の1GiB上限")

# 既存の待ちと試験キューを使い、イベント世代の交差を調べる。
func _state_cases(src: Script) -> void:
	var q := FakeQueue.new()
	var source: RefCounted = src.new()
	source._queue = q
	var absolute := "C:/approved/input.webm"
	var exe := "C:/tool/ffmpeg.exe"
	_expect(source.begin_source(1) and source.adopt(1, absolute, exe, _evidence(1, _metadata())), "正規の候補を採用")
	_expect(source.poll(0).is_empty() and q.opened == 0, "候補だけでは画素確定も起動もしない")
	var broken := _evidence(2, _metadata())
	broken.after.modified = 124
	_expect(source.begin_source(2) and not source.adopt(2, absolute, exe, broken), "取得中の差し替え")
	_expect(not source.adopt(1, absolute, exe, _evidence(1, _metadata())), "古い調査の完了を採用しない")
	_expect(source.request(1, 1, 0, 0, false) == 0, "失効世代は起動しない")
	_expect(source.begin_source(3) and not source.adopt(3, "C:/approved/input.mp4", exe, _evidence(3, _metadata())), "通常MP4は別")
	_expect(source.begin_source(4) and not source.adopt(4, absolute, exe, _evidence(2, _metadata())), "遅れたメタデータ")
	_expect(source.begin_source(5) and source.adopt(5, absolute, exe, _evidence(5, _metadata())), "置換後を採用")
	var first: int = source.request(5, 2, 0, 0, false)
	_expect(first != 0 and q.opened == 1, "通常要求を1件出す")
	_expect(source.request(5, 2, 0, 0, false) == 0 and q.opened == 1, "操作を二重発行しない")
	q.row = _row(first, 379000, 379)
	var event: Dictionary = source.poll(0, _consume)
	_expect(event.get("state") == &"frame" and event.get("source_us") == 379000 \
		and q.released == 1 and not event.has("pixels") and _got == [379000], "貸した画素を返し、実先頭だけ公開")
	q.row = _row(first, 379001, 1137, 2999)
	_expect(source.poll(0, _consume).is_empty() and q.released == 2 and _got.size() == 1, "期限より未来の画素を渡さない")
	q.row = _row(first, 376999, 376)
	_expect(source.poll(30000, _consume).is_empty() and q.released == 3, "始点より早いコマを表示しない")
	var second: int = source.request(5, 3, 32000, 0, true)
	q.row = _row(first, 411000, 411)
	q.visible = {"request_id": first, "state": &"error", "failure": &"decoder_exit"}
	_expect(source.poll(32000, _consume).is_empty() and q.released == 4, "古い通知と画素だけ返却")
	q.visible = {"request_id": second, "state": &"still_ready", "failure": &""}
	q.row = _row(second, 411000, 411)
	event = source.poll(32001, _consume)
	_expect(event.get("state") == &"frame" and event.get("source_us") == 411000 and q.released == 5, "停止中も新世代の実画素だけ")
	q.visible = {"request_id": second, "state": &"eof", "failure": &""}
	_expect(source.poll(32001, _consume).get("state") == &"eof" and source.poll(32001, _consume).is_empty(), "正常EOFを一度だけ通知")
	var current: int = source.request(5, 4, 0, 0, false)
	q.row = _row(current, 379000, 379)
	var action := func(_frame: Dictionary) -> bool:
		source.stop(5, 5)
		return true
	_expect(source.poll(0, action).is_empty() and q.released == 6 and q.stopped == 1, "貸出中に停止されても旧イベントを公開しない")
	q.visible = {"request_id": q._serial, "state": &"error", "failure": &"decoder_exit"}
	_expect(source.poll(0).get("failure") == &"decoder_exit", "通常エラーの通知")
	q.visible = {"request_id": q._serial, "state": &"error", "failure": &"stop_unconfirmed"}
	_expect(source.poll(0).get("failure") == &"stop_unconfirmed", "退出未確認を別に通知")
	_expect(not source.begin_source(6) and not source.adopt(6, absolute, exe, _evidence(6, _metadata())) and source.request(5, 6, 0, 0, false) == 0, "退出未確認の間は新世代も起動しない")
	source.close()
	source.close()
	_expect(q.finished == 1 and source.reclaim().worker_reclaimed and not source.reclaim().can_replace, "閉じる要求は一度、返却後回収")

# 選択を先に宣言し、現在の候補が未着の間にも以前の結果を拒否する。
func _overlapping_probes(src: Script) -> void:
	var q := FakeQueue.new()
	var source: RefCounted = src.new()
	source._queue = q
	if not source.has_method("begin_source"):
		_expect(false, "調査待ちの新世代を先に宣言できる")
		return
	var original := "C:/approved/a.webm"
	var latest := "C:/approved/c.webm"
	var exe := "C:/tool/ffmpeg.exe"
	_expect(source.begin_source(1) and source.adopt(1, original, exe, _evidence(1, _metadata())), "初回の調査を採用")
	_expect(source.request(1, 1, 0, 0, false) > 0, "旧候補の読取を開始")
	_expect(source.begin_source(2) and source.begin_source(3) and q.stopped == 1, "選択時に旧出力は一度だけ失効")
	_expect(not source.adopt(2, original, exe, _evidence(2, _metadata())) 		and source.request(2, 1, 0, 0, false) == 0, "最新だけが調査待ちなら旧完了も拒否")
	_expect(source.adopt(3, latest, exe, _evidence(3, _metadata())) 		and source.request(3, 1, 0, 0, false) > 0, "最新の調査結果だけを採用")
	source.close()
	_expect(source.reclaim().can_replace, "世代競合試験の回収")


# スレッドの回収と物理退出を分け、貸出の最後の異常でも画素を公開しない。
func _shutdown_cases(src: Script) -> void:
	var q := FakeQueue.new()
	var source: RefCounted = src.new()
	source._queue = q
	var opened: bool = source.begin_source(1) and source.adopt(1, "C:/approved/a.webm", "C:/tools/ffmpeg.exe",
		_evidence(1, _metadata()))
	var id: int = source.request(1, 1, 0, 0, false)
	_expect(opened and id > 0, "退出確認用の素材を開く")
	q.row = _row(id, 379000, 379)
	var report_during_loan := func(_frame: Dictionary) -> bool:
		q.visible = {"request_id": id, "state": &"error", "failure": &"stop_unconfirmed"}
		return true
	_expect(source.poll(0, report_during_loan).is_empty() and q.released == 1, "貸した直後の退出未確認は確定通知を止める")
	_expect(source.poll(0).get("failure") == &"stop_unconfirmed", "貸した後の退出未確認を通知")
	q.closes_as = &"stop_unconfirmed"
	q.worker_done = false
	source.close()
	var result: Variant = source.reclaim()
	_expect(result is Dictionary and not result.worker_reclaimed and not result.can_replace,
		"作業中のスレッドは再利用できない")
	q.worker_done = true
	result = source.reclaim()
	_expect(result is Dictionary and result.worker_reclaimed and not result.can_replace and result.state == &"stop_unconfirmed",
		"作業スレッドの回収後も旧子の退出未確認を区別")
	var normal: RefCounted = src.new()
	q = FakeQueue.new()
	normal._queue = q
	_expect(normal.begin_source(1) and normal.adopt(1, "C:/approved/a.webm", "C:/tools/ffmpeg.exe",
		_evidence(1, _metadata())) and normal.request(1, 1, 0, 0, false) > 0, "安全終了の正対照を開く")
	q.closes_as = &"closing"
	normal.close()
	result = normal.reclaim()
	_expect(result is Dictionary and result.worker_reclaimed and not result.can_replace, "正常の終端状態がなければ再利用しない")
	q.visible.state = &"closed"
	result = normal.reclaim()
	_expect(result is Dictionary and result.worker_reclaimed and result.can_replace and result.state == &"closed",
		"実状態の正常終了確認でだけ再利用可能")
	var unopened: RefCounted = src.new()
	unopened.close()
	result = unopened.reclaim()
	_expect(result is Dictionary and result.worker_reclaimed and result.can_replace, "未起動は子がいない")


# 既存の合成素材と同じ場合だけ、既存Windowsデコーダーを実測する。
func _windows_assets() -> Dictionary:
	if OS.get_name() != "Windows":
		return {}
	var alpha := OS.get_environment("VAHREN_2348_MULTIKEY_ALPHA")
	var fake := OS.get_environment("VAHREN_2348_FAKE_ALPHA")
	var exe := OS.get_environment("VAHREN_2348_FFMPEG")
	if alpha.is_empty() or fake.is_empty() or exe.is_empty() or FileAccess.get_sha256(alpha) != REAL_SHA \
			or FileAccess.get_sha256(fake) != SPOOF_SHA:
		return {}
	return {"alpha": alpha, "fake": fake, "exe": exe}

# 実素材でフレームまたは終端状態を回収する。
func _wait(source: RefCounted, relative_time: int) -> Dictionary:
	var until := Time.get_ticks_msec() + 7000
	while Time.get_ticks_msec() < until:
		var ready: Dictionary = source.poll(relative_time, _consume)
		if not ready.is_empty():
			return ready
		await process_frame
	return {}

# 実Windowsの透過と偽タグ。プローブ結果は同じSHAから検査済みの値を渡す。
func _windows_cases(src: Script, media: Dictionary) -> void:
	var source: RefCounted = src.new()
	var meta := _metadata(379, "0.120000", "1/1000", Vector2i(640, 360))
	meta.format.size = str(FileAccess.get_size(media.alpha))
	_expect(source.begin_source(1) and source.adopt(1, media.alpha, media.exe, _evidence(1, meta, FileAccess.get_size(media.alpha),
		FileAccess.get_modified_time(media.alpha))), "実透過の候補")
	_expect(source.request(1, 1, 0, 0, false) > 0, "実透過を開く")
	_expect((await _wait(source, 0)).get("source_us") == 379000, "実透過の最初の元PTS")
	_expect(source.request(1, 2, 460000, 420000, true) > 0, "後ろの停止位置を要求")
	_expect((await _wait(source, 460000)).get("source_us") == 801000, "後ろの停止位置の有効画像")
	_expect(source.request(1, 3, 120000, 80000, true) > 0, "逆シークを要求")
	_expect((await _wait(source, 120000)).get("source_us") == 411000, "逆シークの有効画像")
	_expect(source.request(1, 4, 700000, 395000, true) > 0, "終端位置を要求")
	_expect((await _wait(source, 700000)).get("source_eof", false), "末尾の正しい画素とEOF")
	meta = _metadata(0, "0.000000", "1/1000", Vector2i(640, 360))
	meta.format.size = str(FileAccess.get_size(media.fake))
	meta.streams[0].start_time = "0.000000"
	_expect(source.begin_source(2) and source.adopt(2, media.fake, media.exe, _evidence(2, meta, FileAccess.get_size(media.fake),
		FileAccess.get_modified_time(media.fake))), "偽タグも調査では仮候補")
	_expect(source.request(2, 1, 0, 0, false) > 0, "実デコーダーで透過を確認")
	var rejected: Dictionary = await _wait(source, 0)
	_expect(rejected.get("state") == &"error" and not rejected.has("source_us"), "偽透過の画素を公開しない")
	source.close()
	var until := Time.get_ticks_msec() + 7000
	while Time.get_ticks_msec() < until and not source.reclaim().worker_reclaimed:
		await process_frame
	_expect(source.reclaim().can_replace, "実キューの回収と子の停止確認")
	_real_media = true

# 失敗理由と、実媒体の有無を出力する。
func _run() -> void:
	_expect(FileAccess.file_exists(PATH), "独立部品が存在する")
	if FileAccess.file_exists(PATH):
		var script_data: Script = load(PATH)
		if script_data != null and script_data.can_instantiate():
			_metadata_cases(script_data)
			_state_cases(script_data)
			_overlapping_probes(script_data)
			_shutdown_cases(script_data)
			var media := _windows_assets()
			if not media.is_empty():
				await _windows_cases(script_data, media)
		else:
			_expect(false, "独立部品を直接読み込める")
	print(JSON.stringify({"passed": _passed, "failed": _failed, "windows_media": _real_media}))
	quit(int(_failed != 0))
