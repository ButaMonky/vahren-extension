# #2349: 同時に読み込んだMP3の後続を先頭の全解析まで待たせない。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Fixture := preload("res://tests/editor_cutscene_waveform.gd")
var _board: Control
var _line: Control
var _paths := PackedStringArray()
var _checks := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, label: String) -> void:
	_checks += 1
	_failed += int(not value)
	print("MP3_MULTI ", label, " ", value)


func _run() -> void:
	_board = Board.new()
	root.add_child(_board)
	await process_frame
	_line = _board.get("_timeline")
	var tracks: Array[Dictionary] = []
	var data := Marshalls.base64_to_raw(Fixture.TONE_MP3)
	# 既存の試験素材の連続フレームだけを使い、前の素材がすぐ終わらない長さにする。
	for i in 5:
		var local := "user://issue2349-multi-%s-%s-%s.mp3" % [OS.get_process_id(), Time.get_ticks_usec(), i]
		var path := ProjectSettings.globalize_path(local)
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			break
		for _copy in 64:
			file.store_buffer(data)
		file.close()
		_paths.append(path)
		tracks.append({"kind": "audio", "source": path})
	_check(tracks.size() == 5, "独立した5本の音源と準備枠の上限")
	if tracks.size() == 5:
		await _exercise(tracks)
		await _exercise_scene_cancellation()
	_board.queue_free()
	await process_frame
	for path in _paths:
		DirAccess.remove_absolute(path)
	print("MP3_MULTI_RESULT ", _checks - _failed, "/", _checks)
	quit(int(_failed > 0))


func _exercise(tracks: Array[Dictionary]) -> void:
	_line.call("sync_waveforms", tracks)
	_line.set_process(false)
	var waves: Array = _line.get("_waveforms").values()
	_line.call("_process", 0.0)
	var first: Variant = waves.front()
	var cancel_pending: bool = first.get("_loader") is Thread or first.analyzed > 0.0
	_check(cancel_pending, "最初の読込が成立")
	_line.call("sync_waveforms", tracks.slice(1))
	_line.set_process(false)
	_line.call("_process", 0.0)
	_check(not _line.get("_waveforms").has(tracks.front().source), "取消した音源の波形を破棄")
	var owner: Variant = _line.get("_wave_load_owner")
	if is_same(owner, first):
		_check(not _line.get("_waveforms").values().any(func(w): return w.get("_loader") is Thread),
			"取消したワーカーの終了まで別のワーカーを始めない")
	var wait_until := Time.get_ticks_msec() + 5000
	while is_same(first, _line.get("_wave_load_owner")) and Time.get_ticks_msec() < wait_until:
		_line.call("_process", 0.0)
		_line.set_process(false)
		await process_frame
	_check(not is_same(first, _line.get("_wave_load_owner")), "取消した波形は次の読込を永久に妨げない")
	_line.call("sync_waveforms", tracks)
	_line.set_process(false)
	waves = _line.get("_waveforms").values()
	first = waves.front()
	var largest := 0
	var all_started_before_first_complete := false
	wait_until = Time.get_ticks_msec() + 7000
	while Time.get_ticks_msec() < wait_until:
		_line.call("_process", 0.0)
		_line.set_process(false)
		var active := 0
		for w: Variant in waves:
			var worker: Thread = w.get("_loader")
			active += int(worker != null and worker.is_alive())
		largest = maxi(active, largest)
		if first.done:
			break
		if waves.slice(0, 4).all(func(w): return w.analyzed > 0.0):
			all_started_before_first_complete = true
			break
		await process_frame
	_check(first.seconds >= 30.0, "先頭の完全解析を待つと差が出る長さ")
	_check(all_started_before_first_complete, "先頭の全解析より前に4本の解析済み波形を表示できる")
	_check(largest <= 1, "波形用の同時ワーカーは1本以下")
	var waiting: Variant = waves[4]
	_check(waiting.analyzed == 0.0 and waiting.get("_loader") == null,
		"先頭4本を準備中は5本目のデコーダーを開かない")
	_line.call("sync_waveforms", tracks.slice(1))
	_line.set_process(false)
	wait_until = Time.get_ticks_msec() + 5000
	while waiting.analyzed <= 0.0 and Time.get_ticks_msec() < wait_until:
		_line.call("_process", 0.0)
		_line.set_process(false)
		await process_frame
	_check(waiting.analyzed > 0.0, "先頭枠が空いた後は5本目も準備できる")
	_line.call("sync_waveforms", [])
	_line.set_process(false)
	wait_until = Time.get_ticks_msec() + 5000
	while _line.get("_wave_load_owner") != null and Time.get_ticks_msec() < wait_until:
		_line.call("_process", 0.0)
		_line.set_process(false)
		await process_frame


func _exercise_scene_cancellation() -> void:
	_board.edit_shot({"duration":3.0,"layer_order":"free","tracks":[]})
	await process_frame
	_board.call("_import_dropped_media", _paths.slice(0, 4), {"layer": 1, "at": 0.0})
	var expiry:=Time.get_ticks_msec()+8000
	while _board.get("_media_import_thread")!=null and Time.get_ticks_msec()<expiry:
		await process_frame
	var actual: Array=_board.get("shot").tracks
	_check(actual.size()==4,"通常ドロップ4本")
	if actual.size()!=4:
		return
	_line.call("sync_waveforms",[])
	_line.call("sync_waveforms",actual)
	_line.set_process(false)
	_line.call("_process",0.0)
	var discarded:Variant=_line.get("_wave_load_owner")
	var started: bool = discarded != null and discarded.has_compressed_loader()
	_check(started, "実在読込を始めた音源")
	if not started:
		return
	var removed:String=_line.get("_wave_load_source")
	var which:=actual.find_custom(func(tr): return tr.source==removed)
	_board.call("_remove_track_at",which)
	_line.set_process(false)
	_check(_board.get("shot").tracks.size()==3 and not _line.get("_waveforms").has(removed),"実際の帯削除で元参照なし")
	var undo:bool=_board.call("undo_edit")
	_line.set_process(false)
	var fresh:Variant=_line.get("_waveforms").get(removed)
	_check(undo and fresh!=null and not is_same(fresh,discarded),"Undoで同じファイルを新規の解析へ")
	_board.edit_shot({"duration":3.0,"layer_order":"free","tracks":[]})
	_line.set_process(false)
	_check(_board.get("shot").tracks.is_empty() and _line.get("_waveforms").is_empty(),"場面切替で中間結果を公開しない")
	var new_paths:=PackedStringArray([removed])
	_board.call("_import_dropped_media",new_paths,{"layer":1,"at":0.0})
	expiry=Time.get_ticks_msec()+8000
	while _board.get("_media_import_thread")!=null and Time.get_ticks_msec()<expiry:
		await process_frame
	_line.set_process(false)
	var after:Variant=_line.get("_waveforms").get(removed)
	_check(after!=null and not is_same(after,discarded) and not is_same(after,fresh),"新場面の同じファイルが別の解析")
	expiry=Time.get_ticks_msec()+8000
	while after!=null and after.analyzed<=0 and Time.get_ticks_msec()<expiry:
		_line.call("_process",0.0)
		_line.set_process(false)
		await process_frame
	_check(after!=null and after.analyzed>0 and not is_same(discarded,_line.get("_wave_load_owner"))
		and _line.get("_waveforms").size()==1,"元ワーカー終了後に新場面1本だけに波形を発行")
