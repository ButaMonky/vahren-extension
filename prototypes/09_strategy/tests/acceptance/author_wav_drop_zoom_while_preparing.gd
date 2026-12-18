# 固定2番私有。WAVを取り込んでいる間に通常のホイールで時間軸の倍率だけを変える。
# 実BoardのDrop/Control入力/編集再生資源/波形窓/履歴。headless/Dummyで物理入力・画素・音・ディスクI/Oは採点しない。
extends "res://tests/editor_issue_2349_wav_drop_first_visible.gd"

const WT_BASE := "f72c5659d4c0f6ed9353a404603366116772cbfa"
const WT_FILE := "check_wav_drop_zoom_while_preparing"
const WT_POS := preload("res://scripts/strategy/cutscene_media_position.gd")
const WT_PREP := preload("res://scripts/strategy/cutscene_wav_drop_prepared.gd")
const WT_WINDOW := 262144
const WT_START_LEVEL := 25
const WT_NEXT_LEVEL := 26
const WT_SECONDS := 120.0
const WT_PCM := 23040000

class WitnessBoard extends "res://scripts/strategy/cutscene_editor.gd":
	var watch_source := ""
	var adopts: Array[Dictionary] = []
	var end_reads: Array[Dictionary] = []

	func _adopt_wav_drop(entries: Array[Dictionary], track: Dictionary) -> bool:
		var message: Dictionary = {}
		if entries.size() == 1 and track.get("source", "") == watch_source:
			var entry: Dictionary = entries[0]
			var prepared: Dictionary = entry.get("wav_prepared", {})
			var stream := prepared.get("stream") as AudioStreamWAV
			var peaks: Variant = prepared.get("peaks")
			message = {"source": track.source, "track": String(track.id),
				"request": entry.get("wav_view", {}).duplicate(true),
				"finish": _timeline._wav_window(float(track.start), 0.0, float(track.end)),
				"verified": prepared.get("verified_pcm_snapshot", false),
				"ready_id": str(stream.get_instance_id()) if stream != null else "",
				"pcm_routed_bytes": int(prepared.get("pcm_read", -1)),
				"bytes": int(prepared.get("size", -1)), "mtime": int(prepared.get("mtime", -1)),
				"first": int(prepared.get("first", -1)), "end": int(prepared.get("end", -1)),
				"columns": int(prepared.get("columns", 0)),
				"header": int(peaks.header_bytes_read) if peaks != null else -1}
		var accepted := super._adopt_wav_drop(entries, track)
		if not message.is_empty():
			message.accepted_matching_tile = accepted
			message.seed_points = _wav_drop_seed.get("peaks") != null
			message.seed_stream = str(_wav_drop_seed.stream.get_instance_id()) if not _wav_drop_seed.is_empty() else ""
			adopts.append(message)
		return accepted

	func _refresh_audio_source_end() -> void:
		var track := _current()
		var observe: bool = _audio_source_end_info != null and not watch_source.is_empty() \
			and track.get("source", "") == watch_source
		var before := wt_id(_canvas._sounds.get(watch_source)) if observe else ""
		super._refresh_audio_source_end()
		if observe:
			end_reads.append({"track": String(track.id), "before": before,
				"after": wt_id(_canvas._sounds.get(watch_source)), "at": _audio_source_end_at})

	func wt_id(resource: Variant) -> String:
		return str(resource.get_instance_id()) if resource is AudioStreamWAV else ""

