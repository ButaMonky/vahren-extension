# 参照演出の停止点を切り取り、同時刻の目印、長いループで確かめる。
extends SceneTree

const Composition := preload("res://scripts/strategy/cutscene_composition.gd")
const Message := preload("res://scripts/strategy/cutscene_message.gd")
const Playback := preload("res://scripts/strategy/cutscene_scene_playback.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
var _latest := {}
var passed := 0
var failed := 0


# 既存の台詞から求めた時刻を参照先のローカル時刻との比較に使う。
func _initialize() -> void:
	_run.call_deferred()


# 参照の時間計算とプレイヤーでの復元を一度に実行する。
func _run() -> void:
	var line := _line("source", 0.3)
	var local: float = Message.text_stops(line)[0].time
	_check_references(line, local)
	_check_trim(line, local)
	_check_coalescing(line, local)
	_check_long_loop(line, local)
	_check_loop_boundary()
	_check_short_loop_release()
	_check_rounded_trim_end()
	_check_tiny_period()
	_check_saved_occurrence()
	_check_resume_after_root_marker()
	_check_group_resume()
	_check_duplicate_markers()
	_check_author_preview()
	_check_transparent_text()
	_check_rounded_text_start()
	_check_inclusive_trim_start()
	_check_split_source_clock_start()
	_check_blank_initial_pause()
	print("参照演出の停止点　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


# 同じ元台詞を2回参照しても、時刻と出現の経路が別に残る。
func _check_references(line: Dictionary, local: float) -> void:
	var child := {"duration": 2.0, "tracks": [line]}
	var root_shot := {"duration": 8.0, "tracks": [
		{"id": "first", "kind": "composition", "layer": 1, "start": 1.0, "end": 3.0,
			"shot_ref": {"event": "event", "node": "child"}},
		{"id": "second", "kind": "composition", "layer": 1, "start": 4.0, "end": 6.0,
			"shot_ref": {"event": "event", "node": "child"}}]}
	var origin := {"event": "event", "node": "main"}
	var project := {"events": [{"id": "event", "nodes": [
		{"id": "main", "kind": "shot", "shot": root_shot},
		{"id": "child", "kind": "shot", "shot": child}]}]}
	var resolved := Composition.resolve(root_shot, project, origin)
	if not _check(resolved.problem.is_empty(), "参照元を解決した演出を用意する"):
		return
	var playback := Playback.new(resolved.shot, origin, 1.0)
	var first: Dictionary = playback.next_stop(0.0)
	var second: Dictionary = playback.next_stop(2.0)
	if not (_check(_at(first, 1.0 + local), "一配置目はその親時刻で止まる")
			and _check(_at(second, 4.0 + local), "二配置目は別の親時刻で止まる")):
		return
	var a := _message(first)
	var b := _message(second)
	_check(a.get("path", []) != b.get("path", []), "異なる配置は別々の経路を持つ")
	_check(a.has("source") and a.source == b.get("source"), "同じ参照元の台詞を識別できる")
	_check(playback.next_stop(6.0).is_empty(), "存在しない三度目の停止を作らない")


# 参照を頭と末尾で切っても、表示される範囲の待ちだけが残る。
func _check_trim(line: Dictionary, local: float) -> void:
	var child := {"duration": 2.0, "tracks": [line]}
	var track := _embedded("trim", 1.0, 2.0, child)
	var shot := {"duration": 4.0, "tracks": [track]}
	track.source_in = local + 0.01
	_check(Playback.new(shot, {}, 1.0).next_stop(0.0).is_empty(), "切り取った冒頭の待ちは再発生しない")
	track.source_in = 0.2
	_check(_at(Playback.new(shot, {}, 1.0).next_stop(0.0), 0.8 + local), "範囲内の待ちを親時刻へ変換する")
	track.end = 1.05
	_check(Playback.new(shot, {}, 1.0).next_stop(0.0).is_empty(), "切り取った末尾の待ちを追加しない")


# 親の目印と異なる階層の台詞が重なった場合に、目印と台詞をすべて残す。
func _check_coalescing(line: Dictionary, local: float) -> void:
	var left := _embedded("left", 0.0, 2.0, {"duration": 2.0, "tracks": [line]})
	var nested := _embedded("inside", 0.0, 2.0, {"duration": 2.0, "tracks": [line]})
	var right := _embedded("right", 0.0, 2.0, {"duration": 2.0, "tracks": [nested]})
	right.layer = 2
	var shot := {"duration": 3.0, "tracks": [left, right],
		"markers": [{"id": "cue", "name": "出発", "kind": "stop", "time": local + 0.001, "preview_wait": 2.0}]}
	var playback := Playback.new(shot, {}, 1.0)
	var stop: Dictionary = playback.next_stop(0.0)
	_check(stop.get("name") == "出発" and stop.get("preview_wait") == 2.0, "親の目印の名前と下見設定を優先する")
	var messages: Array = stop.get("messages", [])
	if _check(messages.size() == 2, "同じ停止に二つの台詞をすべて含める"):
		var depths: Array = [messages[0].path.size(), messages[1].path.size()]
		depths.sort()
		_check(depths == [1, 2], "孫の台詞の経路も区別できる")
	_check(playback.next_stop(local + 0.05).is_empty(), "近い停止点に移り直さない")


# 5万周する作品の先頭と末尾を直接評価し、両方の検索時間を記録する。
func _check_long_loop(line: Dictionary, local: float) -> void:
	var child := {"duration": 2.0, "tracks": [line]}
	for level in 3:
		child = {"duration": 2.0, "tracks": [_embedded("nest_%d" % level, 0.0, 2.0, child)]}
	var track := _embedded("loop", 0.0, 50000.0, child)
	track.loop = true
	track.loop_end = 1.0
	var shot := {"duration": 50001.0, "tracks": [track]}
	var checked := Composition.resolve(shot, {})
	if not _check(checked.problem.is_empty(), "5万周の演出が実際の検査を通る"):
		return
	var short_shot := shot.duplicate(true)
	short_shot.duration = 51.0
	short_shot.tracks[0].end = 50.0
	var short := Composition.resolve(short_shot, {})
	if not _check(short.problem.is_empty(), "同じ4階層で50周の対照も検査を通る"):
		return
	var playback := Playback.new(checked.shot, {}, 1.0)
	var first: Dictionary = playback.next_stop(0.0)
	var last: Dictionary = playback.next_stop(49999.0)
	_check(_at(first, local) and _at(last, 49999.0 + local), "先頭と最終周の待ちをそれぞれの時刻で取得する")
	_check(_message(first).get("path", []) != _message(last).get("path", []), "周回も別々の出現として扱う")
	_check(playback.next_stop(50000.0).is_empty(), "帯の終了後に余分な周を作らない")
	print("ループ検索 μs 中央値　50周 %s、5万周 %s（初期化と最初の待ち／最終周の検索）" %
		[_measure_loop(short.shot, 49.0), _measure_loop(checked.shot, 49999.0)])


# 同じ形の演出を30回評価し、装置上のばらつきに備えて中央値を残す。
func _measure_loop(shot: Dictionary, last_from: float) -> Array[int]:
	var opening := PackedInt64Array()
	var tail := PackedInt64Array()
	for sample in 35:
		var start := Time.get_ticks_usec()
		var playback := Playback.new(shot, {}, 1.0)
		playback.next_stop(0.0)
		var after_open := Time.get_ticks_usec()
		playback.next_stop(last_from)
		if sample >= 5:
			opening.append(after_open - start)
			tail.append(Time.get_ticks_usec() - after_open)
	opening.sort()
	tail.sort()
	return [opening[14], tail[14]]


# 折り返しの直前と直後でも、待ちの間隔が許容差より短ければ一度だけ止まる。
func _check_loop_boundary() -> void:
	var early := _line("early", 0.003)
	early.properties.reveal_speed = 0.0
	var late := _line("late", 0.997)
	late.end = 0.999
	late.properties.reveal_speed = 0.0
	var track := _embedded("loop", 0.0, 3.0, {"duration": 1.0, "tracks": [early, late]})
	track.loop = true
	var shot := {"duration": 4.0, "tracks": [track]}
	var stop: Dictionary = Playback.new(shot, {}, 1.0).next_stop(0.99)
	var messages: Array = stop.get("messages", [])
	_check(_at(stop, 0.997) and messages.size() == 2, "折り返しをまたぐ二台詞を一つの停止に含める")
	if messages.size() == 2:
		_check(messages[0].path != messages[1].path, "折り返し前後の周回を区別する")
	shot.markers = [{"id": "boundary", "name": "折り返し", "kind": "stop", "time": 1.0, "preview_wait": 1.5}]
	stop = Playback.new(shot, {}, 1.0).next_stop(0.99)
	_check(_at(stop, 1.0) and stop.get("name") == "折り返し" and stop.get("messages", []).size() == 2,
		"折り返しをまたいだ停止でも作者の目印を優先する")



# 許容差より短い周期でも、合流した停止の解除後に次の周回が残る。
func _check_short_loop_release() -> void:
	var line := _line("fast", 0.002)
	line.end = 0.004
	line.properties.reveal_speed = 0.0
	var loop := _embedded("short", 0.0, 0.1, {"duration": 0.005, "tracks": [line]})
	loop.loop = true
	var shot := {"duration": 1.0, "tracks": [loop]}
	var playback := Playback.new(shot, {}, 1.0)
	var first: Dictionary = playback.next_stop(0.0)
	if not _check(_at(first, 0.002) and first.get("messages", []).size() == 2, "短い二周の待ちをまとめる"):
		return
	var second: Dictionary = playback.next_stop(float(first.time), first)
	_check(_at(second, 0.012) and second.get("messages", []).size() == 2, "解除後は三周目から待つ")
	if second.has("time"):
		_check(_at(playback.next_stop(float(second.time), second), 0.022), "さらに次の周回も失わない")



# 親の終了時刻に丸められる待ちを、終了した参照へ持ち込まない。
func _check_rounded_trim_end() -> void:
	var line := _line("edge", 0.3)
	line.properties.reveal_speed = 0.0
	var track := _embedded("edge_clip", 0.1, 0.4, {"duration": 2.0, "tracks": [line]})
	var shot := {"duration": 1.0, "tracks": [track]}
	_check(Playback.new(shot, {}, 1.0).next_stop(0.0).is_empty(),
		"浮動小数点の丸めで、帯の終了ぴったりに存在しない台詞を待たない")


# 見かけ上の周回数が非常に多くても、直近の少数の停止だけを候補にする。
func _check_tiny_period() -> void:
	var line := _line("tiny", 0.000000004)
	line.end = 0.000000009
	line.properties.reveal_speed = 0.0
	var track := _embedded("tiny_loop", 0.0, 2.0, {"duration": 0.00000001, "tracks": [line]})
	track.loop = true
	var shot := {"duration": 3.0, "tracks": [track]}
	var checked := Composition.resolve(shot, {})
	if not _check(checked.problem.is_empty(), "極小周期の有効な配布データを用意する"):
		return
	var start := Time.get_ticks_usec()
	var playback := Playback.new(checked.shot, {}, 1.0)
	var first: Dictionary = playback.next_stop(0.0)
	var opening := Time.get_ticks_usec() - start
	if not _check(first.has("time") and first.time > 0.0 and first.get("messages", []).size() <= 2, "極小周期でも直近の待ちだけを返す"):
		return
	var second: Dictionary = playback.next_stop(float(first.time), first)
	_check(second.has("time") and second.time > first.time, "解除後に次の極小周期へ進める")
	print("極小周期の初期化と検索 μs %d" % opening)



# 保存した出現を新版で移し、削除した場合との違いを確認する。
func _check_saved_occurrence() -> void:
	var original := _event_with_scene(2.0, true)
	var player := _open(original)
	player._process(5.0)
	var saved := _latest.duplicate(true)
	var expected_offset: float = Message.text_stops(_line("source", 0.3))[0].time
	if not _check(player._stop_state.waiting and absf(player._clock - 2.0 - expected_offset) < 0.00001
			and String(saved.get("shot_stop_id", "")).begins_with("scene:"), "参照の停止を出現の識別子で保存する"):
		player.free()
		return
	player.free()
	var saved_before := saved.duplicate(true)
	player = _open(_event_with_scene(5.0, true), saved)
	_check(player._stop_state.waiting and absf(player._clock - 5.0 - expected_offset) < 0.00001
		and player._shot_notice == null, "同じ出現を新版の移動先で再開する")
	_check(saved == saved_before, "再開時に元のセーブを書き換えない")
	player.free()
	player = _open(_event_with_scene(5.0, false), saved)
	_check(is_zero_approx(player._clock) and not player._stop_state.waiting
		and is_instance_valid(player._shot_notice), "削除された参照の停止は冒頭へ戻し案内する")
	player.free()


# 目印を通過したセーブを再開しても、同じ目印で二度止まらない。
func _check_resume_after_root_marker() -> void:
	var doc := _event_with_scene(2.0, true)
	doc.nodes[0].shot.markers = [{"id": "before", "name": "先に待つ", "kind": "stop", "time": 0.8}]
	var player := _open(doc)
	player._process(1.0)
	if not _check(player._stop_state.waiting and is_equal_approx(player._clock, 0.8), "参照より前にある親の目印で待つ"):
		player.free()
		return
	player._continue_shot()
	player._process(0.4)
	var saved := _latest.duplicate(true)
	var before: float = player._clock
	player.free()
	_check(saved.get("shot_stop_id") == "stop:先に待つ" and is_equal_approx(before, 1.2),
		"親の目印を通過したあとに保存する")
	player = _open(doc, saved)
	_check(not player._stop_state.waiting and is_equal_approx(player._clock, before),
		"通過済みの親の目印には戻らない")
	player._process(2.0)
	_check(player._stop_state.waiting and player._clock > 2.0, "再開後は次にある参照の台詞で待つ")
	player.free()
	saved.erase("shot_stop_id")
	saved.erase("shot_stop_time")
	saved.shot_clock.erase("scene_times")
	saved.shot_clock.erase("scene_search")
	player = _open(doc, saved)
	_check(not player._stop_state.waiting and is_equal_approx(player._clock, before),
		"目印の識別子がない旧セーブの経過位置も保つ")
	player.free()



# 近接する停止が連なっていても、保存したグループの位置を変えない。
func _check_group_resume() -> void:
	var tracks: Array = []
	for at: float in [0.995, 1.001, 1.007]:
		var line := _line(str(at), at)
		line.properties.reveal_speed = 0.0
		line.layer = tracks.size() + 1
		tracks.append(line)
	var doc := _event_with_scene(0.0, true)
	doc.nodes[1].shot.tracks = tracks
	var player := _open(doc)
	player._process(2.0)
	if not _check(player._stop_state.waiting and absf(player._clock - 0.995) < 0.00001, "近接した最初の二台詞で一度待つ"):
		player.free()
		return
	player._continue_shot()
	player._process(1.0)
	var saved := _latest.duplicate(true)
	_check(player._stop_state.waiting and absf(player._clock - 1.007) < 0.00001, "三つ目は次の待ちになる")
	player.free()
	player = _open(doc, saved)
	_check(player._stop_state.waiting and absf(player._clock - 1.007) < 0.00001
		and _latest.get("shot_stop_id") == saved.get("shot_stop_id"), "再開しても前の停止に巻き戻らない")
	player.free()


# 同じ名前を付けた目印も別々に待ち、二つ目から再開できる。
func _check_duplicate_markers() -> void:
	var doc := _event_with_scene(3.0, true)
	doc.nodes[0].shot.markers = [
		{"name": "合図", "kind": "stop", "time": 1.0},
		{"name": "合図", "kind": "stop", "time": 2.0}]
	var player := _open(doc)
	player._process(2.5)
	if not _check(player._stop_state.waiting and is_equal_approx(player._clock, 1.0), "同じ名前の一つ目の目印で待つ"):
		player.free()
		return
	player._continue_shot()
	player._process(2.5)
	var saved := _latest.duplicate(true)
	_check(player._stop_state.waiting and is_equal_approx(player._clock, 2.0), "同じ名前の二つ目の目印も待つ")
	player.free()
	player = _open(doc, saved)
	_check(player._stop_state.waiting and is_equal_approx(player._clock, 2.0), "同名でも保存した二つ目の目印を開く")
	player.free()



# 作者の下見は参照内でも止まるが、通常プレイ用の既読ファイルは変更しない。
func _check_author_preview() -> void:
	var player := Player.new()
	player.preview = true
	var receipt := "user://issue-1141-preview-%d.cfg" % Time.get_ticks_usec()
	player.dialogue_receipt_path = receipt
	root.add_child(player)
	if _check(player.begin(_event_with_scene(1.0, true), {}), "作者の下見を開く"):
		player.set_process(false)
		player._process(2.0)
		var stopped: float = player._clock
		var elapsed: float = player._stop_state.e
		_check(player._stop_state.waiting and stopped > 1.0, "下見も参照の台詞でクリックを待つ")
		player._process(0.25)
		_check(is_equal_approx(player._clock, stopped) and player._stop_state.e > elapsed,
			"クリック待ち中に進行時刻を保ち経過時刻を進める")
		player._continue_shot()
		_check(not FileAccess.file_exists(receipt), "下見は通常プレイ用の既読を保存しない")
	player.free()



# 透明に指定した台詞では構造上の待ちを保ち、見えない本文を履歴と既読に載せない。
func _check_transparent_text() -> void:
	var doc := _event_with_scene(1.0, true)
	doc.nodes[1].shot.tracks[0].properties.color = "#00000000"
	doc.nodes[1].shot.tracks[0].properties.outline_size = 0.0
	doc.nodes[1].shot.tracks[0].properties.name_plate_color = "#00000000"
	var player := _open(doc)
	player._process(2.0)
	_check(player._stop_state.waiting and player._lines_read.is_empty(), "完全に透明な本文は履歴に出さない")
	player._continue_shot()
	_check(player._receipt._seen.is_empty(), "完全に透明な本文はクリックしても既読にしない")
	player.free()



# 親の時刻から逆算した値がわずかに小さくても、開始時点の台詞を表示する。
func _check_rounded_text_start() -> void:
	var doc := _event_with_scene(0.4, true)
	var line := _line("edge", 0.1)
	line.properties.reveal_speed = 0.0
	doc.nodes[1].shot.tracks[0] = line
	var player := _open(doc)
	player._process(1.0)
	_check(player._stop_state.waiting and is_equal_approx(player._clock, 0.5)
		and player._line.get("text", "") == "合図", "参照内の本文開始ぴったりでも台詞を表示して待つ")
	player._continue_shot()
	_check(not player._receipt._seen.is_empty(), "表示した台詞をクリックすると既読になる")
	player.free()


# 切り取りの開始と完全に重なった台詞は有効な待ちとして扱う。
func _check_inclusive_trim_start() -> void:
	var doc := _event_with_scene(0.1, true)
	doc.nodes[0].shot.tracks[0].source_in = 0.4
	var line := _line("trim_start", 0.4)
	line.properties.reveal_speed = 0.0
	doc.nodes[1].shot.tracks[0] = line
	var player := _open(doc)
	player._process(0.5)
	_check(player._stop_state.waiting and is_equal_approx(player._clock, 0.1)
		and player._line.get("text", "") == "合図", "切り取りの開始時刻は含めて表示して待つ")
	player.free()



# 分割により起点を記録した帯も、含める側の切り取り境界で正しく待つ。
func _check_split_source_clock_start() -> void:
	var doc := _event_with_scene(0.1, true)
	var placed: Dictionary = doc.nodes[0].shot.tracks[0]
	placed.end = 1.1
	placed.source_clock = [0.0, 0.4]
	var line := _line("split_start", 0.5)
	line.properties.reveal_speed = 0.0
	doc.nodes[1].shot.tracks[0] = line
	var player := _open(doc)
	player._process(0.5)
	_check(player._stop_state.waiting and is_equal_approx(player._clock, 0.1)
		and player._line.get("text", "") == "合図", "分割した帯も作者が置いた開始位置の待ちを含める")
	player.free()



# 本文の前の <p> は待つが、まだ文字が見えていなければ既読や履歴を作らない。
func _check_blank_initial_pause() -> void:
	var doc := _event_with_scene(1.0, true)
	doc.nodes[1].shot.tracks[0].properties.text = "<p>合図"
	var player := _open(doc)
	player._process(2.0)
	_check(player._stop_state.waiting and player._lines_read.is_empty(), "冒頭の空白待ちを本文の履歴に入れない")
	player._continue_shot()
	_check(player._receipt._seen.is_empty(), "まだ見えない本文を既読にしない")
	player._process(0.4)
	_check(player._lines_read.size() == 1, "クリック後に本文を表示すると履歴へ入る")
	player.free()



# 同じ参照帯の配置時刻だけを変えた版か、参照帯を削除した版を作る。
func _event_with_scene(at: float, include_scene: bool) -> Dictionary:
	var tracks: Array = []
	if include_scene:
		tracks.append({"id": "placed", "kind": "composition", "layer": 1, "start": at, "end": at + 2.0,
			"shot_ref": {"event": "resume", "node": "child"}})
	return {"id": "resume", "name": "参照の再開", "start": "main", "nodes": [
		{"id": "main", "kind": "shot", "title": "本編", "next": "end",
			"shot": {"duration": 9.0, "tracks": tracks}},
		{"id": "child", "kind": "shot", "title": "参照元", "next": "end",
			"shot": {"duration": 2.0, "tracks": [_line("source", 0.3)]}},
		{"id": "end", "kind": "end", "text": "終わり"}]}


# プレイヤーを既読ファイルにつながず開き、実際の保存状態通知を記録する。
func _open(document: Dictionary, previous: Dictionary = {}) -> Control:
	var player := Player.new()
	player.dialogue_receipt_path = ""
	root.add_child(player)
	player.changed.connect(func(state: Dictionary): _latest = state)
	_check(player.begin(document, {}, previous), "保存を検証する演出を開く")
	player.set_process(false)
	return player



# 子を埋め込む帯を1本用意する。
func _embedded(id: String, start: float, end: float, shot: Dictionary) -> Dictionary:
	return {"id": id, "kind": "composition", "layer": 1, "start": start, "end": end, "shot": shot}


# 文字を表示して行末で待つ台詞を1本用意する。
func _line(id: String, start: float) -> Dictionary:
	return {"id": id, "kind": "text", "layer": 1, "start": start, "end": start + 0.8,
		"properties": {"text": "合図<p>", "reveal_speed": 10}}


# 停止点に付随する先頭の台詞を読む。
func _message(stop: Dictionary) -> Dictionary:
	var messages: Array = stop.get("messages", [])
	return {} if messages.is_empty() else messages[0]


# 母数が大きい周回でも絶対誤差で待ちの位置を比較する。
func _at(stop: Dictionary, expected: float) -> bool:
	return stop.has("time") and absf(float(stop.time) - expected) < 0.00001


# 各確認が失敗した場合に、失敗項目と終了コードで報告する。
func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok
