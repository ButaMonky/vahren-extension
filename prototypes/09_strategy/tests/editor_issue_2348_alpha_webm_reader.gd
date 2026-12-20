# #2348の透過Reader。まず旧入口のRED、次に標準NUTヘッダーの境界を純入力で確認する。
# 実素材のReader試験は別ステップで追加し、この段階では全体合格を報告しない。
extends SceneTree

const READER_PATH := "res://scripts/strategy/cutscene_video_frame_reader.gd"
const PARSER_PATH := "res://scripts/strategy/cutscene_video_nut_packet.gd"
const MAGIC := "6e75742f6d756c74696d6564696120636f6e7461696e657200"
const MAIN := "4e4d7a561f5f04ad19030181ff7f010183f400a000060001000000817f0005c7d61f"
const STREAM := "4e5311405bf2f9db1800000459340b08000e83f40000000020100101008a49fd23"
const SYNC := "4e4be4adeeca456906000000000000"
const FIRST := "002981fb408a00"
const SECOND := "0069828e008a00d2f4f17b"
var _count := 0
var _failures := 0

func _initialize() -> void:
	_run.call_deferred()

# ラベルを残し、機械条件が不足した試験を合格にしない。
func _expect(ok: bool, label: String) -> bool:
	_count += 1
	if not ok:
		_failures += 1
		print("FAIL ", label)
	return ok

# 制御した分割でsmall headerを入れる。ここでは画素をメモリに作らない。
func _feed(parser: Variant, bytes: PackedByteArray, chunk: int) -> Error:
	var offset := 0
	while offset < bytes.size():
		var want: int = parser.wanted_header_bytes()
		if want <= 0:
			return ERR_INVALID_DATA
		var end := mini(offset + mini(chunk, want), bytes.size())
		var status: Error = parser.consume_header(bytes.slice(offset, end))
		if status != OK:
			return status
		offset = end
	return OK

# 旧Reader不在ではなく、旧Readerの透過入口だけがない状態をREDにする。
func _run() -> void:
	var mode := OS.get_cmdline_user_args()
	if "--parser-timing-only" in mode:
		_parser_timing()
		return
	if "--media-windows" in mode:
		await _windows_alpha_media()
		return
	if "--reader-assembly-only" in mode:
		_reader_assembly()
		return
	if "--reader-entry-red" in mode:
		if not _expect(OS.get_name() == "Windows" and AudioServer.get_driver_name() == "Dummy", "windows_real_dummy"):
			quit(2)
			return
		print("AUDIO_DRIVER=", AudioServer.get_driver_name())
		var rs := load(READER_PATH) as Script
		if not _expect(rs != null and rs.can_instantiate(), "reader_load"):
			quit(2)
			return
		var reader: Variant = rs.new()
		_expect(reader.has_method("open_alpha_webm"), "RED_ALPHA_ENTRY_ABSENT")
		quit(0 if _failures == 0 else 1)
		return
	if not "--parser-only" in mode:
		print("NOT_YET_MEASURED: real Windows Reader A/B/C and child ownership")
		quit(2)
		return
	var ps := load(PARSER_PATH) as Script
	if not _expect(ps != null and ps.can_instantiate(), "NUT_HELPER_LOAD"):
		quit(1)
		return
	var start := (MAGIC + MAIN + STREAM + SYNC).hex_decode()
	for chunk in [1, 7, 64]:
		var head: Variant = ps.new(Vector2i(32, 16))
		var idx: int = chunk
		if not _expect(_feed(head, start, idx) == OK and not head.at_boundary(), "valid_v3_initial_" + str(idx)):
			continue
		if not _expect(_feed(head, FIRST.hex_decode(), idx) == OK, "frame_header_1_" + str(idx)):
			continue
		var packet: Dictionary = head.packet_meta()
		_expect(packet == {"pts": 15808, "time_base_num": 1, "time_base_den": 64000, "bytes": 1280},
				"first_same_packet_metadata_" + str(idx))
		_expect(head.finish_packet(1280) == OK and head.at_boundary(), "initial_header_once_is_enough_" + str(idx))
		_expect(_feed(head, (MAIN + STREAM + SECOND).hex_decode(), idx) == OK, "compatible_repeat_and_frame_crc_" + str(idx))
		packet = head.packet_meta()
		_expect(int(packet.get("pts", 0)) == 18176 and int(packet.get("bytes", 0)) == 1280,
				"second_same_packet_metadata_" + str(idx))
		_expect(head.finish_packet(1279) != OK and head.packet_meta().is_empty() and not head.at_boundary(),
				"incomplete_packet_never_output_" + str(idx))
	var corrupted := start.duplicate()
	corrupted[corrupted.size() - 1] ^= 1
	var bad: Variant = ps.new(Vector2i(32, 16))
	_expect(_feed(bad, corrupted, 7) != OK and bad.packet_meta().is_empty(), "bad_metadata_crc")
	var mismatch: Variant = ps.new(Vector2i(34, 16))
	_expect(_feed(mismatch, start, 7) != OK and mismatch.packet_meta().is_empty(), "declared_dimensions_mismatch")
	print("EX2348_ALPHA_PARSER_CONTRACT_ONLY ", _count - _failures, "/", _count)
	quit(0 if _failures == 0 else 1)


