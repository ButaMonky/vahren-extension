# 戦場に埋め込まれた背景・立ち絵の破損を、拠点単位の修復と移設後の読込で照合する。
extends "res://tests/editor_issue_1137_map_asset_repair.gd"

const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")


func _run() -> void:
	await _run_kind("background", "png")
	await _run_kind("background", "jpg")
	await _run_kind("portrait", "webp")
	print("戦場の埋め込み画像の修復　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng != 0))


# 背景と立ち絵を別々の作品にして、どちらも拠点単位の修復から再配布まで通す。
func _run_kind(kind: String, extension: String) -> void:
	_folder = ProjectSettings.globalize_path("user://battle-image-repair-%s-%d-%d" % [
		kind, OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(_folder)
	var map_path := _folder.path_join("field.json")
	var broken := _folder.path_join("共有.png")
	var good := _folder.path_join("正常.png")
	var replacement := _folder.path_join("交換." + extension)
	var invalid := _folder.path_join("壊れた交換." + extension)
	_write(broken, "not a PNG")
	_write(invalid, "not an image")
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.ROYAL_BLUE)
	_check(image.save_png(good) == OK, "同じ演出の正常な帯のPNGを作る")
	image.fill(Color.GREEN)
	var saved_image: Error
	match extension:
		"jpg": saved_image = image.save_jpg(replacement)
		"webp": saved_image = image.save_webp(replacement)
		_: saved_image = image.save_png(replacement)
	_check(saved_image == OK, "差し替え用の%sを作る" % extension.to_upper())
	var signal_track := _track("signal_board", "./共有.png")
	signal_track.kind = kind
	var map: Dictionary = Loader.load_json("res://data/maps/town_workshop_bridge.json")
	map.gimmick_scripts = {"canal_warning": {"tracks": [{"type": "cutscene", "shot": {
		"duration": 1.0, "tracks": [signal_track, _track("other_image", "./正常.png")],
	}}]}}
	_write(map_path, JSON.stringify(map))
	var map_hash := FileAccess.get_sha256(map_path)
	var broken_hash := FileAccess.get_sha256(broken)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	var east: Dictionary = editor.doc.data.bases[0]
	var west: Dictionary = editor.doc.data.bases[1]
	east.name = "同名の門"
	west.name = east.name
	east.maps.default = map_path
	west.maps.default = map_path
	var out := _folder.path_join("package")
	_check(editor.doc.export_portable(out) != OK and "画像を開けません" in editor.doc.problem, "破損したまま配布できない")
	_check(Menu.press_item(editor, "作品の検査…"), "通常の作品検査を開く")
	var list := editor.find_child("StrategyProjectIssues", true, false) as ItemList
	var rows := _map_rows(list)
	if _check(rows.size() == 2, "同じ地図でも両拠点の破損した画像帯を出す"):
		var first: Dictionary = list.get_item_metadata(rows[0])
		var second: Dictionary = list.get_item_metadata(rows[1])
		_check(first.id != second.id and "を開けません" in first.message and "共有.png" in first.message,
			"関連する拠点と帯が分かり、破損を欠落と区別できる")
		_check(not editor.doc.repair_embedded_map_asset(first, broken, false) and east.maps.default == map_path,
			"交換候補が壊れている場合は元の参照を維持する")
		_check(not editor.doc.repair_embedded_map_asset(first, invalid, false) and east.maps.default == map_path,
			"拡張子が対応形式でも画像の中身が壊れていれば拒む")
		await _replace(editor, list, rows[0], replacement, false)
		if not _check(east.maps.default != map_path and west.maps.default == map_path,
				"選んだ拠点の地図コピーだけを更新する"):
			editor.free()
			return
		_check(FileAccess.get_sha256(map_path) == map_hash and FileAccess.get_sha256(broken) == broken_hash,
			"元の地図と壊れた画像を上書きしない")
		var tracks := _image_tracks(Loader.load_json(east.maps.default))
		_check(tracks[0].kind == kind and tracks[0].source == replacement and tracks[1].source == good,
			"選んだ画像帯だけに%sを設定し、正常な画像帯はそのまま" % extension.to_upper())
		_check(editor.doc.export_portable(out) != OK, "破損がある共有先を残した状態では配布できない")
		rows = _map_rows(list)
		if _check(rows.size() == 1 and list.get_item_metadata(rows[0]).id == second.id, "再検査には残りの拠点だけが出る"):
			await _replace(editor, list, rows[0], replacement, false)
			_check(_map_rows(list).is_empty(), "両拠点を直せば指摘が消える")
			_verify_moved_package(editor.doc, out, good, replacement, kind)
	editor.free()


func _verify_moved_package(doc, out: String, good: String, replacement: String, kind: String) -> void:
	var saved := _folder.path_join("fixed.json")
	var reopened := Document.new()
	_check(doc.save(saved) == OK and reopened.open(saved) == OK, "修復した作品を保存して厳格に再読込する")
	if not _check(reopened.export_portable(out) == OK, "正常な画像を同梱して配布する"):
		print(reopened.problem)
		return
	var moved := _folder.path_join("moved")
	_check(DirAccess.rename_absolute(out, moved) == OK
		and DirAccess.rename_absolute(good, good + ".offline") == OK
		and DirAccess.rename_absolute(replacement, replacement + ".offline") == OK, "元画像を外して配布先を移設する")
	var manifest := moved.path_join("シナリオ.json")
	var portable := Document.new()
	if not _check(portable.open(manifest) == OK, "移設先の作品を厳格に開く"):
		print(portable.problem)
		return
	var map_path: String = portable.data.bases[0].maps.default
	var loaded := Loader.load_all({"map": map_path})
	var tracks := _image_tracks(loaded.map)
	var canvas := Canvas.new()
	var fixed: Texture2D = canvas._texture(tracks[0].source)
	var unchanged: Texture2D = canvas._texture(tracks[1].source)
	_check(tracks[0].kind == kind and String(tracks[0].source).begins_with(moved + "/") and fixed != null
		and FileAccess.get_sha256(tracks[0].source) == FileAccess.get_sha256(replacement + ".offline"),
		"移設先の戦場から修復した%sを演出の画像読込で開く" % replacement.get_extension().to_upper())
	_check(String(tracks[1].source).begins_with(moved + "/") and unchanged != null
		and FileAccess.get_sha256(tracks[1].source) == FileAccess.get_sha256(good + ".offline"),
		"同じ戦場の正常な帯も移設先に残る")
	canvas.free()
	_write(tracks[0].source, "damaged after packaging")
	var damaged := Document.new()
	_check(damaged.open(manifest) != OK and "画像を開けません" in damaged.problem,
		"配布側で壊された画像も厳格読込の時点で拒む")
	var editing := Document.new()
	if not _check(editing.open_for_editing(manifest) == OK and editing.repairing_assets, "破損した配布版を編集用に開く"):
		return
	var issues: Array[Dictionary] = editing.asset_issues()
	for issue: Dictionary in issues:
		if issue.route == "repair_embedded" and issue.kind == "image" and "signal_board" in issue.message:
			_check(editing.repair_embedded_map_asset(issue, tracks[1].source, false), "配布版で破損した帯を再修復する")
	_check(not issues.is_empty() and editing.asset_issues().is_empty(), "配布版を再修復すると指摘が消える")
	var repacked := _folder.path_join("repacked")
	_check(editing.export_portable(repacked) == OK and Document.new().open(repacked.path_join("シナリオ.json")) == OK,
		"再修復した配布版を再配布して厳格に開く")


func _image_tracks(map: Dictionary) -> Array:
	return map.gimmick_scripts.canal_warning.tracks[0].shot.tracks
