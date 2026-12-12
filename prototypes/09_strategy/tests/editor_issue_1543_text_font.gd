# 通常の字幕書体を下見で切り替え、作品と地図を移設して修復する。
extends SceneTree

const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Geometry := preload("res://scripts/strategy/cutscene_object_geometry.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Fonts := preload("res://tests/editor_issue_1137_battle_gpu_font_repair.gd")
const EVENT := "font_scene"
const GIMMICK := "canal_warning"

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var folder := OS.get_temp_dir().path_join("vahren-text-font-%d-%d" % [
		OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(folder)
	var original := folder.path_join("original.ttf")
	var replacement := folder.path_join("replacement.ttf")
	_write(original, Marshalls.base64_to_raw(Fonts.ORIGINAL_TTF))
	_write(replacement, _wider_test_font())
	var shot := _shot(original)
	if _check(Cuts.validate(shot).is_empty() and _sample_font(shot) == original,
			"字幕帯の書体を保存形式から読み取り、描画用のフレームに渡す"):
		var invalid := _shot(folder.path_join("example.png"))
		_check(not Cuts.validate(invalid).is_empty(), "字幕の書体欄に画像を指定すると検査で止まる")
		if DisplayServer.get_name() != "headless":
			await _render(shot, original, replacement)
		_portable(folder, shot, original, replacement)
	print("字幕の書体：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _shot(font: String) -> Dictionary:
	return {"duration": 2.0, "tracks": [
		{"id": "title", "kind": "text", "start": 0.0, "end": 2.0, "font": font, "speaker": "門",
			"properties": {"text": "星の門", "x": 960.0, "y": 540.0, "line_width": 140.0}}
	]}


func _sample_font(shot: Dictionary) -> String:
	var frames: Array = Cuts.sample(shot, 0.25).get("texts", [])
	return "" if frames.is_empty() else str(frames[0].get("font", ""))


func _render(shot: Dictionary, original: String, replacement: String) -> void:
	root.size = Vector2i(960, 540)
	var canvas := Canvas.new()
	root.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.present(shot)
	canvas.seek(0.25)
	await RenderingServer.frame_post_draw
	var original_pixels := root.get_texture().get_image().get_data()
	var original_items := Geometry.items(canvas, canvas.shot)
	canvas.shot.tracks[0].font = replacement
	canvas.seek(0.25)
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().get_data() != original_pixels,
		"同じ再生位置で書体を替えると本文・話者の描画が切り替わる")
	_check(not original_items.is_empty() and Geometry.items(canvas, canvas.shot) != original_items,
		"書体を替えたときの折り返しを下見の操作枠にも反映する")
	canvas.shot.tracks[0].font = original
	canvas.seek(0.25)
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().get_data() == original_pixels,
		"元の書体に戻すと同じ文字を描画する")
	root.remove_child(canvas)
	canvas.free()


func _portable(folder: String, shot: Dictionary, original: String, replacement: String) -> void:
	var original_sha := FileAccess.get_sha256(original)
	var map: Dictionary = Loader.load_json("res://data/maps/town_workshop_bridge.json")
	map.gimmicks = [GIMMICK]
	map.gimmick_scripts = {GIMMICK: {"start": {"type": "time", "t": 0.0}, "tracks": [
		{"type": "cutscene", "shot": _shot("./original.ttf")},
	]}}
	var map_path := folder.path_join("field.json")
	_write(map_path, JSON.stringify(map).to_utf8_buffer())

	var doc := Document.new()
	doc.data = Loader.load_json("res://data/strategy/city_workshop.json")
	doc.data.events.append({"id": EVENT, "name": "星の門", "start": "show", "nodes": [
		{"id": "show", "kind": "shot", "shot": shot, "next": "done"},
		{"id": "done", "kind": "end", "text": ""},
	]})
	for base: Dictionary in doc.data.bases:
		if base.id == "workshop_city":
			base.maps.default = map_path

	var saved_path := folder.path_join("author.json")
	if not _check(doc.save(saved_path) == OK and doc.open(saved_path) == OK,
			"編集した字幕の書体指定を保存し、作品を開き直す " + doc.problem):
		return
	var output := folder.path_join("package")
	if not _check(doc.export_portable(output) == OK, "戦略と戦場の字幕書体を作品に同梱する " + doc.problem):
		return
	var moved := folder.path_join("moved")
	if not _check(DirAccess.rename_absolute(output, moved) == OK
			and DirAccess.rename_absolute(original, original + ".offline") == OK,
			"配布物を移設して元の書体を取り外す"):
		return
	var manifest := moved.path_join(Document.Assets.FILE_NAME)
	var reopened := Document.new()
	if not _check(reopened.open(manifest) == OK, "移設先で通常通り作品を開く " + reopened.problem):
		return
	var strategy_font := _strategy_font(reopened)
	var battle_font := _battle_font(reopened)
	if not _check(strategy_font.begins_with(moved + "/assets/") and battle_font.begins_with(moved + "/assets/")
			and FileAccess.get_sha256(strategy_font) == original_sha and FileAccess.get_sha256(battle_font) == original_sha,
			"移設先の戦略と戦場で同梱書体を参照する"):
		return
	DirAccess.remove_absolute(strategy_font)
	var damaged := Document.new()
	if not _check(damaged.open_for_editing(manifest) == OK,
			"書体が欠落しても修復用に作品を開く " + damaged.problem):
		return
	var report := Inspector.inspect(damaged.data)
	_check(report.any(func(issue: Dictionary) -> bool:
		return issue.get("id") == EVENT and issue.get("route") == "repair_event" \
			and issue.get("track_path") == ["title"] and issue.get("field") == "font"),
		"作品検査が書体を修復する演出を示す")
	var font_routes: Array[String] = []
	for issue: Dictionary in damaged.asset_issues():
		if issue.get("kind") != "gpu_font":
			continue
		font_routes.append(issue.route)
		var repaired := damaged.repair_embedded_map_asset(issue, replacement) if issue.get("route") == "repair_embedded" \
			else damaged.repair_asset(issue, replacement)
		_check(repaired, "引用元を修復する " + damaged.problem)
	_check("repair_event" in font_routes and "repair_embedded" in font_routes,
		"字幕書体を戦略と戦場の両方で修復する")
	if not _check(damaged.asset_issues().is_empty(), "修復後の素材検査が通る"):
		return
	var repaired_output := folder.path_join("repaired")
	if not _check(damaged.export_portable(repaired_output) == OK, "修復した作品を再配布する " + damaged.problem):
		return
	var repaired_doc := Document.new()
	var expected := FileAccess.get_sha256(replacement)
	_check(repaired_doc.open(repaired_output.path_join(Document.Assets.FILE_NAME)) == OK
		and FileAccess.get_sha256(_strategy_font(repaired_doc)) == expected
		and FileAccess.get_sha256(_battle_font(repaired_doc)) == expected,
		"再配布先の戦略と戦場が差し替えた書体を参照する " + repaired_doc.problem)


func _strategy_font(doc: Document) -> String:
	for event: Dictionary in doc.data.events:
		if event.id == EVENT:
			return _sample_font(event.nodes[0].shot)
	return ""


func _battle_font(doc: Document) -> String:
	for base: Dictionary in doc.data.bases:
		if base.id == "workshop_city":
			var loaded: Dictionary = Loader.load_all({"map": base.maps.default})
			return _sample_font(loaded.map.gimmick_scripts[GIMMICK].tracks[0].shot)
	return ""


# 試験用TTFの字形は異なるが文字送り幅は同じなので、差し替え側の幅を1000から1200にする。
func _wider_test_font() -> PackedByteArray:
	var bytes := Marshalls.base64_to_raw(Fonts.REPLACEMENT_TTF)
	var table_count := bytes[4] * 256 + bytes[5]
	for index in table_count:
		var entry := 12 + index * 16
		if bytes.slice(entry, entry + 4).get_string_from_ascii() == "hmtx":
			var offset := (bytes[entry + 8] << 24) | (bytes[entry + 9] << 16) \
				| (bytes[entry + 10] << 8) | bytes[entry + 11]
			bytes[offset] = 4
			bytes[offset + 1] = 176
			break
	return bytes


func _write(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert(file != null)
	file.store_buffer(bytes)


func _check(condition: bool, label: String) -> bool:
	if condition:
		passed += 1
	else:
		failed += 1
		printerr("失敗　" + label)
	return condition
