# 画面上の立ち絵を直接動かし、見た目・キー・履歴と作品の保存を確認する。
extends SceneTree

const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Loader := preload("res://scripts/data_loader.gd")
const PLAYHEAD := 1.25
const FRONT := "front"
const REAR := "rear"
const OTHER := "other"
# 手前の立ち絵の横位置は0秒〜3秒で動く。本体のドラッグは AviUtl2 2.1.21a の実機と同じく、
# すべてのキー（中間点）に同じ量を足して軌跡ごと動かす（中間点は増やさない）。

var _passed := 0
var _failed := 0
var _work: Workbench
var _guide: Control
var _shot: Dictionary


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("実描画の環境で試験してください。")
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://cutscene-object-guide-%d" % Time.get_ticks_usec())
	var input := folder.path_join("絵")
	DirAccess.make_dir_recursive_absolute(input)
	_shot = _fixture(input)
	_work = Workbench.new()
	root.add_child(_work)
	_work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_work.edit_shot(_shot)
	_work._show_aux_bars(true)
	_work.select_track(_index(REAR))
	_work.seek(PLAYHEAD)
	await process_frame
	await RenderingServer.frame_post_draw
	_guide = _work.find_child("StoryObjectGuide", true, false) as Control
	var mode := _work.find_child("StoryObjectGuideMode", true, false) as BaseButton
	var snap := _work.find_child("StoryObjectGuideSnap", true, false) as BaseButton
	var auto_key := _work.find_child("StoryObjectGuideAutoKey", true, false) as BaseButton
	if not _check(_guide != null and _guide.visible and mode != null and mode.button_pressed
			and snap != null and snap.button_pressed and auto_key != null and auto_key.button_pressed,
			"立ち絵のガイド、自動キー、吸着が既定で有効"):
		await _finish()
		return
	var front := _item(FRONT)
	var rear := _item(REAR)
	if not _check(not front.is_empty() and not rear.is_empty() and not _item(OTHER).is_empty(),
			"別の立ち絵も下見の当たり判定にある"):
		await _finish()
		return
	var world := _stage_transform()
	_check(front.anchor.distance_to(world * _position(FRONT)) < 0.1, "カメラと舞台を通した絵の中央にガイドが合う")
	var hit := _body(front)
	if not _check(Geometry2D.is_point_in_polygon(hit, rear.quad), "同じ位置に奥と手前の立ち絵が重なる"):
		await _finish()
		return
	_click(_screen(hit))
	_check(_selected_id() == FRONT, "重なった立ち絵をクリックすると前の帯を選ぶ")
	_click(_screen(hit))
	_check(_selected_id() == REAR, "同じ場所の再クリックで奥の帯を選ぶ")
	_click(_screen(hit))
	_check(_selected_id() == FRONT, "さらに再クリックすると重なる帯を順に選んで手前へ戻る")
	_move_with_key()
	_snap_and_marquee()
	_without_auto_key(auto_key)
	_scale_and_rotate()
	_move_many()
	_nudge()
	var capture := OS.get_environment("VAHREN_OBJECT_GUIDE_CAPTURE")
	if not capture.is_empty():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture)
	_save_reopen(folder, input)
	_large_scale(folder)
	await _finish()


func _fixture(folder: String) -> Dictionary:
	var front := _portrait(folder, FRONT, Color.CORAL, Vector2(880, 730))
	front.keys = {"x": [[0.0, 860.0, "linear"], [3.0, 908.0, "linear"]]}
	return {"duration": 4.0, "tracks": [
		{"id":"camera", "kind":"camera", "start":0.0, "end":4.0, "properties":{"x":920.0,"y":540.0,"zoom":1.25}},
		_portrait(folder, REAR, Color.STEEL_BLUE, Vector2(840, 750)), front,
		_portrait(folder, OTHER, Color.GOLD, Vector2(1230, 725))]}


# point は絵の足元の位置。一枚絵の立ち絵は X・Y が絵の中央なので、絵の高さ×拡大率÷2 だけ上へずらして置く。
func _portrait(folder: String, id: String, color: Color, point: Vector2) -> Dictionary:
	var path := folder.path_join(id + ".png")
	var image := Image.create_empty(64, 72, false, Image.FORMAT_RGBA8)
	image.fill(color)
	_check(image.save_png(path) == OK, "%sの画像を用意する" % id)
	return {"id": id, "kind": "portrait", "start": 0.0, "end": 4.0, "source": path,
		"properties": {"x":point.x, "y":point.y - 72.0 * 3.0 * 0.5, "scale":3.0}}