# Readerの画素組立を直接またぐ純試験。実プロセス/製品入口のA/B/Cとは別結果。
func _reader_assembly() -> void:
	var rs := load(READER_PATH) as Script
	var hs := load(PARSER_PATH) as Script
	if not _expect(rs != null and rs.can_instantiate() and hs != null and hs.can_instantiate(), "assembly_script_loads"):
		quit(2)
		return
	var reader: Variant = rs.new()
	var shape := Vector2i(32, 16)
	reader._alpha = true
	reader._nut = hs.new(shape)
	reader._generation = 7
	reader._begin_read(shape, 1280)
	_expect(reader._queue_limit() == 2 and reader.stats().buffered_bytes == 0, "assembly_alpha_limit")
	var headers := (MAGIC + MAIN + STREAM + SYNC + FIRST).hex_decode()
	for at in headers.size():
		reader._append_bytes(headers.slice(at, at + 1))
	var pixels := PackedByteArray()
	pixels.resize(1280)
	pixels.fill(85)
	pixels[1040] = 43
	reader._append_bytes(pixels.slice(0, 1279))
	_expect(reader.take_frame().is_empty() and reader.stats().pending_bytes == 1279, "assembly_partial_never_outputs")
	reader._append_bytes(pixels.slice(1279))
	var second_header := (MAIN + STREAM + SECOND).hex_decode()
	for at in second_header.size():
		reader._append_bytes(second_header.slice(at, at + 1))
	reader._append_bytes(pixels.slice(0, 1279))
	var mixed: Dictionary = reader.stats()
	_expect(mixed.queued_frames == 1 and mixed.pending_bytes == 1279 and mixed.buffered_bytes == 2559,
			"assembly_one_complete_and_one_partial")
	reader._append_bytes(pixels.slice(1279))
	var full: Dictionary = reader.stats()
	_expect(full.queued_frames == 2 and full.pending_bytes == 0 and full.buffered_bytes == 2560,
			"assembly_both_frames_fit_two_slots")
	var f: Dictionary = reader.take_frame()
	_expect(f.get("format") == &"yuva420p" and f.get("index") == 0 and f.get("size") == shape and f.get("generation") == 7,
			"assembly_alpha_format_and_generation")
	var observed: PackedByteArray = f.get("pixels", PackedByteArray())
	_expect(f.get("pts") == 15808 and f.get("time_base_num") == 1 and f.get("time_base_den") == 64000 \
			and observed.size() == 1280 and observed[1040] == 43, "assembly_same_packet_pts_alpha")
	var second_frame: Dictionary = reader.take_frame()
	_expect(second_frame.get("index") == 1 and second_frame.get("pts") == 18176 \
			and second_frame.get("generation") == 7 and reader.take_frame().is_empty()
			and reader.stats().buffered_bytes == 0, "assembly_slot_transfer_order_and_release")
	reader.cancel()
	_expect(reader.take_frame().is_empty() and reader.stats().buffered_bytes == 0 and reader.stats().state == &"cancelled",
			"assembly_no_owned_child_cancel_clears")
	var raw: Variant = rs.new()
	raw._begin_read(shape, 768)
	raw._append_bytes(pixels.slice(0, 767))
	_expect(raw.take_frame().is_empty() and raw._queue_limit() == 4, "assembly_raw_4_and_partial")
	raw._append_bytes(pixels.slice(767, 768))
	var old: Dictionary = raw.take_frame()
	_expect(old.size() == 4 and old.get("index") == 0 and old.get("format") == &"yuv420p" \
			and old.get("size") == shape and old.get("pixels") == pixels.slice(0, 768), "assembly_old_i420_shape")
	var webm := "1a45dfa3874282847765626d".hex_decode()
	var fake := "1a45dfa38b4282886d6174726f736b61".hex_decode()
	var in_void := "1a45dfa389ec87776d7765626d00".hex_decode()
	_expect(rs._has_webm_doctype(webm), "webm_actual_doctype")
	_expect(not rs._has_webm_doctype(fake) and not rs._has_webm_doctype(in_void), "webm_not_extension_or_substring")
	var broken: Variant = rs.new()
	broken._alpha = true
	broken._nut = hs.new(shape)
	broken._begin_read(shape, 1280)
	broken._append_bytes("00".hex_decode())
	_expect(broken.take_frame().is_empty() and broken.stats().state == &"reading", "fake_header_unfinished_no_output")
	for i in 24:
		broken._append_bytes("00".hex_decode())
	_expect(broken.take_frame().is_empty() and broken.stats().state == &"error", "fake_header_rejected_zero_output")
	print("EX2348_ALPHA_ASSEMBLY_CONTRACT_ONLY ", _count - _failures, "/", _count)
	quit(0 if _failures == 0 else 1)


# 外部検証済み合成素材を、今回初めて製品Readerの公開入口で照合する。
const MEDIA_SIZE := Vector2i(32, 16)
const MEDIA_BYTES := 1280
const MEDIA_POLL_MS := 6500
const MEDIA_TOTAL_MS := 28500
const A_SHA := "86ee2a91c57ab594d86193601c117e372fdd204992979bfd4582cacef619e743"
var _media_deadline := 0
var _owned_pids: Array[int] = []


# 切り取ったPTSと画素を同じtakeで取得し、試験側にも画素コピーを貯めない。
func _observe_alpha(reader: Variant, max_frames: int) -> Dictionary:
	var result: Array[Dictionary] = []
	var deadline := mini(_media_deadline, Time.get_ticks_msec() + MEDIA_POLL_MS)
	var bounds := true
	var shape_ok := true
	var peak := 0
	while Time.get_ticks_msec() < deadline:
		reader.pump()
		var stats: Dictionary = reader.stats()
		var queued := int(stats.queued_frames)
		var pending := int(stats.pending_bytes)
		var bytes := int(stats.buffered_bytes)
		bounds = bounds and queued + int(pending > 0) <= 2 and bytes >= 0 and bytes <= 2 * MEDIA_BYTES \
				and bytes == queued * MEDIA_BYTES + pending and int(stats.diagnostic_bytes) <= 65536
		peak = maxi(peak, bytes)
		var frame: Dictionary = reader.take_frame()
		while not frame.is_empty():
			var raw: PackedByteArray = frame.get("pixels", PackedByteArray())
			shape_ok = shape_ok and frame.get("format") == &"yuva420p" and frame.get("size") == MEDIA_SIZE \
					and int(frame.get("index", -1)) == result.size() and raw.size() == MEDIA_BYTES and frame.size() == 8
			var luma := -1
			var alpha := -1
			var uniform := false
			if raw.size() == MEDIA_BYTES:
				luma = raw[16 + 8 * 32]
				alpha = raw[768 + 16 + 8 * 32]
				uniform = true
				for at: int in range(768, MEDIA_BYTES):
					if raw[at] != alpha:
						uniform = false
						break
			result.append({"pts": int(frame.get("pts", -1)), "num": int(frame.get("time_base_num", 0)),
					"den": int(frame.get("time_base_den", 0)), "generation": int(frame.get("generation", -1)),
					"size": raw.size(), "y": luma, "alpha": alpha, "alpha_uniform": uniform})
			if result.size() > max_frames:
				return {"rows": result, "bounds": bounds, "shape": shape_ok, "peak": peak, "stats": stats,
						"terminal": false}
			frame = reader.take_frame()
		if stats.state in [&"eof", &"error", &"cancelled"]:
			return {"rows": result, "bounds": bounds, "shape": shape_ok, "peak": peak, "stats": stats,
					"terminal": true}
		await process_frame
	return {"rows": result, "bounds": bounds, "shape": shape_ok, "peak": peak, "stats": reader.stats(),
			"terminal": false}