func _run() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
		or OS.get_environment("DOT2_WAV_DROP_ZOOM_PRIVATE") != WT_BASE:
		wt_hold("専用プロファイルで固定%s、headless/Dummyのみ" % WT_BASE.left(8))
		return
	root.size = Vector2i(1600, 900)
	root.gui_embed_subwindows = true
	var leaf := "user://wav-preparing-zoom-%d-%d.wav" % [OS.get_process_id(), Time.get_ticks_usec()]
	if FileAccess.file_exists(leaf) or not _fixture(leaf, RATE * 120):
		wt_hold("新規の既存公式120秒フィクスチャを用意できない")
		return
	var source := WT_PREP.resolved(leaf)
	var sha := FileAccess.get_sha256(source)
	if sha.is_empty() or FileAccess.get_size(source) != WT_PCM + 44:
		wt_hold("厳密なRIFFの長さが違う")
		return
	var ordinary := await wt_case(source, false)
	if ordinary.is_empty():
		wt_hold("同じ倍率を保つ標準取込の陽性門に未到達")
		return
	var moved := await wt_case(source, true)
	if moved.is_empty():
		wt_hold("取込コミット前の倍率変更または製品入口に未到達")
		return
	_check(FileAccess.get_sha256(source) == sha, "取込・倍率・取消・履歴がWAV原本を書き換えない")
	var lifetime := await wt2_lifetime()
	if lifetime.is_empty():
		wt_hold("同一パス・同秒・同長の置換と履歴の採点に未到達")
		return
	print("WAV_LAST_UNDO_EVIDENCE " + JSON.stringify(lifetime))
	print("WAV_ZOOM_EVIDENCE " + JSON.stringify({"base": WT_BASE, "fixture": sha,
		"steady": ordinary, "zoom_during_drop": moved,
		"measurement": "stream identity and sampled peak spans; no file I/O trace, pixels or speaker"}))
	print("%s: 成功 %d、失敗 %d" % [WT_FILE, passed, failed])
	quit(int(failed > 0))

func wt_hold(reason: String) -> void:
	print("WAV_ZOOM_HOLD " + reason)
	quit(2)

func wt_input(line: Control, at_layer: int, zoom: bool) -> Vector2:
	# 左ラベル直後かつ1フレームより手前の実点を使う。別の段・時間になれば採点不成立。
	var x: float = float(line.LABELS) + 0.25
	if zoom:
		x = float(line.LABELS) + 0.50
	var y: float = float(line.HEADER) + (float(at_layer) - 0.5) * float(line.row_height)
	return Vector2(x, y)

func wt_point_visible(line: Control, point: Vector2) -> bool:
	if line.get_window() != root or line.get_viewport() != root or not line.is_visible_in_tree() \
			or not Rect2(Vector2.ZERO, line.size).has_point(point):
		return false
	var global_point := line.get_global_transform_with_canvas() * point
	if not root.get_visible_rect().has_point(global_point):
		return false
	var parent := line.get_parent()
	while parent is Control:
		var clip := parent as Control
		if clip.clip_contents:
			var p := clip.get_global_transform_with_canvas().affine_inverse() * global_point
			if not Rect2(Vector2.ZERO, clip.size).has_point(p):
				return false
		parent = parent.get_parent()
	return true

func wt_model(value: Variant) -> String:
	return JSON.stringify(value, "", true, true)

func wt_track(shot: Dictionary, source: String) -> Dictionary:
	for item: Dictionary in shot.get("tracks", []):
		if item.get("kind") == "audio" and item.get("source") == source:
			return item
	return {}

func wt_budget(view: Dictionary) -> bool:
	if view.is_empty():
		return false
	var first := floori(float(view.first) * RATE)
	var last := ceili(float(view.end) * RATE)
	return first >= 0 and last > first and last - first <= WT_WINDOW \
		and view.columns >= 1 and view.columns <= 2048

func wt_wait_job(board: WitnessBoard, deadline: int) -> bool:
	while board.get("_media_import_thread") != null and Time.get_ticks_msec() < deadline:
		await process_frame
	return board.get("_media_import_thread") == null

func wt_wait_tile(board: WitnessBoard, line: Control, item: Dictionary, view: Dictionary) -> Dictionary:
	var seed: Dictionary = board.get("_wav_drop_seed")
	if seed.get("source") != item.source:
		return {}
	var limit := Time.get_ticks_msec() + 4500
	while Time.get_ticks_msec() < limit:
		var now: Dictionary = line.call("_wav_window", float(item.start), 0.0, float(item.end))
		if now != view:
			return {}
		var tile: Dictionary = line.call("_visible_wav_tile", item)
		if not tile.is_empty():
			return tile
		await process_frame
	return {}

func wt_span(tile: Dictionary) -> Array[int]:
	if tile.is_empty() or tile.get("peaks") == null:
		return []
	return [int(tile.peaks.first_frame), int(tile.peaks.end_frame), int(tile.columns)]