func _move_with_key() -> void:
	var before := _shot.duplicate(true)
	var changes := _history()
	var start := _position(FRONT)
	var at := _body(_item(FRONT))
	_move_drag(at, at + _delta(Vector2(87, 31)))
	var after := _position(FRONT)
	_check(after.distance_to(start + Vector2(87, 31)) < 2.0, "本体のドラッグで舞台の距離だけ動く（吸着を切った状態）")
	var keys: Array = _shot.tracks[_index(FRONT)].keys.x
	_check(keys.size() == 2 and absf(float(keys[0][1]) - 947.0) < 0.5 and absf(float(keys[1][1]) - 995.0) < 0.5,
		"キーは増やさず、すべてのキーに動かした量を足して軌跡ごと動かす")
	_check(_history() == changes + 1 and _work.undo_edit() and _shot == before,
		"複数回動かした一ドラッグが一度だけ履歴に残って元へ戻る")


func _snap_and_marquee() -> void:
	var at := _body(_item(FRONT))
	var stage: Rect2 = _guide.get("_stage")
	var right: float = _item(FRONT).quad[1].x
	var delta := stage.end.x - right - 3.0
	var count := _history()
	_drag(at, at + Vector2(delta, 0), true, false)
	_check(absf(_item(FRONT).quad[1].x - stage.end.x) < 1.0 and _history() == count + 1,
		"3px離れた右端が画面の端へ吸着する")
	_work.undo_edit()

	var all := Rect2(_item(FRONT).quad[0], Vector2.ZERO)
	for id in [FRONT, REAR, OTHER]:
		for point: Vector2 in _item(id).quad:
			all = all.expand(point)
	all = all.grow(12)
	_drag(all.position, all.end, false, false)
	_check((_guide.get("selected") as PackedStringArray).size() == 3, "空き場所から囲って三つの帯を選ぶ")
	_key(KEY_ESCAPE)
	_check(_selected_id() == "" and (_guide.get("selected") as PackedStringArray).is_empty(), "Escで時間軸と下見の選択を解除する")
	_click(_screen(_body(_item(FRONT))))


func _without_auto_key(toggle: BaseButton) -> void:
	_click(toggle.get_global_transform_with_canvas() * (toggle.size * 0.5))
	_check(not toggle.button_pressed, "自動キーを切り替えられる")
	var before := _shot.duplicate(true)
	var changes := _history()
	var at := _body(_item(FRONT))
	_move_drag(at, at + _delta(Vector2(67, 42)))
	var keys: Array = _shot.tracks[_index(FRONT)].keys.x
	_check(keys.size() == 2 and absf(float(keys[1][1]) - 975.0) < 0.5 and absf(float(keys[0][1]) - 927.0) < 0.5
		and _history() == changes + 1, "自動キーを切っても、下見の直接操作は軌跡ごと動かす（AviUtl2 に自動キーは無い）")
	_work.undo_edit()
	_check(_shot == before, "元に戻せる")
	_click(toggle.get_global_transform_with_canvas() * (toggle.size * 0.5))


# AviUtl2：頂点のアンカーで拡大、頂点の Alt＋ドラッグでZ軸回転。どちらも中心座標の点（一枚絵の立ち絵は絵の中央）が支点。
func _scale_and_rotate() -> void:
	var at := _center(_item(FRONT))
	_click(_screen(_body(_item(FRONT))))
	var points: Dictionary = _guide.call("handle_points", FRONT)
	if not _check(points.has("scale") and points.has("rotate"), "選んだ立ち絵に拡大の頂点と回転のアンカーがある"):
		return
	var scale_at: Vector2 = points.scale
	var pivot: Vector2 = points.center
	var initial := _pose(FRONT)
	var changes := _history()
	_drag(scale_at, at + (scale_at - at) * 1.35, false, false)
	_check(absf(float(_pose(FRONT).scale) - float(initial.scale) * 1.35) < 0.12
		and _position(FRONT).distance_to(Vector2(initial.x, initial.y)) < 0.05 and _history() == changes + 1,
		"頂点を引くと中心座標の点を保ったまま拡大し、一度の編集になる")
	points = _guide.call("handle_points", FRONT)
	var vertex: Vector2 = points.scale
	initial = _pose(FRONT)
	changes = _history()
	_drag(vertex, pivot + (vertex - pivot).rotated(deg_to_rad(31.0)), false, true)
	var difference := angle_difference(deg_to_rad(float(initial.rotation)), deg_to_rad(float(_pose(FRONT).rotation)))
	_check(absf(rad_to_deg(difference) - 31.0) < 2.0
		and _position(FRONT).distance_to(Vector2(initial.x, initial.y)) < 0.05 and _history() == changes + 1,
		"頂点の Alt＋ドラッグで中心座標の点を保ってZ軸回転し、一度の編集になる")
	vertex = _guide.call("handle_points", FRONT).scale
	_drag(vertex, pivot + (vertex - pivot).rotated(deg_to_rad(11.0)), true, true)
	_check(absf(float(_pose(FRONT).rotation) - 45.0) < 0.02, "Shift を足すと現在の角度を15度刻みに吸着する")


