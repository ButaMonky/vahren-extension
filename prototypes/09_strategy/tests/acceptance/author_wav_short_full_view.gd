# 固定2番私有。全体表示のまま、既存PNGと短いWAVを通常タイムラインへ順に入れる。
# 実画素・物理入力・発音・物理I/O・速度ではなく、採用するPCMと波形列を別々に採点する。
extends SceneTree

const SQ_BASE := "f72c5659d4c0f6ed9353a404603366116772cbfa"
const SQ_POS := preload("res://scripts/strategy/cutscene_media_position.gd")
const SQ_PREP := preload("res://scripts/strategy/cutscene_wav_drop_prepared.gd")
const SQ_READER := preload("res://scripts/strategy/cutscene_visible_wav_waveform.gd")
const SQ_WAV := "res://assets/sounds/rain_loop.wav"
const SQ_PNG := "res://data/strategy/art/watergate-night.png"
const SQ_SOURCE_SHA := "76af1d65d290def3caee542954d95436be374e07bd9e8b4bfe01e26f8f4e5b03"
const SQ_FRAMES := 88200
const SQ_RATE := 22050
const SQ_BYTES := 176444

var sq_ok := 0
var sq_red := 0

class WitnessBoard extends "res://scripts/strategy/cutscene_editor.gd":
	var watched_source := ""
	var observed: Array[Dictionary] = []
	var staged_stream: AudioStreamWAV

	func _adopt_wav_drop(entries: Array[Dictionary], track: Dictionary) -> bool:
		var detail: Dictionary = {}
		if entries.size() == 1 and SQ_PREP.resolved(String(track.get("source", ""))) == watched_source:
			var entry: Dictionary = entries[0]
			var ready: Dictionary = entry.get("wav_prepared", {})
			staged_stream = ready.get("stream") as AudioStreamWAV
			detail = {"track": String(track.id), "requested": entry.get("wav_view", {}),
				"final": _timeline._wav_window(float(track.start), 0.0, float(track.end)),
				"ready_id": sq_stream_id(staged_stream), "verified": ready.get("verified_pcm_snapshot", false),
				"first": int(ready.get("first", -1)), "end": int(ready.get("end", -1)),
				"columns": int(ready.get("columns", -1)), "routed_bytes": int(ready.get("pcm_read", -1))}
		var accepted := super._adopt_wav_drop(entries, track)
		if not detail.is_empty():
			detail["accepted_tile"] = accepted
			detail["published_peak"] = _wav_drop_seed.get("peaks") != null
			detail["seed_id"] = sq_stream_id(_wav_drop_seed.get("stream") as AudioStreamWAV)
			observed.append(detail)
		return accepted

	# IDは真偽や符号でなく生存する同じResourceとの比較に使う。
	func sq_stream_id(stream: AudioStreamWAV) -> String:
		return str(stream.get_instance_id()) if stream != null else ""

# DOMではなく同じ実Boardと既存Controlのproduct signalを調べる。
func _initialize() -> void:
	call_deferred("_sq_run")

func _sq_run() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or OS.get_environment("DOT2_WAV_SHORT_FULL_PRIVATE") != SQ_BASE:
		_sq_hold("公式起点・専用profile・headless/Dummyの入場未確認")
		return
	root.size = Vector2i(1366, 768)
	root.gui_embed_subwindows = true
	var fixture := FileAccess.get_file_as_bytes(SQ_WAV)
	var image_sha := FileAccess.get_sha256(SQ_PNG)
	if fixture.size() != SQ_BYTES or FileAccess.get_sha256(SQ_WAV) != SQ_SOURCE_SHA or image_sha.is_empty():
		_sq_hold("固定WAVまたは通常PNGを読めない")
		return
	var leaf := "user://wav-short-full-%d-%d.wav" % [OS.get_process_id(), Time.get_ticks_usec()]
	if FileAccess.file_exists(leaf):
		_sq_hold("私有素材先が既存")
		return
	var out := FileAccess.open(leaf, FileAccess.WRITE)
	if out == null:
		_sq_hold("私有WAVに書けない")
		return
	var wrote := out.store_buffer(fixture)
	out.close()
	if not wrote or FileAccess.get_sha256(leaf) != SQ_SOURCE_SHA:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(leaf))
		_sq_hold("私有コピーを再読照合できない")
		return
	var board := WitnessBoard.new()
	board.watched_source = SQ_PREP.resolved(leaf)
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	var result := await _sq_trial(board, fixture.slice(44), image_sha)
	if board.get("_media_import_thread") != null:
		board.call("_cancel_media_import")
		await _sq_idle(board)
	board.queue_free()
	await process_frame
	await process_frame
	if DirAccess.remove_absolute(ProjectSettings.globalize_path(leaf)) != OK:
		_sq_hold("私有fixtureの片付け未確認")
		return
	if result.is_empty():
		_sq_hold("実入力、読み取り境界、または採点の前提に未到達")
		return
	print("WAV_SHORT_FULL_EVIDENCE " + JSON.stringify(result))
	print("check_wav_short_full_view: 成功 %d、失敗 %d" % [sq_ok, sq_red])
	quit(int(sq_red > 0))

# 正規ボタンとDrop入口を同じBoard内で使う。空の精密窓は従来対照では意図RED。
func _sq_trial(board: WitnessBoard, raw_pcm: PackedByteArray, image_sha: String) -> Dictionary:
	board.edit_shot({"duration": 12.0, "layer_order": "free", "tracks": [
		{"id": "kept_caption", "kind": "text", "layer": 3, "start": 0.0, "end": 2.0,
			"properties": {"text": "元字幕"}, "keys": {}}]})
	board.call("_show_aux_bars", true)
	await process_frame
	var line := board.get("_timeline") as Control
	var canvas := board.get("_canvas") as Control
	var fit := board.find_child("StoryTimelineFit", true, false) as Button
	if line == null or canvas == null or fit == null or fit.disabled or not fit.is_visible_in_tree() \
			or fit.get_window() != root or fit.get_viewport() != root \
			or not board.is_ancestor_of(fit) or fit.pressed.get_connections().is_empty():
		return {}
	fit.pressed.emit()
	await process_frame
	var stage: Dictionary = board.get("shot")
	if stage.tracks.size() != 1 or not _sq_drop(line, 2, ProjectSettings.globalize_path(SQ_PNG)):
		return {}
	await process_frame
	var png := _sq_track(stage, "portrait")
	if png.is_empty() or stage.tracks.size() != 2 or board.get("_media_import_thread") != null \
			or not _sq_png_ready(canvas, png) or not (board.get("_wav_drop_seed") as Dictionary).is_empty() \
			or not board.observed.is_empty():
		return {}
	var png_id := String(png.id)
	var pre_model := _sq_model(stage)
	var pre_history: Dictionary = board.get_edit_history()
	var pre_width: float = line.call("_timeline_width")
	if not _sq_drop(line, 1, board.watched_source) or board.get("_media_import_thread") == null \
			or not board.observed.is_empty() or _sq_model(stage) != pre_model or board.get_edit_history() != pre_history \
			or not await _sq_idle(board) or board.observed.size() != 1:
		return {}
	var item := _sq_track(stage, "audio")
	var record: Dictionary = board.observed[0]
	if item.is_empty() or board.staged_stream == null or item.get("id", "") != record.get("track", "") \
			or float(item.start) != 0.0 or float(item.end) != 4.0 or float(stage.duration) != 12.0:
		return {}
	var asked: Dictionary = record.get("requested", {})
	var target: Dictionary = record.get("final", {})
	var live_view: Dictionary = line.call("_wav_window", float(item.start), 0.0, float(item.end))
	if asked.is_empty() or target.is_empty() or target != live_view or float(line.call("_timeline_width")) != pre_width \
			or float(asked.first) != 0.0 or float(asked.end) != 12.0 \
			or float(target.first) != 0.0 or float(target.end) != 4.0 \
			or int(asked.columns) <= int(target.columns) or not _sq_geometry(line, asked, target) \
			or not bool(record.verified) or int(record.first) != 0 or int(record.end) != SQ_FRAMES \
			or int(record.columns) != int(asked.columns) or int(record.routed_bytes) != SQ_BYTES - 44 \
			or board.staged_stream.data != raw_pcm or board.staged_stream.mix_rate != SQ_RATE \
			or board.staged_stream.format != AudioStreamWAV.FORMAT_16_BITS or board.staged_stream.stereo:
		return {}
	var without: Dictionary = stage.duplicate(true)
	var band_id := String(item.id)
	var bands: Array = without.tracks
	without.tracks = bands.filter(func(row: Dictionary) -> bool: return row.get("id", "") != band_id)
	_sq_check(stage.tracks.size() == 3 and _sq_model(without) == pre_model and _sq_png_ready(canvas, png) \
			and FileAccess.get_sha256(SQ_PNG) == image_sha, "通常PNGの素材・帯・描画用入力と既存字幕を変えない")
	_sq_check(not bool(record.accepted_tile) and not bool(record.published_peak), "帯より広い旧列ピークを初回の正形として採用しない")
	var streams: Dictionary = canvas.get("_sounds")
	var delivered := streams.get(board.watched_source) as AudioStreamWAV
	var retained := is_same(delivered, board.staged_stream) and String(record.seed_id) == String(record.ready_id)
	_sq_check(retained, "通常の全体表示でも、準備済みの同じPCMを捨てない")
	var tile: Dictionary = {}
	if retained:
		var until := Time.get_ticks_msec() + 4500
		while Time.get_ticks_msec() < until:
			if line.call("_wav_window", float(item.start), 0.0, float(item.end)) != target:
				return {}
			tile = line.call("_visible_wav_tile", item)
			if not tile.is_empty():
				break
			await process_frame
	else:
		tile = line.call("_visible_wav_tile", item)
	# 読み戻しオラクルは採用結果の観測後にだけ使用し、I/O量や表示時刻には数えない。
	var oracle := SQ_READER.new().read_peaks(board.watched_source, 0, SQ_FRAMES, int(target.columns))
	if oracle.error != OK or oracle.minima.is_empty() or oracle.maxima.is_empty():
		return {}
	var peaks: Variant = tile.get("peaks")
	var exact: bool = peaks != null and int(tile.get("columns", -1)) == int(target.columns) \
		and int(tile.get("first", -1)) == 0 and int(tile.get("end", -1)) == SQ_FRAMES \
		and int(peaks.sample_rate) == SQ_RATE and peaks.minima == oracle.minima and peaks.maxima == oracle.maxima \
		and is_same(tile.get("stream"), board.staged_stream)
	_sq_check(exact, "確定列で再計算した全ピークが正規Readerと一致し、旧列の使い回しではない")
	var now_history: Dictionary = board.get_edit_history()
	_sq_check(int(now_history.position) == int(pre_history.position) + 1 and not bool(board.get("_playing")) \
		and (canvas.get("_playing") as Dictionary).is_empty() and FileAccess.get_sha256(board.watched_source) == SQ_SOURCE_SHA,
		"一帯・一履歴のみで再生を開始せず、原PCMを書き換えない")
	_sq_check(board.undo_edit() and _sq_model(stage) == pre_model and board.get_edit_history().position == int(pre_history.position) \
		and _sq_track(stage, "portrait").get("id", "") == png_id, "一回のUndoでPNGと字幕だけの元の文書へ戻る")
	return {"png": png_id, "wav": band_id, "ready": record, "delivered": board.sq_stream_id(delivered),
		"confirmed_tile_columns": tile.get("columns", null), "oracle_frames": SQ_FRAMES,
		"measurement": "選択されるPCMと波形データ。物理I/O、速度、画素・発音は未測定"}

