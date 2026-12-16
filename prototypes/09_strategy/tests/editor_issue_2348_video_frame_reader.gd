# 圧縮動画の独立リーダーを、元ファイルからの非ブロッキング読み取りで試す。
# 入力は自作番号付きMP4の隔離コピー。製品の画面・音声出力・作品は使わない。
extends SceneTree

const READER_PATH := "res://scripts/strategy/cutscene_video_frame_reader.gd"
const FRAME_SIZE := Vector2i(160, 90)
const FRAME_BYTES := 21600
const INPUT_SHA := "cb1540d36cec9add31f78884c6884aba3c4ae3f77d019a36391f1d1ab50bf03e"
const LIMIT_MS := 6500
var _checked := 0
var _failed := 0
var _max_pump_usec := 0


# 遅延呼び出しでヘッドレス実行の準備を終えてから始める。
func _initialize() -> void:
	_run.call_deferred()


# 確認した条件と失敗理由を記録する。
func _check(value: bool, label: String) -> bool:
	_checked += 1
	if not value:
		_failed += 1
		print("NG ", label)
	return value


# 終了コードを成功件数・失敗件数と一致させる。
func _finish() -> void:
	print("EX2348_VIDEO_READER 成功 %d、失敗 %d" % [_checked - _failed, _failed])
	quit(int(_failed > 0))


# 画像のY平面だけから合成素材のフレーム番号を読む。
func _encoded_index(frame: Dictionary) -> int:
	var pixels: PackedByteArray = frame.get("pixels", PackedByteArray())
	if pixels.size() != FRAME_BYTES or frame.get("size") != FRAME_SIZE:
		return -1
	var index := 0
	for bit in 12:
		if pixels[12 * FRAME_SIZE.x + 12 + 12 * bit] > 180:
			index |= 1 << bit
	return index


# この短い検体で、非同期ポンプが子の完了まで止まらないことを観察する。
func _timed_pump(reader) -> void:
	var before := Time.get_ticks_usec()
	reader.pump()
	_max_pump_usec = maxi(_max_pump_usec, Time.get_ticks_usec() - before)


# 最後の参照を外しても所有していた子を残さず、枠を使い直せる。
func _drop_active(implementation: Script, source: String, ffmpeg: String) -> void:
	var abandoned = implementation.new()
	if not _check(abandoned.open(source, 0.0, FRAME_SIZE, ffmpeg) == OK
			and await _wait_depth(abandoned, 4), "所有参照を外す前に満杯の子を用意"):
		abandoned.cancel()
		return
	var owned: int = abandoned.get("_pid")
	print("EX2348_OWNED_DROPPED=", owned)
	abandoned = null
	await process_frame
	var running := OS.is_process_running(owned)
	# 壊れている版の対照でなお残っていたときも、この試験自身の子だけ片付ける。
	if running:
		OS.kill(owned)
	var next_reader = implementation.new()
	var reopened: Error = next_reader.open(source, 0.0, FRAME_SIZE, ffmpeg)
	if reopened == OK:
		print("EX2348_OWNED_REOPEN=", next_reader.get("_pid"))
	next_reader.cancel()
	_check(not running and reopened == OK, "参照を外すだけで自分の子を片付け、次の起動を許す")


# UIイベントを待ちながら、所定の枠がそろうか確認する。
func _wait_depth(reader, target: int) -> bool:
	var deadline := Time.get_ticks_msec() + LIMIT_MS
	while Time.get_ticks_msec() < deadline:
		_timed_pump(reader)
		var stats: Dictionary = reader.stats()
		if int(stats.queued_frames) >= target:
			return true
		if StringName(stats.state) != &"reading":
			return false
		await process_frame
	return false


# EOFまで順に読み取り、余ったデータや枠超過を見逃さない。
func _read_tail(reader) -> Dictionary:
	var frames: Array[int] = []
	var ordinals: Array[int] = []
	var in_budget := true
	var deadline := Time.get_ticks_msec() + LIMIT_MS
	while Time.get_ticks_msec() < deadline:
		_timed_pump(reader)
		var progress: Dictionary = reader.stats()
		in_budget = in_budget and int(progress.buffered_bytes) <= 4 * FRAME_BYTES
		var frame: Dictionary = reader.take_frame()
		while not frame.is_empty():
			frames.append(_encoded_index(frame))
			ordinals.append(int(frame.index))
			frame = reader.take_frame()
		if progress.state != &"reading":
			return {"frames": frames, "ordinals": ordinals, "in_budget": in_budget}
		await process_frame
	return {"frames": frames, "ordinals": ordinals, "in_budget": in_budget}


