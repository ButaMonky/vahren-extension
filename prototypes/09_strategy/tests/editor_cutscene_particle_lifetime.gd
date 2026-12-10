# 粒自身の寿命の曲線、作者操作、保存した戦略・戦闘演出の画素を比べる。
extends "res://tests/editor_cutscene_particles.gd"

const Presets := preload("res://scripts/strategy/cutscene_particle_presets.gd")
const PROBES := [Vector2(710, 540), Vector2(860, 540), Vector2(1010, 540),
	Vector2(743, 540), Vector2(710, 573), Vector2(860, 593), Vector2(913, 540)]

var _battle_probe := false


func _run() -> void:
	var smoke := _smoke()
	var shot := {"duration": 3.0, "tracks": [smoke]}
	smoke.emitter.lifetime_curves = {"opacity": [[-0.1, 100.0]]}
	if _check(not Cuts.validate(shot).is_empty(), "寿命の0%より前のキーを拒否"):
		_check_curves(smoke, shot)
	if DisplayServer.get_name() != "headless":
		folder = "user://particle-lifetime-%d" % Time.get_ticks_usec()
		DirAccess.make_dir_recursive_absolute(folder)
		root.size = Vector2i(STAGE)
		await _author_smoke()
		for file in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder.path_join(file))
		DirAccess.remove_absolute(folder)
	print("粒自身の寿命の曲線　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _smoke() -> Dictionary:
	var emitter: Dictionary = Cuts.EMITTER_DEFAULT.duplicate()
	emitter.merge({"rate": 2, "lifetime": 1.0, "angle": 90.0, "spread": 0.0,
		"speed": 300.0, "gravity": 0.0}, true)
	return {"id": "smoke", "kind": "particle", "start": 0.0, "end": 3.0, "emitter": emitter,
		"properties": {"x": 710.0, "y": 540.0, "size": 100.0, "opacity": 0.9, "color": "#ffffff"},
		"keys": {}}


func _check_curves(smoke: Dictionary, shot: Dictionary) -> void:
	smoke.emitter.erase("lifetime_curves")
	var frame: Dictionary = Cuts.sample(shot, 1.0).particles[0]
	var legacy := Cuts.particle_points(frame)
	var model: Variant = load("res://scripts/strategy/cutscene_sample.gd")
	if not _check(model.get_script_method_list().any(func(item: Dictionary) -> bool: return item.name == "particle_lifetime_look"), "共有サンプラーで粒の見た目を読める"):
		return
	var elapsed: Array[float] = []
	var points: PackedVector3Array = model.particle_points(frame, null, elapsed)
	_check(legacy.to_byte_array() == points.to_byte_array() and elapsed == [0.5, 0.0], "同じコマの出生順と従来の数値を保つ")
	var legacy_look: Vector4 = model.particle_lifetime_look({}, 0.5)
	_check(legacy_look == Vector4(1, 0.5, 0, 1), "未指定の曲線は旧来どおり")
	smoke.emitter.lifetime_curves = {"size": [[0, 100, "curve", [0.25, 0.25, 0.75, 0.75]], [1, 300]],
		"color": [[0, "#ffc040"], [1, "#3080ff"]], "opacity": [[0, 100], [1, 20]],
		"rotation": [[0, 0], [1, 180]]}
	smoke.emitter.aspect = 0.4
	var older: Vector4 = model.particle_lifetime_look(smoke.emitter, elapsed[0])
	var newer: Vector4 = model.particle_lifetime_look(smoke.emitter, elapsed[1])
	_check(older.is_equal_approx(Vector4(2, 0.6, 90, 0.4))
		and newer.is_equal_approx(Vector4(1, 1, 0, 0.4)), "年齢順に拡大・薄まり・回転を評価")
	var authored: Dictionary = smoke.emitter.duplicate(true)
	var samples := Cuts.ParticleBirths.new()
	var seek_ages: Array[float] = []
	Cuts.particle_points(Cuts.sample(shot, 2.32).particles[0], samples, seek_ages)
	Cuts.particle_points(Cuts.sample(shot, 1.0).particles[0], samples, seek_ages)
	_check(seek_ages == elapsed, "出生キャッシュでも直接時刻に戻ると同じ経過割合")
	for bad: Variant in [{"size": [[0, 100], [0, 200]]}, {"color": [[0, "bad color"]]},
			{"opacity": [[1.01, 45]]}, {"rotation": [[0, 15, "curve", [0, 4, 0, 0]]]}, {"unknown": [[0, 1]]}]:
		smoke.emitter.lifetime_curves = bad
		_check(not Cuts.validate(shot).is_empty(), "寿命曲線の不正な時刻・値・制御点・項目を拒否")
	smoke.emitter = authored
	var preset := Presets.capture("青く冷える煙", smoke)
	var destination := _smoke()
	destination.id = "destination"
	destination.emitter.lifetime = 2.0
	var preset_path := "user://particle-lifetime-preset-%d.json" % Time.get_ticks_usec()
	var exported := Presets.write_file(preset_path, preset.preset)
	var imported := Presets.read_file(preset_path)
	_check(exported.is_empty() and imported.problem.is_empty()
		and imported.preset.emitter.lifetime_curves == JSON.parse_string(JSON.stringify(authored.lifetime_curves)),
		"新しい設定を書き出し、旧形式と同じ入り口から読み込む")
	DirAccess.remove_absolute(preset_path)
	var applied := Presets.build_track(preset.preset, destination)
	if not _check(preset.problem.is_empty() and applied.problem.is_empty() and applied.track.emitter == authored
			and destination.id == applied.track.id and not destination.emitter.has("lifetime_curves"), "既存の形式で寿命曲線を独立複製"):
		return
	applied.track.emitter.lifetime_curves.size[0][1] = 71
	_check(smoke.emitter.lifetime_curves.size[0][1] == 100
		and preset.preset.emitter.lifetime_curves.size[0][1] == 100, "適用先を変えても元の設定とプリセットに伝わらない")


func _author_smoke() -> void:
	var workshop := Editor.new()
	workshop.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	var shot := _art()
	shot.tracks[1].properties.y = 880.0
	shot.tracks[1].properties.text = "煙が広がる"
	shot.tracks.append(_smoke())
	workshop.initial_data.events[0].nodes[0].shot = shot
	root.add_child(workshop)
	workshop._open_events()
	var work = workshop.get_child(workshop.get_child_count() - 1)._shot
	var smoke_index := Workbench.KeyTools.track_index(work.shot, "smoke")
	work.select_track(smoke_index)
	if work.find_child("ParticleLifetimeOpen", true, false) == null:
		_press(work._fields, "素材と時間", true)
	await process_frame
	var open := work.find_child("ParticleLifetimeOpen", true, false) as Button
	if not _check(open != null, "制作画面の粒子欄に寿命曲線を開くボタンがある"):
		workshop.free()
		return
	open.pressed.emit()
	var channel := work.find_child("ParticleLifetimeChannel", true, false) as OptionButton
	var age := work.find_child("ParticleLifetimeAge", true, false) as Range
	var add := work.find_child("ParticleLifetimeAdd", true, false) as Button
	var aspect := work.find_child("ParticleLifetimeAspect", true, false) as SpinBox
	aspect.value = 0.4
	var values := {"大きさ": [100.0, 300.0], "色": [Color("#ffc040"), Color("#3080ff")],
		"不透明度": [100.0, 20.0], "回転": [0.0, 180.0]}
	for label: String in values:
		_select(channel, label)
		for i in 2:
			age.value = float(i) * 100.0
			add.pressed.emit()
			var field_name := "ParticleLifetimeColorValue" if label == "色" else "ParticleLifetimeNumberValue"
			var field: Control = work.find_child(field_name, true, false)
			if field is ColorPickerButton:
				field.color = values[label][i]
				field.color_changed.emit(field.color)
			else:
				field.value = values[label][i]
	_select(channel, "大きさ")
	var keys := work.find_child("ParticleLifetimeKeys", true, false) as OptionButton
	keys.select(0)
	keys.item_selected.emit(0)
	var ease = work.find_child("ParticleLifetimeEase", true, false)
	var history: int = work.get_edit_history().position
	var ease_picked := _select(ease._preset, "ベジェ曲線")
	shot = work.shot
	_check(ease_picked and work.get_edit_history().position == history + 1
		and shot.tracks[smoke_index].emitter.lifetime_curves.size[0][2] == "curve", "区間のベジェを画面で設定し一回の履歴に残す")
	_check(shot.tracks[smoke_index].emitter.lifetime_curves.size() == 4 and Cuts.validate(shot).is_empty(),
		"大きさ・色・不透明度・回転を作者の操作で設定")
	work.seek(1.0)
	var refresh := work.find_child("ParticleLifetimeRefreshBirths", true, false) as Button
	var birth := work.find_child("ParticleLifetimeBirth", true, false) as OptionButton
	refresh.pressed.emit()
	birth.select(0)
	birth.item_selected.emit(0)
	_check(birth.item_count == 2 and is_equal_approx(age.value, 50.0), "今のコマで古い方の粒を選び、その粒の歳で下見")
	age.value = 75.0
	_check(is_equal_approx(work.time, 1.0), "粒だけの下見は演出自体の再生位置を変えない")
	var after := await _pixels(work._canvas, PROBES)
	_check(after[0].r > after[1].r and after[1].b > after[0].b and _same_color(after[2], BACKDROP),
		"同じ画面で異なる出生の粒を色、濃さ、背景の画素で比較")
	_check(after[3].r > BACKDROP.r + 0.08 and _same_color(after[4], BACKDROP)
		and after[5].b > BACKDROP.b + 0.07 and _same_color(after[6], BACKDROP),
		"古い煙で大きさと回転の差を実画素で確認")
	work.seek(2.2)
	_drag_time(work, 1.0)
	_release_time(work)
	work.seek(1.0)
	_check(await _pixels(work._canvas, PROBES) == after, "直接移動と逆スクラブの画素が一致")
	var capture := OS.get_environment("VAHREN_PARTICLE_LIFETIME_CAPTURE")
	if not capture.is_empty():
		_check(root.get_texture().get_image().save_png(capture) == OK, "演出の調整画面を記録")
	var path := folder.path_join("scenario.json")
	var saved := Author.new()
	if _check(workshop.doc.save(path) == OK and saved.open(path) == OK, "作者の操作で作った寿命曲線を保存・再読込"):
		var loaded: Dictionary = saved.data.events[0].nodes[0].shot
		_check(loaded.tracks[smoke_index].emitter == JSON.parse_string(JSON.stringify(shot.tracks[smoke_index].emitter)),
			"四つの曲線と粒の形が全て残る")
		var game := Player.new()
		root.add_child(game)
		game.begin(saved.data.events[0], {})
		game.set_process(false)
		game._canvas.seek(1.0)
		var runtime := await _pixels(game._canvas, PROBES)
		var matches := true
		for i in after.size():
			matches = _same_color(runtime[i], after[i]) and matches
		_check(matches, "再読込後の戦略演出でも同じ二粒を描く")
		game.free()
		workshop.free()
		await _battle_smoke(path, loaded, after)
	else:
		workshop.free()


func _battle_smoke(path: String, shot: Dictionary, editor_pixels: PackedColorArray) -> void:
	# 継承元の地図への取り込みと通常戦闘を使い、二粒の中心を採る。
	_battle_probe = true
	await _check_battle(path, shot, PackedColorArray([editor_pixels[0], editor_pixels[1]]))
	_battle_probe = false


func _pixels(canvas: Control, points: Array) -> PackedColorArray:
	if _battle_probe:
		return await super._pixels(canvas, [PROBES[0], PROBES[1]])
	return await super._pixels(canvas, points)
