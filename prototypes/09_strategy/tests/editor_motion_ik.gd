# ボーン編集で手先を動かし、姿勢を保存して通常戦闘の絵まで確かめる。
extends "res://tests/check_motion_maker.gd"

const Data := preload("res://scripts/data_loader.gd")
const TIP := "hand_tip"
const UPPER := "upper_arm"
const LOWER := "lower_arm"
const KEY_TIME := 0.4
const TARGET := Vector2(14, -43)
const INK := Color("#f579d0")


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	await _settle()
	if is_instance_valid(editor.autosave.recovery):
		editor.autosave.recovery.get_ok_button().pressed.emit()
	editor.set_mode("motion_maker")
	await _settle()
	var maker: Maker = editor.motion_maker
	var prefix := "user://motion-ik-%d" % Time.get_ticks_usec()
	var art := Image.create_empty(7, 7, false, Image.FORMAT_RGBA8)
	art.fill(INK)
	if art.save_png(prefix + ".png") != OK:
		_verify("手先の試験画像を保存する", false)
	else:
		var path: String = await _author(maker, prefix)
		editor.queue_free()
		await _settle()
		if not path.is_empty() and "--author-only" not in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
			await _battle(path)
		if not path.is_empty():
			var assets := prefix + "_parts"
			if DirAccess.dir_exists_absolute(assets):
				for image in DirAccess.get_files_at(assets):
					DirAccess.remove_absolute(assets.path_join(image))
				DirAccess.remove_absolute(assets)
			DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(prefix + ".png")
	print("手先・足先でポーズの制作　成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng > 0))


# ドラッグと数値の両方で下見し、選んだ時刻の回転キーだけを確定する。
func _author(maker: Maker, prefix: String) -> String:
	maker._set_document(_document(prefix + ".png"), "", false)
	maker._phase.select(1)
	maker._phase.item_selected.emit(1)
	maker.select_handle("bone", "root")
	var toggle := _find(maker, "MotionIkEnabled") as CheckButton
	_verify("親の骨が2本そろわない骨では有効にできない", toggle != null and toggle.disabled)
	if toggle == null:
		return ""
	maker.select_handle("bone", TIP)
	maker.seek(KEY_TIME)
	var unchanged := maker.draft.duplicate(true)
	toggle = _find(maker, "MotionIkEnabled") as CheckButton
	_verify("手先を選んだ動きの画面で姿勢の道具を選べる", toggle != null and not toggle.disabled and not toggle.button_pressed)
	if toggle == null or toggle.disabled:
		return ""
	var initial: Vector2 = _position(maker.current_pose(), TIP)
	toggle.button_pressed = true
	await _settle()
	var canvas: Control = maker._canvas
	var matrix: Transform2D = canvas._view()
	await _mouse(canvas, matrix * initial, matrix * TARGET)
	var x := _find(maker, "MotionIkTargetX") as SpinBox
	var y := _find(maker, "MotionIkTargetY") as SpinBox
	var bend := _find(maker, "MotionIkBend") as OptionButton
	var apply := _find(maker, "MotionIkApply") as Button
	var note := _find(maker, "MotionIkNotice") as Label
	_verify("手先の位置とひじの向き、確定欄を表示する", x != null and y != null and bend != null and apply != null and note != null)
	if x == null or y == null or bend == null or apply == null or note == null:
		return ""
	var preview := maker.current_pose()
	var elbow: Vector2 = _position(preview, LOWER)
	_verify("手先をキャンバスでドラッグすると絵と座標がすぐに追い、保存済みのキーは動かない",
		_position(preview, TIP).distance_to(TARGET) < 0.05 and Vector2(x.value, y.value).distance_to(TARGET) < 0.05
		and maker.draft == unchanged and not apply.disabled)
	var alternate := 1 - bend.selected
	bend.select(alternate)
	bend.item_selected.emit(alternate)
	_verify("ひじの曲がる側を変えても手先は同じ場所に着く",
		_position(maker.current_pose(), TIP).distance_to(TARGET) < 0.05 and _position(maker.current_pose(), LOWER).distance_to(elbow) > 3.0)
	x.value = 120
	_verify("届かない位置は知らせ、手先を伸びる範囲の端に収める",
		note.text.contains("届かない") and is_equal_approx(_position(maker.current_pose(), UPPER).distance_to(
			_position(maker.current_pose(), TIP)), 25.0))
	x.value = TARGET.x
	_verify("適用する前に他の時刻へ動かして戻ると下見だけが消える", _scrub_before_apply(maker, initial, unchanged))
	x = _find(maker, "MotionIkTargetX") as SpinBox
	y = _find(maker, "MotionIkTargetY") as SpinBox
	apply = _find(maker, "MotionIkApply") as Button
	x.value = TARGET.x
	y.value = TARGET.y
	var saved_pose := maker.current_pose()
	var capture := OS.get_environment("VAHREN_IK_EDITOR_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await _settle()
		await RenderingServer.frame_post_draw
		_verify("手先でポーズを作る画面を写す", root.get_texture().get_image().save_png(capture) == OK)
	apply.pressed.emit()
	var changed := maker.draft.duplicate(true)
	var tracks: Dictionary = maker.current_clip().tracks
	var before: Dictionary = unchanged.clips.idle.tracks
	_verify("確定すると回転の2本だけ現在の時刻に記録し、他のキーとイージングを保つ",
		tracks[UPPER].rotation.size() == 3 and tracks[UPPER].rotation[0] == before[UPPER].rotation[0]
		and tracks[UPPER].rotation[2] == before[UPPER].rotation[2]
		and tracks[UPPER].rotation[1].slice(2) == before[UPPER].rotation[1].slice(2)
		and tracks[LOWER].rotation.size() == 3 and is_equal_approx(float(tracks[LOWER].rotation[1][0]), KEY_TIME)
		and tracks[LOWER].y == before[LOWER].y
		and _position(Rig.sample(changed, "idle", KEY_TIME), TIP).distance_to(_position(saved_pose, TIP)) < 0.05)
	maker.undo()
	_verify("元に戻す1回で二つの回転を一緒に戻す", maker.draft == unchanged)
	maker.redo()
	_verify("やり直すと二つの回転を一緒に復元する", maker.draft == changed)
	var path := prefix + ".json"
	maker._save_to(path)
	var reopened := Rig.load_file(path)
	_verify("標準の動きファイルとして開き直し、手先とイージングを保つ", not reopened.is_empty()
		and _position(Rig.sample(reopened, "idle", KEY_TIME), TIP).distance_to(TARGET) < 0.05
		and reopened.clips.idle.tracks[UPPER].rotation[1][2] == "curve"
		and FileAccess.file_exists(Rig.image_path(path, reopened.parts[0].image)))
	return path if not reopened.is_empty() else ""


func _scrub_before_apply(maker: Maker, initial: Vector2, unchanged: Dictionary) -> bool:
	maker.seek(0.67)
	maker.seek(KEY_TIME)
	return maker.draft == unchanged and _position(maker.current_pose(), TIP).distance_to(initial) < 0.05


# 編集した待機の動きで通常戦闘を開き、実際の絵が指定した手先にあることを確かめる。
func _battle(path: String) -> void:
	var stage: Dictionary = Data.load_json("res://data/stage_motion.json")
	stage._seed = 1229
	stage.squads[0].leader_motion = path
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	bridge.battle_request.clear()
	game.paused = true
	game.set_process(false)
	var unit: int = game.sim.utype[0]
	_verify("通常戦闘が作者の保存した動きを隊長に割り当てる", game.sim.motion_rigs.get(unit, {}).get("path") == path)
	var view = game.view
	var foot: Vector2 = view.foot_of(0)
	game.camera.position = foot + Vector2(12, -26)
	game.camera.zoom = Vector2.ONE * 5.0
	game.camera.force_update_scroll()
	view.cull_rect = Rect2(game.camera.position - Vector2(400, 200), Vector2(800, 400))
	game.minimap.hide()
	game.hud.hide()
	game.end_label.hide()
	await _settle()
	view.advance(KEY_TIME)
	await process_frame
	await RenderingServer.frame_post_draw
	var screen: Vector2 = view.get_canvas_transform() * (foot + TARGET)
	var image := root.get_texture().get_image()
	var pixel := Vector2i((screen * Vector2(image.get_size()) / root.get_visible_rect().size).round())
	var paint := image.get_pixelv(pixel) if Rect2i(Vector2i.ZERO, image.get_size()).has_point(pixel) else Color.TRANSPARENT
	_verify("通常戦闘の画素にも、確定した手先の位置に自作の絵が出る",
		Vector3(paint.r, paint.g, paint.b).distance_to(Vector3(INK.r, INK.g, INK.b)) < 0.12)
	game.queue_free()
	await _settle()


func _find(maker: Maker, label: String) -> Node:
	return maker.find_child(label, true, false)


func _position(pose: Dictionary, id: String) -> Vector2:
	var transform: Transform2D = pose.bones[id]
	return transform.origin


func _document(image: String) -> Dictionary:
	return {"format": "vahren-motion", "version": 1, "name": "手を上げる",
		"bones": [{"id": "root", "name": "足元"},
			{"id": UPPER, "name": "上腕", "parent": "root", "x": 0, "y": -32},
			{"id": LOWER, "name": "前腕", "parent": UPPER, "x": 14, "y": 0},
			{"id": TIP, "name": "手先", "parent": LOWER, "x": 11, "y": 0}],
		"parts": [{"id": "hand", "name": "手の印", "bone": TIP, "image": image, "pivot": [3.5, 3.5]}],
		"clips": {"idle": {"duration": 1.0, "loop": false, "tracks": {
			UPPER: {"rotation": [[0.0, 0.0, "in"], [KEY_TIME, -15.0, "curve", [0.35, 0.1, 0.75, 0.9]], [1.0, 12.0]]},
			LOWER: {"rotation": [[0.0, 0.0, "inout"], [1.0, 10.0]], "y": [[0.0, 0.0], [1.0, 0.0]]}}}}}