# 指定時刻、満杯、取消、EOFを実FFmpegの入口から確かめる。
func _run() -> void:
	if not _check(OS.get_name() == "Windows" and AudioServer.get_driver_name() == "Dummy",
			"Windowsと実Dummy音声を使う"):
		_finish()
		return
	var sandbox := OS.get_environment("EX2348_TEST_ROOT").replace("\\", "/").simplify_path().to_lower()
	var user_dir := ProjectSettings.globalize_path("user://").replace("\\", "/").simplify_path().to_lower()
	var source := OS.get_environment("EX2348_TEST_SOURCE")
	var ffmpeg := OS.get_environment("EX2348_TEST_FFMPEG")

	# 表紙の追加対照も、専用ユーザーデータと合成ファイルの指定が成立しているときだけ行う。
	if "--cover-only" in OS.get_cmdline_user_args():
		var folder := OS.get_environment("EX2348_TEST_COVER_DIR").replace("\\", "/").simplify_path()
		if _check(not sandbox.is_empty() and user_dir.begins_with(sandbox + "/appdata/")
				and folder.to_lower() == sandbox + "/cover-fixtures" and FileAccess.file_exists(ffmpeg),
				"表紙試験用の隔離領域と既存FFmpeg"):
			var candidate: Script = load(READER_PATH)
			if _check(candidate != null and candidate.can_instantiate(), "独立リーダーを読み込める"):
				await _cover_only(candidate, ffmpeg, folder)
		_finish()
		return
	if not _check(not sandbox.is_empty() and user_dir.begins_with(sandbox + "/appdata/")
			and source.replace("\\", "/").simplify_path().to_lower().begins_with(sandbox + "/")
			and FileAccess.get_sha256(source) == INPUT_SHA and FileAccess.file_exists(ffmpeg),
			"独立user://、隔離された番号入り動画、既存FFmpegだけを使う"):
		_finish()
		return
	if not _check(ResourceLoader.exists(READER_PATH), "独立した圧縮動画リーダーがまだない"):
		_finish()
		return
	var implementation: Script = load(READER_PATH)
	if not _check(implementation != null and implementation.can_instantiate(), "GDScript部品を読み込める"):
		_finish()
		return
	if "--drop-only" in OS.get_cmdline_user_args():
		await _drop_active(implementation, source, ffmpeg)
		_finish()
		return
	var reader = implementation.new()
	var rival = implementation.new()
	var fixture_dir := ProjectSettings.globalize_path("user://video-reader-2348")
	if not _check(DirAccess.make_dir_recursive_absolute(fixture_dir) == OK,
			"壊れた入力専用の隔離場所を作る"):
		_finish()
		return
	var bad := fixture_dir.path_join("broken.mp4")
	var bad_file := FileAccess.open(bad, FileAccess.WRITE)
	if not _check(bad_file != null, "不正な自作入力を作れる"):
		_finish()
		return
	bad_file.store_string("synthetic non-container input")
	bad_file.close()

	var invalid_params := true
	for invalid in ["../movie.mp4", "https://example.invalid/a.mp4",
			source.get_base_dir().path_join("./" + source.get_file()), source + ":stream", source + ".missing"]:
		invalid_params = reader.open(invalid, 0.0, FRAME_SIZE, ffmpeg) != OK and invalid_params
	_check(invalid_params and reader.open(source, INF, FRAME_SIZE, ffmpeg) != OK
			and reader.open(source, -0.25, FRAME_SIZE, ffmpeg) != OK
			and reader.open(source, 0.0, Vector2i(161, 90), ffmpeg) != OK
			and reader.open(source, 0.0, Vector2i(1922, 1080), ffmpeg) != OK
			and reader.open(source, 0.0, Vector2i(16384, 16384), ffmpeg) != OK
			and int(reader.get("_pid")) == 0, "不正・ネット形式・非正規・寸法・時刻を起動前に拒否")

	if not _check(reader.open(source, 31.0, FRAME_SIZE, ffmpeg) == OK
			and await _wait_depth(reader, 4), "31秒から圧縮元を開いて4枠を用意できる"):
		print("PREFILL ", reader.stats())
		reader.cancel()
		_finish()
		return
	var first_pid: int = reader.get("_pid")
	print("EX2348_OWNED_FIRST=", first_pid)
	_check(first_pid > 0 and rival.open(source, 0.0, FRAME_SIZE, ffmpeg) == ERR_BUSY
			and int(rival.get("_pid")) == 0, "同時には独立リーダー1本だけ")
	for ignored in 12:
		_timed_pump(reader)
		await process_frame
	var held: Dictionary = reader.stats()
	_check(int(held.queued_frames) == 4 and int(held.pending_bytes) == 0 and int(held.buffered_bytes) == 4 * FRAME_BYTES
			and int(held.decoded_frames) == 4 and int(reader.get("_pid")) == first_pid,
			"満杯では同じ子を維持し、追加のデコード済みデータを取り込まない")
	var first: Dictionary = reader.take_frame()
	_check(first.get("index") == 0 and first.get("format") == &"yuv420p" and _encoded_index(first) == 930, "31秒の先頭番号をY平面から照合")
	_check(await _wait_depth(reader, 4) and int(reader.get("_pid")) == first_pid
			and int(reader.stats().decoded_frames) == 5, "1枠取り出すと同じ子から直後のフレームを補充")
	var observed: Array[int] = []
	var ordinals: Array[int] = []
	for ignored in 4:
		var item: Dictionary = reader.take_frame()
		observed.append(_encoded_index(item))
		ordinals.append(int(item.get("index", -1)))
	_check(observed == [931, 932, 933, 934] and ordinals == [1, 2, 3, 4],
			"再開後も順番が保たれ、フレームが重複しない")
	_check(await _wait_depth(reader, 4), "満杯中のキャンセル対照を用意")
	reader.cancel()
	reader.cancel()
	_check(reader.stats().state == &"cancelled" and reader.take_frame().is_empty()
			and int(reader.stats().buffered_bytes) == 0 and int(reader.get("_pid")) == 0,
			"満杯の取消で待機・旧フレーム・子の所有権を解除し、再取消も安全")

	if _check(rival.open(source, 119.8, FRAME_SIZE, ffmpeg) == OK, "取消後に別の個体で終端へシークできる"):
		var tail_pid: int = rival.get("_pid")
		print("EX2348_OWNED_TAIL=", tail_pid)
		var tail := await _read_tail(rival)
		var last: Dictionary = rival.stats()
		_check(tail.frames == [3594, 3595, 3596, 3597, 3598, 3599] and tail.ordinals == [0, 1, 2, 3, 4, 5]
				and tail.in_budget and last.state == &"eof" and int(last.exit_code) == 0 and int(rival.get("_pid")) == 0
				and rival.take_frame().is_empty(), "末尾の残り6フレームを排出して正常EOF")
	rival.cancel()

	if _check(reader.open(bad, 0.0, FRAME_SIZE, ffmpeg) == OK, "形式名は正しくても壊れた合成ファイルを試せる"):
		print("EX2348_OWNED_BAD=", reader.get("_pid"))
		var broken_data := await _read_tail(reader)
		var broken: Dictionary = reader.stats()
		_check(broken_data.frames.is_empty() and broken.state == &"error" and broken.failure == &"decoder_exit"
				and int(broken.exit_code) != 0 and int(broken.diagnostic_bytes) <= 65536
				and int(reader.get("_pid")) == 0, "壊れたMP4をほどよい診断で安全に停止")
	reader.cancel()

	# 途中データで子が正常終了する端だけは、固定幅を崩さず状態機械へ合成入力する。
	var partial = implementation.new()
	partial.set("_frame_bytes", 4)
	partial.call("_append_bytes", PackedByteArray([16, 17]))
	_check(partial.take_frame().is_empty() and int(partial.stats().pending_bytes) == 2,
			"短く届いた分を保持するが、境界に達するまでは渡さない")
	partial.call("_append_bytes", PackedByteArray([18, 19]))
	_check(partial.take_frame().get("pixels") == PackedByteArray([16, 17, 18, 19]),
			"分割入力から欠落や埋め草なしで1枚を組み立てる")
	partial.call("_append_bytes", PackedByteArray([16, 16, 16]))
	partial.call("_on_eof", 0)
	_check(partial.stats().state == &"error" and partial.stats().failure == &"partial_frame"
			and partial.take_frame().is_empty(), "途中フレームを正常EOFや完成フレームと混同しない")

	var noise = implementation.new()
	var within: bool = noise.call("_record_diagnostic", 65536)
	var exceeds: bool = noise.call("_record_diagnostic", 1)
	_check(within and not exceeds and noise.stats().failure == &"diagnostic_limit"
			and int(noise.stats().diagnostic_bytes) == 65536, "stderrの上限ちょうどと1バイト超を区別")
	await _drop_active(implementation, source, ffmpeg)
	print("EX2348_PUMP_WALL_MAX_USEC=", _max_pump_usec)
	_check(_max_pump_usec > 0 and _max_pump_usec < 250000,
			"実パイプを有界に読んだ各呼び出しが、この検体では完了待ちで停止しない")
	var fixtures := DirAccess.get_files_at(fixture_dir)
	_check(FileAccess.get_sha256(source) == INPUT_SHA
			and fixtures == PackedStringArray(["broken.mp4"]) and DirAccess.get_directories_at(fixture_dir).is_empty(),
			"入力SHAを維持し画素の連番・音声やその他の素材を生成しない")
	_finish()