func wt_peak(tile: Dictionary, second: float, amplitude: int, expected_rate: int = RATE) -> bool:
	if tile.is_empty() or tile.get("peaks") == null:
		return false
	var peaks: Variant = tile.peaks
	if int(peaks.sample_rate) != expected_rate:
		return false
	var bins: int = peaks.maxima.size()
	var at := roundi(second * expected_rate)
	if bins <= 0 or at < peaks.first_frame or at >= peaks.end_frame:
		return false
	var index := floori(float(at - int(peaks.first_frame)) * bins / float(peaks.end_frame - peaks.first_frame))
	if index < 0 or index >= bins:
		return false
	return int(peaks.minima[index]) == -amplitude and int(peaks.maxima[index]) == amplitude

func wt_exact(tile: Dictionary, view: Dictionary, deep: bool) -> bool:
	if not wt_budget(view):
		return false
	var expected := [floori(float(view.first) * RATE), ceili(minf(float(view.end), WT_SECONDS) * RATE), int(view.columns)]
	return wt_span(tile) == expected and wt_peak(tile, 90.30 if deep else 0.30, 9400 if deep else 24000) \
		and wt_peak(tile, 90.58 if deep else 0.58, 24000 if deep else 9400)

func wt_inspector(board: WitnessBoard) -> bool:
	var deadline := Time.get_ticks_msec() + 2800
	while bool(board.get("_wav_inspector_waiting")) and Time.get_ticks_msec() < deadline:
		await process_frame
	var holder := board.get("_fields") as Control
	if holder == null:
		return false
	var notice := holder.find_child("StoryAudioSourceEndInfo", true, false) as Label
	var jump := holder.find_child("StoryAudioSourceEnd", true, false) as Button
	return notice != null and notice.is_visible_in_tree() and notice.text == "音源の終わり　120.000 秒" \
		and jump != null and jump.is_visible_in_tree() and not jump.disabled \
		and is_equal_approx(float(board.get("_audio_source_end_at")), WT_SECONDS)

func wt_cancel(board: WitnessBoard, line: Control, source: String, prior_id: String) -> bool:
	var original: Dictionary = board.get("shot")
	var doc_before := wt_model(original)
	var history: Dictionary = board.get_edit_history()
	var before_calls := board.adopts.size()
	var before_streams := board.end_reads.size()
	var point := Vector2.INF
	var target: Dictionary = {}
	for displayed_row in range(3, 16):
		var candidate_point := wt_input(line, displayed_row, false)
		if not wt_point_visible(line, candidate_point):
			continue
		var candidate := WT_POS.at_point(line, candidate_point)
		if int(candidate.get("layer", 0)) >= 3 and is_equal_approx(float(candidate.get("at", -1.0)), 90.0):
			point = candidate_point
			target = candidate
			break
	var drop := {"cutscene_files": PackedStringArray([source])}
	if target.is_empty() or not line.call("_can_drop_data", point, drop):
		return false
	line.call("_drop_data", point, drop)
	if board.get("_media_import_thread") == null or board.adopts.size() != before_calls:
		return false
	board.call("_cancel_media_import")
	if not await wt_wait_job(board, Time.get_ticks_msec() + 9500):
		return false
	var seed: Dictionary = board.get("_wav_drop_seed")
	var canvas: Control = board.get("_canvas")
	var sounds: Dictionary = canvas.get("_sounds")
	_check(wt_model(original) == doc_before and board.get_edit_history() == history \
		and board.adopts.size() == before_calls and board.end_reads.size() == before_streams \
		and board.wt_id(seed.get("stream")) == prior_id and board.wt_id(sounds.get(source)) == prior_id,
		"同じ素材の追加を正規取消すると元の帯・履歴・読み込み済みPCMを差し替えない")
	return true

