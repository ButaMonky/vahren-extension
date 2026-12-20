# 単独の外部Ogg Vorbisを実Timelineから置く。合成素材の作成・実行手順は対応報告を参照。
extends "res://tests/editor_issue_2349_batch_wav_provisional_source_end.gd"

const VB_WITNESS := preload("res://tests/editor_issue_2349_batch_wav_provisional_source_end.gd")
const VB_BASE := "ba313b7a0f20e2af9c16172c6b831425cb50d8de"
const VB_LEAVES := ["vorbis599.ogg", "vorbis601.ogg", "opus-short.ogg", "pcm-short.wav"]
var _vb_rows: Array[Dictionary] = []
var _vb_lane := ""
var _vb_fences: Dictionary = {}
var _vb_positionless_rows: Array[Dictionary] = []
# Byte-exact synthetic tone from #1569; loaded as data, not as a script.
const VB_OGG_FIXTURE_B64 := (
	"T2dnUwACAAAAAAAAAABLvHweAAAAACApFdoBHgF2b3JiaXMAAAAAAkAfAAAAAAAAQGoAAAAAAACZAU9nZ1MAAAAAAAAAAAAAS7x8" +
	"HgEAAAC5j9rODD7/////////////XQN2b3JiaXMMAAAATGF2ZjYzLjUuMTAxAQAAAB4AAABlbmNvZGVyPUxhdmM2My43LjEwMCBs" +
	"aWJ2b3JiaXMBBXZvcmJpcxFCQ1YBAAABAAxSFCElGVNKYwiVUlIpBR1jUFtHHWPUOUYhZBBTiEkZpXtPKpVYSsgRUlgpRR1TTFNJ" +
	"lVKWKUUdYxRTSCFT1jFloXMUS4ZJCSVsTa50FkvomWOWMUYdY85aSp1j1jFFHWNSUkmhcxg6ZiVkFDpGxehifDA6laJCKL7H3lLp" +
	"LYWKW4q91xpT6y2EGEtpwQhhc+211dxKasUYY4wxxsXiUyiC0JBVAAABAABABAFCQ1YBAAoAAMJQDEVRgNCQVQBABgCAABRFcRTH" +
	"cRxHkiTLAkJDVgEAQAAAAgAAKI7hKJIjSZJkWZZlWZameZaouaov+64u667t6roOhIasBADIAAAYJR51DkJpjEgQKeakGGOEEEII" +
	"DYFFFXPQWgiuc1BKzBBYziDlpEJgOWQQg4yBBxVCyjkHInVKKQYluFZCxhwQGrJCAAjNADBIEiBpGiBpGgAAAAAAAABIngZongho" +
	"nggAAAAAAAAAkuYBmugBmugBAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" +
	"AAAAAAAAAAAAACB5HuCJIuCJIgAAAAAAAABoogh4ngmIpgkAAAAAAAAAmigCnikComkCAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" +
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAACB5HuCJIuCJIgAAAAAAAABoogiIpgl4ogkAAAAAAAAA" +
	"migComkCnukBAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" +
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" +
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" +
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" +
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" +
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" +
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" +
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" +
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAIAAAIcAAACLAQCg1ZEQDECQA4HEeSAADAcRzLAgAAx3EsCwAALMvSNAAAsCxL0wAAAAAA" +
	"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABAAADDgAAASYUAYKDVkJ" +
	"AEQBABgMRdMAlgWwLICmATQN4HkA0QOYJgAQAABQ4AAAEGCDpsTiAIWGrAQAogAADIriSJblefA8TRNFeJ6miSJE0/NEEabpeaII" +
	"1fQ804Sqep5pwnVF0TSBKJqmAACAAgcAgAAbNCUWByg0ZCUAEBIAYFAUSfI8zxNF01RVVYXneZ4oiqJpqqrrwvM8TxRF0TRV1XUh" +
	"ip5nmqapqq7ruhBFzzNN01RV13VdmKYomqZpqqrryjJMUxRN0zRV1XVlGaoqiqZpmqrqurIMRNE0TVNVXVeWgSiapqq6ruvKMhBF" +
	"01RVV3VdWQamqaqq6rqyK8sA1VRV15VlWQaoquu6rizLNkBVXdd1ZdmWAa7rurIsy7YNwHVlWZZtWwAAwIEDAECAEXSSUWURNppw" +
	"4QEoNGRFABAFAAAYo5RiShnGJIQSQsSYhFBCqKSUUlIpFYQSSiqlglBCSKFkUlJKqZQKQiklhVBBKKWUEAoAADtwAAA7sBAKDVkJ" +
	"AOQBABCEIMQYY4xJCRljzDnnIISMMeacc1JKxhhzzjkpJWOMOeeclNI555xzTkrpnHPOOSeldM4555yTUkrpnHPOSSmldM4556SU" +
	"UjrnnHMCAIAKHAAAAmwU2ZxgJKjQkJUAQCoAgMFxLMvzPE8UTVOTJE3zPM8TTVXVJEnTPE8UTVNVeZ7niaIoiqaq8jzPE0VRNE1V" +
	"5bqiKIqmaKqqSnZFTxRNU1VdFaIoiqapqq4L0xRF01RV14Usm6aquqrswrZNUzVV1XWB66qq68oycF3VdFXZFQAAnuAAAFRgw+oI" +
	"J0VjgYWGrAQAMgAACEIQUkohpJRCSCmFkFIKIQEAAAMOAAABJpSBQkNWAgCpAAAAIVJKKaWUUiKlpJRSSimlVMxJKaWUUkoppZRS" +
	"SimllFJKKaWUUkoppZRSSimllFJKKaWUUkoppZRSSimllFJKKaWUUkoppZRSSimllFJKKaWUUkoppZRSSimllFJKKaWUUkoppZRS" +
	"QgihAEDsCgeAnQgbVkc4KRoLLDRkJQAQDgAAGIMQYxBSai3GCiGlIJTSWou5VggxBqGU1lqsMWjMOSkptRhjjEFjzklJKcYYaw0q" +
	"hZBSay3GmmNwLYSUWosxxtqDEKq1FmOsueYchHAtpRhrzTXnIITOMdaaa849ByF0jjHWmnPOPQghfM215lpzzkEIIWztNeeccw5C" +
	"CCF8z0HnGnTwQQjhc80555wLADB5cACASrBxhpWks8LR4EJDVgIAuQEAhDFKMeacc9BBCCGEEFJqGWPMOQghlFJKKaWklDLGmHPQ" +
	"QQghhFJKSal1zjnnIIRQSimllJJSyphzzkEIoZRSSiklpdQ55yCEEEIppZRSSkqpc85BCCGEUkoppZTUUggdhBBCKaWUUkopKaWU" +
	"OgchhFJKKaWUUlJLLYUQQiillFJKKaWklFIKIYRSSimllFJKaamlFEIopZRSSimllNJSSimlUkoppZRSSikppZZSS6WUUkoppZSS" +
	"SkoppZRKKaWUUkoppZSUWmoplVJKKaWUUkopKbXUUkqplFJKKaWUUlJqKbWUWimplFJKKaWklFJKKaVSSimllFJKaS21lFprKZVS" +
	"SimllNRaai21lFIqpZRSSimlAACgAwcAgAAjKi3ETjOuPAJHFDJMQAEAACAAIMAEEBggKBiFIEAYAQEAAAAAAAGADwCApAAIiIhm" +
	"zuAAIUFhgaHB4QEiAgAAEEAAAAAAAAAAAAABT2dnUwAAAB8AAAAAAABLvHweAgAAAB/zw4ogAQEBAQEBAQEBAQEBAQEBdFYYFxYY" +
	"FxYYFxYYFhUYFhgAAAAAAAAAAAAAAAAAAABMOcWN2bBVZqG+Xtne7/d7er1eJ05E77z44h0vfP/3n+idz4dKHjx4kGgfeuihVh48" +
	"ePAg0Yc+Pz9XMx8fHxNda63az1vR33/9vEV/tfpZSO/O7p39z+6d/e/c+/5v977/273vP1FEb71+FtHff/28Sf//Cmw/3UgtRW/Q" +
	"+i+922FmZhY6+/0ju30/fRt7vV/v6P16v+Zw/Agn8SN3OPspHI6fwuH4KRz2yeH7aR2+n9bh+2kdfn06Hn59Oh5+fToe/mg/KbXf" +
	"SvwCbD0z504oAgAAAAAAAG4HAABlc2o/2kIAbD0z504oAgAAAAAAAG4BAFA2p/aLWyhsPTPnbjAAaH7trzoAAAAAAOCW3zQGbD0z" +
	"525QBAAAAAAAAIwnAICgKXx0f2oqbD0z525QBAAAAAAAAHgCAAiqHLOHpAJsPTPnbjAA6H71zxoAAAAAAOBH874BbD0z525QBAAA" +
	"AAAAADxNAADCjOxxzgAFbD0z504oAgAAAAAAAJ4AAEXYgoFzNwdsPTPnbjAA6P7Zuw0AAAAAAKSGLG0FbD0z525QBAAAAAAAAMxb" +
	"AABIKqM/SkkBbD0z525QBAAAAAAAALgFACgCKXuSAmw9M+duMABo3v21AAAAAAAAfUjPBmw9M+duUAQAAAAAAADcDgAAKgP4qGOg" +
	"AGw9M+duUAQAAAAAAADcAgCgzGWCzAhsPTPnblAEAAAAAAAA3E4AAKoDeGD0QAVPZ2dTAASAPgAAAAAAAEu8fB4DAAAAbqHTtCAW" +
	"FhgWFxgVFxcWGBcWGBttAQEBAQEBAQEBAQEBAQEBAWw9M+duMABo3v1nHQAAAAAA8CflHQBsPTPnblAEAAAAAAAAeAIACAq1e5AK" +
	"bD0z525QBAAAAAAAAMwnAABoKit8mJIKbD0z524wAOj+2WcNAAAAAADkhuy0Bmw9M+dOKAIAAAAAAACeAABF2IKBW2wObD0z525Q" +
	"BAAAAAAAADwNAADCjOzxwAABbD0z524wAOh+9WsbAAAAAACgB/8LbD0z525QBAAAAAAAALgFACii3HCupABsPTPnblAEAAAAAAAA" +
	"jFsAgCLC/+dqCmw9M+duMABofu0vdQAAAAAAQC2fJwBsPTPnTigCAAAAAAAAbgcAAGVzaj/aQgBsPTPnTigCAAAAAAAAbgEAUDan" +
	"9otbKGw9M+duMABofu2vOgAAAAAA4JbfNAZsPTPnblAEAAAAAAAAjCcAgKApfHR/aipsPTNnNygQAAAAAAAA4AkATHmrCIqgyhYf" +
	"SipkP2MFPlyOrMxtZma126Hb0Upn+e98eVTlTv3w0IM8lDzkwUN90NdbW5bVNG0ve3nX26x+tGNNVrL8rjXlG/a0tu/3T+u83z+t" +
	"837/tM7b/sH9b38d3P/218H9b38d3P/2N8k3tLrWlK/b6noAAAAAAAAAAAAAAAAAAAAAAA=="
)