# 試験片の読取は4コマだけ。表紙が映像に混ざらないことを実リーダーの画素で確かめる。
func _cover_stream_frames(implementation: Script, path: String, ffmpeg: String) -> Dictionary:
	var reader = implementation.new()
	var size := Vector2i(32, 16)
	var frames: Array[PackedByteArray] = []
	var limit := Time.get_ticks_msec() + LIMIT_MS
	var indices_ok := true
	var bounded := true
	var opened: Error = reader.open(path, 0.0, size, ffmpeg)
	if opened != OK:
		reader.cancel()
		return {"state": &"rejected", "frames": frames}
	while Time.get_ticks_msec() < limit:
		reader.pump()
		var info: Dictionary = reader.stats()
		var retained := int(info.get("buffered_bytes", -1))
		bounded = bounded and retained >= 0 and retained <= 3072
		var frame: Dictionary = reader.take_frame()
		while not frame.is_empty():
			var pixels: PackedByteArray = frame.get("pixels", PackedByteArray())
			indices_ok = indices_ok and int(frame.get("index", -1)) == frames.size() and pixels.size() == 768
			indices_ok = indices_ok and frame.get("size") == size and frame.get("format") == &"yuv420p"
			frames.append(pixels)
			if frames.size() > 4:
				reader.cancel()
				return {"state": &"extra_frames", "frames": frames}
			frame = reader.take_frame()
		if info.state != &"reading":
			return {"state": info.state, "failure": info.failure, "frames": frames, "indices_ok": indices_ok, "bounded": bounded}
		await process_frame
	reader.cancel()
	return {"state": &"probe_timeout", "frames": frames}


