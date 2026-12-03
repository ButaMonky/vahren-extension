# 同じリグを作者画面・持ち運んだ戦略の演出・通常戦闘で描く。
extends "res://tests/editor_blank_project_campaign.gd"

const MarshEditor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const RigBattle := preload("res://scripts/rig_battle_view.gd")
const SOURCE := "res://data/strategy/marsh_guardian_loop.json"
const RIG_PATH := "res://library/共通/motions/original_marsh_guardian/motion.json"
const PROJECT := "葦殻、渡しを守る"
const INTRO := "reed_intro"
const HOME := "reed_watch"
const GATE := "shoal_watch"
const FOOT := Vector2(23, -3)
const NEAR_FOOT := Color("#759b80")
const FAR_FOOT := Color("#527d73")
const PHASES := [0.75, 2.5, 4.75, 8.75]

var _original_images: Dictionary = {}


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	_folder = OS.get_temp_dir().path_join("v408-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	for part in ["source/rig", "out"]:
		DirAccess.make_dir_recursive_absolute(_folder.path_join(part))
	if _check(FileAccess.file_exists(RIG_PATH), "配布した動きのファイルがある"):
		var external := _copy_source_rig()
		if not external.is_empty():
			await _check_motion_maker(external)
			var received := await _author_and_export(external)
			if not received.is_empty():
				await _play_portable(received)
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	if _failed == 0:
		_remove_tree(_folder)
	print("葦殻の作者画面、移設と通常戦闘　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 自分で作った外部のリグを作品に指定する場合と同じ状態を用意する。
func _copy_source_rig() -> String:
	var rig := Rig.load_file(RIG_PATH)
	if not _check(not rig.is_empty() and rig.clips.has("idle") and rig.clips.idle.loop
			and is_equal_approx(float(rig.clips.idle.duration), 4.0), "配布したリグは4秒の待機を繰り返す"):
		return ""
	var library := RIG_PATH.get_base_dir() + "/"
	var target_root := _folder.path_join("source/rig")
	var copied := true
	for part: Dictionary in rig.parts:
		for field: String in ["image", "image_far"]:
			var source := String(part.get(field, ""))
			if source.is_empty():
				continue
			var original := Rig.image_path(RIG_PATH, source).simplify_path()
			if not original.begins_with(library):
				_check(false, "部品のPNGが葦殻の素材フォルダー外を参照しています %s" % original)
				return ""
			var relative := original.trim_prefix(library)
			var path := target_root.path_join(relative)
			DirAccess.make_dir_recursive_absolute(path.get_base_dir())
			copied = DirAccess.copy_absolute(ProjectSettings.globalize_path(original), path) == OK and copied
			part[field] = relative
			_original_images[relative] = FileAccess.get_sha256(original)
	var external := target_root.path_join("motion.json")
	if not _check(copied and not _original_images.is_empty() and Rig.save_file(external, rig) == OK,
			"同じ動きのJSONと全部品のPNGを臨時の外部フォルダーへ置く"):
		return ""
	return external


func _check_motion_maker(external_rig: String) -> void:
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	editor.set_mode("motion_maker")
	await process_frame
	var maker: Control = editor.motion_maker
	if not _check(_press(maker._toolbar, "開く…") and _last_file(maker) != null, "ボーン・動きの作者画面で開く"):
		editor.queue_free()
		await process_frame
		return
	_last_file(maker).file_selected.emit(external_rig)
	await process_frame
	var phase := maker.find_child("MotionEditPhase", true, false) as OptionButton
	var clips := maker.find_child("MotionClipChoice", true, false) as OptionButton
	var directions := _facing_picker(maker._toolbar)
	if not _check(maker.document_path == external_rig and _pick_id(phase, "motion") and _pick_id(clips, "idle")
			and directions != null, "外部リグを開き、待機と向きを選べる"):
		editor.queue_free()
		await process_frame
		return
	await process_frame
	var timeline: Control = maker._timeline
	var near := _part_images(maker.current_pose().parts)
	var start: Vector2 = maker.current_pose().bones.torso.origin
	_drag(timeline, Vector2(timeline._x(0.25), 10), Vector2(timeline._x(1.0), 10))
	var crest: Vector2 = maker.current_pose().bones.torso.origin
	_check(absf(float(maker.playhead) - 1.0) < 0.05 and crest.y < start.y - 2.5,
		"作者の目盛りをドラッグした瞬間、1秒の胴の持ち上がりへ動く")
	_check(_pick_id(directions, "far") and _part_images(maker.current_pose().parts) != near,
		"作者画面の向き選択で奥向きのPNGに切り替わる")
	_drag(timeline, Vector2(timeline._x(1.0), 10), Vector2(timeline._x(3.0), 10))
	var low: Vector2 = maker.current_pose().bones.torso.origin
	_check(low.y > crest.y + 4.0, "奥向きのまま目盛りを動かすと3秒の低い姿勢になる")
	_drag(timeline, Vector2(timeline._x(3.0), 10), Vector2(timeline._x(1.0), 10))
	_check(Vector2(maker.current_pose().bones.torso.origin).is_equal_approx(crest), "巻き戻すと同じ胴の座標を再現")
	editor.queue_free()
	await process_frame


func _facing_picker(toolbar: Control) -> OptionButton:
	for node: OptionButton in toolbar.find_children("*", "OptionButton", false, false):
		if node.item_count >= 2 and node.get_item_metadata(0) == "near" and node.get_item_metadata(1) == "far":
			return node
	return null


func _part_images(parts: Array) -> Array:
	return parts.map(func(part: Dictionary) -> String: return part.image)


func _author_and_export(external_rig: String) -> String:
	var fixture: Dictionary = Loader.load_json(SOURCE)
	for track: Dictionary in fixture.events[0].nodes[0].shot.tracks:
		if track.get("source", "") == RIG_PATH:
			track.source = external_rig
	fixture.persons[0].leader_motion = external_rig
	var editor := MarshEditor.new()
	editor.initial_data = fixture
	root.add_child(editor)
	await process_frame
	if not _check(_press(editor, "イベントを作る"), "作品の作者画面から戦略演出を開く"):
		editor.queue_free()
		return ""
	var events: Control = editor.get_child(editor.get_child_count() - 1)
	var work = events._shot
	await process_frame
	await _check_story_preview(work)
	events.close_requested.emit()
	await process_frame
	if not _check(_press(editor, "作品を書き出す…") and _last_file(editor) != null, "作者画面で素材込みの作品を書き出す"):
		editor.queue_free()
		return ""
	_last_file(editor).dir_selected.emit(_folder.path_join("out"))
	var exported := _folder.path_join("out/作品-" + PROJECT)
	var moved := _folder.path_join("received")
	if not _check(DirAccess.rename_absolute(exported, moved) == OK, "書き出した作品を別の場所へ移す"):
		print(editor.doc.problem)
		editor.queue_free()
		return ""
	editor.queue_free()
	await process_frame
	_remove_tree(_folder.path_join("source"))
	var file := moved.path_join(SCENARIO_FILE)
	var raw: Dictionary = Loader.load_json(file)
	var raw_person: String = raw.persons[0].leader_motion
	var posed: Array = raw.events[0].nodes[0].shot.tracks.filter(func(track: Dictionary) -> bool:
		return track.kind == "portrait")
	if not _check(raw_person.begins_with("./assets/") and posed.size() == 2
			and posed.all(func(track: Dictionary) -> bool: return track.source == raw_person)
			and not FileAccess.file_exists(external_rig), "元のリグとPNGを外しても、演出と人材が移した同じリグを参照"):
		return ""
	var moved_rig := moved.path_join(raw_person)
	var actual := {}
	for part: Dictionary in Rig.load_file(moved_rig).get("parts", []):
		for field in ["image", "image_far"]:
			if String(part.get(field, "")).is_empty():
				continue
			var image := Rig.image_path(moved_rig, part[field])
			if image.simplify_path().begins_with(moved.path_join("assets") + "/"):
				actual[FileAccess.get_sha256(image)] = true
	var expected: Array = _original_images.values()
	if not _check(not expected.is_empty() and expected.all(func(value: String) -> bool: return actual.has(value)),
			"移動先のPNGは全て元と同じSHA256"):
		return ""
	return file


func _check_story_preview(work: Control) -> void:
	var canvas: Control = work._canvas
	var timeline: Control = work._timeline
	var signatures: Array = []
	var fixed_feet := true
	var previous := 0.25
	for at: float in PHASES:
		_seek(timeline, previous, at)
		previous = at
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		signatures.append(_story_signature(canvas, image))
		fixed_feet = fixed_feet and _feet_are_colored(canvas, image) and absf(canvas.seconds - at) < 0.04
	_check(fixed_feet, "演出の定規から4時点を選んでも手前・奥それぞれの足元が同じ色")
	_check(_distance(signatures[0], signatures[1]) > 0.012, "胴・前肢・触角の動きが実画素に現れる")
	_check(_distance(signatures[0], signatures[2]) < 0.012 and _distance(signatures[0], signatures[3]) < 0.012,
		"手前・奥の両方とも4秒ごとに同じ位相の画素へ戻る")
	_seek(timeline, PHASES[3], PHASES[0])
	await process_frame
	await RenderingServer.frame_post_draw
	_check(_distance(signatures[0], _story_signature(canvas, root.get_texture().get_image())) < 0.012,
		"巻き戻しでも最初に見た姿勢の画素を再現")
	await _capture("作者の手前と奥")
	var measurements := PackedFloat64Array()
	for i in 36:
		await process_frame
		var start := Time.get_ticks_usec()
		_seek(timeline, PHASES[i % PHASES.size()], PHASES[(i + 1) % PHASES.size()])
		await RenderingServer.frame_post_draw
		measurements.append(float(Time.get_ticks_usec() - start) / 1000.0)
	_report_times("戦略の実描画までのシーク", measurements)


func _seek(timeline: Control, from: float, to: float) -> void:
	_drag(timeline, Vector2(timeline.pixel(from), 10), Vector2(timeline.pixel(to), 10))


func _drag(control: Control, from: Vector2, to: Vector2) -> void:
	var transform := control.get_global_transform_with_canvas()
	var start: Vector2 = transform * from
	var finish: Vector2 = transform * to
	for down in [true, false]:
		if not down:
			var motion := InputEventMouseMotion.new()
			motion.position = finish
			motion.global_position = finish
			motion.relative = finish - start
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT
			root.push_input(motion, true)
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = start if down else finish
		click.global_position = click.position
		click.pressed = down
		root.push_input(click, true)


func _story_signature(canvas: Control, image: Image) -> Array[Color]:
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var colors: Array[Color] = []
	for anchor in [Vector2(600, 810), Vector2(1320, 810)]:
		for y in range(-84, -7, 4):
			for x in range(-44, 49, 4):
				colors.append(_color(image, transform * (anchor + Vector2(x, y) * 4.7)))
	return colors


func _feet_are_colored(canvas: Control, image: Image) -> bool:
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var a := _color(image, transform * (Vector2(600, 810) + FOOT * 4.7))
	var b := _color(image, transform * (Vector2(1320, 810) + FOOT * 4.7))
	return _difference(a, NEAR_FOOT) < 0.10 and _difference(b, FAR_FOOT) < 0.10


func _color(image: Image, point: Vector2) -> Color:
	return image.get_pixelv(Vector2i(point.clamp(Vector2.ZERO, Vector2(image.get_size() - Vector2i.ONE))))


func _difference(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)


func _distance(a: Array[Color], b: Array[Color]) -> float:
	if a.size() != b.size() or a.is_empty():
		return 3.0
	var error := 0.0
	for index in a.size():
		error += _difference(a[index], b[index])
	return error / a.size()


func _play_portable(path: String) -> void:
	var game := await _title()
	if not _check(_press(game.dialog, "戦略地図を作る"), "タイトルから移動先の作品を選ぶ"):
		return
	var editor := game.get_child(game.get_child_count() - 1)
	if not _check(_press(editor, "開く…") and _last_file(editor) != null, "通常の作品を開くダイアログ"):
		return
	_last_file(editor).file_selected.emit(path)
	await process_frame
	if not _check(editor.doc.data.name == PROJECT and _press(editor, "試遊")
			and _press(game.dialog, "渡しの見回り隊　（", true) and game.core.story.event == INTRO
			and game._story_view != null and game._story_view._shot_active, "試遊の普通の勢力選択で移した演出が始まる"):
		return
	var story: Control = game._story_view
	var frames: Array = []
	var feet := true
	var limit := Time.get_ticks_msec() + 15000
	for at: float in PHASES:
		while story._shot_active and story._clock < at and Time.get_ticks_msec() < limit:
			await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		frames.append(_story_signature(story._canvas, image))
		feet = feet and story._shot_active and story._clock >= at and _feet_are_colored(story._canvas, image)
	_check(feet and _distance(frames[0], frames[1]) > 0.012
		and _distance(frames[0], frames[2]) < 0.07 and _distance(frames[0], frames[3]) < 0.07,
		"移設後の戦略演出で同じ足元と両向きの動きを2周期以上描く")
	await _capture("移設後の戦略再生")
	while story._shot_active and Time.get_ticks_msec() < limit:
		await process_frame
	if not _check(story.flow.current_id == "word" and _press(story._footer, "次へ")
			and _press(story._footer, "戦略地図へ") and game.core.story.base == GATE
			and game.core.is_player_turn(), "演出から会話を通り、通常の出撃へ進む"):
		return
	_click(game.overlay, game.base_pos(HOME))
	await process_frame
	if not _check(_click_item(game.person_list, "reed_shell") and _press(game, "出撃"), "葦殻を選んで出撃"):
		return
	_click(game.overlay, game.base_pos(GATE))
	await process_frame
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "浅瀬で通常戦闘を開く"):
		return
	await scene_changed
	var battle := current_scene
	await _check_battle(battle, path)


func _check_battle(battle: Node, project_path: String) -> void:
	var sim = battle.sim
	var leader: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var type: int = sim.utype[leader]
	var motion: Dictionary = sim.motion_rigs.get(type, {})
	if not _check(not motion.is_empty() and String(motion.path).begins_with(project_path.get_base_dir().path_join("assets") + "/")
			and motion.path == _bridge.battle_request.stage.squads[0].leader_motion
			and is_equal_approx(float(motion.data.clips.idle.duration), 4.0), "移設したリグが人材の通常戦闘と描画へ届く"):
		return
	if sim.auto_teams[0]:
		_key(KEY_C)
	_check(not sim.auto_teams[0], "通常のCキーで味方の移動命令を止め、待機を確かめる")
	var view: Node2D = battle.view
	var animator: RefCounted = view._rig_view
	var spawn: Vector2 = sim.pos[leader]
	battle.camera.position = view.foot_of(leader) + Vector2(0, -48)
	var frames: Array = []
	var cadence := PackedFloat64Array()
	var fixed_feet := true
	var limit := Time.get_ticks_msec() + 15000
	for at: float in PHASES:
		while float(animator._states.get(leader, {}).get("time", 0.0)) < at and Time.get_ticks_msec() < limit:
			var start := Time.get_ticks_usec()
			await RenderingServer.frame_post_draw
			if cadence.size() < 60:
				cadence.append(float(Time.get_ticks_usec() - start) / 1000.0)
		var state: Dictionary = animator._states.get(leader, {})
		var image := root.get_texture().get_image()
		var foot: Vector2 = view.foot_of(leader)
		var transform := view.get_global_transform_with_canvas()
		var mirror := RigBattle.pose_mirror(sim.facing[leader])
		var contacts := _battle_foot(image, transform * (foot + Vector2(FOOT.x * mirror, FOOT.y - 1.0))) \
			and _battle_foot(image, transform * (foot + Vector2(-FOOT.x * mirror, FOOT.y - 1.0)))
		fixed_feet = fixed_feet and float(state.get("time", 0.0)) >= at and float(state.get("walk_weight", 0.0)) == 0.0 \
			and sim.pos[leader].is_equal_approx(spawn) and contacts
		var signature: Array[Color] = []
		for y in range(-84, -7, 4):
			for x in range(-44, 49, 4):
				signature.append(_color(image, transform * (foot + Vector2(x * mirror, y))))
		frames.append(signature)
	_check(fixed_feet and sim.tick > 240, "通常戦闘を止めず8秒以上進め、待機の足元を実画素で確認")
	_check(_distance(frames[0], frames[1]) > 0.012
		and _distance(frames[0], frames[2]) < 0.08 and _distance(frames[0], frames[3]) < 0.08,
		"通常戦闘の描画でも姿勢が変わり、同じ位相に2回戻る")
	_report_times("通常戦闘のフレーム間隔", cadence)
	await _capture("移設後の通常戦闘")
	battle.queue_free()
	await process_frame


# 戦場は雨などで暗くなるため、両足の緑青の色の比と周囲の画素を確かめる。
func _battle_foot(image: Image, screen: Vector2) -> bool:
	var matches := 0
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var color := _color(image, screen + Vector2(dx, dy))
			if color.g > 0.18 and color.g - color.r > color.g * 0.10 \
					and color.g - color.r < color.g * 0.44 and absf(color.g - color.b) < color.g * 0.28:
				matches += 1
	return matches >= 5


func _report_times(label: String, values: PackedFloat64Array) -> void:
	if values.is_empty():
		return
	values.sort()
	print("%s  %d件　中央値 %.2f ms　95%% %.2f ms" %
		[label, values.size(), values[int(values.size() / 2.0)], values[ceili(values.size() * 0.95) - 1]])


func _capture(label: String) -> void:
	var directory := OS.get_environment("VAHREN_MARSH_CAPTURE")
	if directory.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(directory.path_join(label + ".png"))