func _move_many() -> void:
	_click(_screen(_only_on(FRONT)))
	_click(_screen(_body(_item(OTHER))), true)
	var first := _position(FRONT)
	var second := _position(OTHER)
	var changes := _history()
	var moved := Vector2(45, -28)
	# #1646（563ecae7）：重なった本体は中心が近い物を先につかむので、手前の絵の本体だけがある点を押す。
	var at := _only_on(FRONT)
	_check(at != Vector2.INF, "手前の立ち絵だけがある点を押せる")
	_move_drag(at, at + _delta(moved))
	_check(_position(FRONT).distance_to(first + moved) < 2.0
		and _position(OTHER).distance_to(second + moved) < 2.0 and _history() == changes + 1,
		"Ctrlで選んだ別の立ち絵も同じ距離を一度の操作で動く")


# id の絵の本体だけをつかめる点を探す。ほかの立ち絵の絵・区間の枠・頂点や回転のアンカーは避ける。
func _only_on(id: String) -> Vector2:
	var quad: PackedVector2Array = _item(id).quad
	var bounds := Rect2(quad[0], Vector2.ZERO)
	for corner in quad:
		bounds = bounds.expand(corner)
	for row in range(1, 40):
		for column in range(1, 40):
			var point := bounds.position + bounds.size * Vector2(column / 40.0, row / 40.0)
			var alone := Geometry2D.is_point_in_polygon(point, quad) \
				and (_guide.call("_anchor_at", point) as Dictionary).is_empty() \
				and (_guide.call("_box_at", point, PackedStringArray([id])) as Dictionary).is_empty()
			for other: String in [FRONT, REAR, OTHER]:
				if other != id and Geometry2D.is_point_in_polygon(point, _item(other).quad):
					alone = false
			if alone:
				return point
	return Vector2.INF


func _nudge() -> void:
	_click(_screen(_only_on(FRONT)))
	var before := _position(FRONT)
	_key(KEY_RIGHT)
	_check(_position(FRONT).distance_to(before + Vector2(1, 0)) < 0.05, "右キーで舞台の1pxだけ動く")
	_key(KEY_UP, true)
	_check(_position(FRONT).distance_to(before + Vector2(1, -10)) < 0.05, "Shift＋上キーで舞台の10pxだけ動く")


func _save_reopen(folder: String, input: String) -> void:
	var doc := Document.new()
	if not _check(doc.open("res://data/strategy/city_workshop.json") == OK, "演出を保存する戦略作品を開く"):
		return
	doc.data.intro_events = {}
	doc.data.events = [{"id":"object_guide", "name":"立ち絵の移動", "start":"scene", "nodes":[
		{"id":"scene", "kind":"shot", "shot":_shot.duplicate(true), "next":"done"},
		{"id":"done", "kind":"end"}]}]
	var output := folder.path_join("作品")
	if not _check(doc.export_portable(output) == OK, "操作後の演出を画像とともに書き出す " + doc.problem):
		return
	var expected := _pose(FRONT).duplicate(true)
	var received := Document.new()
	_check(DirAccess.rename_absolute(input, folder.path_join("元の絵を移動")) == OK
		and received.open(output.path_join(Document.Assets.FILE_NAME)) == OK, "元の素材を移して出力した作品を開ける")
	var restored: Array = received.data.get("events", [])
	if restored.is_empty():
		_check(false, "持ち運んだ演出のキーと移動・拡大・回転が一致する")
		return
	var scene: Dictionary = restored[0].nodes[0].shot
	var frames: Array = Cuts.sample(scene, PLAYHEAD).portraits
	var result: Dictionary = frames.filter(func(frame: Dictionary): return frame.id == FRONT)[0]
	var saved_front: Dictionary = scene.tracks[_index(FRONT)]
	_check(result.pose == expected and saved_front.keys == _shot.tracks[_index(FRONT)].keys,
		"持ち運んだ演出のキーと移動・拡大・回転が一致する")


