# 同じ登録素材を弾の発射・命中に割り当て、通常戦闘の二つの年齢を描く。
extends "res://tests/editor_projectile_particle_presets.gd"

const Life := preload("res://scripts/strategy/cutscene_sample.gd")


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var legacy := "legacy-pixels" in OS.get_cmdline_user_args()
	var folder := OS.get_temp_dir().path_join("vahren-skill-lifetime-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	var map_path := folder.path_join("floor.json")
	var raw := Map.blank_dict(24, 18)
	raw.terrain_palette.g = "dirt"
	var file := FileAccess.open(map_path, FileAccess.WRITE)
	file.store_string(Map.dict_to_text(raw))
	file.close()
	var preset := _life_preset("煙 " + folder.get_file(), legacy)
	var both := {"launch": preset, "hit": preset}
	var ids := await _author_lifetime(folder, map_path, both)
	var opened := Editor.Document.new()
	if not ids.is_empty() and _check(opened.open(folder.path_join("moved/シナリオ.json")) == OK,
			"元の登録を外した後で移動先の作品を開く"):
		var stage := _stage(opened.data)
		var authored: Dictionary = stage.squads[0].leader_skill
		var expected: Variant = JSON.parse_string(JSON.stringify(preset.emitter))
		_check(authored.projectile_particles.launch.emitter == expected and authored.projectile_particles.hit.emitter == expected,
			"同じプリセットの曲線と形が発射・命中に残る")
		stage.squads = [_squad(0, START, authored), _squad(1, TARGET)]
		var with_particles := await _lifetime_battle(stage, legacy)
		var plain := stage.duplicate(true)
		plain.squads[0].leader_skill.erase("projectile_particles")
		var without := await _fight(plain, 1)
		_check(with_particles.hp == without.hp and with_particles.hash == without.hash,
			"粒子の有無で通常戦闘の命中・体力・照合値を変えない")
	_finish()


func _life_preset(title: String, legacy: bool) -> Dictionary:
	var preset := _preset(title, "#ffffff")
	preset.span = 2.4
	preset.properties.size = 64.0
	preset.emitter.merge({"rate": 2.0, "lifetime": 1.0, "angle": 90.0, "speed": 240.0}, true)
	if not legacy:
		preset.emitter.aspect = 0.35
		preset.emitter.lifetime_curves = {
			"size": [[0.0, 100.0], [1.0, 240.0]],
			"color": [[0.0, "#ff601f", "step"], [0.5, "#208cff", "step"]],
			"opacity": [[0.0, 100.0, "step"], [0.5, 35.0, "step"]],
			"rotation": [[0.0, 0.0, "step"], [0.5, 90.0, "step"]]}
	return preset


# 既存の技エディターの操作を使い、一つのプリセットを両方の段階に選ぶ。
func _author_lifetime(folder: String, map_path: String, both: Dictionary) -> String:
	var preset: Dictionary = both.launch
	if not _check(Presets.save_new(Presets.DIRECTORY, preset).is_empty(), "寿命の曲線のあるプリセットを登録"):
		return ""
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	_press(editor, "技を作る…")
	await process_frame
	var dialog := editor.get_child(editor.get_child_count() - 1) as Window
	if not _check(dialog != null and _press(dialog, "追尾弾を追加"), "制作画面から追尾弾を作る"):
		editor.queue_free()
		return ""
	var launch := dialog.find_child("ProjectileLaunchParticles", true, false) as OptionButton
	var hit := dialog.find_child("ProjectileHitParticles", true, false) as OptionButton
	var id: String = dialog._active
	_check(_choose(launch, preset.name) and _choose(hit, preset.name) and _press(dialog, "選んだ人材に割り当てる")
		and editor.doc.data.persons[0].battle_skill == id, "同じ登録を発射・命中に選び人材に割り当てる")
	editor.doc.data.bases[1].maps = {"default": ProjectSettings.globalize_path(map_path)}
	editor.doc.data.bases[1].battle_gimmicks = []
	var draft := folder.path_join("draft.json")
	editor._save(draft)
	var stored := Editor.Document.new()
	var export := folder.path_join("moved")
	var saved := stored.open(draft) == OK and stored.export_portable(export) == OK
	_check(saved, "設定した戦略作品を移動できる形で保存")
	editor.queue_free()
	await process_frame
	var registration := Presets.DIRECTORY.path_join(String(preset.name).to_lower().sha256_text() + ".json")
	DirAccess.remove_absolute(registration)
	DirAccess.remove_absolute(map_path)
	DirAccess.remove_absolute(draft)
	_check(not FileAccess.file_exists(registration), "プリセットの元の登録を取り除く")
	return id if saved else ""


# 作成・再読込した技でネイティブの発射・着弾通知を実際に出す。
func _lifetime_battle(stage: Dictionary, legacy: bool) -> Dictionary:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.paused = true
	root.add_child(game)
	bridge.battle_request.clear()
	game.set_process(false)
	var sim = game.sim
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var layer = game.view._projectile_particles
	var shown := {"launch": false, "hit": false}
	for i in 130:
		sim.step()
		game.view.on_step()
		if layer == null:
			break
		for play: Dictionary in layer.plays.duplicate():
			if play.tick != sim.tick or shown[play.phase]:
				continue
			shown[play.phase] = true
			if play.phase == "launch":
				var launch: PackedFloat32Array = sim.native.get_projectile_launches()
				_check(launch.size() >= 6 and play.anchor.is_equal_approx(
					game.view.project_foot(Vector2(launch[2], launch[3]), play.source)), "寿命の設定をしても発射位置は実際の通知と一致")
			else:
				_check(play.target >= 0 and play.anchor.is_equal_approx(game.view.foot_of(play.target)),
					"命中の煙は対象の足元から出る")
			if DisplayServer.get_name() != "headless":
				await _inspect_lifetime_pixels(game, layer, play, legacy)
		if shown.hit:
			break
	_check(shown.launch and shown.hit, "通常戦闘で実発射と実命中の粒子を確認")
	var result := {"hp": sim.hp.duplicate(), "hash": sim.native.checksum()}
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	game.queue_free()
	await process_frame
	return result


# 二粒の位置、縦横の長さ、背景からの混色をGPUの画素で調べる。
func _inspect_lifetime_pixels(game: Node, layer, play: Dictionary, legacy: bool) -> void:
	var all: Array[Dictionary] = layer.plays.duplicate()
	layer.plays.assign([play])
	var clock: float = layer._display_time
	for i in 14:
		layer.advance(0.045)
	var age: float = layer._age(play)
	var sampled: Dictionary = Life.sample(play.shot, age).particles[0]
	var ages: Array[float] = []
	var particles := Life.particle_points(sampled, null, ages)
	if not _check(particles.size() == 2 and ages[0] > 0.5 and ages[1] < 0.5, "異なる寿命段階の二粒が同時にある"):
		layer.plays.assign(all)
		layer._display_time = clock
		return
	var older: Vector2 = play.anchor + Vector2(particles[0].x, particles[0].y)
	var younger: Vector2 = play.anchor + Vector2(particles[1].x, particles[1].y)
	game.camera.position = (older + younger) / 2.0
	game.camera.zoom = Vector2.ONE
	game.camera.make_current()
	game.camera.force_update_scroll()
	game.view.advance(0.0)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var transform: Transform2D = game.view.get_global_transform_with_canvas()
	if legacy:
		var sample_center := Vector2i(transform * ((older + younger) / 2.0))
		var region := Rect2i(sample_center - Vector2i(104, 45), Vector2i(208, 90))
		var pixels := image.get_region(region).get_data()
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		digest.update(pixels)
		print("legacy-pixels %s %s" % [play.phase, digest.finish().hex_encode()])
	else:
		layer.hide()
		await RenderingServer.frame_post_draw
		var background := root.get_texture().get_image()
		layer.show()
		var young_ink := _at(image, transform * younger)
		var older_ink := _at(image, transform * older)
		var older_bg := _at(background, transform * older)
		_check(young_ink.r - young_ink.b > 0.6 and older_ink.b - older_bg.b > 0.16
			and older_ink.b - older_bg.b < 0.4, play.phase + "　色と不透明度が生まれた時刻で異なる")
		var across_young := transform * (younger + Vector2(0, 26))
		var beside_young := transform * (younger + Vector2(28, 0))
		var high_older := transform * (older + Vector2(0, 36))
		var side_older := transform * (older + Vector2(34, 0))
		_check(_at(image, across_young).is_equal_approx(_at(background, across_young))
			and _at(image, beside_young).r - _at(background, beside_young).r > 8.0 / 255.0
			and _at(image, high_older).b - _at(background, high_older).b > 15.0 / 255.0
			and _at(image, side_older).is_equal_approx(_at(background, side_older)),
			play.phase + "　古い煙が大きくなり縦へ回転する")
		var capture := OS.get_environment("VAHREN_SKILL_LIFETIME_CAPTURE")
		if not capture.is_empty() and play.phase == "hit":
			_check(image.save_png(capture) == OK, "実戦の着弾効果の画面を記録")
	layer.plays.assign(all)
	layer._display_time = clock
	layer.queue_redraw()


func _at(image: Image, at: Vector2) -> Color:
	return image.get_pixelv(Vector2i(at))
