# 表情で動かした眉に粒子を付け、出生位置を下見と実戦で見比べる。
extends "res://tests/editor_cutscene_bone_emitter.gd"

const StoryPlayer := preload("res://scripts/strategy/scenario_event_view.gd")
const FACE_SITE := Vector2(960, 530)
const FACE_SCALE := 6.0
const BROW := "brow"
const FACE_CLIP := "raise"
const PARTICLE_OFFSET := Vector2(0, -7.0)


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://expression-bone-emitter-%d" % Time.get_ticks_usec())
	var source := folder.path_join("source")
	DirAccess.make_dir_recursive_absolute(source)
	if _make_source(source) and await _author_face(source):
		var map := await _import_bone(folder, source)
		if not map.is_empty():
			var moved := _package(folder, source, map)
			if not moved.is_empty():
				await _portable_battle(moved)
	root.get_node("Bridge").battle_request = {}
	root.get_node("Bridge").core = null
	_remove(folder)
	print("表情の骨から出る粒の画面　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails != 0))


# 作者の欄から、眉を動かす表情と粒子の発生元を設定する。
func _author_face(source: String) -> bool:
	var doc := Editor.Document.new()
	if not _check(doc.open(source.path_join(SOURCE)) == OK, "元の戦略演出を開く"):
		return false
	var rig_path := source.path_join("portrait.json")
	if not _check(_save_face(rig_path), "眉が独立して動く立ち絵を保存する"):
		return false
	var shot: Dictionary = doc.data.events[0].nodes[0].shot
	shot.tracks[0].erase("keys")
	shot.tracks[0].properties = {"opacity": 0.0}
	shot.tracks[1].properties = {"opacity": 0.0}
	shot.tracks[3].properties.text = "眉の動きから生まれる光"
	shot.tracks.append({"id": "guide", "title": "灯りの案内人", "kind": "portrait", "start": 0.0,
		"end": 2.0, "source": rig_path, "properties": {"x": FACE_SITE.x, "y": FACE_SITE.y, "scale": FACE_SCALE}})
	var spark := _particle("smoke", Vector2.ZERO, SMOKE_COLOR)
	spark.title = "眉から出る光"
	spark.properties.size = 24.0
	spark.emitter.merge({"continuous": true, "bursts": [], "rate": 2}, true)
	shot.tracks.append(spark)
	var edit := Workbench.new()
	root.add_child(edit)
	edit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	edit.edit_shot(shot)
	edit.select_track(Workbench.KeyTools.track_index(edit.shot, "guide"))
	var authored := await _author_expression(edit)
	if authored:
		authored = await _author_emitter(edit)
	var saved := authored and doc.save(source.path_join(SOURCE)) == OK
	edit.queue_free()
	await process_frame
	if not _check(saved and doc.open(source.path_join(SOURCE)) == OK, "表情と骨を設定したシナリオを保存し、開き直す"):
		return false
	await _play_story(doc.data.events[0])
	return true


# 表情の名前と使う動きを決め、位置に0％と100％のキーを打つ。
func _author_expression(edit: Control) -> bool:
	if not _check(_press_named(edit, "StoryExpressionParameterAdd"), "新しい名前付きの表情項目を足す"):
		return false
	await process_frame
	var id: String = edit._current().expression_parameters[0].id
	var field := edit.find_child("StoryExpressionParameterName_" + id, true, false) as LineEdit
	if not _check(field != null, "表情に「眉を上げる」と名前を付ける欄が出る"):
		return false
	field.text = "眉を上げる"
	field.text_submitted.emit(field.text)
	if not _check(_press_named(edit, "StoryExpressionParameterMotion_" + id), "表情の動きを選ぶ欄を開く"):
		return false
	await process_frame
	var motion := Cuts.expression_motion_channel(id)
	if not _check(_choose(edit, motion.to_pascal_case() + "BaseValue", FACE_CLIP), "素材の眉のクリップを選ぶ"):
		return false
	if not _check(_press_named(edit, "StoryExpressionParameterProgress_" + id), "表情の位置のキーを編集する"):
		return false
	await process_frame
	var progress := Cuts.expression_progress_channel(id)
	for at in [0.0, 0.5]:
		edit.seek(at)
		if not _check(_press_named(edit, "StoryAddChannelKey"), "時刻 %.1f の表情キーを足す" % at):
			return false
		await process_frame
		var input := edit.find_child(progress.to_pascal_case() + "KeyValue", true, false) as SpinBox
		if not _check(input != null, "表情キーの値を設定できる"):
			return false
		input.value = 100.0 if at > 0.0 else 0.0
	var keys: Array = edit._current().keys.get(progress, [])
	return _check(keys.size() == 2 and keys[0][1] == 0.0 and keys[1][1] == 100.0, "二つの値を編集画面に保存する")


# 二つの粒を、二つの時刻の別々の眉の位置に置く。
func _author_emitter(edit: Control) -> bool:
	edit.select_track(Workbench.KeyTools.track_index(edit.shot, "smoke"))
	_open_bones(edit)
	await process_frame
	if not _check(_pick_bone(edit, "StoryEmitterPortrait", "guide") and _pick_bone(edit, "StoryEmitterBone", BROW),
			"眉の骨を粒子の発生元に選ぶ"):
		return false
	var offset := edit.find_child("StoryEmitterBoneOffsetY", true, false) as SpinBox
	if not _check(offset != null, "発生位置を眉から少し上へずらす"):
		return false
	offset.value = PARTICLE_OFFSET.y
	edit.seek(0.24)
	var early := _smoke(edit._canvas)
	var born_first := _point(-15.0, -12.0)
	var born_second := _point(31.0, -30.0)
	_check(early.size() == 1 and _at_point(early, 0, born_first), "表情が変わる前は最初の眉の位置だけに粒が出る")
	edit.seek(FRESH_AT)
	var points := _smoke(edit._canvas)
	var both := _at_point(points, 0, born_first) and _at_point(points, 1, born_second)
	_check(points.size() == 2 and both, "表情を変えた後の粒は新しい眉から出て、古い粒は前の位置に残る")
	_watch = points
	edit.seek(1.19)
	edit.seek(0.1)
	edit.seek(FRESH_AT)
	var screenshot := await _pixels()
	_check(_smoke(edit._canvas) == points, "再生位置を前後へ動かしても出生位置が戻る")
	if _headed():
		_check(_smoke_pixels(screenshot, edit._canvas, _birth_points()), "下見の両方の出生位置に光の画素を描く")
		var capture := OS.get_environment("VAHREN_EXPRESSION_BONE_CAPTURE")
		if both and not capture.is_empty():
			_check(screenshot.save_png(capture) == OK, "作者画面を撮影する")
	return true


# 開き直した戦略会話でも同じ時刻に同じ場所へ粒を出す。
func _play_story(event: Dictionary) -> void:
	var player := StoryPlayer.new()
	root.add_child(player)
	player.begin(event, {})
	player.set_process(false)
	player._canvas.seek(FRESH_AT)
	var image := await _pixels()
	_check(_smoke(player._canvas) == _watch, "保存して開き直した通常の戦略演出も下見と同じ粒を返す")
	if _headed():
		_check(_smoke_pixels(image, player._canvas, _birth_points()), "戦略演出でも新旧の眉の位置に光を描く")
	player.queue_free()
	await process_frame


# 書き出した地図を別の素材フォルダーに移してから通常戦闘を開く。
func _portable_battle(path: String) -> void:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": {"map": path, "_attack_team": 0, "_seed": 711,
		"sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
		"squads": [{"team": 0, "leader": "soldier", "x": 2, "y": 4, "facing": [1, 0], "troops": []},
			{"team": 1, "leader": "soldier", "x": 20, "y": 14, "facing": [-1, 0], "troops": []}]}}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle.paused = false
	_tick_to(battle, FRESH_AT)
	battle._process(0.0)
	var view = battle.gimmick_view
	var points := _smoke(view._cutscene) if _visible(view) else PackedVector3Array()
	# 戦闘は刻みで進むため透明度の時刻は下見と少し異なる。出生位置を照合する。
	if _check(points.size() == 2 and _at_point(points, 0, _point(-15.0, -12.0))
			and _at_point(points, 1, _point(31.0, -30.0)), "移設先の通常戦闘にも二つの出生位置を引き継ぐ"):
		if _headed():
			_check(_smoke_pixels(await _pixels(), view._cutscene, _birth_points()), "通常戦闘の粒も両方の位置に描く")
	battle.queue_free()
	await process_frame


