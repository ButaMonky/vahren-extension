# 帯の一括移動が、曲線の基準、素材時刻、段の有効範囲を保つことを確かめる。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const KeyTools := preload("res://scripts/strategy/cutscene_key_tools.gd")
const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")

var _ok := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var api: Variant = KeyTools
	if _check(api.has_method("translate_bands"), "帯を一括で移動する共通処理がある"):
		_mixed_bands(api)
		_split_audio(api)
		_composition(api)
		_composition_without_loop(api)
		_destination_layers(api)
		_rejections(api)
		_legacy_order(api)
		await _commit_at_right_edge()
	print("帯の一括移動　成功 %d、失敗 %d" % [_ok, _failed])
	quit(int(_failed != 0))


# 時間移動だけなら、段番号がある帯とない帯の配列順をそのまま使う。
func _legacy_order(api: Variant) -> void:
	var old := _band("old", "portrait", 2, 2.0, 3.0)
	old.erase("layer")
	var shot := _shot([_band("first", "portrait", 1, 0.0, 1.0), old])
	var result: Dictionary = api.translate_bands(shot, ["first"], 0.5)
	if _accepted(result, "段番号が混在する作品の位置を変える"):
		_check(result.shot.tracks[0].id == "first" and result.shot.tracks[1].id == "old"
			and not result.shot.tracks[1].has("layer"), "変更しない段や描画順を維持する")


# 画面が計算した時刻差を確定に使い、浮動小数点の逆算で右端を越えない。
func _commit_at_right_edge() -> void:
	var work := Workbench.new()
	root.add_child(work)
	work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var band := _band("edge", "portrait", 1, 0.01, 0.03)
	work.edit_shot({"duration": 0.15, "tracks": [band]})
	var body := Workbench.Timeline.BandHit.BODY
	var plan: Dictionary = work._band_drag_plan(band, body, 1.0)
	work._commit_band_drag(0, body, plan.guide, 0.15, -1, plan.shift)
	_check(float(work.shot.tracks[0].end) == 0.15 and is_equal_approx(float(work.shot.tracks[0].start), 0.13),
		"通常の帯を小数の右端へ移動できる")
	_check(work.undo_edit() and float(work.shot.tracks[0].end) == 0.03 and work.redo_edit()
		and float(work.shot.tracks[0].end) == 0.15, "右端への移動は1回で取り消せる")
	var another := _band("rounded", "portrait", 1, 0.01, 0.03)
	work.edit_shot({"duration": 0.29, "tracks": [another]})
	var rounded: Dictionary = work._band_drag_plan(another, body, 1.0)
	work._commit_band_drag(0, body, rounded.guide, 0.29, -1, rounded.shift)
	_check(float(work.shot.tracks[0].end) == 0.29, "足し戻した結果の端数も作品の右端にそろえる")
	var split := Cuts.split_track({"duration": 1.0, "tracks": [
		_band("split", "portrait", 1, 0.01, 0.5)]}, 0, 0.29, "tail")
	if _accepted(split, "衝突確認用の帯を分割する"):
		var left: Dictionary = split.shot.tracks[0]
		left.end = 0.03
		split.shot.tracks[1].layer = 2
		work.edit_shot(split.shot)
		var contact: Dictionary = work._band_drag_plan(left, body, 1.0)
		work._commit_band_drag(0, body, contact.guide, 0.29, -1, contact.shift)
		_check(float(work.shot.tracks[0].end) == 0.29
			and Cuts.validate(work.shot).is_empty(), "別の段にある分割片の手前にも隙間なく置ける")
	work.queue_free()
	await process_frame


# 種類の違う帯を一度に移し、相対位置・曲線・選択していない帯を保つ。
func _mixed_bands(api: Variant) -> void:
	var picture := _band("picture", "portrait", 1, 1.0, 4.0)
	picture.keys = {"x": [[0.0, 150.0, "curve", [0.2, 0.1, 0.8, 0.9]], [3.0, 610.0]]}
	var voice := _band("voice", "audio", 2, 2.0, 5.0)
	voice.source_in = 0.25
	voice.keys = {"volume": [[0.0, 0.0, "linear"], [1.5, 1.0]]}
	var caption := _band("caption", "text", 3, 4.0, 7.0)
	caption.properties = {"text": "開門"}
	caption.keys = {"opacity": [[0.0, 1.0, "step"], [2.0, 0.0]]}
	var fixed := _band("fixed", "portrait", 4, 8.0, 10.0)
	var shot := _shot([picture, voice, caption, fixed])
	var before := shot.duplicate(true)
	var moved: Dictionary = api.translate_bands(shot, ["picture", "voice", "caption"], 1.5)
	if not _accepted(moved, "立ち絵と音声と文字の帯を同時に動かす"):
		return
	var candidate: Dictionary = moved.shot
	_check(shot == before and candidate.duration == shot.duration and _find(candidate, "fixed") == fixed,
		"元の演出、全体の長さ、指定しなかった帯を維持する")
	var shared_shift := true
	for original: Dictionary in [picture, voice, caption]:
		var band := _find(candidate, original.id)
		shared_shift = shared_shift and is_equal_approx(float(band.start), float(original.start) + 1.5) \
			and is_equal_approx(float(band.end), float(original.end) + 1.5) and band.layer == original.layer
	_check(shared_shift, "3本の幅と相対位置を保って同じ秒数だけ移す")
	_check(_find(candidate, "picture").keys == picture.keys and _find(candidate, "voice").keys == voice.keys
		and _find(candidate, "caption").keys == caption.keys, "相対キーの秒、補間、曲線の制御点を保つ")
	var original_sample := Cuts.sample(shot, 2.75)
	var moved_sample := Cuts.sample(candidate, 4.25)
	_check(original_sample.portraits[0].pose == moved_sample.portraits[0].pose
		and original_sample.audio[0].pose == moved_sample.audio[0].pose
		and is_equal_approx(original_sample.audio[0].offset, moved_sample.audio[0].offset),
		"対応する前後の時刻で、画像の姿勢と音声の音量・素材時刻が同じになる")


# 分割した音声を0秒へ近付け、曲線の元時刻と正規化された素材時刻を照合する。
func _split_audio(api: Variant) -> void:
	var original := _band("voice", "audio", 1, 2.0, 8.0)
	original.source_in = 0.25
	original.keys = {"volume": [[0.0, 0.15, "in"], [4.0, 1.0], [6.0, 0.4]]}
	var split := Cuts.split_track(_shot([original]), 0, 4.0, "tail")
	if not _accepted(split, "音声の帯を試験用に分割する"):
		return
	var left: Dictionary = split.shot.tracks[0]
	var tail: Dictionary = split.shot.tracks[1]
	var tail_only := _shot([tail])
	var result: Dictionary = api.translate_bands(tail_only, ["tail"], -3.0)
	if _accepted(result, "先頭の分割片がなくても、後ろの分割片を0秒に近付ける"):
		var moved := _find(result.shot, "tail")
		_check(moved.start == 1.0 and moved.end == 5.0 and Cuts.key_origin(moved) == -1.0
			and moved.key_duration == tail.key_duration and moved.keys == tail.keys and moved.split_group == "voice",
			"分割片の長さと元の曲線の基準を同じ秒数だけ移す")
		_check(moved.source_clock == [0.0, 1.25] and moved.source_in == tail.source_in,
			"負になる素材時計の基準を0に寄せ、差を素材側へ足す")
		var playback_kept := true
		for at: float in [4.0, 4.25, 5.5, 7.75]:
			var before := Cuts.sample(tail_only, at)
			var after := Cuts.sample(result.shot, at - 3.0)
			playback_kept = playback_kept and is_equal_approx(Cuts._media_time(tail, at),
				Cuts._media_time(moved, at - 3.0)) and before.audio[0].pose == after.audio[0].pose
		_check(playback_kept, "分割後も、移動前と対応する時刻の音量と素材時刻を維持する")
	var siblings := _shot([left, tail.duplicate(true)])
	siblings.tracks[1].layer = 2
	_rejected(api, siblings, ["tail"], -1.0, {}, "別の段でも同じ分割元の帯と時間が重なれば移動を拒む")
	var separated: Dictionary = api.translate_bands(siblings, ["tail"], 0.75)
	if _accepted(separated, "別の段で元の分割片から離れる移動は有効"):
		_check(_find(separated.shot, "voice") == left and _find(separated.shot, "tail").split_group == "voice",
			"移していない分割片と、分割片同士の共通IDを維持する")
	var together: Dictionary = api.translate_bands(split.shot, ["voice", "tail"], 0.5)
	if _accepted(together, "境界を共有した分割片を同時に移動できる"):
		_check(_find(together.shot, "voice").end == 4.5 and _find(together.shot, "tail").start == 4.5,
			"移動後も分割点を共有し、重なりや隙間はできない")


# 入れ子が繰り返す区間と子を読む位置を、分割片の移動の前後で比較する。
func _composition(api: Variant) -> void:
	var child := {"duration": 4.0, "tracks": []}
	var band := _band("nested", Cuts.COMPOSITION, 1, 2.5, 8.5)
	band.shot = child
	band.source_in = 0.25
	band.loop = true
	band.loop_end = 2.25
	var split := Cuts.split_track(_shot([band]), 0, 5.25, "nested_tail")
	if not _accepted(split, "繰り返す入れ子を試験用に分割する"):
		return
	var tail: Dictionary = split.shot.tracks[1]
	var shot := _shot([tail])
	var old_window := Cuts.composition_window(tail)
	for shift: float in [1.25, -3.75]:
		var result: Dictionary = api.translate_bands(shot, ["nested_tail"], shift)
		if not _accepted(result, "繰り返す入れ子の分割片を %.2f 秒移せる" % shift):
			continue
		var moved := _find(result.shot, "nested_tail")
		var new_window := Cuts.composition_window(moved)
		_check(moved.shot == child and new_window.origin == old_window.origin + shift
			and new_window.begin == old_window.begin and new_window.finish == old_window.finish
			and new_window.period == old_window.period,
			"親の基準が負になっても入れ子の中身と繰り返し範囲を維持する %.2f" % shift)
		var same := true
		for at: float in [5.25, 6.0, 6.49, 6.5, 7.5, 8.25]:
			var old_frame: Array = Cuts.sample(shot, at).compositions
			var new_frame: Array = Cuts.sample(result.shot, at + shift).compositions
			same = same and old_frame.size() == 1 and new_frame.size() == 1 \
				and is_equal_approx(old_frame[0].time, new_frame[0].time) \
				and is_equal_approx(Cuts._media_time(tail, at), Cuts._media_time(moved, at + shift))
		var before_lap: Array = Cuts.sample(result.shot, 6.49 + shift).compositions
		var after_lap: Array = Cuts.sample(result.shot, 6.5 + shift).compositions
		_check(same and before_lap.size() == 1 and after_lap.size() == 1
			and is_equal_approx(before_lap[0].time, 2.24) and is_equal_approx(after_lap[0].time, 0.25),
			"繰り返しの折り返しの両側で、移動前後に同じ素材時刻を読む %.2f" % shift)
		if shift < 0.0:
			var stopped: Dictionary = result.shot.duplicate(true)
			var stopped_band := _find(stopped, "nested_tail")
			stopped_band.loop = false
			var single_frame: Array = Cuts.sample(stopped, 5.25 + shift).compositions
			var looping_frame: Array = Cuts.sample(result.shot, 5.25 + shift).compositions
			_check(Cuts.validate(stopped).is_empty() and stopped_band.source_clock == moved.source_clock
				and single_frame.size() == 1 and looping_frame.size() == 1
				and is_equal_approx(single_frame[0].time, 3.0) and is_equal_approx(looping_frame[0].time, 1.0),
				"時計の基準が負の入れ子でも繰り返しを解除でき、素材の元の時刻を読む")


# 繰り返さない入れ子は音声と同じ表記に戻し、子の再生時刻を保つ。
func _composition_without_loop(api: Variant) -> void:
	var band := _band("once", Cuts.COMPOSITION, 1, 2.0, 8.0)
	band.shot = {"duration": 10.0, "tracks": []}
	band.source_in = 0.5
	var split := Cuts.split_track(_shot([band]), 0, 4.0, "once_tail")
	if not _accepted(split, "繰り返さない入れ子を試験用に分割する"):
		return
	var before: Dictionary = split.shot.tracks[1]
	var result: Dictionary = api.translate_bands(_shot([before]), ["once_tail"], -3.0)
	if not _accepted(result, "繰り返さない入れ子を元の素材時計が負になる時刻へ移す"):
		return
	var after := _find(result.shot, "once_tail")
	var frame: Array = Cuts.sample(result.shot, 2.25).compositions
	_check(after.source_clock == [0.0, 1.5] and after.source_in == before.source_in
		and frame.size() == 1 and is_equal_approx(frame[0].time, 3.75)
		and is_equal_approx(Cuts._media_time(before, 5.25), Cuts._media_time(after, 2.25)),
		"負の時計を0と素材側の差に直しても、移動前と対応する子の時刻を読む")