class VorbisBoard extends VB_WITNESS.AdmissionBoard:
	func _refresh_audio_source_end() -> void:
		var count := inspector.size()
		super._refresh_audio_source_end()
		if inspector.size() == count + 1:
			var record: Dictionary = inspector.back()
			var key := Canvas.Rig.image_path(Canvas.SOURCE_BASE, String(record.source))
			var stream: AudioStream = _canvas._sounds.get(key)
			record["audio_class"] = stream.get_class() if stream != null else ""


func _run() -> void:
	var expect := OS.get_environment("DOT2_VORBIS_BGM_EXPECT")
	_vb_lane = OS.get_environment("DOT2_VORBIS_BGM_LANE")
	if _vb_lane not in ["linux-vorbis-wav","full-with-bundled-opus"] \
			or (_vb_lane == "linux-vorbis-wav" and OS.get_name() != "Linux"):
		_vb_finish("HOLD explicit lane required",2)
		return
	if OS.get_environment("DOT2_VORBIS_BGM_BASE") != VB_BASE or expect not in ["old","candidate"] \
			or DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		_vb_finish("HOLD unadmitted mode/profile", 2)
		return
	# The outer authorized supervisor materializes exactly these four generated assets in own user://.
	# Ogg Opus really requires the stock bundled decoder, including its supervised child.
	var dir := ProjectSettings.globalize_path("user://bgm-vorbis-fixture")
	var manifest := dir.path_join("fixture.json")
	if not FileAccess.file_exists(manifest):
		_vb_finish("HOLD fixture manifest absent",2)
		return
	var m: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest))
	if not m is Dictionary or m.size() != 4:
		_vb_finish("HOLD fixture manifest invalid", 2)
		return
	if _vb_lane == "full-with-bundled-opus" and not WholeBoard.Canvas.ExternalAudio.available():
		_vb_finish("HOLD stock bundled decoder unavailable; no fallback to a partial lane",2)
		return
	for leaf: String in VB_LEAVES:
		var path := dir.path_join(leaf)
		if FileAccess.get_size(path) <= 0 or FileAccess.get_size(path) > 8 * 1024 * 1024 \
				or FileAccess.get_sha256(path) != m.get(leaf, "") \
				or ResourceLoader.exists(path, "AudioStream"):
			_vb_finish("HOLD external per-file SHA, length, or resource mode", 2)
			return
	var leaves: Array = VB_LEAVES if _vb_lane == "full-with-bundled-opus" else [VB_LEAVES[0],VB_LEAVES[1],VB_LEAVES[3]]
	for leaf: String in leaves:
		var control_opus := leaf == "opus-short.ogg"
		if WholeBoard.Canvas.ExternalAudio.handles(dir.path_join(leaf)) != control_opus:
			_vb_finish("HOLD Ogg codec routing did not match fixture", 2)
			return
	root.size = Vector2i(1366, 768)
	root.gui_embed_subwindows = true
	# No timeline coordinate is a supported import, not an invalid positioned drop.
	for source: String in [VB_LEAVES[3], VB_LEAVES[0]]:
		var row: Dictionary = await _vb_positionless_drop(dir.path_join(source), source == VB_LEAVES[0])
		_vb_positionless_rows.append(row)
	for row: Dictionary in _vb_positionless_rows:
		if not bool(row.get("ok", false)):
			_vb_finish(String(row["reason"]), int(row["os"]))
			return
	var arms := [
		{"leaf":VB_LEAVES[0],"seconds":599.0,"start":300.0,"class":"AudioStreamOggVorbis","allowed":true},
		{"leaf":VB_LEAVES[1],"seconds":601.0,"allowed":false},
		{"leaf":VB_LEAVES[2],"seconds":0.6,"start":0.15,"class":"AudioStreamWAV","allowed":true},
		{"leaf":VB_LEAVES[3],"seconds":2.0,"start":0.5,"class":"AudioStreamWAV","allowed":true}]
	var long_board := await _vb_open_board()
	var original: Dictionary = long_board.shot.duplicate(true)
	var before_history: Dictionary = long_board.get_edit_history()
	# The overlimit result belongs to the same Board with the completed normal edit.
	for i: int in [0,1]:
		var arm: Dictionary = arms[i]
		var row: Dictionary = await _vb_trial(long_board, dir.path_join(arm.leaf), arm, i+1)
		if i == 1 and row.get("verdict") == "PASS":
			var restored: Dictionary = await _vb_undo_after_rejection(long_board,original,before_history)
			row["undo_after_rejection"] = restored
			if not bool(restored.get("ok",false)):
				row["verdict"] = String(restored.get("verdict","HOLD"))
				row["os"] = int(restored.get("os",2))
		_vb_rows.append(row)
		if row.get("verdict") != "PASS":
			await _vb_close_board(long_board)
			_vb_finish(String(row.get("verdict","HOLD")) + " " + String(arm.leaf), int(row.get("os",2)))
			return
	await _vb_close_board(long_board)
	for i: int in [2,3]:
		var arm: Dictionary = arms[i]
		if String(arm.leaf) not in leaves:
			continue
		var b := await _vb_open_board()
		var row: Dictionary = await _vb_trial(b,dir.path_join(arm.leaf),arm,1)
		await _vb_close_board(b)
		_vb_rows.append(row)
		if row.get("verdict") != "PASS":
			_vb_finish(String(row.get("verdict","HOLD")) + " " + String(arm.leaf), int(row.get("os",2)))
			return
	for leaf: String in VB_LEAVES:
		if FileAccess.get_sha256(dir.path_join(leaf)) != m[leaf]:
			_vb_finish("HOLD fixture bytes changed", 2)
			return
	if _vb_rows.size() != leaves.size():
		_vb_finish("HOLD actual and intended arm count disagree",2)
		return
	# This hardened-candidate gate is separate from the three/four nominal program rows.
	if expect == "candidate":
		_vb_fences = await _vb_negative_fences(dir)
		if not bool(_vb_fences.get("ok",false)):
			_vb_finish("HOLD or FAIL negative fences: "+String(_vb_fences.get("reason","")), int(_vb_fences.get("os",2)))
			return
	var count: int = _vb_rows[0].cold.size()
	if expect == "old":
		# This exit is intentional evidence, only after all selected functional arms passed.
		var old_result := "DUPLICATE_CONFIRMED" if count == 2 else ("NOT_REPRODUCED" if count == 1 else "HOLD unexpected cold count")
		_vb_finish(old_result, 1 if count == 2 else 2)
	else:
		_vb_finish("FIX_VERIFIED" if count == 1 else "FAIL redundant endpoint persisted", 0 if count == 1 else 1)


