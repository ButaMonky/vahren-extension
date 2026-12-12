# 戦場地図にある粒子帯を作品検査で一件ずつ直し、再配布後の通常戦闘を確かめる。
extends "res://tests/editor_issue_1426_battle_cutscene_audio_repair.gd"

const Sprites := preload("res://scripts/strategy/cutscene_particle_sprites.gd")
const CutData := preload("res://scripts/strategy/cutscene_sample.gd")
const ShotPaths := preload("res://scripts/strategy/cutscene_composition.gd")
const TARGET := "workshop_city"
const CUE := "canal_warning"
const DIRECT := ["gate_left"]
const NESTED := ["child", "gate_right"]
const RED := Color("#ff1800")
const BLUE := Color("#183cff")


func _run() -> void:
	_folder = OS.get_temp_dir().path_join("vahren-battle-particle-%d-%d" % [
		OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(_folder)
	var direct_file := _folder.path_join("red.png")
	var nested_file := _folder.path_join("blue.png")
	var wrong_file := _folder.path_join("wrong.png")
	_check(_image(RED).save_png(direct_file) == OK and _image(BLUE).save_png(nested_file) == OK
		and _image(BLUE, 15).save_png(wrong_file) == OK, "二組の交換画像と格子に合わない画像を用意する")
	await _exercise(direct_file, nested_file, wrong_file)
	print("戦場演出の粒子画像修復：成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng != 0))


func _exercise(direct_file: String, nested_file: String, wrong_file: String) -> void:
	var child := {"id": "child", "kind": CutData.COMPOSITION, "start": 0.0, "end": 2.0, "shot": {
		"duration": 2.0, "tracks": [_band("gate_right", 1370.0)]}}
	var map: Dictionary = Loader.load_json("res://data/maps/town_workshop_bridge.json")
	map.gimmicks = [CUE]
	map.gimmick_scripts = {CUE: {"start": {"type": "time", "t": 0.0}, "tracks": [
		{"type": "cutscene", "shot": {"duration": 2.0, "tracks": [_band("gate_left", 550.0), child]}}
	]}}
	var original := _folder.path_join("field.json")
	_write(original, JSON.stringify(map))
	var original_hash := FileAccess.get_sha256(original)
	var work := Document.new()
	work.data = Loader.load_json("res://data/strategy/city_workshop.json")
	for base: Dictionary in work.data.bases:
		if base.id == TARGET:
			base.maps.default = original
	work.data.events[0].start = "siege"
	var first_package := _folder.path_join("first")
	if not _check(work.export_portable(first_package) == OK, "正常な粒子PNGを含む作品を配布する " + work.problem):
		return
	var manifest := first_package.path_join(Document.Assets.FILE_NAME)
	var saved := Document.new()
	if not _check(saved.open(manifest) == OK, "故障前の配布物を通常読込する " + saved.problem):
		return
	var broken_path := _battle_map(saved.data)
	var damaged: Dictionary = Loader.load_json(broken_path)
	_sprite(damaged, DIRECT).png = ""
	_write(broken_path, JSON.stringify(damaged))
	var strict := Document.new()
	_check(strict.open(manifest) != OK and "粒子" in strict.problem, "直下のPNGのみ欠落した状態でも通常読込を拒む")
	_sprite(damaged, NESTED).png = "!"
	_write(broken_path, JSON.stringify(damaged))
	var broken_hash := FileAccess.get_sha256(broken_path)
	_check(_resolves_later_cue(damaged, direct_file), "破損を報告しても後続の別演出の相対素材を解決する")
	var invalid := damaged.duplicate(true)
	_sprite(invalid, NESTED).pivot = [0.25]
	_check(not Cuts.resolve_map(invalid, broken_path, true).problem.is_empty(),
		"画像以外の設定が壊れた地図は修復用読込でも拒む")

	var editor := Editor.new()
	root.add_child(editor)
	await process_frame
	editor._load(manifest)
	await process_frame
	if not _check(editor.doc.repairing_assets, "作者画面から配布作品を修復用に開く " + editor._status.text):
		editor.queue_free()
		return
	var repaired := await _repair_images(editor, broken_path, direct_file, nested_file, wrong_file)
	var authored := _folder.path_join("repaired.json")
	var ready := repaired and _check(editor.doc.save(authored) == OK and strict.open(authored) == OK,
		"修復版を別名保存して通常読込する " + editor.doc.problem)
	editor.queue_free()
	await process_frame
	if not ready:
		return
	_check(FileAccess.get_sha256(original) == original_hash and FileAccess.get_sha256(broken_path) == broken_hash,
		"元の地図と壊れた配布元の地図を上書きしない")
	var out := _folder.path_join("repaired-package")
	var moved := _folder.path_join("moved")
	if not _check(strict.export_portable(out) == OK and DirAccess.rename_absolute(out, moved) == OK
		and DirAccess.rename_absolute(first_package, first_package + ".offline") == OK
		and DirAccess.remove_absolute(direct_file) == OK and DirAccess.remove_absolute(nested_file) == OK,
		"再配布物を移設し、交換元の画像と配布元なしで開く " + strict.problem):
		return
	if _check(strict.open(moved.path_join(Document.Assets.FILE_NAME)) == OK, "再配布した作品だけで通常読込する " + strict.problem):
		await _battle(strict.data, moved)


func _resolves_later_cue(damaged: Dictionary, image: String) -> bool:
	var map := damaged.duplicate(true)
	var background := {"id": "ok", "kind": "background", "start": 0.0, "end": 2.0,
		"source": "./" + image.get_file()}
	map.gimmick_scripts["later"] = {"tracks": [{"type": "cutscene", "shot": {
		"duration": 2.0, "tracks": [background]}}]}
	var resolution := Cuts.resolve_map(map, _folder.path_join("field.json"))
	return "粒子" in resolution.problem and background.source == image


func _repair_images(editor: Control, old_map: String, direct_file: String, nested_file: String, wrong_file: String) -> bool:
	var first := _issue(editor.doc.asset_issues(), DIRECT)
	var second := _issue(editor.doc.asset_issues(), NESTED)
	if not _check(not first.is_empty() and not second.is_empty() and first.slot != second.slot
			and first.map_path == old_map and second.map_path == old_map
			and first.id == TARGET and second.id == TARGET, "同名の二帯を拠点・ギミック・入れ子IDで区別する"):
		return false
	_check(_reject_locked(editor.doc.data, old_map, nested_file), "親に鍵がある入れ子のPNGは書き換えない")
	_check(not editor.doc.repair_embedded_map_asset(first, wrong_file) and _battle_map(editor.doc.data) == old_map,
		"格子と合わないPNGでは指定先を変更しない")
	if not await _choose(editor, DIRECT, direct_file):
		return false
	var staged := _battle_map(editor.doc.data)
	var map: Dictionary = Loader.load_json(staged)
	if not _check(staged != old_map and _sprite_color(map, DIRECT).is_equal_approx(RED)
			and _issue(editor.doc.asset_issues(), DIRECT).is_empty()
			and not _issue(editor.doc.asset_issues(), NESTED).is_empty(), "直下だけを修復して別の欠落は残す"):
		return false
	_check(not editor.doc.repair_embedded_map_asset(second, nested_file)
		and _battle_map(editor.doc.data) == staged, "修復前の古い検査行では次の帯を変更しない")
	_check(editor.doc.export_portable(_folder.path_join("still-broken")) != OK, "残りの欠落を放置したまま配布できない")
	if not await _choose(editor, NESTED, nested_file):
		return false
	map = Loader.load_json(_battle_map(editor.doc.data))
	return _check(editor.doc.asset_issues().is_empty() and _sprite_color(map, DIRECT).is_equal_approx(RED)
		and _sprite_color(map, NESTED).is_equal_approx(BLUE)
		and float(_sprite(map, NESTED).fps) == 6.0 and int(_sprite(map, NESTED).frames) == 2
		and _sprite(map, NESTED).pivot == [0.25, 0.75], "入れ子も修復し、両帯の画像・格子・速さ・支点を保つ")


func _reject_locked(data: Dictionary, source: String, replacement: String) -> bool:
	var locked_map: Dictionary = Loader.load_json(source)
	locked_map.gimmick_scripts[CUE].tracks[0].shot.tracks[1].locked = true
	var locked_path := _folder.path_join("locked.json")
	_write(locked_path, JSON.stringify(locked_map))
	var current := Document.new()
	current.data = data.duplicate(true)
	for base: Dictionary in current.data.bases:
		if base.id == TARGET:
			base.maps.default = locked_path
	var issue := _issue(current.asset_issues(), NESTED)
	return issue.get("track_locked", false) and not current.repair_embedded_map_asset(issue, replacement) \
		and _battle_map(current.data) == locked_path


func _choose(editor: Control, path: Array, replacement: String) -> bool:
	for list: ItemList in editor.find_children("StrategyProjectIssues", "ItemList", true, false):
		if list.get_window().visible and list.get_window() != root:
			list.get_window().hide()
	if not _check(Menu.press_item(editor, "作品の検査…"), "作品の検査を開き直す"):
		return false
	await process_frame
	for list: ItemList in editor.find_children("StrategyProjectIssues", "ItemList", true, false):
		if not list.is_visible_in_tree() or not list.get_window().visible:
			continue
		for index in list.item_count:
			var row: Dictionary = list.get_item_metadata(index)
			if row.get("kind") == "embedded_particle_png" and row.get("track_path") == path:
				await _replace(editor, list, index, replacement, false)
				return true
	return _check(false, "修復一覧から該当の粒子帯を選ぶ " + str(path))


func _battle(data: Dictionary, folder: String) -> void:
	var bridge := root.get_node("Bridge")
	bridge.core = null
	bridge.battle_request.clear()
	bridge.battle_result.clear()
	if not _check(change_scene_to_file(STRATEGY_SCENE) == OK, "通常の戦略画面を開く"):
		return
	var game := await _wait_scene(STRATEGY_SCENE)
	if not _check(game != null, "移設作品の出撃を準備する"):
		return
	game._workshop_scenario = data
	game._start_new("blue")
	if not _check(_press_visible(game._story_view, "戦略地図へ"), "章から出撃先へ進む"):
		return
	var attack: Dictionary = game.core.make_attack(["pilot"], TARGET)
	attack.seed = 3987
	game._open_battle_dialog(attack, "attack")
	if not _check(_press_visible(game.dialog, "戦う（戦闘画面へ）"), "通常の戦闘開始を押す"):
		return
	var battle := await _wait_scene(BATTLE_SCENE)
	var map_path := _battle_map(data)
	if not _check(battle != null and battle.sim != null and battle.sim.native != null
			and map_path.begins_with(folder + "/") and bridge.battle_request.stage.map == map_path,
			"通常戦闘で移設先の修復済み地図を使う"):
		return
	battle.set_process(false)
	for step in 15:
		battle._process(battle.sim.dt)
	var canvas: Control = battle.gimmick_view._cutscene
	if not _check(canvas != null and canvas.visible and not canvas._pose.get("particles", []).is_empty(),
			"修復した戦場演出が起動して粒子を発生させる"):
		return
	if DisplayServer.get_name() != "headless":
		await _check_pixels(canvas)
	battle.queue_free()
	await process_frame


func _check_pixels(canvas: Control) -> void:
	await RenderingServer.frame_post_draw
	var visible := root.get_texture().get_image()
	canvas.hide()
	await RenderingServer.frame_post_draw
	var hidden := root.get_texture().get_image()
	var red := 0
	var blue := 0
	for y in range(0, visible.get_height(), 2):
		for x in range(0, visible.get_width(), 2):
			var color := visible.get_pixel(x, y)
			if color.is_equal_approx(hidden.get_pixel(x, y)):
				continue
			red += int(color.r > 0.40 and color.r > 2.0 * maxf(color.g, color.b))
			blue += int(color.b > 0.40 and color.b > 2.0 * maxf(color.r, color.g))
	_check(red > 9 and blue > 9, "通常戦闘で直下と入れ子の差し替えた粒子を描画する")


func _battle_map(data: Dictionary) -> String:
	for base: Dictionary in data.get("bases", []):
		if base.id == TARGET:
			return base.maps.default
	return ""


func _issue(rows: Array[Dictionary], path: Array) -> Dictionary:
	for row: Dictionary in rows:
		if row.get("kind") == "embedded_particle_png" and row.get("track_path") == path:
			return row
	return {}


func _band(id: String, x: float) -> Dictionary:
	var emitter := CutData.EMITTER_DEFAULT.duplicate(true)
	emitter.merge({"continuous": false, "bursts": [[0, 1]], "speed": 0.0, "gravity": 0.0,
		"sprite": Sprites.pack_sheet(_image(Color.GREEN).save_png_to_buffer(), 2, 1, 2, 6.0, Vector2(0.25, 0.75)).sprite}, true)
	return {"id": id, "title": "同名の粒子", "kind": CutData.PARTICLE, "start": 0.0, "end": 2.0,
		"properties": {"x": x, "y": 530.0, "size": 70.0}, "emitter": emitter}


func _image(color: Color, width := 32) -> Image:
	var image := Image.create_empty(width, 16, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return image


func _sprite(map: Dictionary, path: Array) -> Dictionary:
	return ShotPaths.track_at_path(map.gimmick_scripts[CUE].tracks[0].shot, path).emitter.sprite


func _sprite_color(map: Dictionary, path: Array) -> Color:
	var decoded := Sprites.read(_sprite(map, path))
	return decoded.image.get_pixel(1, 1) if decoded.problem.is_empty() else Color.TRANSPARENT
