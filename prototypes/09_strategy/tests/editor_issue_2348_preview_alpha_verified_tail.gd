# 明示停止αの終端証拠だけを試す。実素材の所有者やWindowsは代役で証明しない。
extends SceneTree

const BaseQueue := preload("res://scripts/strategy/cutscene_video_preview_queue.gd")
const SIZE := Vector2i(2, 2)
const SOURCE := "private_fixture.webm"
const TICKS := [0, 33, 67, 100, 133, 167, 200, 233, 267, 300, 333, 367, 400, 433, 467, 500, 533, 567, 600, 633, 667, 700, 733, 767]

class Authority extends RefCounted:
	var lock := Mutex.new()
	var ticket := RefCounted.new()
	var seal := RefCounted.new()
	var live := true
	var refuse := false
	var expected := PackedInt64Array()
	var numerator := 1
	var denominator := 1000
	var end_pts := 800
	var omit_end := false
	var clip_end := 800000
	var scope_intent := 9

	# 代替所有者から新しい要求だけに固定の小さい署名代役を返す。
	func snapshot_alpha_tail(token: RefCounted, path: String, epoch: int, band: int, intent: int) -> Dictionary:
		if refuse or not alpha_tail_current(token, seal, path, epoch, band, intent):
			return {}
		var receipt := {"seal": seal, "size": Vector2i(2, 2), "container_us": 0, "video_us": 0, "preroll_us": 0,
			"pts": expected, "time_base_num": numerator, "time_base_den": denominator,
			"source_end_pts": end_pts, "clip_end_us": clip_end, "decoder_generation": 1}
		if omit_end:
			receipt.erase("source_end_pts")
		return receipt

	# UIを呼ばず、同じ貸出票の世代だけを同期照合する。
	func alpha_tail_current(token: RefCounted, lease: RefCounted, path: String, epoch: int, band: int, intent: int) -> bool:
		lock.lock()
		var valid := live and token == ticket and lease == seal and path == "private_fixture.webm" \
			and epoch == 7 and band == 4 and intent == scope_intent
		lock.unlock()
		return valid

	# 貸出後に証拠が使えなくなった状態を作る。
	func revoke() -> void:
		lock.lock()
		live = false
		lock.unlock()

class FakeReader extends RefCounted:
	var issued := PackedInt64Array()
	var packet_generation := 1
	var basis := Vector2i(1, 1000)
	var phase := &"idle"
	var reason := &""
	var exit_code := -1
	var rows: Array[Dictionary] = []
	var reads := 0
	var regular_opens := 0
	var mp4_opens := 0
	var verified_opens := 0
	var owner_exact := true
	var exit_verified := true
	var end_error := false
	var unconfirmed := false
	var never_ready := false
	var active_seal: RefCounted
	var expected_seal: RefCounted

	# 旧入口は新しい証拠と無関係に、以前と同じ列を返す。
	func open_alpha_webm_keyframe(_p: String, _sz: Vector2i, _exe: String, _c: int, _v: int, _t: int, _r: int) -> Error:
		regular_opens += 1
		return _begin()

	# 旧MP4も、未確認の透過子を持つQueueから物理起動してはならない。
	func open(_p: String, _start: float, _sz: Vector2i, _exe: String) -> Error:
		mp4_opens += 1
		return _begin()

	# 開口に束縛された証拠を持つReaderだけが供給できる代役。
	func open_verified_alpha_tail(_p: String, _sz: Vector2i, _exe: String, _c: int, _v: int, _t: int, _r: int, seal: RefCounted) -> Error:
		if not owner_exact or seal != expected_seal:
			return ERR_UNAUTHORIZED
		active_seal = seal
		verified_opens += 1
		return _begin()

	# 代役の受領を開始し、既存の所有状態を上書きしない。
	func _begin() -> Error:
		reads = 0
		rows.clear()
		phase = &"reading"
		reason = &""
		exit_code = -1
		return OK

	# 読んだPTSに所属する一枚だけを進める。
	func pump_with_slot_limit(limit: int) -> Error:
		if phase == &"reading" and not never_ready and limit == 1 and rows.is_empty():
			if reads == issued.size():
				phase = &"error" if end_error else &"eof"
				reason = &"partial_frame" if end_error else &""
				exit_code = 0
			else:
				var pixels := PackedByteArray()
				pixels.resize(10)
				pixels.fill(0) # 全透明は有効な画素。
				pixels[0] = reads
				rows.push_back({"pts": issued[reads], "time_base_num": basis.x, "time_base_den": basis.y,
					"pixels": pixels, "generation": packet_generation, "format": &"yuva420p", "size": Vector2i(2, 2)})
				reads += 1
		return OK

	# Readerが所有子の退出を確認できないときも、正常予定とは区別する。
	func verified_alpha_tail_exit_confirmed(seal: RefCounted) -> bool:
		return seal == active_seal and exit_verified and phase == &"eof" and exit_code == 0

	# 実装の取消経路を借り手の返却処理と混ぜない。
	func cancel() -> void:
		rows.clear()
		if unconfirmed:
			phase = &"error"
			reason = &"stop_unconfirmed"
		else:
			phase = &"cancelled"
			reason = &""
		exit_code = -1

	# 輸送状態だけ返し、終了0と素材完全性を混同しない。
	func stats() -> Dictionary:
		return {"state": phase, "failure": reason, "exit_code": exit_code, "queued_frames": rows.size(),
			"buffered_bytes": rows.size()*10, "frame_bytes": 10}

	# 単一枠だけを既存Queueの規約で渡す。
	func take_frame() -> Dictionary:
		return {} if rows.is_empty() else rows.pop_front()

