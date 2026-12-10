# 見本の骨と演出を読み、通常戦闘の刻みで再生して画面を残す。
extends SceneTree

const ActiveBattle := preload("res://scripts/strategy/active_battle_save.gd")
const Map := preload("res://scripts/battle_map.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const Cinema := preload("res://scripts/battle_cutscene.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")

const STAGE := "res://data/stage_temae_yarare.json"
const GIMMICK := "battle/cutscenes/temae_yarare_sample.json"
const ASSETS := "res://library/共通/motions/temae_yarare_sample/"
const PERSON := "temae_captain"
const TIMES := [0.0, 0.6, 1.8, 2.6, 3.3]
const CAPTURE_NAMES := {0.0: "temae-yarare-0-0.png", 0.6: "temae-yarare-0-6.png",
	1.8: "temae-yarare-1-8.png", 2.6: "temae-yarare-2-6.png"}

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = Vector2i(1920, 1080)
	var stage: Variant = Loader.load_json(STAGE)
	var wrapper: Variant = Loader.load_json("res://data/" + GIMMICK)
	var rig := Rig.load_file(ASSETS + "motion.json")
	_check(not rig.is_empty(), "ボーン素材を通常のローダーで読む")
	if not rig.is_empty():
		_check_rig(rig)
	_check(FileAccess.file_exists(ASSETS + "provenance.md"), "素材に生成元の記録がある")
	if _check(wrapper is Dictionary and wrapper.get("tracks", []).size() == 1,
			"演出ファイルをギミックとして読む"):
		var track: Dictionary = wrapper.tracks[0]
		var shot: Variant = track.get("shot")
		if _check(track.get("type") == "cutscene" and float(track.get("at", -1)) == 0.0
				and Cinema.playable(shot), "条件成立からすぐ再生できる演出がある"):
			_check_shot(shot)
			_check_cast(shot, rig)
			await _check_author(shot)
		if _check(stage is Dictionary and stage.get("extra_gimmicks", []) == [GIMMICK], "見本の戦闘が演出ファイルを参照"):
			await _check_battle(stage)
	print("手前やられの見本　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 別部品をすべて透過画像として読み、描画と表情の素材がそろっているか見る。
func _check_rig(rig: Dictionary) -> void:
	var required := ["hair_back", "body", "neck", "head", "hair_front", "arm_upper", "arm_lower",
		"hand_pressed", "face_ouch", "face_dizzy", "face_blush", "glass_crack"]
	var bones: Array = rig.bones.map(func(bone: Dictionary) -> String: return bone.id)
	_check(["root", "body", "neck", "head", "arm_upper", "arm_lower", "hand"].all(
		func(id: String) -> bool: return id in bones) and rig.parts.size() >= 8, "胴、顔、腕と手を別々の骨と部品で動かす")
	for face: String in ["ouch", "dizzy", "blush"]:
		_check(rig.get("expressions", {}).get(face, {}).get("head") == "face_%s.png" % face,
			"表情「%s」が頭の絵を切り替える" % face)
	for clip: String in ["slam", "stuck", "slide"]:
		_check(rig.clips.has(clip) and not rig.clips[clip].get("tracks", {}).is_empty(), "動き「%s」にキーがある" % clip)
	for asset: String in required:
		var path := ASSETS + asset + ".png"
		var image := Image.load_from_file(path)
		_check(image != null and not image.is_empty() and image.detect_alpha() != Image.ALPHA_NONE,
			"透過部品「%s」を読み込む" % asset)


# 動きの三段と、衝撃で同時に始まる画面効果を台本から照合する。
func _check_shot(shot: Dictionary) -> void:
	_check(is_equal_approx(float(shot.duration), 3.15), "演出の長さは3.15秒")
	var effects: Array = shot.tracks
	var portrait_clips := []
	for track: Dictionary in effects:
		if track.kind == "portrait" and track.get("source", "").ends_with("motion.json"):
			portrait_clips.append(track.properties.get("clip", ""))
	_check(portrait_clips == ["slam", "stuck", "slide"], "接近、衝突、ずり落ちの順にボーンの絵を出す")
	_check(effects.any(func(track: Dictionary) -> bool: return track.kind == "effect" and is_equal_approx(track.start, 0.35)),
		"当たる刻みに画面の色の帯がある")
	_check(effects.any(func(track: Dictionary) -> bool: return track.kind == Cuts.CAMERA_SHAKE and is_equal_approx(track.start, 0.35)),
		"当たる刻みに揺れの帯がある")
	_check(effects.any(func(track: Dictionary) -> bool: return (track.get("source", "").ends_with("glass_crack.png")
		and is_equal_approx(track.start, 0.35))), "当たる刻みにガラスのひびを出す")
	_check(effects.any(func(track: Dictionary) -> bool: return track.id == "ko_glass_hit" and track.kind == "audio"),
		"衝突音を後から割り当てられる")


# 同じ台本で役者を変えても、ひびや元の台本は変えない。
func _check_cast(shot: Dictionary, rig: Dictionary) -> void:
	var bind_actor := Callable(Cinema, "cast_shot")
	if not _check(bind_actor.is_valid(), "役者を台本へ割り当てられる"):
		return
	var saved := shot.duplicate(true)
	var source := "user://other_person/motion.json"
	var cast: Dictionary = bind_actor.call(shot, "slam", {"path": source, "data": rig})
	_check([cast.tracks[0].source, cast.tracks[1].source, cast.tracks[2].source] == [source, source, source],
		"ひとつの役者の飛来・張り付き・ずり落ちを同じ素材へ差し替える")
	_check(cast.tracks[3].source == shot.tracks[3].source and shot == saved,
		"ひびの絵と保存する元台本は変わらない")
	var incompatible := rig.duplicate(true)
	incompatible.expressions.erase("blush")
	_check(bind_actor.call(shot, "slam", {"path": source, "data": incompatible}) == shot,
		"キーで使う表情が足りない時は元の素材を使う")
	_check(bind_actor.call(shot, "slam", {}) == shot, "人材に素材がなければ元の素材を使う")


# 表示する立ち絵を作者画面で選び、地図を書き出して選択を読み直す。
func _check_author(shot: Dictionary) -> void:
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	for i in 4:
		await process_frame
	editor._open_dict(Map.blank_dict(36, 24))
	editor.set_mode("gimmick")
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	tool.add_event()
	var menu: PopupMenu = tool._add_track.get_popup()
	for index in menu.item_count:
		if menu.get_item_text(index).begins_with("戦略演出"):
			menu.id_pressed.emit(menu.get_item_id(index))
			break
	tool.tracks()[0].shot = shot
	tool.tracks()[0].shot_name = "手前やられ"
	tool._build_props()
	var person := editor.find_child("BattleCutsceneCastPerson", true, false) as LineEdit
	var portrait := editor.find_child("BattleCutsceneCastPortrait", true, false) as OptionButton
	if _check(person != null and portrait != null and portrait.item_count == 2, "作者画面で同じ素材の立ち絵を1種類として選べる"):
		person.text = PERSON
		person.text_submitted.emit(PERSON)
		portrait.select(1)
		portrait.item_selected.emit(1)
		var saved: Variant = JSON.parse_string(Map.dict_to_text(editor.map_for_save()))
		var track: Dictionary = saved.gimmick_scripts.values()[0].tracks[0]
		_check(track.cast_person == PERSON and track.cast_portrait == "slam" and not track.get("pause_battle", false),
			"地図を再読込して役者の指定を保持し、戦闘は止めない")
		var folder := OS.get_environment("VAHREN_TEMAE_CAPTURE_DIR")
		if DisplayServer.get_name() != "headless" and not folder.is_empty() and DirAccess.make_dir_recursive_absolute(folder) == OK:
			var cast := person.get_parent().get_parent() as FoldableContainer
			cast.folded = false
			await process_frame
			var parent := cast.get_parent()
			while parent != null and not parent is ScrollContainer:
				parent = parent.get_parent()
			if parent is ScrollContainer:
				parent.ensure_control_visible(cast)
			await process_frame
			await RenderingServer.frame_post_draw
			var png := root.get_texture().get_image()
			_check(png != null and png.save_png(folder.path_join("temae-actor-editor.png")) == OK, "役者を指定する実画面を保存")
	editor.queue_free()
	for i in 4:
		await process_frame


# 別の立ち絵を使う作品を、同じ台本で通常戦闘に渡すための素材を作る。
func _make_actor_rig(folder: String) -> String:
	var path := folder.path_join("motion.json")
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return ""
	for name: String in DirAccess.get_files_at(ASSETS):
		if name.get_extension() == "png" and DirAccess.copy_absolute(ASSETS.path_join(name), folder.path_join(name)) != OK:
			return ""
	var rig := Rig.load_file(ASSETS + "motion.json")
	for part: Dictionary in rig.parts:
		if part.get("id") == "head":
			part.image = "face_blush.png"
	return path if Rig.save_file(path, rig) == OK else ""


# 起動用の stage=temae_yarare か、同じ設定を渡す通常戦闘の入口を使う。
func _check_battle(stage: Dictionary) -> void:
	var bridge := root.get_node("Bridge")
	var actor_folder := ""
	var actor_path := ""
	if "stage=temae_yarare" not in OS.get_cmdline_user_args():
		var stage_copy := stage.duplicate(true)
		actor_folder = "user://temae_actor_%d" % Time.get_ticks_usec()
		actor_path = _make_actor_rig(actor_folder)
		_check(not actor_path.is_empty(), "違う立ち絵の素材を開ける")
		stage_copy.squads[0].leader_motion = actor_path
		stage_copy._seed = 12345
		bridge.battle_request = {"stage": stage_copy}
	if DisplayServer.get_name() != "headless":
		root.size = Vector2i(1920, 1080)
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle: Node = current_scene
	battle.set_process(false)
	bridge.battle_request.clear()
	_check(battle.data.stage.id == "proto_temae_yarare", "試作戦闘の起動設定を読む")
	var folder := OS.get_environment("VAHREN_TEMAE_CAPTURE_DIR")
	var rendering := DisplayServer.get_name() != "headless" and not folder.is_empty()
	if rendering:
		_check(DirAccess.make_dir_recursive_absolute(folder) == OK, "画面写真の一時フォルダーを作る")
	var sim: RefCounted = battle.sim
	var view: Node = battle.gimmick_view
	var dt: float = sim.dt
	var checkpoint_ready: bool = not actor_path.is_empty() and sim.prepare_checkpoint()
	if not actor_path.is_empty():
		_check(checkpoint_ready, "役者のいる戦闘の途中保存を準備できる")
	_check(sim.battle_person_state(PERSON) == "alive", "見本の人材が生存して出撃")
	while sim.battle_person_state(PERSON) == "alive" and sim.tick < roundi(20.0 / dt) and sim.winner == -1:
		battle._process(dt)
		if sim.battle_person_state(PERSON) == "alive" and not view._cutscene_overlays.is_empty():
			_check(false, "本人が生存中に演出が始まった")
			break
	if _check(sim.battle_person_state(PERSON) == "defeated", "普通の戦闘で本人が戦闘不能になる"):
		var defeat_tick: int = sim.tick
		if not actor_path.is_empty():
			_check(sim.battle_person_motion(PERSON).get("path") == actor_path, "倒れた本人の素材を参照できる")
		_check(view._cutscene_overlays.is_empty(), "戦闘不能になった刻みまでは待機する")
		battle._process(dt)
		var start_tick: int = sim.tick
		print("戦闘不能: %d 刻み、再生開始: %d 刻み (%.2f 秒)" % [defeat_tick, start_tick, start_tick * dt])
		_check(start_tick == defeat_tick + 1 and view._cutscene_cues.size() == 1,
			"次の刻みに演出が1回だけ始まる")
		var start_positions: PackedVector2Array = sim.pos.duplicate()
		for offset: float in TIMES:
			var tick := start_tick + roundi(offset / dt)
			for _step in range(sim.tick, tick):
				battle._process(dt)
			var time := tick * dt
			_check(sim.tick == tick, "演出中も戦闘が進む")
			var live: Array[Dictionary] = Cinema.active_layers(view._cutscene_cues, time)
			var is_during := offset < 3.15
			if _check(live.size() == int(is_during), "開始%.1f秒後の演出の有無が正しい" % offset) and is_during:
				var canvas: Control = view._cutscene_overlays.get(live[0].index, view._cutscene)
				_check(is_instance_valid(canvas) and canvas.is_visible_in_tree() and absf(canvas.seconds - (tick - start_tick) * dt) < 0.001,
					"通常画面の演出が対応する時刻を描く")
			if is_during and not live.is_empty() and offset == 0.0 and not actor_path.is_empty():
				var canvas: Control = view._cutscene_overlays.get(live[0].index)
				_check(is_instance_valid(canvas) and canvas.shot.tracks[0].source == actor_path,
					"通常戦闘の再生に人材本人の立ち絵が入る")
			if offset == 0.6:
				_check(not battle.paused and battle.speed_i == 0 and not view.dialogue_active(),
					"演出中も等速・非停止で、会話待ちに入らない")
				var moved := false
				for id in sim.pos.size():
					if sim.alive[id] == 1 and start_positions[id].distance_to(sim.pos[id]) > 0.1:
						moved = true
						break
				_check(moved, "演出を表示している間に生存ユニットが実際に移動する")
				var select_key := InputEventKey.new()
				select_key.keycode = KEY_A
				select_key.pressed = true
				select_key.ctrl_pressed = true
				root.push_input(select_key, true)
				_check(not battle.view.selected.is_empty(), "演出中のCtrl+Aで味方部隊を選択できる")
				var zoom_before: int = battle.zoom_i
				var wheel := InputEventMouseButton.new()
				wheel.position = root.get_visible_rect().size * 0.5
				wheel.button_index = MOUSE_BUTTON_WHEEL_UP
				wheel.pressed = true
				root.push_input(wheel, true)
				_check(battle.zoom_i == zoom_before + 1, "演出の上に送ったホイール入力で戦場を拡大できる")
			if checkpoint_ready and offset == 0.6:
				var bytes: PackedByteArray = sim.capture_checkpoint()
				var restored := ActiveBattle.make_sim(battle.data, battle.seed_value)
				var accepted := not bytes.is_empty() and restored.prepare_checkpoint() and restored.restore_checkpoint(bytes)
				if _check(accepted, "演出途中の保存・復元: " + restored.checkpoint_problem):
					battle.sim = restored
					sim = restored
					battle._setup_battle_view()
					view.update(time, 0.0, false)
					var resumed: Control = view._cutscene_overlays.values()[0] if not view._cutscene_overlays.is_empty() else null
					_check(is_instance_valid(resumed) and resumed.shot.tracks[1].source == actor_path
						and absf(resumed.seconds - (tick - start_tick) * dt) < 0.001,
						"再開時も同じ人材・同じ秒から表示する")
			if rendering and CAPTURE_NAMES.has(offset):
				await process_frame
				await RenderingServer.frame_post_draw
				var png := root.get_texture().get_image()
				_check(png != null and png.get_size() == Vector2i(1920, 1080)
					and png.save_png(folder.path_join(CAPTURE_NAMES[offset])) == OK, "開始%.1f秒後の1920×1080画像を保存" % offset)
		_check(view._cutscene_cues.size() == 1 and view._cutscene_overlays.is_empty(), "演出を片付け、二重に再生しない")
		_check(battle.view.visible and sim.winner == -1 and sim.tick == start_tick + roundi(3.3 / dt), "演出後も戦場が進む")
	battle.queue_free()
	await process_frame
	# 荒天のループ音の解放をオーディオスレッドに渡してから終了する。
	await create_timer(0.25).timeout
	if not actor_folder.is_empty():
		for name: String in DirAccess.get_files_at(actor_folder):
			DirAccess.remove_absolute(actor_folder.path_join(name))
		DirAccess.remove_absolute(actor_folder)


func _check(condition: bool, message: String) -> bool:
	if condition:
		passed += 1
	else:
		failed += 1
		print("NG: " + message)
	return condition