func _press_named(edit: Control, id: String) -> bool:
	var button := edit.find_child(id, true, false) as Button
	if button == null or button.disabled:
		return false
	button.pressed.emit()
	return true


func _point(x: float, y: float) -> Vector2:
	return FACE_SITE + (Vector2(x, y) + PARTICLE_OFFSET) * FACE_SCALE


func _at_point(points: PackedVector3Array, index: int, wanted: Vector2) -> bool:
	return index < points.size() and wanted.distance_to(Vector2(points[index].x, points[index].y)) < 0.002


func _birth_points() -> PackedVector3Array:
	var first := _point(-15.0, -12.0)
	var second := _point(31.0, -30.0)
	return PackedVector3Array([Vector3(first.x, first.y, 1.0), Vector3(second.x, second.y, 1.0)])


# 点検用の立ち絵と、眉だけを移動する短いクリップを用意する。
func _save_face(path: String) -> bool:
	var face := Image.create_empty(88, 82, false, Image.FORMAT_RGBA8)
	var fabric := Color("#315569")
	var hair := Color("#4a3541")
	var skin := Color("#daa885")
	for y in face.get_height():
		for x in face.get_width():
			var point := Vector2(x, y)
			if ((point - Vector2(44, 72)) / Vector2(42, 19)).length_squared() <= 1:
				face.set_pixel(x, y, fabric)
			if ((point - Vector2(44, 35)) / Vector2(33, 32)).length_squared() <= 1:
				face.set_pixel(x, y, hair if y < 19 else skin)
	face.fill_rect(Rect2i(22, 33, 12, 4), Color("#5a3b45"))
	face.fill_rect(Rect2i(57, 33, 12, 4), Color("#5a3b45"))
	face.fill_rect(Rect2i(36, 53, 16, 2), Color("#a45d55"))
	face.fill_rect(Rect2i(31, 68, 26, 6), Color("#819995"))
	var brow := Image.create_empty(14, 4, false, Image.FORMAT_RGBA8)
	brow.fill_rect(Rect2i(1, 0, 11, 3), hair)
	var rig := {"format": Rig.FORMAT, "version": Rig.VERSION, "name": "灯りの案内人",
		"bones": [{"id": "head"}, {"id": BROW, "parent": "head", "x": -15, "y": -12}],
		"parts": [{"id": "face_art", "bone": "head", "image": "portrait.png", "pivot": [44, 38]},
			{"id": "brow_art", "bone": BROW, "image": "brow.png", "pivot": [7, 2], "order_near": 1}],
		"clips": {FACE_CLIP: {"duration": 1.0, "tracks": {BROW: {
			"x": [[0.0, -15.0], [1.0, 31.0]], "y": [[0.0, -12.0], [1.0, -30.0]]}}}}}
	return face.save_png(path.get_base_dir().path_join("portrait.png")) == OK \
		and brow.save_png(path.get_base_dir().path_join("brow.png")) == OK and Rig.save_file(path, rig) == OK