func wt_case(source: String, zoom: bool) -> Dictionary:
	var board := WitnessBoard.new()
	board.watch_source = source
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	var initial := {"duration": 125.0, "layer_order": "free",
		"tracks": [{"id": "keep_caption", "kind": "text", "layer": 2, "start": 0.0, "end": 2.0,
			"properties": {"text":"元の字幕"}, "keys": {}}]}
	board.edit_shot(initial)
	await process_frame
	var line := board.get("_timeline") as Control
	if line == null or not board.is_ancestor_of(line):
		board.queue_free()
		return {}
	line.call("set_scale_level", WT_START_LEVEL)
	line.call("scroll_to_time", 0.0)
	await process_frame
	var shot: Dictionary = board.get("shot")
	var model_before := wt_model(shot)
	var history_before: Dictionary = board.get_edit_history()
	var point := wt_input(line, 1, false)
	var target := WT_POS.at_point(line, point)
	var drop := {"cutscene_files": PackedStringArray([source])}
	if not wt_point_visible(line, point) or int(target.get("layer", 0)) != 1 \
			or float(target.get("at", -1.0)) != 0.0 or not line.call("_can_drop_data", point, drop):
		board.queue_free()
		return {}
	var old_view: Dictionary = line.call("_wav_window", 0.0, 0.0, WT_SECONDS)
	line.call("_drop_data", point, drop)
	var job := board.get("_media_import_job") as RefCounted
	if job == null or board.get("_media_import_thread") == null or not board.adopts.is_empty():
		board.queue_free()
		return {}
	var issued: Dictionary = job.get("wav_view")
	if not wt_budget(issued) or issued != old_view or float(issued.first) >= 0.28 or float(issued.end) <= 0.60:
		board.call("_cancel_media_import")
		await wt_wait_job(board, Time.get_ticks_msec() + 9500)
		board.queue_free()
		return {}
	if zoom:
		var mouse := InputEventMouseButton.new()
		mouse.position = wt_input(line, 1, true)
		mouse.button_index = MOUSE_BUTTON_WHEEL_UP
		mouse.pressed = true
		mouse.ctrl_pressed = true
		line.call("_gui_input", mouse)
	var now: Dictionary = line.call("_wav_window", 0.0, 0.0, WT_SECONDS)
	if int(line.call("scale_level")) != (WT_NEXT_LEVEL if zoom else WT_START_LEVEL) \
			or not wt_budget(now) or float(now.first) >= 0.28 or float(now.end) <= 0.60 \
			or (now != issued) != zoom or not board.adopts.is_empty() \
			or board.get("_media_import_thread") == null or wt_model(shot) != model_before \
			or board.get_edit_history() != history_before:
		board.call("_cancel_media_import")
		await wt_wait_job(board, Time.get_ticks_msec() + 9500)
		board.queue_free()
		return {}
	if not await wt_wait_job(board, Time.get_ticks_msec() + 9500) or board.adopts.size() != 1:
		board.queue_free()
		return {}
	var adoption: Dictionary = board.adopts[0]
	var track := wt_track(shot, source)
	if track.is_empty() or adoption.request != issued or adoption.finish != now \
			or not adoption.verified or String(adoption.ready_id).is_empty() or adoption.header != 44 \
			or int(adoption.pcm_routed_bytes) != WT_PCM or int(adoption.bytes) != WT_PCM + 44 \
			or int(adoption.mtime) <= 0 or int(adoption.mtime) != FileAccess.get_modified_time(source) \
			or int(adoption.first) != floori(float(issued.first) * RATE) \
			or int(adoption.end) != ceili(float(issued.end) * RATE) or int(adoption.columns) != int(issued.columns):
		board.queue_free()
		return {}
	var suffix := "（取込中に倍率変更）" if zoom else "（倍率を固定）"
	var history: Dictionary = board.get_edit_history()
	var cut: Dictionary = shot.duplicate(true)
	var layout: Array = cut.tracks
	var id := String(track.id)
	var snapshot := wt_model(shot)
	layout = layout.filter(func(item: Dictionary): return String(item.id) != id)
	cut.tracks = layout
	_check(shot.tracks.size() == 2 and wt_model(cut) == model_before and float(track.start) == 0.0 \
		and float(track.end) == WT_SECONDS and int(track.layer) == 1 \
		and int(history.position) == int(history_before.position) + 1, "元の字幕・尺・履歴を守って一帯追加" + suffix)
	var canvas := board.get("_canvas") as Control
	if canvas == null or not await wt_inspector(board):
		board.queue_free()
		return {}
	var sounds: Dictionary = canvas.get("_sounds")
	var delivered := board.wt_id(sounds.get(source))
	var incident: Array[Dictionary] = board.end_reads.duplicate(true)
	if delivered.is_empty() or incident.is_empty():
		board.queue_free()
		return {}
	var read_end: bool = delivered == adoption.ready_id
	for record: Dictionary in incident:
		read_end = read_end and record.track == id \
			and (String(record.before).is_empty() or record.before == adoption.ready_id) \
			and record.after == adoption.ready_id
	_check(read_end and adoption.seed_stream == adoption.ready_id,
		"検査済みの同じPCMリソースを終端と編集プレビューで共有" + suffix)
	_check(bool(adoption.accepted_matching_tile) == (not zoom) and bool(adoption.seed_points) == (not zoom),
		"窓一致だけが初回詳細を確定し、不一致は古い窓を初回として受理しない" + suffix)
	var tile := await wt_wait_tile(board, line, track, now)
	_check(wt_exact(tile, now, false) and board.wt_id(tile.get("stream")) == delivered,
		"帯の確定表示窓だけに最初のWAV形を取り出す" + suffix)
	line.call("scroll_to_time", 90.0)
	var deep_view: Dictionary = line.call("_wav_window", float(track.start), 0.0, float(track.end))
	if not wt_budget(deep_view) or not is_equal_approx(float(deep_view.first), 90.0) or float(deep_view.end) <= 90.60:
		board.queue_free()
		return {}
	var deep := await wt_wait_tile(board, line, track, deep_view)
	_check(wt_exact(deep, deep_view, true) and board.wt_id(deep.get("stream")) == delivered,
		"90秒の逆の形を同じ再生PCMのまま取得" + suffix)
	if not zoom and not await wt_cancel(board, line, source, delivered):
		board.queue_free()
		return {}
	var undone: bool = board.undo_edit()
	_check(undone and wt_model(shot) == model_before \
		and board.get_edit_history().position == history_before.position, "Undo一回で元の文書へ戻る" + suffix)
	var redone: bool = board.redo_edit()
	_check(redone and wt_model(shot) == snapshot and wt_track(shot, source).get("id", "") == id \
		and board.get_edit_history().position == history.position, "Redoで同じ帯のID・位置・端を復元" + suffix)
	var evidence := {"zoom": zoom, "track": id, "seed": adoption, "confirmed_elapsed_not_measured": true,
		"canvas_id": delivered, "endpoint_resources": incident, "window": wt_span(tile), "deep_window": wt_span(deep)}
	board.free()
	await process_frame
	return evidence