# 同じ時間軸幾何で、幅が元の表示区間と実帯端に対応することを確認する。
func _sq_geometry(line: Control, asked: Dictionary, target: Dictionary) -> bool:
	return float(line.call("_visible_duration")) == 12.0 and float(line.get("_view_start")) == 0.0 \
		and int(asked.columns) == ceili(float(line.call("pixel", 12.0)) - float(line.call("pixel", 0.0))) \
		and int(target.columns) == ceili(float(line.call("pixel", 4.0)) - float(line.call("pixel", 0.0)))

# 座標が実タイムラインの可視域で、正しい段とframe0に届く場合だけ実Dropへ進む。
func _sq_drop(line: Control, layer: int, path: String) -> bool:
	if line.get_window() != root or line.get_viewport() != root or not line.is_visible_in_tree():
		return false
	var loc := Vector2(float(line.LABELS) + 0.25, float(line.HEADER) + (float(layer) - 0.5) * float(line.get("row_height")))
	if not Rect2(Vector2.ZERO, line.size).has_point(loc):
		return false
	var screen_point := line.get_global_transform_with_canvas() * loc
	if not root.get_visible_rect().has_point(screen_point):
		return false
	var outer := line.get_parent()
	while outer is Control:
		var clip := outer as Control
		if clip.clip_contents:
			var local_point := clip.get_global_transform_with_canvas().affine_inverse() * screen_point
			if not Rect2(Vector2.ZERO, clip.size).has_point(local_point):
				return false
		outer = outer.get_parent()
	var target := SQ_POS.at_point(line, loc)
	var data := {"cutscene_files": PackedStringArray([path])}
	if int(target.get("layer", 0)) != layer or float(target.get("at", -1)) != 0.0 or not line.call("_can_drop_data", loc, data):
		return false
	line.call("_drop_data", loc, data)
	return true

# PNGの現描画入力、素材パス、正寸法を確認する。実画素とは区別する。
func _sq_png_ready(canvas: Control, png: Dictionary) -> bool:
	var pose: Dictionary = canvas.get("_pose")
	for item: Dictionary in pose.get("portraits", []):
		if item.get("id", "") == png.get("id", "") and String(item.get("source", "")) == SQ_PNG:
			var texture := canvas.call("_texture", SQ_PNG) as Texture2D
			return texture != null and texture.get_width() > 0 and texture.get_height() > 0
	return false

# 同じ種別の初めの帯を、この限定場面の識別にだけ使う。
func _sq_track(stage: Dictionary, kind: String) -> Dictionary:
	for row: Dictionary in stage.tracks:
		if row.get("kind", "") == kind:
			return row
	return {}

# 時間をすげ替えず完了を待つ。
func _sq_idle(board: WitnessBoard) -> bool:
	var deadline := Time.get_ticks_msec() + 9500
	while board.get("_media_import_thread") != null and Time.get_ticks_msec() < deadline:
		await process_frame
	return board.get("_media_import_thread") == null

# 文書のすべての値を順序込みで比較する。
func _sq_model(value: Dictionary) -> String:
	return JSON.stringify(value, "", true, true)

# 実到達した項目だけ採点する。
func _sq_check(passes: bool, label: String) -> void:
	if passes:
		sq_ok += 1
	else:
		sq_red += 1
		print("FAIL " + label)

# 入場の不足を製品REDに数えない。
func _sq_hold(reason: String) -> void:
	print("WAV_SHORT_FULL_HOLD " + reason)
	quit(2)