func _large_scale(folder: String) -> void:
	var path := folder.path_join("小さな絵.png")
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.SEA_GREEN)
	image.save_png(path)
	_shot = {"duration": 4.0, "tracks": [{"id": FRONT, "kind": "portrait", "start": 0.0,
		"end": 4.0, "source": path, "properties": {"x": 960.0, "y": 650.0 - 8.0 * 30.0 * 0.5, "scale": 30.0}}]}
	_work.edit_shot(_shot)
	_work.select_track(0)
	_work.seek(PLAYHEAD)
	var center := _center(_item(FRONT))
	var handle: Vector2 = _guide.call("handle_points", FRONT).scale
	_drag(handle, center + (handle - center) * 1.1, false, false)
	_check(absf(float(_pose(FRONT).scale) - 33.0) < 0.3, "保存されていた30倍の絵も角を外へ引くと拡大する")


func _item(id: String) -> Dictionary:
	for row: Dictionary in _guide.get("items"):
		if row.id == id:
			return row
	return {}


func _center(row: Dictionary) -> Vector2:
	return (row.quad[0] + row.quad[2]) * 0.5


# 本体をつかむ点。一枚絵の立ち絵は絵の中央が中心座標の点（回転のアンカー）なので、中央から真下へ外した絵の上を押す。
# 横へ外すと、横へ動くキーの区間の枠（中間点の位置へずらした操作枠）の重心の方が近くなり、そちらをつかむ。
func _body(row: Dictionary) -> Vector2:
	return _center(row) + (row.quad[3] - row.quad[0]) * 0.15


func _index(id: String) -> int:
	return Workbench.KeyTools.track_index(_shot, id)


func _selected_id() -> String:
	return String(_shot.tracks[_work.selected].id) if _work.selected >= 0 else ""


func _pose(id: String) -> Dictionary:
	var frames: Array = Cuts.sample(_shot, PLAYHEAD).portraits
	for frame: Dictionary in frames:
		if frame.id == id:
			return frame.pose
	return {}


func _position(id: String) -> Vector2:
	var pose := _pose(id)
	return Vector2(pose.x, pose.y)


func _history() -> int:
	return int(_work.get_edit_history().position)


func _stage_transform() -> Transform2D:
	return _work._canvas._stage_view() * _work._canvas._camera_pose()


func _delta(world_delta: Vector2) -> Vector2:
	return _stage_transform().basis_xform(world_delta)


func _screen(local: Vector2) -> Vector2:
	return _guide.get_global_transform_with_canvas() * local


func _click(point: Vector2, ctrl := false, alt := false) -> void:
	_mouse(point, true, false, alt, ctrl)
	_mouse(point, false, false, alt, ctrl)


# 吸着を切って本体を動かす（AviUtl2 では Alt は拡大に使うので、吸着の入切は設定で行う）。
func _move_drag(first: Vector2, last: Vector2) -> void:
	var snapping: bool = _guide.get("snap_enabled")
	_guide.set("snap_enabled", false)
	_drag(first, last, false, false)
	_guide.set("snap_enabled", snapping)


func _drag(first: Vector2, last: Vector2, shift: bool, alt: bool, ctrl := false) -> void:
	var start := _screen(first)
	var finish := _screen(last)
	_mouse(start, true, shift, alt, ctrl)
	var previous := start
	for fraction in [0.35, 0.65, 1.0]:
		var motion := InputEventMouseMotion.new()
		motion.position = start.lerp(finish, fraction)
		motion.global_position = motion.position
		motion.relative = motion.position - previous
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		motion.shift_pressed = shift
		motion.alt_pressed = alt
		motion.ctrl_pressed = ctrl
		root.push_input(motion, true)
		previous = motion.position
	_mouse(finish, false, shift, alt, ctrl)


func _mouse(point: Vector2, down: bool, shift: bool, alt: bool, ctrl: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	event.shift_pressed = shift
	event.alt_pressed = alt
	event.ctrl_pressed = ctrl
	root.push_input(event, true)


func _key(code: Key, shift := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		event.shift_pressed = shift
		root.push_input(event)


func _check(condition: bool, message: String) -> bool:
	_passed += int(condition)
	_failed += int(not condition)
	print("OK " if condition else "NG ", message)
	return condition


func _finish() -> void:
	_work.queue_free()
	await process_frame
	print("立ち絵の直接操作：成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))