class LocalQueue extends "res://scripts/strategy/cutscene_video_preview_queue.gd":
	var authority := Authority.new()
	var reader := FakeReader.new()
	var has_provider := true

	# 先行する源の実Readerを変更せず、入力代役を差し込む。
	func _new_reader() -> RefCounted:
		return reader

	# 正式画面に供給者を接続せず、試験だけ証拠発行者を持つ。
	func _new_verified_alpha_tail_owner() -> RefCounted:
		return authority if has_provider else null

class ActualReaderQueue extends "res://scripts/strategy/cutscene_video_preview_queue.gd":
	var authority := Authority.new()

	# 実際の現Readerをそのまま使い、同一開口APIがない場合を対照にする。
	func _new_verified_alpha_tail_owner() -> RefCounted:
		return authority


var pass_count := 0
var fail_count := 0

# 旧版でも同じ試験ファイルを読めるよう、入口は動的に選ぶ。
func _expect(ok: bool, label: String) -> bool:
	if ok:
		pass_count += 1
		print("OK ", label)
	else:
		fail_count += 1
		print("FAIL ", label)
	return ok

# 正常終端と、元の前半16枚だけ届いた状態を同じ期待列で対照にする。
func _new_fixture(limit := 24, provider := true) -> LocalQueue:
	var q := LocalQueue.new()
	q.has_provider = provider
	q.authority.expected = PackedInt64Array(TICKS)
	q.reader.issued = q.authority.expected.slice(0, limit)
	q.reader.expected_seal = q.authority.seal
	return q

# 観測だけ行いUIやフレーム受入れを進めない。
func _await_result(q: RefCounted, serial: int) -> Dictionary:
	var until := Time.get_ticks_usec() + 1800000
	while Time.get_ticks_usec() < until:
		var status: Dictionary = q.status()
		if status.request_id == serial and status.state in [&"still_ready", &"verified_tail_unavailable",
				&"open_rejected", &"error", &"seek_budget", &"no_frame_before_target", &"stopped"]:
			return status
		OS.delay_usec(350)
	return {}

# 所有を残さずに同じ代役を次の対照へ混ぜない。
func _close(q: RefCounted) -> bool:
	q.request_close()
	var until := Time.get_ticks_usec() + 1800000
	while Time.get_ticks_usec() < until:
		if q.reclaim():
			return q.status().state in [&"closed", &"stop_unconfirmed"]
		OS.delay_usec(350)
	return false

# 新要求は帯・意図・素材世代と同じ版の証拠を別に渡す。
func _request(q: LocalQueue, time: int, epoch := 7, band := 4, intent := 9) -> int:
	return int(q.call("request_verified_alpha_tail", SOURCE, "known", SIZE, 0, 0, time, 0,
		epoch, band, intent, q.authority.ticket))

# 製品旧入口を変更する代わりでないことをREDでも証明する。
func _legacy_unchanged() -> void:
	var q := _new_fixture(16, false)
	_expect(q.start() == OK, "旧入口の独立worker")
	var id: int = q.request_alpha(SOURCE, "known", SIZE, 0, 0, 789000, 0, true)
	var st := _await_result(q, id)
	var fr: Dictionary = q.acquire()
	_expect(st.get("state") == &"still_ready" and fr.get("source_eof") == true and fr.get("source_us") == 500000,
		"旧入口は退出0の末尾を従来どおり返すため新入口だけを直す")
	if not fr.is_empty():
		q.release(int(fr.lease_id))
	_expect(q.reader.regular_opens == 1 and q.reader.verified_opens == 0 and _close(q), "既定は専用開口を呼ばない")

# P/Sの中間は旧と新に共通の正対照として先に測る。
func _legacy_bracket() -> void:
	var q := _new_fixture(24, false)
	var started := q.start() == OK
	var id: int = q.request_alpha(SOURCE, "known", SIZE, 0, 0, 65000, 0, true)
	_await_result(q, id)
	var frame: Dictionary = q.acquire()
	_expect(started and id > 0 and frame.get("source_us") == 33000 \
		and frame.get("following_source_us") == 67000 and not bool(frame.get("source_eof", true)),
		"旧入口のP/S正常対照も同じ正式試験で実行")
	if not frame.is_empty():
		q.release(int(frame.lease_id))
	_expect(q.reader.regular_opens == 1 and q.reader.verified_opens == 0 and _close(q),
		"旧P/Sの所有回収")


# 容器EOFだけを証拠とせず、終端Eが未供給の時は専用開口も作らない。
func _missing_end() -> void:
	var q := _new_fixture()
	q.authority.omit_end = true
	_expect(q.start() == OK, "素材終端Eを供給しない代役")
	var id := _request(q, 799000)
	var st := _await_result(q, id)
	_expect(id > 0 and st.get("state") == &"open_rejected" and st.get("failure") == &"preflight"
		and q.acquire().is_empty() and q.reader.verified_opens == 0 and q.reader.regular_opens == 0, "Eなしは旧EOFの絵へ戻らない")
	_expect(_close(q), "終端証明なしの所有を回収")


# 現Readerには証拠に結び付いた開口がない。仮供給者だけで起動可能にはならない。
func _actual_reader_without_contract() -> void:
	var q := ActualReaderQueue.new()
	q.authority.expected = PackedInt64Array(TICKS)
	var started := q.start() == OK
	var id := int(q.call("request_verified_alpha_tail", SOURCE, "known", SIZE, 0, 0, 799000, 0,
		7, 4, 9, q.authority.ticket))
	var st := _await_result(q, id)
	_expect(started and id > 0 and st.get("state") == &"open_rejected" and st.get("failure") == &"preflight"
		and st.get("reader_frames") == 0 and q.acquire().is_empty(),
		"本物Readerは専用開口なし、発行者の代役の要求を開口前に拒否")
	_expect(_close(q), "本物Readerを起動せず回収")


# 実際にはアプリから有効にできない既定OFFを保つ。
func _default_off() -> void:
	var q := _new_fixture(24, false)
	_expect(q.start() == OK and not bool(q.call("supports_verified_alpha_tail")) and _request(q, 790000) == 0,
		"供給者のないQueueは既定OFFで開始しない")
	_expect(q.reader.regular_opens == 0 and q.reader.verified_opens == 0 and _close(q), "OFFの退出と開口0")

# 信頼済み最終絵をP<=T<Eの範囲だけ、Sを作らずに貸す。
func _positive() -> void:
	var q := _new_fixture()
	_expect(q.start() == OK and bool(q.call("supports_verified_alpha_tail")), "独立代替所有者は契約を持つ")
	var id := _request(q, 799999)
	var st := _await_result(q, id)
	_expect(id > 0 and st.get("state") == &"still_ready" and int(st.get("peak_pixel_bytes", 0)) <= 20, "24枚完全・二枠内")
	var fr: Dictionary = q.acquire()
	_expect(fr.get("verified_alpha_still") == true and fr.get("verified_alpha_terminal") == true and fr.get("source_eof") == true \
		and fr.get("source_us") == 767000 and fr.get("following_source_us") == -1 and fr.get("hold_until_exclusive_us") == 800000,
		"真のP≦T＜Eのみ、終端に架空Sを付けない")
	if not fr.is_empty():
		_expect(q.acquire().is_empty() and bool(q.call("finish_verified_alpha_tail", int(fr.lease_id), true)),
			"貸出は単一、確定時も現証拠を再照合")
		_expect(not bool(q.call("finish_verified_alpha_tail", int(fr.lease_id), true)), "同じ貸出票を二重に使わない")
	_expect(q.reader.verified_opens == 1 and q.reader.regular_opens == 0 and _close(q), "既存再開口へ迂回しない")

