# 見本の骨と演出を読み、通常戦闘の刻みで再生して画面を残す。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const Cinema := preload("res://scripts/battle_cutscene.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")

const STAGE := "res://data/stage_temae_yarare.json"
const GIMMICK := "battle/cutscenes/temae_yarare_sample.json"
const ASSETS := "res://library/共通/motions/temae_yarare_sample/"
const TIMES := [4.9, 5.0, 5.6, 6.8, 7.6, 8.3]
const CAPTURE_NAMES := {5.0: "temae-yarare-5-0.png", 5.6: "temae-yarare-5-6.png",
	6.8: "temae-yarare-6-8.png", 7.6: "temae-yarare-7-6.png"}

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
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
		if _check(track.get("type") == "cutscene" and float(track.get("at", -1)) == 5.0
				and Cinema.playable(shot), "5秒から通常画面で再生できる演出がある"):
			_check_shot(shot)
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


# 起動用の stage=temae_yarare か、同じ設定を渡す通常戦闘の入口を使う。
func _check_battle(stage: Dictionary) -> void:
	var bridge := root.get_node("Bridge")
	if "stage=temae_yarare" not in OS.get_cmdline_user_args():
		var stage_copy := stage.duplicate(true)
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
	var dt: float = battle.sim.dt
	for time: float in TIMES:
		var tick := roundi(time / dt)
		for _step in range(battle.sim.tick, tick):
			if battle.sim.winner != -1:
				break
			battle._process(dt)
		_check(battle.sim.tick == tick and battle.sim.winner == -1, "通常戦闘を%.1f秒まで進める" % time)
		var view: Node = battle.gimmick_view
		var live: Array[Dictionary] = Cinema.active_layers(view._cutscene_cues, time)
		var is_during := time >= 5.0 and time < 8.15
		if _check(live.size() == int(is_during), "%.1f秒で演出の有無が正しい" % time) and is_during:
			var canvas: Control = view._cutscene_overlays.get(live[0].index, view._cutscene)
			_check(is_instance_valid(canvas) and canvas.is_visible_in_tree() and absf(canvas.seconds - (time - 5.0)) < 0.001,
				"通常画面の演出が対応する時刻を描く")
		if rendering and CAPTURE_NAMES.has(time):
			await process_frame
			await RenderingServer.frame_post_draw
			var png := root.get_texture().get_image()
			_check(png != null and png.get_size() == Vector2i(1920, 1080)
				and png.save_png(folder.path_join(CAPTURE_NAMES[time])) == OK, "%.1f秒の1920×1080画像を保存" % time)
	_check(battle.view.visible and battle.gimmick_view._cutscene_overlays.is_empty(),
		"演出を片付け、戦場を描き続ける")
	battle.queue_free()
	await process_frame
	# 荒天のループ音の解放をオーディオスレッドに渡してから終了する。
	await create_timer(0.25).timeout


func _check(condition: bool, message: String) -> bool:
	if condition:
		passed += 1
	else:
		failed += 1
		print("NG: " + message)
	return condition