# 入力の既知PTSはms。時刻基準を先に丸めず、固定された小さな試料範囲で整数照合。
func _media_expected(observed: Dictionary, stamps: Array, alphas: Array, ys: Array, generation: int) -> bool:
	if not observed.terminal or not observed.bounds or not observed.shape or observed.rows.size() != stamps.size() \
			or observed.stats.state != &"eof" or int(observed.stats.exit_code) != 0:
		return false
	for at: int in stamps.size():
		var row: Dictionary = observed.rows[at]
		var n := int(row.num)
		var d := int(row.den)
		var p := int(row.pts)
		if n <= 0 or n > 1000000 or d <= 0 or d > 1000000 or p < 0 or p > 1000000000 \
				or p * n * 1000 != int(stamps[at]) * d or row.generation != generation \
				or row.alpha != alphas[at] or row.y != ys[at] or not row.alpha_uniform:
			return false
	return true


# ログに素材パス・stderr本文・画像を出さず、判定前に観測値と終端を採る。
func _media_evidence(label: String, obs: Dictionary) -> void:
	print("EX2348_ALPHA_EVIDENCE ", label, " ", JSON.stringify(obs))


# 子を起動できた時点の所有PIDを記録する。途中失敗時にも取りこぼさない。
func _record_media_pid(reader: Variant, label: String) -> int:
	var pid := int(reader.get("_pid"))
	if pid > 0:
		_owned_pids.append(pid)
		print("EX2348_ALPHA_OWNED ", label, " ", pid)
	return pid


# 実際の公開cancelとpumpだけで退出を待つ。テストも通常PID終了APIへは渡さない。
func _cancel_media(reader: Variant) -> Dictionary:
	reader.cancel()
	var empty := true
	var deadline := Time.get_ticks_msec() + MEDIA_POLL_MS
	while Time.get_ticks_msec() < deadline:
		empty = empty and reader.take_frame().is_empty() and int(reader.stats().buffered_bytes) == 0
		if reader.stats().state != &"stopping":
			break
		reader.pump()
		await process_frame
	return {"discarded": empty, "stats": reader.stats(), "pid": int(reader.get("_pid"))}


# 入力を複製した読取専用の試料と個別 user:// だけを許す。
func _windows_alpha_media() -> void:
	var sandbox := OS.get_environment("EX2348_ALPHA_ROOT").replace("\\", "/").simplify_path()
	var fixture_dir := sandbox.path_join("alpha-fixtures")
	var user_dir := ProjectSettings.globalize_path("user://").replace("\\", "/").simplify_path()
	var ffmpeg := OS.get_environment("EX2348_TEST_FFMPEG")
	var files := PackedStringArray(["audio-leading.webm", "tag-only.webm", "true-a255.webm"])
	var expected_hashes := [A_SHA, OS.get_environment("EX2348_ALPHA_C_SHA"), OS.get_environment("EX2348_ALPHA_B_SHA")]
	if not _expect(OS.get_name() == "Windows" and AudioServer.get_driver_name() == "Dummy" and sandbox.is_absolute_path() \
			and user_dir.to_lower().begins_with(sandbox.to_lower() + "/userdata/") and FileAccess.file_exists(ffmpeg) \
			and DirAccess.get_files_at(fixture_dir) == files and DirAccess.get_directories_at(fixture_dir).is_empty(),
			"media_windows_dummy_and_private_fixtures"):
		quit(2)
		return
	var hashes_ok := true
	for at: int in files.size():
		hashes_ok = hashes_ok and String(expected_hashes[at]).length() == 64 \
				and FileAccess.get_sha256(fixture_dir.path_join(files[at])) == expected_hashes[at]
	var script := load(READER_PATH) as Script
	if not _expect(hashes_ok and script != null and script.can_instantiate(), "media_exact_fixture_hashes_and_reader"):
		quit(2)
		return
	var a := fixture_dir.path_join(files[0])
	var c := fixture_dir.path_join(files[1])
	var b := fixture_dir.path_join(files[2])
	_media_deadline = Time.get_ticks_msec() + MEDIA_TOTAL_MS
	var reader: Variant = script.new()
	var rival: Variant = script.new()
	var ok := await _real_positive(reader, a, ffmpeg, "A_audio_leads", 101000, 247000,
			[247, 284, 359, 432, 613, 700], [0, 43, 88, 128, 195, 255], [48, 72, 96, 120, 144, 168])
	if ok:
		ok = await _real_positive(reader, b, ffmpeg, "B_physical_alpha_all_255", 31000, 31000,
				[31, 119, 203], [255, 255, 255], [48, 72, 96])
	if ok:
		ok = await _real_tag_rejection(reader, c, ffmpeg)
	if ok:
		ok = await _real_full_cancel_seek(reader, rival, a, ffmpeg)
	# 異常時も、次の試験に進まず、現在の所有子だけを片付ける。
	if int(reader.get("_pid")) > 0:
		_media_evidence("cleanup_reader", await _cancel_media(reader))
	if int(rival.get("_pid")) > 0:
		_media_evidence("cleanup_rival", await _cancel_media(rival))
	_check_media_final(reader, rival, fixture_dir, files, expected_hashes)
	print("EX2348_ALPHA_WINDOWS_READER ", _count - _failures, "/", _count)
	quit(0 if ok and _failures == 0 else 1)


