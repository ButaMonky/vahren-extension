# 作品検査の一覧から音が尽きる位置と隠れたカメラを開く。音素材は試験用に生成する。
extends SceneTree

const MapEditor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Loader := preload("res://scripts/data_loader.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


# 正常な切り替えと意図的な無音の帯を、実際に問題がある帯と同じ作品に置く。
func _run() -> void:
	var wav := AudioStreamWAV.new()
	wav.mix_rate = 8000
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	var samples := PackedByteArray()
	samples.resize(8000)
	for i in samples.size():
		samples[i] = roundi(32 * sin(TAU * i / 80.0)) & 255
	wav.data = samples
	var path := "user://timeline-check-%d.wav" % OS.get_process_id()
	if not _check(wav.save_to_wav(path) == OK, "1秒のWAVを作る"):
		_finish()
		return
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var shot := {"duration": 6.0, "tracks": [
		{"kind": "camera", "id": "wide", "title": "広場の全景", "start": 0.0, "end": 3.0},
		{"kind": "audio", "id": "bell", "title": "鐘", "source": path, "start": 1.0, "end": 3.5,
			"source_in": 0.25},
		{"kind": "camera", "id": "near", "title": "門の近景", "start": 2.5, "end": 4.0},
		{"kind": "camera", "id": "exit", "title": "街道", "start": 4.0, "end": 6.0},
		{"kind": "audio", "id": "short", "source": path, "start": 0.0, "end": 0.5},
		{"kind": "audio", "id": "muted", "source": path, "start": 2.0, "end": 4.0, "properties": {"volume": 0.0}},
		{"kind": "audio", "id": "fade", "source": path, "start": 2.0, "end": 4.0,
			"keys": {"volume": [[0.0, 1.0], [0.5, 0.0]]}},
		{"kind": "audio", "id": "blank", "start": 4.0, "end": 6.0},
		{"kind": "audio", "id": "exact", "source": path, "start": 4.0, "end": 5.0},
	]}
	data.events = [{"id": "market", "name": "朝の広場", "start": "scene", "nodes": [
		{"id": "scene", "title": "開門", "kind": "shot", "shot": shot, "next": "done"},
		{"id": "done", "kind": "end", "text": "完"}]}]
	data.intro_events = {"blue": "market", "red": "market"}
	var editor := MapEditor.new()
	editor.initial_data = data
	root.add_child(editor)
	await process_frame
	var before: Dictionary = editor.doc.data.duplicate(true)
	before.events[0].nodes[0].shot.layer_order = "free"
	for expected in [[1, 1.75, "鐘"], [0, 2.5, "広場の全景"]]:
		editor._inspect_project()
		var dialog := editor.get_child(-1) as Inspector
		var capture := OS.get_environment("VAHREN_TIMELINE_CHECK_CAPTURE")
		if expected[0] == 1 and not capture.is_empty():
			await process_frame
			await RenderingServer.frame_post_draw
			_check(dialog.get_texture().get_image().save_png(capture) == OK, "検査一覧を画像に保存")
		var issues := dialog.issues
		_check(issues.size() == 2, "短い切り出し・無音・端だけ接するカメラは正常")
		var index := -1
		for i in issues.size():
			if issues[i].get("track", -1) == expected[0] and issues[i].get("time", -1.0) == expected[1]:
				index = i
		if _check(index >= 0, "%sの時刻を検出" % expected[2]):
			var issue := issues[index]
			_check(expected[2] in issue.message and "開門" in issue.message and ("%.2f" % expected[1]) in issue.message,
				"作者の場面名・帯名・時刻が一覧から読める")
			if expected[0] == 0:
				_check("門の近景" in issue.message, "隠したカメラも特定する")
			dialog._list.select(index)
			dialog._list.item_selected.emit(index)
			dialog._jump.pressed.emit()
			await process_frame
			await process_frame
			var events := editor.get_child(-1) as MapEditor.EventEditor
			if _check(events != null, "警告のボタンからイベント編集を開く"):
				_check(events._event().id == "market" and events._node().id == "scene"
					and events._shot.selected == expected[0] and is_equal_approx(events._shot.time, expected[1]),
					"該当イベント・場面・トラック・時刻へ移動")
				events.queue_free()
		else:
			dialog.queue_free()
		await process_frame
	_check(editor.doc.data == before and not editor._dirty, "検査と移動で作品に変更が付かない")
	# 分割時に残した元の時計と、帯の開始前に音が尽きている場合も再生と同じ結果になる。
	shot.tracks[0].end = 2.5
	var bell: Dictionary = shot.tracks[1]
	bell.source_clock = [0.5, 0.25]
	_check(_warning_time(data, 1) == 1.25, "分割した帯の元の時計を使う")
	bell.source_clock = [0.0, 0.5]
	_check(_warning_time(data, 1) == 1.0, "開始時点ですでに音が尽きているときは帯の先頭を示す")
	bell.erase("source_clock")
	bell.end = 1.75
	_check(Inspector.inspect(data).is_empty(), "音源に合う長さと重ならないカメラに直すと警告が消える")
	# 帯の終端で鳴り始める段階キーは聞こえず、終端直前に音量が上がる補間は聞こえる。
	bell.end = 3.0
	bell.keys = {"volume": [[0.0, 0.0, "step"], [2.0, 1.0]]}
	_check(_warning_time(data, 1) < 0.0, "次の区間の頭だけ音があるときは警告しない")
	bell.keys = {"volume": [[0.0, -2.0], [2.0, 0.1]]}
	_check(_warning_time(data, 1) == 1.75, "無音で始まっても終端近くで音が出る区間は検出")
	# 3本が同時に有効なら再生順の最後のカメラが隠す側になる。
	shot.tracks[0].end = 3.0
	shot.tracks.append({"kind": "camera", "id": "top", "title": "時計塔", "start": 2.5, "end": 3.0,
		"properties": {"zoom": 2.0}})
	var third := false
	for warning in Inspector.inspect(data):
		if warning.get("track") == 0 and warning.time == 2.5:
			third = "時計塔" in warning.message and Inspector.Cuts.sample(shot, warning.time).camera.zoom == 2.0
	_check(third, "3本重なる時刻も警告名が実際に映るカメラと一致")
	# 埋め込んだ子の一部だけを親に出し、その範囲で聞こえない音と隠れるカメラを調べる。
	var embedded := {"duration": 5.0, "tracks": [
		{"id": "inner_bell", "kind": "audio", "source": path, "start": 0.5, "end": 3.0},
		{"id": "first", "kind": "camera", "start": 0.0, "end": 2.5},
		{"id": "visible", "kind": "camera", "start": 1.0, "end": 2.0},
		{"id": "outside", "kind": "camera", "start": 0.0, "end": 0.25}]}
	shot.tracks = [{"id": "inset", "title": "小窓", "kind": "composition",
		"start": 2.0, "end": 3.0, "source_in": 1.25, "shot": embedded}]
	var nested := Inspector.inspect(data)
	_check(nested.size() == 2, "小窓で使わない時刻の重なりは数えない")
	var positions := {}
	for warning in nested:
		if warning.get("track") == 0 and "小窓" in warning.message:
			positions[warning.time] = warning.message
	_check(positions.has(2.0) and "visible" in positions[2.0], "子の重なりを親の表示開始時刻へ写す")
	_check(positions.has(2.25) and "inner_bell" in positions[2.25], "子の音切れを親の帯と時刻に対応させる")
	var legacy := data.duplicate(true)
	var unordered: Dictionary = legacy.events[0].nodes[0].shot
	unordered.erase("layer_order")
	unordered.tracks.append({"id": "back", "kind": "background", "start": 0.0, "end": 6.0})
	var moved := Inspector.inspect(legacy)
	_check(moved.size() == 2 and moved.all(func(issue: Dictionary) -> bool: return issue.get("track") == 1)
		and not unordered.has("layer_order"), "検査の移動先が、旧演出を開いた後の帯の段を指す")
	editor.queue_free()
	await process_frame
	DirAccess.remove_absolute(path)
	_finish()


# 返された警告の移動時刻を取り出す。
func _warning_time(data: Dictionary, index: int) -> float:
	for issue in Inspector.inspect(data):
		if issue.get("track", -1) == index:
			return float(issue.get("time", -1.0))
	return -1.0


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


func _finish() -> void:
	print("演出の時間検査　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
