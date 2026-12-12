# #1297：段が埋まっているときの帯の追加と、段番号の無い旧形式の101本目以降。
# 足した帯で検査が通らなくなったり、旧形式の帯が編集画面から消えたりしないことを、保存して開き直して確かめる。
# 空き段がまったく無い（段の絶対の上限まで埋まっている）ときは、理由を出して何も変えずに断る。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Layers := preload("res://scripts/strategy/cutscene_layers.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func band(id: String, layer: Variant) -> Dictionary:
	var track := {"id": id, "kind": "text", "start": 0.0, "end": 2.0, "source": "", "properties": {"text": id}, "keys": {}}
	if layer != null:
		track.layer = layer
	return track


# JSON に書き出して読み直し、エディターで開き直す（ディスク保存と同じ文字列を通す）。
func reopen(board: Variant) -> void:
	var path := "user://issue_1297_full_layers.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(board.shot))
	file.close()
	var loaded: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	board.edit_shot(loaded)
	await process_frame


# 帯ごとに、タイムラインの行（帯そのものの行）があるか。
func all_rows_shown(board: Variant) -> bool:
	var shown := {}
	for item: Dictionary in board._timeline.rows:
		if String(item.prop).is_empty() and int(item.track) >= 0:
			shown[int(item.track)] = true
	return shown.size() == board.shot.tracks.size()


func ids_of(tracks: Array) -> Array:
	return tracks.map(func(t: Dictionary) -> String: return t.id)


func run() -> void:
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 1) 段1〜100が全部同じ時間で埋まっていても、足した帯は重ならない段へ置かれ、保存し直しても検査を通る
	var full: Array = []
	for i in 100:
		full.append(band("f%03d" % i, i + 1))
	board.edit_shot({"duration": 2.0, "tracks": full})
	await process_frame
	check(Cuts.validate(board.shot).is_empty(), "段1〜100が埋まった演出は検査を通る")
	board.seek(0.0)
	board.add_short_text()
	board.add_track("text")
	await process_frame
	check(board.shot.tracks.size() == 102 and Cuts.validate(board.shot).is_empty(),
		"満杯から2本足しても検査を通る：%s" % Cuts.validate(board.shot))
	var layers: Array = board.shot.tracks.map(func(t: Dictionary) -> int: return int(t.layer))
	await reopen(board)
	check(board.shot.tracks.size() == 102 and Cuts.validate(board.shot).is_empty()
			and board.shot.tracks.map(func(t: Dictionary) -> int: return int(t.layer)) == layers,
		"保存して開き直しても102本・段・検査が保たれる")
	check(all_rows_shown(board), "開き直した102本すべてに行がある")
	# 2) 段番号の無い旧形式101本：開くと101本すべてが行に出て、足しても重なり順のまま検査を通る
	var legacy: Array = []
	for i in 101:
		legacy.append(band("t%03d" % i, null))
	var legacy_ids := ids_of(legacy)
	board.edit_shot({"duration": 2.0, "tracks": legacy.duplicate(true)})
	await process_frame
	check(board.shot.tracks.size() == 101 and all_rows_shown(board), "旧形式の101本すべてに行がある（%d行）" % board._timeline.rows.size())
	check(ids_of(board.shot.tracks) == legacy_ids, "旧形式の帯の並び（重なり順）は変えない")
	board.add_short_text()
	await process_frame
	check(board.shot.tracks.size() == 102 and Cuts.validate(board.shot).is_empty(),
		"旧形式101本に足しても検査を通る：%s" % Cuts.validate(board.shot))
	await reopen(board)
	check(board.shot.tracks.size() == 102 and Cuts.validate(board.shot).is_empty() and all_rows_shown(board),
		"保存して開き直しても102本すべてが見え、検査を通る")
	check(ids_of(board.shot.tracks).slice(0, 101) == legacy_ids, "開き直しても旧101本の並びとIDが保たれる")
	# 3) 段の絶対の上限まで同じ時間で埋まっている（空き段が無い）ときは、理由を出して何も変えずに断る。
	#    1万本を画面に並べると重いので、行は作らずに演出だけを差し替えて追加の処理を呼ぶ。
	var packed: Array = []
	for i in Layers.LAYER_HARD_MAX:
		packed.append(band("h%05d" % i, i + 1))
	board.shot = {"duration": 2.0, "tracks": packed}
	board.selected = -1
	board.time = 0.0
	var history: int = board.get_edit_history().labels.size()
	board.add_short_text()
	var status: Label = board._track_status
	check(board.shot.tracks.size() == Layers.LAYER_HARD_MAX and Cuts.validate(board.shot).is_empty(),
		"空き段が無ければ帯を足さず、検査も通ったまま：%s" % Cuts.validate(board.shot))
	check(board.selected == -1 and board.get_edit_history().labels.size() == history, "選択と履歴も変えない")
	check(status.visible and status.text.contains("空き段"), "断った理由を表示する：%s" % status.text)
	board.free()
	print("満杯の段への追加と旧形式の101本目以降　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func check(ok: bool, title: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + title)