# 比較A/Bでは同じ公開入口を既知寸法と元時刻で呼び、正常EOFまで取る。
func _real_positive(reader: Variant, path: String, ffmpeg: String, label: String, origin: int, video: int,
		stamps: Array, alphas: Array, ys: Array) -> bool:
	var opened: Error = reader.open_alpha_webm(path, MEDIA_SIZE, ffmpeg, origin, video, 0, 0)
	if not _expect(opened == OK and _record_media_pid(reader, label) > 0, label + "_public_open"):
		return false
	var generation := int(reader.get("_generation"))
	var obs := await _observe_alpha(reader, stamps.size())
	_media_evidence(label, obs)
	return _expect(generation > 0 and _media_expected(obs, stamps, alphas, ys, generation) \
			and int(reader.get("_pid")) == 0, label + "_same_packet_pts_alpha_and_clean_eof")


# Cは拡張子では落とさず、実デコーダーのタグだけの入力を1枚も返さず拒否する。
func _real_tag_rejection(reader: Variant, path: String, ffmpeg: String) -> bool:
	var opened: Error = reader.open_alpha_webm(path, MEDIA_SIZE, ffmpeg, 31000, 31000, 0, 0)
	if not _expect(opened == OK and _record_media_pid(reader, "C_tag_but_no_alpha") > 0, "C_observes_decoder"):
		return false
	var obs := await _observe_alpha(reader, 0)
	_media_evidence("C_tag_but_no_alpha", obs)
	return _expect(obs.terminal and obs.bounds and obs.rows.is_empty() and obs.stats.state == &"error" \
			and obs.stats.failure == &"decoder_exit" and int(obs.stats.exit_code) not in [-1, 0] \
			and int(reader.get("_pid")) == 0, "C_rejected_zero_frames_not_eof")


# 既存Aで2枠満杯にし、生きた子の正の退出を計測してからだけシーク再開する。
func _real_full_cancel_seek(reader: Variant, rival: Variant, source: String, ffmpeg: String) -> bool:
	var opened: Error = reader.open_alpha_webm(source, MEDIA_SIZE, ffmpeg, 101000, 247000, 0, 0)
	if not _expect(opened == OK, "cancel_open_same_A_fixture"):
		return false
	var old_pid := _record_media_pid(reader, "D_live_old")
	var old_generation := int(reader.get("_generation"))
	var deadline := mini(_media_deadline, Time.get_ticks_msec() + MEDIA_POLL_MS)
	while int(reader.stats().queued_frames) < 2 and reader.stats().state == &"reading" and Time.get_ticks_msec() < deadline:
		reader.pump()
		await process_frame
	var full: Dictionary = reader.stats()
	var alive := old_pid > 0 and OS.is_process_running(old_pid)
	for tick: int in 4:
		if not alive:
			break
		reader.pump()
		await process_frame
	var held: Dictionary = reader.stats()
	print("EX2348_ALPHA_D_HELD ", JSON.stringify({"live": alive, "full": full, "held": held}))
	if not _expect(alive and OS.is_process_running(old_pid) and full.state == &"reading" \
			and held.state == &"reading" and held.queued_frames == 2 and held.decoded_frames == 2 \
			and full.queued_frames == 2 and held.pending_bytes == 0 and held.buffered_bytes == 2560,
			"D_live_full_two_no_growth"):
		return false
	var busy: Error = rival.open_alpha_webm(source, MEDIA_SIZE, ffmpeg, 101000, 247000, 80000, 37000)
	if not _expect(busy == ERR_BUSY and int(rival.get("_pid")) == 0, "D_no_second_owner_before_cancel"):
		_record_media_pid(rival, "unexpected_rival")
		return false
	reader.cancel()
	var state_after_cancel: StringName = reader.stats().state
	var rejected := true
	if state_after_cancel == &"stopping":
		rejected = rival.open_alpha_webm(source, MEDIA_SIZE, ffmpeg, 101000, 247000, 80000, 37000) == ERR_BUSY \
				and int(rival.get("_pid")) == 0
		if not rejected:
			_record_media_pid(rival, "unexpected_rival_stopping")
	var stop := await _cancel_media(reader)
	_media_evidence("D_cancel", stop)
	if not _expect(rejected and stop.discarded and stop.stats.state == &"cancelled" and stop.pid == 0 \
			and int(stop.stats.exit_code) != -1 and not OS.is_process_running(old_pid),
			"D_cancel_discard_positive_exit_bounded"):
		return false
	var reopened: Error = rival.open_alpha_webm(source, MEDIA_SIZE, ffmpeg, 101000, 247000, 80000, 37000)
	if not _expect(reopened == OK and _record_media_pid(rival, "D_new_seek") > 0, "D_reopens_after_confirmed_exit"):
		return false
	var next_generation := int(rival.get("_generation"))
	var obs := await _observe_alpha(rival, 5)
	_media_evidence("D_relative_183ms_target_absolute_327ms", obs)
	return _expect(next_generation > old_generation and _media_expected(obs, [284, 359, 432, 613, 700],
			[43, 88, 128, 195, 255], [72, 96, 120, 144, 168], next_generation) \
			and int(rival.get("_pid")) == 0 and reader.take_frame().is_empty(),
			"D_relative_seek_brackets_327ms_with_284_359_and_old_zero")


