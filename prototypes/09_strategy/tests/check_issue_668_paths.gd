# 通常検査が壊れた演出参照を一箇所ずつ出し、並べ替えても同じ素材欄を直せることを確かめる。
extends SceneTree

const Composition := preload("res://scripts/strategy/cutscene_composition.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
var _passed := 0
var _failed := 0


# 描画を必要としない参照診断と差し替えの比較を実行する。
func _initialize() -> void:
	_run.call_deferred()


# 固有の保存先を使い、同名の帯と入れ子の帯を別の使用箇所として扱う。
func _run() -> void:
	_check_references()
	_check_replacement_limits()
	_check_replacement_loop()
	_check_assets()
	_check_dialogue_voice()
	print("参照の検査と修復先　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 同じ表示名の帯が二つ、手前の場面がそれらを間接に利用する作品。
func _check_references() -> void:
	var one := _reference("a", "missing_a", 1)
	var two := _reference("b", "missing_b", 2)
	var child := _embedded("child", [_reference("inside", "missing_child", 1)], 3)
	var source := _shot("source", [one, two, child])
	var relay := _shot("relay", [_reference("use_source", "source", 1)])
	var main := _shot("main", [_reference("use_relay", "relay", 1)])
	var data := _project([main, relay, source])
	var failures := Inspector.inspect(data).filter(func(issue: Dictionary) -> bool:
		return String(issue.get("message", "")).contains("missing_"))
	var paths: Array = []
	for issue: Dictionary in failures:
		if issue.get("id") == "event" and issue.get("node") == "source":
			paths.append(issue.get("track_path", []))
	_check(failures.size() == 3 and paths.size() == 3, "上流に同じ欠落を繰り返さず編集元の3件を表示する")
	_check(["a"] in paths and ["b"] in paths and ["child", "inside"] in paths,
		"同名の別帯と入れ子の帯をIDで区別する")


# 他にも欠落がある草稿で一件ずつ直せる一方、新しい循環や階層超過は許さない。
func _check_replacement_limits() -> void:
	var source := _shot("source", [_reference("unrelated", "missing_other", 1),
		_embedded("embedded", [_reference("change", "missing_change", 1)], 2)])
	var leaf := _shot("leaf", [])
	var tail2 := _shot("tail_2", [_reference("tail2_tail3", "tail_3", 1)])
	var tail1 := _shot("tail_1", [_reference("tail1_tail2", "tail_2", 1)])
	var tail0 := _shot("tail_0", [_reference("tail0_tail1", "tail_1", 1)])
	var tail3 := _shot("tail_3", [_reference("tail3_leaf", "leaf", 1)])
	var doc := _project([source, leaf, tail0, tail1, tail2, tail3])
	var origin := {"event": "event", "node": "source"}
	var target := ["embedded", "change"]
	var trial: Dictionary = source.shot.duplicate(true)
	var track := Composition.track_at_path(trial, target)
	track.shot_ref.node = "leaf"
	_check(Composition.reference_replacement_problem(trial, doc, origin, target).is_empty(),
		"別の帯に欠落が残っていても正しい参照に直せる")
	track.shot_ref.node = "tail_0"
	_check(not Composition.reference_replacement_problem(trial, doc, origin, target).is_empty(),
		"埋め込みの経路を含めて既存の参照深さの上限を守る")
	track.shot_ref.node = "source"
	_check(not Composition.reference_replacement_problem(trial, doc, origin, target).is_empty(),
		"別に欠落があっても新しい循環参照は許さない")



# 既存の循環エラーがあっても置換した帯の繰り返し範囲を検証する。
func _check_replacement_loop() -> void:
	var change := _reference("change", "long", 2)
	change.loop = true
	change.loop_end = 1.5
	var source := _shot("source", [_reference("cycle", "source", 1), change])
	var long_shot := _shot("long", [])
	var short_shot := _shot("short", [])
	short_shot.shot.duration = 1.0
	var doc := _project([source, long_shot, short_shot])
	var origin := {"event": "event", "node": "source"}
	var trial: Dictionary = source.shot.duplicate(true)
	_check(Composition.reference_replacement_problem(trial, doc, origin, ["change"]).is_empty(),
		"既存の循環があっても長さが足りる参照を選べる")
	trial.tracks[1].shot_ref.node = "short"
	_check(not Composition.reference_replacement_problem(trial, doc, origin, ["change"]).is_empty(),
		"先に検出される循環に隠れた短い繰り返し範囲を拒否する")


# 開いた一覧を残したまま帯順を変えても、選んだ一箇所だけを置換できる。
func _check_assets() -> void:
	var folder := ProjectSettings.globalize_path("user://issue-668-assets-%d" % Time.get_ticks_usec())
	if not _check(DirAccess.make_dir_recursive_absolute(folder) == OK, "試験素材の場所を作る"):
		return
	var missing := folder.path_join("missing.png")
	var replacement := folder.path_join("replacement.png")
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.RED)
	if not _check(image.save_png(replacement) == OK, "差し替え用画像を作る"):
		return
	var one := _background("one", missing, 1)
	var two := _background("two", missing, 2)
	var leaf := _background("leaf", missing, 1)
	leaf.locked = true
	var source := _shot("source", [one, two, _embedded("child", [leaf], 3)])
	var document := Document.new()
	document.data = _project([_shot("main", [_reference("use_source", "source", 1)]), source])
	var saved_issues := document.asset_issues().filter(func(issue: Dictionary) -> bool:
		return issue.get("route") == "repair_event" and String(issue.get("path", "")).ends_with("/missing.png"))
	if not _check(saved_issues.size() == 3, "同じ欠落画像の3つの使用箇所を個別に見つける"):
		return
	var old_row: Dictionary = saved_issues[0]
	_check(old_row.get("track_path", []) == ["one"], "差し替えの行には帯IDがある")
	source.shot.tracks.reverse()
	if _check(document.repair_asset(old_row, replacement), "並べ替え前の選択から同じ帯を差し替える"):
		_check(FileAccess.file_exists(one.source) and two.source == missing and leaf.source == missing,
			"同じ画像を使う他の帯を変更しない")
		_check(not document.repair_asset(old_row, replacement), "修復済みの古い行で別の帯を直さない")
	var nested := document.asset_issues().filter(func(issue: Dictionary) -> bool:
		return issue.get("track_path", []) == ["child", "leaf"])
	if _check(nested.size() == 1 and document.repair_asset(nested[0], replacement), "埋め込みの子の欄だけ直す"):
		_check(FileAccess.file_exists(leaf.source) and leaf.locked and two.source == missing,
			"専用修復では子のロックを保ち、別の帯へ転記しない")
	var original: Array = document.asset_issues().filter(func(issue: Dictionary) -> bool:
		return issue.get("track_path", []) == ["two"])
	if _check(original.size() == 1, "削除する使用箇所の行を取る"):
		var index: int = source.shot.tracks.find(two)
		source.shot.tracks.remove_at(index)
		var created := two.duplicate(true)
		source.shot.tracks.insert(index, created)
		_check(not document.repair_asset(original[0], replacement) and created.source == missing,
			"削除した帯と同じIDで作り直した別帯は古い行から修復しない")


# 同じ文章と同じ音声を使う行でも、同一の編集行だけを個別に直す。
func _check_dialogue_voice() -> void:
	var folder := ProjectSettings.globalize_path("user://issue-668-voice-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var missing := folder.path_join("missing.wav")
	var replacement := folder.path_join("replacement.wav")
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_8_BITS
	sound.mix_rate = 8000
	var samples := PackedByteArray()
	samples.resize(800)
	samples.fill(128)
	sound.data = samples
	if not _check(sound.save_to_wav(replacement) == OK, "差し替え用音声を作る"):
		return
	var first := {"text": "同じ台詞", "voice": missing}
	var second := first.duplicate()
	var lines := [first, second]
	var document := Document.new()
	document.data = _project([{"id": "talk", "kind": "dialogue", "title": "会話", "next": "end", "lines": lines}])
	var rows := document.asset_issues().filter(func(issue: Dictionary) -> bool: return issue.has("dialogue_line"))
	if not _check(rows.size() == 2, "同じ声を使う同じ台詞の行を二つ見つける"):
		return
	lines.reverse()
	if _check(document.repair_asset(rows[0], replacement), "並べ替えても元の台詞の音声を直す"):
		_check(FileAccess.file_exists(String(first.voice)) and second.voice == missing, "もう片方の台詞の音声を変えない")
	lines.remove_at(0)
	var third := second.duplicate()
	lines.push_front(third)
	_check(not document.repair_asset(rows[1], replacement) and third.voice == missing,
		"削除した行の古い検査結果で同じ見た目の別行を修復しない")



# 同名の場面と帯でもIDは区別できる作品を作る。
func _project(nodes: Array) -> Dictionary:
	return {"events": [{"id": "event", "name": "参照修復", "start": nodes[0].id,
		"nodes": nodes + [{"id": "end", "kind": "end", "text": "終了"}]}]}


# 通常の参照帯を用意する。
func _reference(id: String, target: String, layer: int) -> Dictionary:
	return {"id": id, "kind": "composition", "title": "同じ表示名", "start": 0.0, "end": 1.0,
		"layer": layer, "shot_ref": {"event": "event", "node": target}}


# 作品の中へ直接保存される親帯を用意する。
func _embedded(id: String, tracks: Array, layer: int) -> Dictionary:
	return {"id": id, "kind": "composition", "title": "同じ表示名", "start": 0.0, "end": 1.0,
		"layer": layer, "shot": {"duration": 2.0, "tracks": tracks}}


# 同じ名前で素材を使用する帯を作る。
func _background(id: String, source: String, layer: int) -> Dictionary:
	return {"id": id, "kind": "background", "title": "同じ表示名", "start": 0.0, "end": 1.0,
		"layer": layer, "source": source}


# 結末へ続く演出の場面を作る。
func _shot(id: String, tracks: Array) -> Dictionary:
	return {"id": id, "kind": "shot", "title": "同じ場面名", "next": "end",
		"shot": {"duration": 2.0, "tracks": tracks}}


# 失敗した条件は表示し、全条件の終了コードへ反映する。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
	return ok