# 表紙と映像が別のストリームにある同一素材を、表紙なし版と比較する。
func _cover_only(implementation: Script, ffmpeg: String, folder: String) -> void:
	var names := PackedStringArray(["plain-h264.mp4", "cover-h264.mp4", "cover-only.mp4", "mpeg4-part2.mp4"])
	var expected_files := DirAccess.get_files_at(folder)
	var hashes: Array[String] = []
	for name: String in names:
		var fingerprint := FileAccess.get_sha256(folder.path_join(name))
		if not _check(not fingerprint.is_empty(), "自作動画の対照が揃っている：" + name):
			return
		hashes.append(fingerprint)
	if not _check(hashes[0] != hashes[1], "表紙の有無で元MP4の内容は異なる"):
		return
	var normal: Dictionary = await _cover_stream_frames(implementation, folder.path_join(names[0]), ffmpeg)
	if not _check(normal.state == &"eof" and normal.frames.size() == 4 and normal.indices_ok and normal.bounded,
			"表紙なしH.264は4枚・固定4枠・連番のまま"):
		return
	var covered: Dictionary = await _cover_stream_frames(implementation, folder.path_join(names[1]), ffmpeg)
	_check(covered.state == &"eof" and covered.frames == normal.frames
			and covered.get("indices_ok", false) and covered.get("bounded", false),
			"先頭の表紙を飛ばし、表紙なしと同じ映像4枚：" + String(covered.state))
	for index: int in [2, 3]:
		var negative: Dictionary = await _cover_stream_frames(implementation, folder.path_join(names[index]), ffmpeg)
		_check(negative.state in [&"error", &"rejected"] and negative.frames.is_empty(), "映像がない／非H.264は表示しない：" + names[index])
	var unchanged := DirAccess.get_files_at(folder) == expected_files
	for index: int in names.size():
		unchanged = unchanged and FileAccess.get_sha256(folder.path_join(names[index])) == hashes[index]
	_check(unchanged, "元MP4のSHAと素材フォルダーが不変")