# Match the async route used when Window.files_dropped has no timeline location.
func _vb_positionless_drop(path: String, preceded_by_text: bool) -> Dictionary:
	var b := await _vb_open_board()
	if preceded_by_text:
		b.add_track("text")
	var r := {"case":"positionless_after_text" if preceded_by_text else "positionless_empty_board",
		"ok":false,"reason":"HOLD positionless preparation","os":2}
	var before: Dictionary = b.shot.duplicate(true)
	var before_history: Dictionary = b.get_edit_history()
	var kept: Array = before.tracks
	if kept.size() != (1 if preceded_by_text else 0) or not b._canvas._sounds.is_empty() \
			or (preceded_by_text and (kept[0].get("kind") != "text" or kept[0].get("layer") != 1)):
		await _vb_close_board(b)
		return r
	b.timing_armed = true
	b._import_dropped_media(PackedStringArray([path]), {})
	var captured: Dictionary = b._media_import_target.duplicate()
	var deferred: bool = b._media_import_thread != null and b.shot == before and b.get_edit_history() == before_history
	var until := Time.get_ticks_msec() + 18000
	while b._media_import_thread != null and Time.get_ticks_msec() < until:
		await process_frame
	b.timing_armed = false
	r["worker_deferred"] = deferred
	r["captured_target_keys"] = captured.keys()
	r["commits"] = b.commit_timing.size()
	r["bands"] = b.shot.tracks.size()
	if not deferred or b._media_import_thread != null or b.commit_timing.size() != 1:
		await _vb_close_board(b)
		return r
	var added: Dictionary = b._current()
	var kept_intact: bool = not preceded_by_text or (b.shot.tracks.size() == 2 and b.shot.tracks[0] == kept[0])
	var end_seconds := 599.0 if preceded_by_text else 2.0
	var type_name := "AudioStreamOggVorbis" if preceded_by_text else "AudioStreamWAV"
	var stream: AudioStream = b._canvas._sounds.get(path)
	var ids: Dictionary = {}
	for event: Dictionary in b.inspector:
		if event.get("source") == path and event.get("track") == added.get("id") and event.get("audio_class") == type_name \
				and event.get("before_stream") == 0 and int(event.get("after_stream", 0)) != 0:
			ids[int(event.after_stream)] = true
	var placed: bool = b.shot.tracks.size() == kept.size()+1 and kept_intact \
			and added.get("kind") == "audio" and added.get("source") == path and added.get("layer") == kept.size()+1 \
			and added.get("start") == 0.0 and absf(float(added.get("end", -1))-end_seconds) < 0.025 \
			and absf(float(b.shot.duration)-maxf(float(before.duration),end_seconds)) < 0.025 \
			and b.get_edit_history().get("position", -1) == int(before_history.position)+1 \
			and stream != null and stream.get_class() == type_name and not b._audio_source_end_jump.disabled \
			and absf(b._audio_source_end_at-end_seconds) < 0.028 \
			and (not preceded_by_text or (ids.size() == 2 and ids.has(stream.get_instance_id()))) \
			and not b._playing and b._canvas._playing.is_empty()
	r["placed"] = placed
	r["kept_track_intact"] = kept_intact
	r["stream_ids_at_commit"] = ids.keys()
	var after: Dictionary = b.shot.duplicate(true)
	var history_ok: bool = placed and b.undo_edit() and b.shot == before and b.can_redo_edit() \
			and b.redo_edit() and b.shot == after and not b._playing and b._canvas._playing.is_empty()
	r["history_ok"] = history_ok
	r["ok"] = captured.is_empty() and placed and history_ok
	r["os"] = 0 if r.ok else 1
	r["reason"] = "PASS positionless drop" if r.ok else "FAIL positionless target, placement, or history"
	await _vb_close_board(b)
	return r


# Reuse actual short #1569 generated PCM, never encode another asset or start a decoder.
func _vb_negative_fences(dir: String) -> Dictionary:
	# 旧版では未定義なので、候補の負対照だけで呼び出す。
	var identify := Callable(WholeBoard, &"_external_vorbis_identification")
	if not identify.is_valid():
		return {"ok":false,"reason":"candidate Vorbis guard missing","os":2}
	var box := ProjectSettings.globalize_path("user://bgm-vorbis-fences")
	var source_dir := box.path_join("folder")
	if DirAccess.dir_exists_absolute(box) or FileAccess.file_exists(box) \
			or DirAccess.make_dir_recursive_absolute(source_dir) != OK:
		return {"ok":false,"reason":"private folder unavailable","os":2}
	var raw := source_dir.path_join("short.ogg")
	var ignore := box.path_join("ignored.txt")
	var counterfeit := box.path_join("fake.ogg")
	var wav := dir.path_join("pcm-short.wav")
	var from_wav := FileAccess.get_file_as_bytes(wav)
	var fixture := Marshalls.base64_to_raw(VB_OGG_FIXTURE_B64)
	if fixture.size()!=3952 or from_wav.is_empty() or not _vb_write_private(raw,fixture) \
			or not _vb_write_private(ignore,"unsupported test text".to_utf8_buffer()) \
			or not _vb_write_private(counterfeit,from_wav) \
			or FileAccess.get_sha256(raw)!="f179b1e68dec88ba568292b12f3b93ab66c86f81c713b26d6b01cb36f470ef07":
		return {"ok":false,"reason":"fixture bytes","os":2}
	var positive: bool = identify.call(raw) == true
	var guard := {"ordinary_true_vorbis":positive, "non_vorbis_renamed":not identify.call(counterfeit),
		"plain_wav":not identify.call(wav),
		"ogg_opus":WholeBoard.Canvas.ExternalAudio.handles(dir.path_join("opus-short.ogg")) \
			and not identify.call(dir.path_join("opus-short.ogg")),
		"project_ogg":not identify.call("res://data/games/waterways_title.ogg"),
		"project_ogg_absolute":not identify.call(
			ProjectSettings.globalize_path("res://data/games/waterways_title.ogg")),
		"video_extension":not identify.call(box.path_join("video.ogv"))}
	var actual: Array[Dictionary] = []
	for v: bool in guard.values():
		if not v:
			return {"ok":false,"reason":"typed-signature fence","os":1,"guard_only":guard}
	# Four accepted, real stock drops retain the old provisional/final two resources.
	for arm: Array in [["folder",[source_dir],1],["filtered",[raw,ignore],1],
			["mixed",[wav,raw],2],["duplicate_path",[raw,raw],1]]:
		var b := await _vb_open_board()
		var result: Dictionary = await _vb_fence_drop(b, String(arm[0]), PackedStringArray(arm[1]), int(arm[2]),raw)
		await _vb_close_board(b)
		actual.append(result)
		if not bool(result.ok):
			return {"ok":false,"reason":arm[0],"os":result.os,"guard_only":guard,"actual_drop":actual}
	# Use the real existing video-id dispatch with a non-video input. No moving-image/decoder starts.
	var vboard := await _vb_open_board()
	var unchanged: Dictionary = vboard.shot.duplicate(true)
	var hist: Dictionary = vboard.get_edit_history()
	vboard.timing_armed = true
	var replacement := {"video_id":"no-video-in-test"}
	vboard._import_dropped_media(PackedStringArray([raw]),replacement)
	var seen := vboard._media_import_thread != null
	var dest: Dictionary = vboard._media_import_target
	var classified := dest == replacement
	var until := Time.get_ticks_msec()+6000
	while vboard._media_import_thread != null and Time.get_ticks_msec()<until:
		await process_frame
	var video_ok: bool = seen and classified and vboard._media_import_thread==null \
		and vboard.commit_timing.size()==1 and vboard.shot==unchanged and vboard.get_edit_history()==hist \
		and vboard.inspector.is_empty() and vboard._canvas._playing.is_empty()
	await _vb_close_board(vboard)
	return {"ok":video_ok,"reason":"video target preserved" if video_ok else "video target gate or retirement",
		"os":0 if video_ok else 2,"guard_only":guard,"actual_drop":actual,"video_target_rejected":video_ok,
		"decoded_video":false,"opus_played":false}


