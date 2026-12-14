# 段の端と不正な値：最終段で重ならない、不正な段は開くときに直す、保存して開き直しても段が残る。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Layers := preload("res://scripts/strategy/cutscene_layers.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func band(id: String, layer: Variant, start := 0.0, end := 3.0) -> Dictionary:
	var track := {"id": id, "kind": "text", "start": start, "end": end, "source": "", "properties": {}, "keys": {}}
	if layer != null:
		track.layer = layer
	return track


func run() -> void:
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 1) 手書き JSON の不正な段（0・負・文字・上限超過）は、開くときに最下段へ振り直して見えるようにする
	board.edit_shot({"duration": 10.0, "tracks": [band("ok", 2), band("zero", 0), band("neg", -3), band("text", "x"), band("big", Layers.LAYER_HARD_MAX + 1)]})
	await process_frame
	var layers: Array = board.shot.tracks.map(func(t: Dictionary) -> int: return int(t.layer))
	check(Cuts.validate(board.shot).is_empty(), "不正な段は開くと直り、検査を通る：%s" % Cuts.validate(board.shot))
	check(layers.min() >= 1 and layers.max() <= 100 and layers.size() == 5 and layers[0] == 2,
		"帯は消えず、正しい段は変わらない：%s" % str(layers))
	check(board.shot.tracks.all(func(t: Dictionary) -> bool: return Layers.valid_value(t.layer)), "全ての帯が正しい段を持つ")
	# 2) 小数で書かれた整数の段（2.0）は正しい値として受け入れる
	check(Layers.valid_value(2.0) and not Layers.valid_value(2.5) and not Layers.valid_value(0) and not Layers.valid_value("2"), "段の値の判定")
	board.edit_shot({"duration": 10.0, "tracks": [band("a", 2.0), band("b", 3.0)]})
	await process_frame
	check(Cuts.validate(board.shot).is_empty() and board.shot.tracks[0].id == "a", "2.0 の段は受け入れる")
	# 3) 実際の最終段に帯があるとき、挿入して帯を重ねない。
	var last := Layers.LAYER_HARD_MAX
	board.edit_shot({"duration": 10.0, "tracks": [band("prev", last-1), band("last", last)]})
	await process_frame
	check(not Layers.can_shift_down(board.shot, last-1) and not Layers.can_shift_down(board.shot, last)
		and Layers.can_shift_down(board.shot, last+1), "最後の段が使われていれば、そこから後ろへはずらせない")
	var before: Array = board.shot.tracks.duplicate(true)
	board._layer_menu_action(4, last-1)
	await process_frame
	check(board.shot.tracks == before and Cuts.validate(board.shot).is_empty(), "最終段まで使っていると挿入を拒み、何も変えない")
	# 4) 段100まで使っているとき、新しい帯は重ならない段へ置く
	board.edit_shot({"duration": 10.0, "tracks": [band("n100", 100, 0.0, 10.0)]})
	await process_frame
	board.add_track("text")
	await process_frame
	check(Cuts.validate(board.shot).is_empty() and board.shot.tracks.size() == 2, "段100の帯と重ならない段へ新しい帯を置く：%s" % Cuts.validate(board.shot))
	# 5) 段の挿入と削除は取り消せる
	board.edit_shot({"duration": 10.0, "tracks": [band("a", 1), band("b", 2)]})
	await process_frame
	var snapshot: Array = board.shot.tracks.duplicate(true)
	board._layer_menu_action(4, 1)
	await process_frame
	check(int(board.shot.tracks[0].layer) == 2 and int(board.shot.tracks[1].layer) == 3, "段を挿入すると以降が1段ずつ下がる")
	board.undo_edit()
	check(board.shot.tracks == snapshot, "段の挿入を取り消せる")
	# 6) 保存して開き直しても段が残る
	board.edit_shot({"duration": 10.0, "tracks": [band("a", 1, 0.0, 2.0), band("b", 1, 4.0, 6.0), band("c", 3)]})
	await process_frame
	var text := JSON.stringify(board.shot)
	var loaded: Variant = JSON.parse_string(text)
	board.edit_shot(loaded)
	await process_frame
	check(Cuts.validate(board.shot).is_empty() and board.shot.tracks.map(func(t: Dictionary) -> String: return "%s@%d" % [t.id, int(t.layer)]) == ["a@1", "b@1", "c@3"],
		"保存して開き直しても段と時間が残る")
	# 7) 段を持たない古い演出が101本（全部が重なる）でも、全部が見えて、足しても検査を通る（古い形式に本数の制限は無い）
	var legacy: Array = []
	for i in 101:
		legacy.append(band("t%d" % i, null, 0.0, 2.0))
	board.edit_shot({"duration": 2.0, "tracks": legacy})
	await process_frame
	check(Cuts.validate(board.shot).is_empty() and Layers.max_layer(board.shot) == 101 and Layers.row_count(board.shot) >= 101,
		"段の無い101本は、101段まで全部見える：%s" % Cuts.validate(board.shot))
	board.add_track("text")
	await process_frame
	check(board.shot.tracks.size() == 102 and Cuts.validate(board.shot).is_empty(), "101本の演出に1本足しても検査を通る：%s" % Cuts.validate(board.shot))
	# 8) 段1〜100が全部使われていても、足すと重ならない段へ置き、挿入も101段へ広がる
	var full: Array = []
	for i in 100:
		full.append(band("f%d" % i, i + 1, 0.0, 2.0))
	board.edit_shot({"duration": 2.0, "tracks": full})
	await process_frame
	var full_before: Array = board.shot.tracks.duplicate(true)
	board._layer_menu_action(4, 2)
	await process_frame
	check(board.shot.tracks[0].layer == 1 and board.shot.tracks[1].layer == 3
		and board.shot.tracks.back().layer == 101 and Cuts.validate(board.shot).is_empty(), "段100まで埋まっていても挿入できる")
	check(board.undo_edit() and board.shot.tracks == full_before,"挿入を一度で戻す")
	board.add_track("text")
	await process_frame
	check(board.shot.tracks.size() == 101 and Cuts.validate(board.shot).is_empty(), "満杯でも足せて、検査を通る：%s" % Cuts.validate(board.shot))
	board.undo_edit()
	check(board.shot.tracks == full_before, "取り消すと満杯の状態に戻る")
	# 9) 101段まで使っている演出から1本消しても、残りの段は不正にならない（本数が減っても段は変わらない）
	var wide: Array = []
	for i in 101:
		wide.append(band("w%d" % i, i + 1, 0.0, 2.0))
	board.edit_shot({"duration": 2.0, "tracks": wide})
	await process_frame
	board.shot.tracks.remove_at(0)
	check(Cuts.validate(board.shot).is_empty() and Layers.valid_value(101), "1本消しても段101の帯は不正にならない：%s" % Cuts.validate(board.shot))
	var kept: Array = board.shot.tracks.map(func(t: Dictionary) -> int: return int(t.layer))
	board.edit_shot(board.shot)
	await process_frame
	check(board.shot.tracks.map(func(t: Dictionary) -> int: return int(t.layer)) == kept, "開き直しても段は書き換わらない")
	check(not Layers.valid_value(Layers.LAYER_HARD_MAX + 1) and Layers.valid_value(Layers.LAYER_HARD_MAX), "段の番号の絶対の上限")
	print("演出の段の端と不正な値　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
