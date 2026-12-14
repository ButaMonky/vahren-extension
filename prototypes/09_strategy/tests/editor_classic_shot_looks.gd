# #1689 原作式の技 段階4「見た目」：戦闘画面と技のエディターの再生で、原作式の弾を絵で描く。
# 自作の数値と、試験の中で作る小さな絵（4コマの帯・光の絵）だけを使う。
#   戦闘画面：絵を読み、加算（bright）・地面（ground）の描き分け、出た弾の画面の揺れ（shake）、消えた所の光（flash）。
#   再生：同じ絵を小さな戦場に描く（揺れ・光も）。
# 使い方：xvfb-run -a godot --audio-driver Dummy --path . --script res://tests/editor_classic_shot_looks.gd
#   VAHREN_CLASSIC_LOOKS_CAPTURE=保存先.png で戦闘画面を、同じ名前の _playback.png で再生の絵を保存する。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Classic := preload("res://scripts/classic_skill.gd")
const Looks := preload("res://scripts/classic_shot_looks.gd")
const Playback := preload("res://scripts/strategy/classic_skill_playback.gd")
const PlaybackView := preload("res://scripts/strategy/classic_skill_playback_view.gd")
const Check := preload("res://tests/check_classic_shot_looks.gd")
const STRIP := "user://test_classic_shot_looks/strip.png"
const FLASH := "user://test_classic_shot_looks/flash.png"

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Check.make_strip(STRIP)
	var glow := Image.create_empty(12, 12, false, Image.FORMAT_RGBA8)
	glow.fill(Color(1.0, 1.0, 0.6, 0.8))
	glow.save_png(FLASH)
	Looks.forget_textures()
	var skill := Check.lights(STRIP)
	skill.parts.shot["flash_image"] = FLASH
	skill.parts.shot["ray"] = "200,255,255,255"
	var stage: Dictionary = Loader.load_json("res://data/stage_motion.json")
	stage._seed = 16890
	stage.squads[0].leader = "archer"
	stage.squads[0].leader_skill = skill
	stage.squads[0].leader_classic = Classic.resolve(skill, "cs_lights", {"cs_lights": skill})
	stage.squads[0].hold = true
	stage.squads[1].hold = true
	stage["_battle_transform_skills"] = {"cs_lights": skill}
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	if not _check(change_scene_to_file("res://scenes/main.tscn") == OK, "通常戦闘を開く"):
		bridge.battle_request.clear()
		_finish()
		return
	await scene_changed
	bridge.battle_request.clear()
	var game := current_scene
	game.paused = true
	var sim = game.sim
	var layer: Node2D = game.view._classic_layer
	if _check(sim.classic_enabled and layer != null and layer.get("passes") != null, "原作式の弾の層ができる"):
		sim.set_auto(0, false)
		sim.set_auto(1, false)
		await _battle(game, layer)
	game.set_process(false)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.2).timeout
	game.queue_free()
	await process_frame
	await _playback(skill)
	_finish()


func _battle(game: Node, layer: Node2D) -> void:
	var sim = game.sim
	var passes: Array = layer.passes
	_check(passes.size() == 4 and passes[2].z_index == -1 and not passes[2].z_as_relative and passes[0].z_as_relative,
		"地面の弾はユニットの下（z -1）に描く")
	_check(passes[1].material is CanvasItemMaterial and passes[1].material.blend_mode == CanvasItemMaterial.BLEND_MODE_ADD
		and passes[0].material == null, "bright の弾は加算で描く")
	var camera: Camera2D = game.camera
	var shook := false
	var saw_image := false
	var saw_ground := false
	var saw_flash := false
	var captured := false
	for i in 120:
		sim.step()
		game.view.on_step()
		layer.refresh()
		shook = shook or camera.offset != Vector2.ZERO
		saw_flash = saw_flash or not layer.flashes.is_empty()
		var shots: PackedFloat32Array = layer.shots
		for k in range(0, shots.size(), 8):
			var look: Dictionary = layer.style_of(int(shots[k]))
			saw_image = saw_image or (look.image == STRIP and Looks.texture(look.image) != null)
			saw_ground = saw_ground or look.ground
		if not captured and not shots.is_empty():
			captured = true
			await process_frame
			await RenderingServer.frame_post_draw
			var path := OS.get_environment("VAHREN_CLASSIC_LOOKS_CAPTURE")
			if not path.is_empty():
				root.get_texture().get_image().save_png(path)
		if saw_flash and saw_ground and i > 60:
			break
	_check(saw_image, "部品の絵（image）を戦闘の弾に使う")
	_check(layer.looks.size() == layer.shots.size() / 2, "見た目の値（高さ・不透明度）を弾ごとに読む")
	_check(shook, "揺れる部品が出るとカメラが揺れる")
	_check(saw_flash, "光る部品が消えた所が光る")
	_check(saw_ground, "当たった所から出た地面の部品も描く")
	# 揺れが収まったら、カメラに足した分を戻す（ほかの揺れが無ければ 0 に戻る）
	layer.shake.advance(layer.shake.remaining)
	layer._apply_shake(true)
	_check(layer.shake_offset == Vector2.ZERO and camera.offset.is_zero_approx(), "揺れが収まると揺れの分を戻す")
	await process_frame
	await RenderingServer.frame_post_draw
	_check(true, "絵の弾を描いても画面が止まらない")


func _playback(skill: Dictionary) -> void:
	var view: Control = PlaybackView.new()
	view.size = Vector2(480, 200)
	view.rebuild = func() -> RefCounted: return Playback.new(skill, "cs_lights", {"cs_lights": skill})
	root.add_child(view)
	await process_frame
	if not _check(view.ensure(), "再生の記録を作る"):
		view.queue_free()
		return
	var record: RefCounted = view.current()
	var with_image := -1
	for i in record.frames.size():
		if not record.frames[i].is_empty():
			with_image = i
			break
	_check(with_image >= 0, "再生に弾が出る")
	view.show_frame(maxi(with_image, 0) + 2)
	var bright: Control = view.find_child("ClassicBright", true, false)
	_check(bright != null and bright.material is CanvasItemMaterial, "再生でも bright は加算で描く")
	await process_frame
	await RenderingServer.frame_post_draw
	var path := OS.get_environment("VAHREN_CLASSIC_LOOKS_CAPTURE")
	if not path.is_empty():
		root.get_texture().get_image().save_png(path.get_basename() + "_playback.png")
	if not record.flashes.is_empty():
		view.show_frame(int(record.flashes[0].frame))
		await process_frame
		await RenderingServer.frame_post_draw
	_check(true, "再生で絵・光を描いても止まらない")
	view.queue_free()
	await process_frame


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


func _finish() -> void:
	print("editor_classic_shot_looks: %d passed, %d failed" % [passed, failed])
	quit(int(failed != 0))