# 最後の通常音声帯をUndoしてから版を差し替える。履歴は同じパスのまま、旧PCMだけを持ち越さない。
func wt2_lifetime() -> Dictionary:
	var stem := "user://wav-last-undo-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var source := WT_PREP.resolved(stem + ".wav")
	var standby := WT_PREP.resolved(stem + "-next.wav")
	if FileAccess.file_exists(source) or FileAccess.file_exists(standby):
		return {}
	var a := PackedByteArray()
	a.resize(160044)
	for field: Array in [[0, "RIFF"], [8, "WAVEfmt "], [36, "data"]]:
		var label: PackedByteArray = String(field[1]).to_ascii_buffer()
		for n in label.size():
			a[int(field[0]) + n] = label[n]
	a.encode_u32(4, 160036)
	a.encode_u32(16, 16)
	a.encode_u16(20, 1)
	a.encode_u16(22, 1)
	a.encode_u32(24, 8000)
	a.encode_u32(28, 16000)
	a.encode_u16(32, 2)
	a.encode_u16(34, 16)
	a.encode_u32(40, 160000)
	var b: PackedByteArray = a.duplicate()
	for n in range(80044, 80444, 2):
		b.encode_s16(n, 20000)
	# 同じ整数秒に書く機会だけを待つ。実mtimeの同値を後で確認し、時刻は偽装しない。
	var gate := Time.get_ticks_msec() + 1800
	while fposmod(Time.get_unix_time_from_system(), 1.0) > 0.25:
		if Time.get_ticks_msec() >= gate:
			return {}
		await process_frame
	var wrote_a := wt2_emit_wav(source, a)
	var wrote_b := wt2_emit_wav(standby, b) if wrote_a else false
	var stamp := FileAccess.get_modified_time(source) if wrote_a else 0
	var result := {}
	if wrote_b and stamp > 0 and FileAccess.get_modified_time(standby) == stamp \
			and FileAccess.get_sha256(source) == "c46ca7050a32b0bb5133651542091622b93b94b819c066ada3829abaee4b269e" \
			and FileAccess.get_sha256(standby) == "33daa5ddd084b6d026c5fdbb6ea11bc08d0b7274dbbd4c452e19ff229cf41a9a":
		var board := WitnessBoard.new()
		board.watch_source = source
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await process_frame
		result = await wt2_lifetime_board(board, source, standby, stamp)
		if board.get("_media_import_thread") != null:
			board.call("_cancel_media_import")
			await wt_wait_job(board, Time.get_ticks_msec() + 9500)
		board.free()
		await process_frame
	for leaf: String in [source, standby]:
		if FileAccess.file_exists(leaf):
			DirAccess.remove_absolute(leaf)
	return result