func _vb_write_private(path: String, bytes: PackedByteArray) -> bool:
	if FileAccess.file_exists(path):
		return false
	var file := FileAccess.open(path,FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.close()
	return FileAccess.get_size(path)==bytes.size()


func _vb_fence_drop(b: VorbisBoard, tag: String, paths: PackedStringArray, want: int, source: String) -> Dictionary:
	var line: Control = b._timeline
	line.call("fit_view")
	var x: float = line.call("pixel",0.0)
	var step: float = float(line.call("pixel",1.0/float(line.FPS)))-x
	var point := Vector2(x+minf(0.25,step*0.25),float(line.HEADER)+float(line.get("row_height"))*0.5)
	var selected: Dictionary = MediaPoint.at_point(line,point)
	var r := {"case":tag,"ok":false,"os":2}
	var data := {"cutscene_files":paths}
	if step<=0.0 or not _vb_inside(line,point) or selected.get("at")!=0.0 or selected.get("layer")!=1 \
			or not line.call("_can_drop_data",point,data):
		return r
	b.timing_armed = true
	line.call("_drop_data",point,data)
	if b._media_import_thread == null:
		return r
	var dest: Dictionary = b._media_import_target
	r["raw_guard_empty"] = not dest.has("direct_vorbis_path")
	var until := Time.get_ticks_msec()+6500
	while b._media_import_thread != null and Time.get_ticks_msec()<until:
		await process_frame
	if b._media_import_thread != null or b.commit_timing.size()!=1 or b.shot.tracks.size()!=want \
			or b._current().get("source")!=source or int(b.get_edit_history().position)!=1:
		return r
	var ids: Dictionary = {}
	for item: Dictionary in b.inspector:
		if item.source == source and item.track == b._current().id and item.audio_class == "AudioStreamOggVorbis" \
				and item.before_stream == 0 and item.after_stream != 0 and not item.end_button_disabled:
			ids[item.after_stream] = true
	r["typed_cold"] = ids.keys()
	r["bands"] = b.shot.tracks.size()
	r["ok"] = r.raw_guard_empty and ids.size()==2 and not b._playing and b._canvas._playing.is_empty()
	r["os"] = 0 if r.ok else 1
	return r


func _vb_open_board() -> VorbisBoard:
	var b := VorbisBoard.new()
	root.add_child(b)
	b.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.edit_shot({"duration":2.5,"layer_order":"free","tracks":[]})
	b._show_aux_bars(true)
	await process_frame
	return b


func _vb_close_board(b: VorbisBoard) -> void:
	if b._playing:
		b.pause()
	if b._media_import_thread != null:
		b._cancel_media_import()
	b.queue_free()
	await process_frame


func _vb_undo_after_rejection(b: VorbisBoard, original: Dictionary, original_history: Dictionary) -> Dictionary:
	var button := b.find_child("StoryHistoryUndo",true,false) as BaseButton
	var before: Dictionary = b.get_edit_history()
	if button == null or button.disabled or not _vb_control(b,button) \
			or not button.pressed.is_connected(Callable(b,"undo_edit")):
		return {"ok":false,"verdict":"HOLD Undo control not reached","os":2}
	button.pressed.emit()
	await process_frame
	var after: Dictionary = b.get_edit_history()
	var ok: bool = b.shot == original and int(after.position) == int(original_history.position) \
		and int(before.position)==int(after.position)+1 and after.labels==before.labels \
		and b.can_redo_edit() and not b._playing and b._canvas._playing.is_empty() \
		and b._canvas._sounds.is_empty()
	return {"ok":ok,"before":before.position,"after":after.position,
		"document_restored":b.shot==original,"can_redo_drop":b.can_redo_edit(),
		"verdict":"PASS" if ok else "FAIL Undo did not remove original D&D","os":0 if ok else 1}


func _vb_trial(b: VorbisBoard, path: String, arm: Dictionary, layer: int) -> Dictionary:
	b.timing_armed = false
	b.commit_timing.clear()
	b.inspector.clear()
	b._timeline.fit_view()
	await process_frame
	var r := {"leaf":arm.leaf,"verdict":"HOLD","os":2}
	var line: Control = b._timeline
	var x0: float = line.call("pixel", 0.0)
	var x1: float = line.call("pixel", 1.0/float(line.FPS))
	var loc := Vector2(x0+minf(0.25,(x1-x0)*0.25), float(line.HEADER)+float(line.get("row_height"))*(float(layer)-0.5))
	var loc_data: Dictionary = MediaPoint.at_point(line, loc)
	var data := {"cutscene_files":PackedStringArray([path])}
	if not _vb_inside(line,loc) or x1 <= x0 or loc_data.get("layer") != layer \
			or loc_data.get("at") != 0.0 or not line.call("_can_drop_data", loc, data) \
			or (bool(arm.allowed) and not b._canvas._sounds.is_empty()) \
			or (not bool(arm.allowed) and (b.shot.tracks.size()!=1 or b._canvas._sounds.size()!=1)) \
			or b._playing or not b._canvas._playing.is_empty():
		r["fault"] = "normal D&D admission"
		return r
	var before := b.shot.duplicate(true)
	var sounds_before: Dictionary = b._canvas._sounds.duplicate()
	var h := b.get_edit_history()
	r["rss_before_drop"] = _vb_mem()
	b.timing_armed = true
	line.call("_drop_data", loc, data)
	if b._media_import_thread == null or b.shot != before or b.get_edit_history() != h:
		r["fault"] = "drop worker or defer not established"
		return r
	var limit := Time.get_ticks_msec()+18000
	while b._media_import_thread != null and Time.get_ticks_msec() < limit:
		await process_frame
	b.timing_armed = false
	r["commit"] = b.commit_timing.duplicate(true)
	r["inspector"] = b.inspector.duplicate(true)
	r["rss_after_commit"] = _vb_mem()
	if b._media_import_thread != null or b.commit_timing.size() != 1:
		r["fault"] = "commit monitor did not observe exactly one natural worker return"
		return r
	if not bool(arm.allowed):
		r["stock_result"] = b._track_status.text
		if b.shot == before and b.get_edit_history() == h and b.inspector.is_empty() \
				and b._canvas._sounds == sounds_before and b._canvas._playing.is_empty() \
				and b._track_status.text == "一度に取り込める音声は合計10分までです。":
			r["verdict"] = "PASS"
			r["os"] = 0
		else:
			r["fault"] = "601 belongs to the unchanged total-length rejection, not corruption"
		return r
	var track := b._current()
	if b.shot.tracks.size() != 1 or track.get("kind") != "audio" or track.get("source") != path \
			or track.get("start") != 0.0 or absf(float(track.get("end",-1)) - float(arm.seconds)) > 0.025 \
			or int(b.get_edit_history().position) != int(h.position)+1:
		r["fault"] = "accepted source, band and one history record"
		return r
	var final_stream: AudioStream = b._canvas._sounds.get(path)
	if final_stream == null or final_stream.get_class() != arm["class"] or b._audio_source_end_jump.disabled \
			or absf(b._audio_source_end_at - float(arm.seconds)) > 0.028 or b._playing \
			or not b._canvas._playing.is_empty():
		r["fault"] = "exact final source endpoint / stream type / no autoplay"
		return r
	var cold: Array[int] = []
	var prev_time := -1
	var completed: Dictionary = b.commit_timing[0]
	for event: Dictionary in b.inspector:
		if event.source != path or event.track != track.id \
				or int(event.begin_us) < maxi(prev_time,int(completed.begin_us)) \
				or int(event.end_us) < int(event.begin_us) or int(event.end_us) > int(completed.end_us):
			r["fault"] = "foreign or reordered synchronous observer"
			return r
		prev_time = int(event.end_us)
		if event.before_stream == 0 and event.after_stream != 0 and not event.end_button_disabled \
				and event.audio_class == arm["class"] \
				and absf(float(event.audio_end)-float(arm.seconds)) <= 0.028:
			if cold.has(int(event.after_stream)):
				r["fault"] = "duplicate ID in cold trace"
				return r
			cold.append(int(event.after_stream))
	r["cold"] = cold
	r["band"] = track.id
	r["final_stream"] = final_stream.get_instance_id()
	if String(arm.leaf) == VB_LEAVES[0] and (cold.is_empty() or cold.back() != final_stream.get_instance_id()):
		r["fault"] = "Vorbis final cache is not the last real observed endpoint resource"
		return r
	var play_result: Dictionary = await _vb_play_stop(b, track.id, final_stream,
		float(arm["start"]), String(arm.leaf) == VB_LEAVES[0], String(arm.leaf) == VB_LEAVES[2])
	r.merge(play_result,true)
	r["rss_after_stop"] = _vb_mem()
	if bool(r.get("played",false)) and bool(r.get("steady_stop",false)):
		r["verdict"] = "PASS"
		r["os"] = 0
	return r


func _vb_play_stop(b: VorbisBoard, id: String, stream: AudioStream, start: float,
		capture_marker: bool, short_opus: bool) -> Dictionary:
	var field := b.find_child("StorySeekField",true,false) as LineEdit
	var button := b._play as BaseButton
	var proof := {"played":false,"steady_stop":false}
	if field == null or not field.is_editable() or not _vb_control(b,field) or field.text_submitted.get_connections().size() != 1 \
			or button == null or button.disabled or not _vb_control(b,button) \
			or not button.pressed.is_connected(Callable(b,"_toggle")):
		proof["fault"] = "stock seek and transport controls"
		return proof
	field.text = str(start)
	field.text_submitted.emit(field.text)
	if not is_equal_approx(b.time,start) or not field.text.is_empty() or b._playing:
		proof["fault"] = "actual numeric seek submitted"
		return proof
	var capture: AudioEffectCapture
	var bus_slot := -1
	if capture_marker:
		capture = AudioEffectCapture.new()
		capture.buffer_length = 0.30
		bus_slot = AudioServer.get_bus_effect_count(0)
		AudioServer.add_bus_effect(0,capture)
	button.pressed.emit()
	var player: AudioStreamPlayer = b._canvas._playing.get(id)
	var pos := -1.0
	var until := Time.get_ticks_msec()+1200
	var max_pos := minf(stream.get_length()-0.025,start+(0.38 if short_opus else 1.4))
	while is_instance_valid(player) and Time.get_ticks_msec() < until:
		pos = player.get_playback_position()
		if player.playing and pos > start + 0.020 and pos < max_pos:
			break
		await process_frame
	var progress: bool = is_instance_valid(player) and player.playing and is_same(player.stream,stream) \
		and b._canvas._playing.get(id) == player and pos > start+0.020 and pos < max_pos
	proof["position"] = pos
	var marker_ok := not capture_marker
	if capture_marker and progress:
		# Same admitted Godot Player; use #1569 position plus existing bundled-audio mixer DFT.
		capture.clear_buffer()
		var rate := AudioServer.get_mix_rate()
		var n := roundi(float(rate)*0.10)
		var cap_end := Time.get_ticks_msec()+850
		while Time.get_ticks_msec()<cap_end and capture.get_frames_available()<n \
				and b._canvas._playing.get(id)==player and player.playing:
			await process_frame
		if capture.get_frames_available()>=n and b._canvas._playing.get(id)==player and player.playing:
			var pcm := capture.get_buffer(n)
			var middle_peak := _vb_tone(pcm,787.0,rate)
			var origin_peak := _vb_tone(pcm,421.0,rate)
			marker_ok = middle_peak>0.025 and middle_peak>4.0*origin_peak
			proof["dummy_mid_787"] = middle_peak
			proof["dummy_head_421"] = origin_peak
	proof["played"] = progress and marker_ok
	var explicit := b._playing and not button.disabled
	if explicit:
		button.pressed.emit()
	if capture_marker:
		AudioServer.remove_bus_effect(0,bus_slot)
	await process_frame
	await process_frame
	proof["steady_stop"] = explicit and not b._playing and b._canvas._playing.is_empty() and not is_instance_valid(player)
	proof["stop_source_retained"] = is_same(b._canvas._sounds.get(String(b._current().get("source",""))),stream)
	if not proof.stop_source_retained:
		proof["steady_stop"] = false
	return proof


func _vb_tone(pcm: PackedVector2Array, hz: float, rate: int) -> float:
	if pcm.is_empty():
		return 0.0
	var re := 0.0
	var im := 0.0
	for i: int in pcm.size():
		var phase := TAU * hz * float(i) / rate
		var sample := (pcm[i].x+pcm[i].y)*0.5
		re += sample*cos(phase)
		im += sample*sin(phase)
	return sqrt(re*re+im*im)*2.0/pcm.size()


func _vb_control(b: Control, c: Control) -> bool:
	return c.is_visible_in_tree() and c.get_window() == root and c.get_viewport() == root and b.is_ancestor_of(c)


func _vb_inside(line: Control, point: Vector2) -> bool:
	if not line.is_visible_in_tree() or line.get_window()!=root or line.get_viewport()!=root \
			or not Rect2(Vector2.ZERO,line.size).has_point(point):
		return false
	var at := line.get_global_transform_with_canvas()*point
	if not root.get_visible_rect().has_point(at):
		return false
	var node := line.get_parent()
	while node is Control:
		var c := node as Control
		if c.clip_contents and not Rect2(Vector2.ZERO,c.size).has_point(
				c.get_global_transform_with_canvas().affine_inverse()*at):
			return false
		node = node.get_parent()
	return true


func _vb_mem() -> Dictionary:
	var result := {}
	if not FileAccess.file_exists("/proc/self/status"):
		return result
	for line: String in FileAccess.get_file_as_string("/proc/self/status").split("\n"):
		if line.begins_with("VmRSS:") or line.begins_with("VmHWM:"):
			var parts := line.split(":",false,1)
			result[parts[0]] = parts[1].strip_edges().to_int()
	return result


func _vb_finish(verdict: String, code: int) -> void:
	var win: Dictionary = {"job":155238081083,"windows_ci_prior_short":95,"fail":0,
		"counts_in_this_run":false,"long_vorbis":false} if _vb_lane == "linux-vorbis-wav" else {}
	print("VORBIS_BGM_RESULT " + JSON.stringify({"outcome":verdict,"arms":_vb_rows,
		"lane":_vb_lane,"actual_arm_count":_vb_rows.size(),"negative_fences":_vb_fences,
		"positionless_drop":_vb_positionless_rows,"short_opus_run_here":_vb_rows.any(
			func(row: Dictionary) -> bool: return row.get("leaf") == VB_LEAVES[2]),"windows_reference_only":win,
		"physical_audio":false,"pixels":false,"native_input":false,
		"memory":"sampled RSS KiB; process-cumulative HWM KiB; no per-arm peak claim",
		"io":"same path SHA reads before trials; inspector commit resource creations, not OS bytes"}))
	quit(code)
