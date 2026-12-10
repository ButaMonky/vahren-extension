# 戦略イベントのクリック待ちを保存し、表情の骨から出た粒を出生時の位置で再生する。
extends "res://tests/editor_expression_bone_emitter.gd"

const STOP := 0.25
const WAIT := 0.5
const DURATION := 2.0
var _saved := {}


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://bone-emitter-wait-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join("portrait.json")
	if _check(_save_face(path), "眉の動きがある確認用の立ち絵を作る"):
		for portrait_runs: bool in [false, true]:
			for emitter_runs: bool in [false, true]:
				await _play_wait_case(path, portrait_runs, emitter_runs)
		await _play_nested_case(path)
		if _headed():
			await _check_waiting_body_pixels(path)
	_remove(folder)
	print("クリック待ちと表情の粒　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails > 0))


# 停止／進行を組み替えても、発生した瞬間の表情にだけ追従する。
func _play_wait_case(path: String, portrait_runs: bool, emitter_runs: bool) -> void:
	var tag := "%s立ち絵と%s粒子" % ["動く" if portrait_runs else "止まる", "動く" if emitter_runs else "止まる"]
	var document := _wait_story(path, portrait_runs, emitter_runs)
	var player := StoryPlayer.new()
	_saved = {}
	root.add_child(player)
	player.changed.connect(_remember)
	if not _check(player.begin(document, {}), tag + "で演出を開始"):
		player.queue_free()
		await process_frame
		return
	player.set_process(false)
	player._process(STOP)
	if not _check(player._continue.visible and player._stop_state.waiting, tag + "がクリック待ちに入る"):
		player.queue_free()
		await process_frame
		return
	var arrived := _smoke(player._canvas)
	_check(_matching_births(arrived, [0.0, STOP]), tag + "は停止マーカー到着時に二粒を表示")
	player._process(WAIT)
	var waited := _smoke(player._canvas)
	var expected_wait := [0.0, STOP]
	if emitter_runs:
		expected_wait.append_array([0.5, 0.75] if portrait_runs else [STOP, STOP])
	var correct_wait := _matching_births(waited, expected_wait)
	_check(player._clock == STOP and correct_wait, tag + "のクリック待ち中の出生位置")
	_check(_existing_births(arrived, waited), tag + "は既に出た粒の位置を保つ")
	if _headed() and portrait_runs and emitter_runs:
		var frame := await _pixels()
		_check(_has_waiting_pixels(frame, player._canvas, expected_wait), "クリック待ちの画面に四つの発生点が写る")
		var capture := OS.get_environment("VAHREN_BONE_EMITTER_WAIT_CAPTURE")
		if correct_wait and not capture.is_empty():
			_check(frame.save_png(capture) == OK, "クリック待ちの画面を撮影")
	var snapshot: Variant = JSON.parse_string(JSON.stringify(_saved))
	player.queue_free()
	await process_frame
	player = StoryPlayer.new()
	root.add_child(player)
	if _check(snapshot is Dictionary and player.begin(document, {}, snapshot), tag + "の待ち状態を再読込"):
		player.set_process(false)
		_check(player._continue.visible and _smoke(player._canvas) == waited, tag + "の待ちと出生位置が再読込で一致")
		player._continue.pressed.emit()
		player._process(0.25)
		var expected_after := expected_wait.duplicate()
		expected_after.append(1.0 if portrait_runs else 0.5)
		var released := _smoke(player._canvas)
		_check(not player._continue.visible and player._clock == 0.5 and _matching_births(released, expected_after),
			tag + "で再開した後は新しい時刻の位置へ次の粒を出す")
		_check(_existing_births(waited, released), tag + "は再開後も以前の出生位置を保つ")
	player.queue_free()
	await process_frame

# 親の待ち時刻を子の局所時刻に換算して粒を出す。
func _play_nested_case(path: String) -> void:
	var document := _wait_story(path, false, true)
	var child: Dictionary = document.nodes[0].shot
	child.erase("markers")
	document.nodes[0].shot = {
		"duration": DURATION + 0.5, "markers": [{"time": STOP + 0.5, "name": "親の灯りの合図", "kind": "stop"}],
		"tracks": [{"id": "child", "kind": "composition", "start": 0.5, "end": DURATION + 0.5, "shot": child}]}
	var player := StoryPlayer.new()
	root.add_child(player)
	if _check(player.begin(document, {}), "入れ子の演出を開始"):
		player.set_process(false)
		player._process(STOP + 0.5 + WAIT)
		var surface: SubViewport = player._canvas._compositions.get("child")
		if _check(player._stop_state.waiting and surface != null, "親が止まっても子の面を表示"):
			var canvas := surface.get_child(0) as Control
			_check(_matching_births(_smoke(canvas), [0.0, STOP, STOP, STOP]), "親の待ちを子の同じ台本位置へ換算")
			player._continue.pressed.emit()
			player._process(0.25)
			_check(_matching_births(_smoke(canvas), [0.0, STOP, STOP, STOP, 0.5]), "再開後も入れ子の粒の出生位置を保つ")
	player.queue_free()
	await process_frame

# 台本の再生位置が同じでも、待ち中に進んだ骨の描画を更新する。
func _check_waiting_body_pixels(path: String) -> void:
	var document := _wait_story(path, true, false)
	var actor: Dictionary = document.nodes[0].shot.tracks[0]
	actor.erase("expression_parameters")
	actor.erase("keys")
	actor.properties.erase(Cuts.expression_motion_channel("eyebrow"))
	actor.properties.clip = FACE_CLIP
	var player := StoryPlayer.new()
	root.add_child(player)
	player.begin(document, {})
	player.set_process(false)
	player._process(STOP)
	var before := await _pixels()
	var original := FACE_SITE + Vector2(lerpf(-15.0, 31.0, STOP), lerpf(-12.0, -30.0, STOP)) * FACE_SCALE
	var at := _stage_at(player._canvas, original)
	player._process(WAIT)
	var after := await _pixels()
	_check(player._clock == STOP and _at(before, at).r < 0.4 and _at(after, at).r > 0.6,
		"待ち中に進む体のクリップも、古い眉の画素を残さない")
	player.queue_free()
	await process_frame


# 出生の間隔を四分の一秒に揃えて、止まった時刻でも経過時刻でも照合する。
func _wait_story(path: String, portrait_runs: bool, emitter_runs: bool) -> Dictionary:
	var axis := "eyebrow"
	var portrait := {"id": "guide", "kind": "portrait", "start": 0.0, "end": DURATION, "source": path,
		"run_during_wait": portrait_runs, "expression_parameters": [{"id": axis, "name": "眉を上げる"}],
		"properties": {"x": FACE_SITE.x, "y": FACE_SITE.y, "scale": FACE_SCALE, Cuts.expression_motion_channel(axis): FACE_CLIP},
		"keys": {Cuts.expression_progress_channel(axis): [[0.0, 0.0], [DURATION, 100.0]]}}
	var spark := _particle("smoke", Vector2.ZERO, SMOKE_COLOR)
	spark.properties.size = 24.0
	spark.run_during_wait = emitter_runs
	spark.bone_emitter = {"portrait": "guide", "bone": BROW, "offset": [PARTICLE_OFFSET.x, PARTICLE_OFFSET.y]}
	spark.emitter.merge({"continuous": true, "bursts": [], "rate": 4}, true)
	var shot := {"duration": DURATION, "markers": [{"time": STOP, "name": "灯りの合図", "kind": "stop"}],
		"tracks": [portrait, spark]}
	return {"id": "wait_for_light", "name": "灯りの合図", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "shot": shot, "next": "end"}, {"id": "end", "kind": "end", "text": "おわり"}]}


# 立ち絵を評価した時刻を、点検用クリップの座標へ変換する。
func _expected_point(age: float) -> Vector2:
	return _point(lerpf(-15.0, 31.0, age / DURATION), lerpf(-12.0, -30.0, age / DURATION))


# 透明度が変わっても出生時の座標が一致する。
func _existing_births(previous: PackedVector3Array, points: PackedVector3Array) -> bool:
	if previous.size() > points.size():
		return false
	for i in previous.size():
		if not _at_point(points, i, Vector2(previous[i].x, previous[i].y)):
			return false
	return true


func _matching_births(points: PackedVector3Array, ages: Array) -> bool:
	if points.size() != ages.size():
		return false
	for i in ages.size():
		if not _at_point(points, i, _expected_point(ages[i])):
			return false
	return true


# 描画された発生点の色も確認し、計算上の座標と画面を照合する。
func _has_waiting_pixels(image: Image, canvas: Control, ages: Array) -> bool:
	for age: float in ages:
		var color := _at(image, _stage_at(canvas, _expected_point(age)))
		if color.b < 0.7 or color.g < 0.65 or color.r > 0.65:
			return false
	return true


func _remember(state: Dictionary) -> void:
	_saved = state