# 正常なP/SはEOFと取り違えず、先の元時刻をそのまま返す。
func _inside_bracket() -> void:
	var q := _new_fixture()
	_expect(q.start() == OK, "終端より前の独立worker")
	var serial := _request(q, 65000)
	_await_result(q, serial)
	var row: Dictionary = q.acquire()
	_expect(row.get("source_us") == 33000 and row.get("following_source_us") == 67000 \
		and row.get("verified_alpha_still") == true and row.get("verified_alpha_terminal") == false \
		and row.get("source_eof") == false and not row.has("hold_until_exclusive_us"), "正式なP/Sを終端へ化けさせない")
	if not row.is_empty():
		q.call("finish_verified_alpha_tail", int(row.lease_id), true)
	_expect(_close(q), "既存P/Sと区別して返却")

# 様々な異常でも新しい末尾を従来経路へ逃がさない。
func _negative(mode: StringName, label: String) -> void:
	var q := _new_fixture(16 if mode == &"short" else 24)
	var t := 790000
	var epoch := 7
	var band := 4
	var intent := 9
	match mode:
		&"interior":
			q.reader.issued.remove_at(9)
			t = 310000
		&"duplicate":
			q.reader.issued[9] = q.reader.issued[8]
			t = 310000
		&"basis":
			q.reader.basis = Vector2i(1, 999)
		&"packet_epoch":
			q.reader.packet_generation = 2
		&"clip":
			q.authority.clip_end = 779000
			t = 779000
		&"end":
			t = 800000
		&"epoch":
			epoch = 8
		&"band":
			band = 5
		&"intent":
			intent = 10
		&"revoked":
			q.authority.revoke()
		&"wrong_open":
			q.reader.owner_exact = false
		&"unknown_exit":
			q.reader.exit_verified = false
		&"diagnostic":
			q.reader.end_error = true
		&"deadline":
			q.reader.never_ready = true
	var started := q.start() == OK
	var id := _request(q, t, epoch, band, intent)
	var st := _await_result(q, id)
	_expect(started and id > 0 and st.get("state") in [&"verified_tail_unavailable", &"open_rejected", &"error"] \
		and q.acquire().is_empty() and q.reader.regular_opens == 0, label)
	_expect(_close(q), "異常でも所有を返す " + String(mode))

# 形式EOFと物理退出の証明を分ける。代役は第二の実開口数まで数える。
func _unconfirmed_then_all_routes() -> void:
	for route: StringName in [&"verified", &"alpha", &"mp4"]:
		var q := _new_fixture()
		q.reader.exit_verified = false
		var started := q.start() == OK
		var first := _request(q, 799000)
		var st := _await_result(q, first)
		var first_reader := q.reader.stats()
		_expect(started and first > 0 and first_reader.get("state") == &"eof"
			and first_reader.get("exit_code") == 0 and q.acquire().is_empty(), "形式EOF0のみで採用しない " + String(route))
		var later := 0
		if route == &"verified":
			later = _request(q, 799000)
		elif route == &"alpha":
			later = q.request_alpha(SOURCE, "known", SIZE, 0, 0, 799000, 0, true)
		else:
			later = q.request_mp4("private_fixture.mp4", "known", SIZE, 0.0)
		var later_st := _await_result(q, later) if later > 0 else q.status()
		var frame := q.acquire()
		_expect(st.get("failure") == &"stop_unconfirmed" and later_st.get("failure") == &"stop_unconfirmed"
			and q.reader.verified_opens == 1 and q.reader.regular_opens == 0 and q.reader.mp4_opens == 0
			and frame.is_empty(), "退出不明は次の開口0: " + String(route))
		if not frame.is_empty():
			q.release(int(frame.lease_id))
		_expect(_close(q), "退出不明は論理worker回収だけ " + String(route))


# 16/24を表示しなくても、同じ子の退出まで確認済みなら通常の次要求は可能。
func _short_but_reaped() -> void:
	var q := _new_fixture(16)
	var started := q.start() == OK
	var first := _request(q, 799000)
	var before := _await_result(q, first)
	_expect(started and first > 0 and before.get("state") == &"verified_tail_unavailable"
		and q.acquire().is_empty() and q.reader.verified_opens == 1,
		"確認済み退出でも16/24の終端絵は不採用")
	var next := q.request_alpha(SOURCE, "known", SIZE, 0, 0, 789000, 0, true)
	var after := _await_result(q, next)
	var frame: Dictionary = q.acquire()
	_expect(next > 0 and after.get("state") == &"still_ready" and frame.get("source_us") == 500000
		and q.reader.regular_opens == 1 and q.reader.verified_opens == 1,
		"退出を確認した別要求では旧通常入口を物理再利用可")
	if not frame.is_empty():
		q.release(int(frame.lease_id))
	_expect(_close(q), "確認済み16/24の後続も回収")