# 段を先着順に占有せず、全選択を動かしたあとの形を一度だけ評価する。
func _destination_layers(api: Variant) -> void:
	var shot := _shot([_band("upper", "portrait", 1, 1.0, 3.0), _band("lower", "portrait", 2, 1.0, 3.0)])
	var swapped: Dictionary = api.translate_bands(shot, ["upper", "lower"], 0.0, {"upper": 2, "lower": 1})
	if _accepted(swapped, "時間が重なる2本の段を1回で交換する"):
		_check(_find(swapped.shot, "upper").layer == 2 and _find(swapped.shot, "lower").layer == 1
			and _find(swapped.shot, "upper").start == 1.0 and _find(swapped.shot, "lower").end == 3.0,
			"占有していた相手が同時に移った段へ置き、元の終了時刻を保つ")
	_rejected(api, shot, ["upper", "lower"], 0.0, {"upper": 3, "lower": 3},
		"時間の重なる選択同士を同じ段へ移す場合は拒む")
	var adjacent := _shot([_band("first", "portrait", 1, 1.0, 2.0), _band("second", "portrait", 2, 2.0, 3.0)])
	var joined: Dictionary = api.translate_bands(adjacent, ["first", "second"], 0.5, {"first": 3, "second": 3})
	if _accepted(joined, "境界だけが接する帯は同じ段に移せる"):
		_check(_find(joined.shot, "first").end == _find(joined.shot, "second").start
			and _find(joined.shot, "first").layer == 3 and _find(joined.shot, "second").layer == 3,
			"隣接する境界を維持して同じ段へ置く")
	var legacy := shot.duplicate(true)
	for track: Dictionary in legacy.tracks:
		track.erase("layer")
	var legacy_shift: Dictionary = api.translate_bands(legacy, ["upper", "lower"], 1.0)
	if _accepted(legacy_shift, "段を持たない旧形式では、時間が重なる帯も別々の段として動かせる"):
		_check(not _find(legacy_shift.shot, "upper").has("layer") and not _find(legacy_shift.shot, "lower").has("layer"),
			"時間だけの移動では旧形式に新しい段番号を書き足さない")


# 一つの移動が失敗した場合は、同時に指定した有効な帯にも変更を残さない。
func _rejections(api: Variant) -> void:
	var first := _band("first", "portrait", 1, 0.5, 1.5)
	var second := _band("second", "text", 2, 2.0, 3.0)
	var fixed := _band("fixed", "portrait", 1, 2.5, 4.0)
	var late := _band("late", "portrait", 3, 9.0, 11.0)
	var shot := _shot([first, fixed, second, late])
	var locked := shot.duplicate(true)
	var locked_band := _find(locked, "second")
	locked_band.locked = true
	_rejected(api, locked, ["first", "second"], 0.25, {}, "鍵を掛けた帯を含む選択は一括で拒む")
	_rejected(api, shot, ["first", "does_not_exist"], 0.25, {}, "存在しないIDを含む選択は一括で拒む")
	_rejected(api, shot, ["second", "late"], 2.0, {}, "一方の終了が場面外なら移動を一括で拒む")
	_rejected(api, shot, ["second", "first"], -0.75, {}, "一方の開始が0秒より前なら移動を一括で拒む")
	_rejected(api, shot, ["first", "second"], 0.25, {"second": 0}, "有効な段より上へ出る移動を拒む")
	_rejected(api, shot, ["first", "second"], 0.25, {"second": preload("res://scripts/strategy/cutscene_layers.gd").LAYER_HARD_MAX + 1}, "有効な段より下へ出る移動を拒む")
	_rejected(api, shot, ["first", "second"], 1.25, {}, "動かさない帯と同じ段で重なる移動を拒む")
	var touching: Dictionary = api.translate_bands(shot, ["first", "second"], 1.0)
	if _accepted(touching, "同じ段の固定帯に境界だけが接する候補は受け付ける"):
		_check(_find(touching.shot, "first").end == fixed.start and _find(touching.shot, "fixed") == fixed,
			"固定帯は動かさず、その開始時刻に移動した帯の終点を合わせる")


# 検査で使える最小の帯に、種類に応じた素材参照を付ける。
func _band(id: String, kind: String, layer: int, start: float, end: float) -> Dictionary:
	var result := {"id": id, "kind": kind, "layer": layer, "start": start, "end": end}
	if kind == "portrait":
		result.source = "picture.png"
	if kind == "audio":
		result.source = "voice.wav"
	return result


# 既知の12秒の場面を作る。
func _shot(tracks: Array) -> Dictionary:
	return {"duration": 12.0, "layer_order": "free", "tracks": tracks}


# 段交換後も同じ帯をIDで探す。
func _find(shot: Dictionary, id: String) -> Dictionary:
	for track: Dictionary in shot.tracks:
		if track.id == id:
			return track
	return {}


# 断られた操作は、候補を返さず、元の演出を一切編集しない。
func _rejected(api: Variant, shot: Dictionary, ids: Array, shift: float, targets: Dictionary, label: String) -> void:
	var before := shot.duplicate(true)
	var result: Dictionary = api.translate_bands(shot, ids, shift, targets)
	_check(Cuts.validate(before).is_empty() and not result.problem.is_empty()
		and result.get("shot", {}).is_empty() and shot == before, label)


# 許可された候補も演出の通常検査に通ることを確認する。
func _accepted(result: Dictionary, label: String) -> bool:
	return _check(result.problem.is_empty() and Cuts.validate(result.get("shot", {})).is_empty(),
		label + " " + String(result.problem))


# 失敗した照合箇所だけを表示する。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_ok += 1
	else:
		_failed += 1
		push_error(label)
	return ok