# 結果後にもSHA、一時領域の入力一覧、知っている子の終了を照合する。
func _check_media_final(reader: Variant, rival: Variant, dir: String, files: PackedStringArray, hashes: Array) -> void:
	var unchanged := DirAccess.get_files_at(dir) == files and DirAccess.get_directories_at(dir).is_empty()
	for at: int in files.size():
		unchanged = unchanged and FileAccess.get_sha256(dir.path_join(files[at])) == hashes[at]
	_expect(unchanged, "media_input_sha_and_fixture_directory_unchanged")
	var clean := int(reader.get("_pid")) == 0 and int(rival.get("_pid")) == 0
	for pid: int in _owned_pids:
		clean = clean and not OS.is_process_running(pid)
	_expect(clean, "media_godot_owned_processes_clear")


# 有理PTSをmsに丸めず、stream最大PTS差のCRC条件を固定32x16の通常範囲で照合。
func _parser_timing() -> void:
	var ps := load(PARSER_PATH) as Script
	if not _expect(ps != null and ps.can_instantiate(), "timing_helper_loads"):
		quit(2)
		return
	var initial := (MAGIC + MAIN + STREAM + SYNC).hex_decode()
	var sub_ms: Variant = ps.new(Vector2i(32, 16))
	var sub_result := _feed(sub_ms, initial, 7)
	if sub_result == OK:
		sub_result = _feed(sub_ms, "002981fb418a00".hex_decode(), 3)
	_expect(sub_result == OK and sub_ms.packet_meta() == {"pts": 15809, "time_base_num": 1,
			"time_base_den": 64000, "bytes": 1280} and sub_ms.finish_packet(1280) == OK,
			"submillisecond_rational_pts_preserved_unchanged")
	var cases := [
		{"hex": "002985ef408a00", "pts": 79808, "pass": true, "name": "crc_not_required_at_exact_64000_tick_boundary"},
		{"hex": "006985f0008a00dcfcddbe", "pts": 79872, "pass": true, "name": "crc_required_over_boundary_valid_crc"},
		{"hex": "002985f0008a00", "pts": 79872, "pass": false, "name": "crc_required_over_boundary_missing"},
	]
	for row: Dictionary in cases:
		var reader: Variant = ps.new(Vector2i(32, 16))
		var start_ok: bool = _feed(reader, initial, 7) == OK and _feed(reader, FIRST.hex_decode(), 3) == OK \
				and reader.finish_packet(1280) == OK
		if not _expect(start_ok, String(row.name) + "_pinned_start"):
			continue
		var status := _feed(reader, String(row.hex).hex_decode(), 3)
		var result: Dictionary = reader.packet_meta()
		if row.pass:
			_expect(status == OK and result.get("pts") == row.pts and result.get("time_base_num") == 1 \
					and result.get("time_base_den") == 64000 and reader.finish_packet(1280) == OK, String(row.name))
		else:
			_expect(status == ERR_INVALID_DATA and result.is_empty() and reader.failure == &"missing_frame_crc", String(row.name))
	print("EX2348_ALPHA_PARSER_TIMING_ONLY ", _count - _failures, "/", _count)
	quit(0 if _failures == 0 else 1)