# 分数PTSを丸めて未来の絵を公開しない。
func _fractional() -> void:
	for target: int in [767433, 767434, 800799, 800800]:
		var q := _new_fixture()
		q.authority.expected = PackedInt64Array([23])
		q.reader.issued = PackedInt64Array([23])
		q.authority.numerator = 1001
		q.authority.denominator = 30000
		q.authority.end_pts = 24
		q.authority.clip_end = 805000
		q.reader.basis = Vector2i(1001, 30000)
		_expect(q.start() == OK, "分数用worker %d" % target)
		var id := _request(q, target)
		_await_result(q, id)
		var fr: Dictionary = q.acquire()
		var good := target == 767434 or target == 800799
		_expect((not fr.is_empty()) == good and (not good or fr.get("pts") == 23), "分数の左右境界 %d" % target)
		if good and not fr.is_empty():
			q.call("finish_verified_alpha_tail", int(fr.lease_id), true)
		_expect(_close(q), "分数の所有を返す")

# 既に借りている画素は奪わず、失効・停⽌の後は採用しない。
func _revocation_and_stop() -> void:
	for stop_now: bool in [false, true]:
		var q := _new_fixture()
		var started := q.start() == OK
		var id := _request(q, 799000)
		_await_result(q, id)
		var fr: Dictionary = q.acquire()
		_expect(started and not fr.is_empty(), "返却対照の貸出")
		if not fr.is_empty():
			var lease: int = fr.lease_id
			var next := _request(q, 799500)
			_expect(next == 0, "貸出中は別の新要求を開始しない")
			if stop_now:
				q.request_stop()
			else:
				q.authority.revoke()
			_expect(fr.pixels.size() == 10 and not bool(q.call("finish_verified_alpha_tail", lease, true)) \
				and not q.release(lease), "失効/取消後は採用0、貸出票は一度だけ返る")
		_expect(_close(q), "取消対照の返却後に回収")

# 途中で停止を挟み、退出不明の旧子から次を開かない。
func _old_exit_unknown() -> void:
	var q := _new_fixture()
	q.reader.never_ready = true
	q.reader.unconfirmed = true
	_expect(q.start() == OK, "退出不明対照worker")
	var first := _request(q, 790000)
	var until := Time.get_ticks_usec() + 150000
	while Time.get_ticks_usec() < until and q.status().get("state") != &"reading":
		OS.delay_usec(500)
	var stop := q.request_stop()
	var st := _await_result(q, stop)
	_expect(first > 0 and st.get("failure") == &"stop_unconfirmed" and q.acquire().is_empty() \
		and _request(q, 790000) == 0, "旧退出不明で両方の新規を止める")
	_expect(_close(q), "論理回収と子退出不明は別")

# 新しい入口が存在しない旧コードも、同じ試験で意図REDにする。
func _initialize() -> void:
	_legacy_unchanged()
	_legacy_bracket()
	if _expect(BaseQueue.new().has_method("request_verified_alpha_tail"), "証拠付き停止α入口"):
		_default_off()
		_missing_end()
		_actual_reader_without_contract()
		_positive()
		_inside_bracket()
		_negative(&"short", "16/24・終了0でも末尾の誤表示なし")
		_negative(&"interior", "途中欠落をまたぐ広いP/Sを採用しない")
		_negative(&"duplicate", "欠落を重複で埋めても不採用")
		_negative(&"basis", "元のtime base不一致")
		_negative(&"packet_epoch", "開口に束縛された画素世代と不一致")
		_negative(&"clip", "編集上の排他終端")
		_negative(&"end", "素材の排他終端")
		_negative(&"epoch", "同じパスの別世代")
		_negative(&"band", "別帯")
		_negative(&"intent", "別操作")
		_negative(&"revoked", "失われた版")
		_negative(&"wrong_open", "開口に同じ証拠を結び付けない場合")
		_negative(&"unknown_exit", "0でも退出確認なし")
		_negative(&"diagnostic", "不完全フレーム")
		_negative(&"deadline", "250msを過ぎた要求")
		_unconfirmed_then_all_routes()
		_short_but_reaped()
		_fractional()
		_revocation_and_stop()
		_old_exit_unknown()
	print("透過停止終端 成功 %d 件、失敗 %d 件" % [pass_count, fail_count])
	quit(int(fail_count > 0))
