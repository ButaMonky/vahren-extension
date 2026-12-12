# 技に同梱したPNGと、同梱データが欠けた場合の作者の入口を照合する。
extends "res://tests/editor_battle_skill_particle_lifetime.gd"

const Inspect := preload("res://scripts/strategy/scenario_project_inspector.gd")
const DRAW_COLOR := Color("#37a7f1")


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := OS.get_temp_dir().path_join("vahren-skill-png-audit-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	var map_path := folder.path_join("floor.json")
	var raw := Map.blank_dict(24, 18)
	raw.terrain_palette.g = "dirt"
	_write(map_path, Map.dict_to_text(raw))
	var png_path := folder.path_join("author-chip.png")
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(DRAW_COLOR)
	if not _check(image.save_png(png_path) == OK, "自作の粒子コマPNGを保存する"):
		_finish()
		return
	var loaded := Life.ParticleSprites.read_png_file(png_path)
	var packed := Life.ParticleSprites.pack_png(loaded.get("bytes", PackedByteArray()))
	var preset := _life_preset("作者素材 " + folder.get_file(), false)
	preset.emitter.sprite = packed.get("sprite", {})
	if not _check(packed.get("problem", "no picture").is_empty() and Presets.validate(preset).is_empty(),
		"PNGを技用の粒子プリセットに埋め込む"):
		_finish()
		return
	var id := await _author_lifetime(folder, map_path, {"launch": preset, "hit": preset})
	var moved := folder.path_join("moved/シナリオ.json")
	var author_png_removed := DirAccess.remove_absolute(png_path) == OK
	var doc := Editor.Document.new()
	if _check(not id.is_empty() and author_png_removed and not FileAccess.file_exists(png_path)
		and doc.open(moved) == OK, "元のPNGと登録を外して配布した作品を厳格読込"):
		var stage := _stage(doc.data)
		var skill: Dictionary = stage.squads[0].leader_skill
		var image_key := Life.ParticleSprites.image_key(preset.emitter.sprite)
		_check(Life.ParticleSprites.image_key(skill.projectile_particles.hit.emitter.sprite) == image_key,
			"戦略から渡った技に作者の画像を保持する")
		stage.squads = [_squad(0, START, skill), _squad(1, TARGET)]
		await _battle_image(stage, DRAW_COLOR)
		await _check_corruption(folder, moved, id)
	_finish()


# 戦闘の命中通知で、組み込んだPNGが実際のTextureに届く。
func _battle_image(stage: Dictionary, hit_color: Color) -> void:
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
	var observed := {}
	for frame in 130:
		sim.step()
		game.view.on_step()
		if layer == null:
			break
		for play: Dictionary in layer.plays:
			if play.tick != sim.tick or not play.has("art") or play.art.textures.size() != 1:
				continue
			var texture: Texture2D = play.art.textures[0]
			var decoded: Image = texture.get_image()
			var expected := hit_color if play.phase == "hit" else DRAW_COLOR
			if decoded != null and decoded.get_pixel(4, 4).is_equal_approx(expected):
				observed[play.phase] = true
		if observed.size() == 2:
			break
	_check(observed.has("launch") and observed.has("hit"), "通常戦闘の発射・命中の両方に同梱PNGが届く")
	game.queue_free()
	await process_frame


# 命中側のPNGだけを空にし、復旧用の読込と検査の案内を比較する。
func _check_corruption(folder: String, moved: String, id: String) -> void:
	var data: Dictionary = Loader.load_json(moved)
	var particles: Dictionary = data.battle_skills[id].projectile_particles
	var launch: Dictionary = particles.launch.duplicate(true)
	particles.hit.emitter.sprite.png = ""
	var broken := folder.path_join("moved/damaged.json")
	_write(broken, JSON.stringify(data))
	var original_sha := FileAccess.get_sha256(broken)
	var strict := Editor.Document.new()
	_check(strict.open(broken) == ERR_INVALID_DATA, "破損した画像の作品を通常読込が拒否する")
	_check_invalid_work(folder, data, id)
	_check_particle_fields(moved.get_base_dir(), data, id)
	var author := Editor.Document.new()
	if not _check(author.open_for_editing(broken) == OK and author.repairing_assets,
		"作者は画像だけが破損した作品を修復用に開ける"):
		return
	var issues := Inspect.inspect(author.data, moved.get_base_dir())
	var offered := false
	for issue: Dictionary in issues:
		if issue.get("id") == id and issue.get("route") == "skill_definition" and "命中の粒子" in issue.message:
			offered = true
	_check(offered, "通常の作品検査が技IDと命中欄を案内する")
	_check(author.save(folder.path_join("should-not-save.json")) == ERR_INVALID_DATA
		and author.export_portable(folder.path_join("should-not-export")) == ERR_INVALID_DATA,
		"未修復の画像がある作品は保存・配布できない")
	_check(author.data.battle_skills[id].projectile_particles.hit.emitter.sprite.png == "",
		"修復用に開いただけでは技の内容を変えない")
	var edited := await _repair_in_editor(broken, id)
	if not _check(edited != null, "検査から技を開き、命中欄だけのプリセットを置き換える"):
		return
	_check(edited.data.battle_skills[id].projectile_particles.launch == launch
		and edited.asset_issues().is_empty(), "発射側を維持し、再検査で欠落が解消する")
	var repaired := folder.path_join("moved/repaired.json")
	var export_dir := folder.path_join("re-export")
	var final_dir := folder.path_join("receiver")
	var receiver := Editor.Document.new()
	if _check(edited.save(repaired) == OK and FileAccess.get_sha256(broken) == original_sha
		and edited.export_portable(export_dir) == OK and DirAccess.rename_absolute(export_dir, final_dir) == OK
		and receiver.open(final_dir.path_join("シナリオ.json")) == OK,
		"元の作品を保ち、修復版を別名で保存・再配布して移設先で厳格に開く"):
		var stage := _stage(receiver.data)
		stage.squads = [_squad(0, START, stage.squads[0].leader_skill), _squad(1, TARGET)]
		await _battle_image(stage, Color("#d83c90"))


# 画像以外の正しさを、作者用読込でも緩めない。
func _check_invalid_work(folder: String, source: Dictionary, id: String) -> void:
	var invalid := folder.path_join("invalid.json")
	var doc := Editor.Document.new()
	var data := source.duplicate(true)
	data.battle_skills[id].reach = -1.0
	_write(invalid, JSON.stringify(data))
	_check(doc.open_for_editing(invalid) == ERR_INVALID_DATA, "画像と射程が両方壊れた技は開けない")
	data = source.duplicate(true)
	data.battle_skills[id].projectile_particles.hit.emitter.sprite.columns = 0
	_write(invalid, JSON.stringify(data))
	_check(doc.open_for_editing(invalid) == ERR_INVALID_DATA, "画像の格子が無効な技は開けない")
	data = source.duplicate(true)
	data.battle_skills[id].projectile_particles.hit.emitter.rate = 400
	_write(invalid, JSON.stringify(data))
	_check(doc.open_for_editing(invalid) == ERR_INVALID_DATA, "同じ粒子の発生率が無効な技は開けない")


# 技種ごとの粒子欄をすべて修復一覧と厳格読込の対照で確認する。
func _check_particle_fields(directory: String, source: Dictionary, id: String) -> void:
	var cases := [
		[Skill.instant_beam("光線"), "beam_particles", "launch"],
		[Skill.homing_shot("飛び道具"), "projectile_particles", "hit"],
		[Skill.ground_field("地面設置"), "ground_particles", "place"],
		[Skill.summon_wave("召喚", "soldier"), "summon_particles", "appear"],
		[Skill.spear("固定攻撃"), "fixed_strike_particles", "prepare"],
		[Skill.area_burst("範囲攻撃"), "area_burst_particles", "activate"],
	]
	var preset: Dictionary = source.battle_skills[id].projectile_particles.hit
	var candidate := directory.path_join("particle-fields.json")
	for row: Array in cases:
		var data := source.duplicate(true)
		var skill: Dictionary = row[0]
		skill[row[1]] = {row[2]: preset}
		data.battle_skills[id] = skill
		_write(candidate, JSON.stringify(data))
		var author := Editor.Document.new()
		var strict := Editor.Document.new()
		var accepted := author.open_for_editing(candidate) == OK
		var issues := author.asset_issues() if accepted else []
		_check(accepted and strict.open(candidate) == ERR_INVALID_DATA and issues.size() == 1
			and issues[0].id == id and issues[0].slot == row[1] + "/" + row[2],
			skill.name + "の破損画像を修復一覧の該当欄に案内する")


# 既存の修復一覧から該当の技を開き、既存の命中欄で選び直す。
func _repair_in_editor(broken: String, id: String) -> Editor.Document:
	var preset := _life_preset("代わりの画像 " + str(OS.get_process_id()), false)
	var replacement := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	replacement.fill(Color("#d83c90"))
	preset.emitter.sprite = Life.ParticleSprites.pack_png(replacement.save_png_to_buffer()).sprite
	if not Presets.save_new(Presets.DIRECTORY, preset).is_empty():
		return null
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	editor._load(broken)
	await process_frame
	await process_frame
	var issue_window: Window = null
	for child: Node in editor.get_children():
		if child is Inspect and child.visible:
			issue_window = child
			break
	var result: Editor.Document
	if issue_window != null:
		var played: Array[Dictionary] = []
		editor.play_requested.connect(func(work: Dictionary) -> void: played.append(work))
		_check(_press(editor, "試遊") and played.is_empty() and "命中の粒子" in editor._status.text,
			"作品の試遊も未修復の技の名前と命中欄を案内して止める")
		var items := issue_window.find_child("StrategyProjectIssues", true, false) as ItemList
		for row in items.item_count:
			var issue: Dictionary = items.get_item_metadata(row)
			if issue.get("id") == id and "命中の粒子" in issue.message:
				items.select(row)
				items.item_selected.emit(row)
				_press(issue_window, "問題の場所へ")
				break
		await process_frame
		var skill := editor.get_child(editor.get_child_count() - 1)
		var hit := skill.find_child("ProjectileHitParticles", true, false) as OptionButton
		if hit != null and skill._active == id and _choose(hit, preset.name):
			result = editor.doc
	editor.queue_free()
	await process_frame
	var registration := Presets.DIRECTORY.path_join(String(preset.name).to_lower().sha256_text() + ".json")
	DirAccess.remove_absolute(registration)
	return result


func _write(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(content)
	file.close()