func wt2_emit_wav(path: String, bytes: PackedByteArray) -> bool:
	var target := FileAccess.open(path, FileAccess.WRITE)
	if target == null:
		return false
	target.store_buffer(bytes)
	var good := target.get_error() == OK and target.get_position() == bytes.size()
	target.close()
	return good


func wt2_lifetime_board(board: WitnessBoard, source: String, standby: String, stamp: int) -> Dictionary:
	board.edit_shot({"duration": 15.0, "layer_order": "free",
		"tracks": [{"id": "keep_caption", "kind": "text", "layer": 2, "start": 0.0, "end": 2.0,
			"properties": {"text": "元の字幕"}, "keys": {}}]})
	await process_frame
	var line := board.get("_timeline") as Control
	var canvas := board.get("_canvas") as Control
	if line == null or canvas == null or not board.is_ancestor_of(line):
		return {}
	line.call("set_scale_level", WT_START_LEVEL)
	line.call("scroll_to_time", 0.0)
	await process_frame
	var shot: Dictionary = board.get("shot")
	var before := wt_model(shot)
	var old_history: int = board.get_edit_history().position
	var point := wt_input(line, 1, false)
	var target := WT_POS.at_point(line, point)
	var drop := {"cutscene_files": PackedStringArray([source])}
	if not wt_point_visible(line, point) or int(target.get("layer", 0)) != 1 \
			or float(target.get("at", -1.0)) != 0.0 or not line.call("_can_drop_data", point, drop):
		return {}
	line.call("_drop_data", point, drop)
	if board.get("_media_import_thread") == null or not await wt_wait_job(board, Time.get_ticks_msec() + 9500) \
			or board.adopts.size() != 1:
		return {}
	var track := wt_track(shot, source)
	var initial: Dictionary = board.get("_wav_drop_seed")
	var from_worker := initial.get("stream") as AudioStreamWAV
	if track.is_empty() or from_worker == null or not bool(board.adopts[0].accepted_matching_tile) \
			or not initial.get("verified_pcm_snapshot", false) or int(initial.get("mtime", 0)) != stamp:
		return {}
	var old_id := board.wt_id(from_worker)
	var picked := String(track.id)
	var committed := wt_model(shot)
	var history: int = board.get_edit_history().position
	var previous_window: Dictionary = line.call("_wav_window", float(track.start), 0.0, float(track.end))
	var mouse := InputEventMouseButton.new()
	mouse.position = wt_input(line, 1, true)
	mouse.button_index = MOUSE_BUTTON_WHEEL_UP
	mouse.pressed = true
	mouse.ctrl_pressed = true
	line.call("_gui_input", mouse)
	var zoomed: Dictionary = line.call("_wav_window", float(track.start), 0.0, float(track.end))
	if zoomed == previous_window or int(line.call("scale_level")) != WT_NEXT_LEVEL \
			or wt_model(shot) != committed or not wt_budget(zoomed):
		return {}
	line.call("scroll_to_time", 5.0)
	var open_window: Dictionary = line.call("_wav_window", float(track.start), 0.0, float(track.end))
	if not wt_budget(open_window) or float(open_window.first) > 5.001 or float(open_window.end) < 5.03:
		return {}
	var first := await wt_wait_tile(board, line, track, open_window)
	if first.is_empty() or board.wt_id(first.get("stream")) != old_id or not wt_peak(first, 5.01, 0, 8000):
		return {}
	var old_wave := line.call("_audio_waveform", track) as RefCounted
	if not await wt2_overview_ready(old_wave):
		return {}
	_check(board.undo_edit() and history == old_history + 1 and board.get_edit_history().position == old_history \
		and wt_model(shot) == before and wt_track(shot, source).is_empty(), "最後の音声帯だけUndoして既存字幕・履歴を保つ")
	var after_undo: Dictionary = board.get("_wav_drop_seed")
	var during_undo: Dictionary = canvas.get("_sounds")
	var undo_seed_id := board.wt_id(after_undo.get("stream"))
	var undo_canvas_id := board.wt_id(during_undo.get(source))
	_check(undo_seed_id.is_empty() and undo_canvas_id.is_empty(), "最後の参照を外したUndoでは旧PCMを保持・再注入しない")
	if not wt_track(shot, source).is_empty() or FileAccess.get_modified_time(standby) != stamp \
			or DirAccess.remove_absolute(source) != OK or DirAccess.rename_absolute(standby, source) != OK:
		return {}
	var sha_b := FileAccess.get_sha256(source)
	if FileAccess.get_size(source) != 160044 or FileAccess.get_modified_time(source) != stamp \
			or sha_b != "33daa5ddd084b6d026c5fdbb6ea11bc08d0b7274dbbd4c452e19ff229cf41a9a":
		return {}
	if not board.redo_edit():
		return {}
	var restored := wt_track(shot, source)
	_check(wt_model(shot) == committed and restored.get("id") == picked and board.get_edit_history().position == history \
		and not bool(board.get("_playing")), "同じ版IDではなく同じ帯IDをRedoし、文書・時間・再生停止を保つ")
	if restored.is_empty():
		return {}
	var live := canvas.call("_audio_source_stream", source) as AudioStreamWAV
	var live_id := board.wt_id(live)
	_check(live != null and live_id != old_id and live.data.size() == 160000 \
		and live.data.decode_s16(80000) == 20000, "Redoでは旧IDでなく、現Bの後段PCMを標準の素材取得から得る")
	line.call("scroll_to_time", 5.0)
	var view: Dictionary = line.call("_wav_window", float(restored.start), 0.0, float(restored.end))
	if not wt_budget(view) or float(view.first) > 5.001 or float(view.end) < 5.03:
		return {}
	var route := "overview"
	var visible_peak := 0.0
	var current_seed: Dictionary = board.get("_wav_drop_seed")
	if current_seed.get("source") == source:
		route = "detailed"
		var selected := await wt_wait_tile(board, line, restored, view)
		if selected.is_empty():
			return {}
		var maxima: PackedInt32Array = selected.peaks.maxima
		for value: int in maxima:
			visible_peak = maxf(visible_peak, float(value) / 32768.0)
	else:
		var wave := line.call("_audio_waveform", restored) as RefCounted
		if not await wt2_overview_ready(wave):
			return {}
		var bins: PackedFloat32Array = wave.get("peaks")
		if bins.is_empty() or not is_equal_approx(float(wave.get("seconds")), 10.0):
			return {}
		var bin_first := clampi(floori(float(view.first) * bins.size() / 10.0), 0, bins.size())
		var bin_limit := clampi(ceili(float(view.end) * bins.size() / 10.0), 0, bins.size())
		for i in range(bin_first, bin_limit):
			visible_peak = maxf(visible_peak, bins[i])
	_check(is_equal_approx(visible_peak, 20000.0 / 32768.0), "Redoで通常描画が選ぶ窓データは古い無音でなく現Bの後段ピーク")
	return {"same_path": true, "same_length": 160044, "same_integer_mtime": stamp, "b_sha256": sha_b,
		"old_stream": old_id, "after_undo_seed": undo_seed_id, "after_undo_canvas": undo_canvas_id,
		"new_stream": live_id, "track_id": picked, "view": view, "peak": visible_peak, "route": route,
		"measurement": "real model, Resource identity and chosen peak data; not pixels, physical audio or disk reads"}


func wt2_overview_ready(wav: RefCounted) -> bool:
	var deadline := Time.get_ticks_msec() + 3000
	while wav != null and not bool(wav.get("done")) and Time.get_ticks_msec() < deadline:
		await process_frame
	return wav != null and bool(wav.get("done")) and String(wav.get("message")).is_empty()
